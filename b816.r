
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
    31                          IO_CLOCK_EPOCH = IO+$a0	; 8 bytes, little endian: seconds since 1970 (UTC)
    32                          IO_CLOCK_MS = IO+$a8	; 2 bytes: milliseconds
    33                          IO_CLOCK_HOUR = IO+$aa
    34                          IO_CLOCK_MINUTE = IO+$ab
    35                          IO_CLOCK_SECOND = IO+$ac
    36                          IO_CLOCK_MONTH = IO+$ad	; 0-11
    37                          IO_CLOCK_DOM = IO+$ae
    38                          IO_CLOCK_YEAR = IO+$af	; 2 bytes
    39                          IO_CLOCK_DOW = IO+$b1	; 0-6, Sunday = 0
    40                          IO_CLOCK_UPDATE = IO+$b2	; write: read the clock into the above
    41                          IO_SND_REG_WRITE = IO+$101	; the sound (docs/audio.md), for BEEP: write a voice
    42                          IO_SND_REG = IO+$102	; 4 bytes: a register's value
    43                          IO_SND_REG_SELECT = IO+$106	; the register
    44                          IO_SND_TRIGGER = IO+$107	; write a voice: it starts
    45                          IO_SND_OFF = IO+$109	; write a voice: it stops
    46                          IO_SND_ON = IO+$111	; $80: sound on
    47                          IO_SND_MIX = IO+$128	; the mix: the voices' sum / 2^n
    48                          BEEPVOICE = 31	; BEEP's voice
    49                          
    50                          MLI_ENTRY = $1010	; the ProDOS 8 MLI in ROM (docs/mli.md): D6.B call, A6 table
    51                          MLI_FILER = $1018	; the ROM filer's command line (returns when it quits)
    52                          MLI_CATALOG = $1020	; print a catalog: A0 = counted path (0 = the prefix)
    53                          EDVEC = $1028	; the screen editor (docs/editor.md): JMP abs.l, A6 = its table
    54                          MLI_FBUFS = $178000	; the I/O buffers of files #1-#8, 1024 bytes each
    55                          MLI_LSBUF = $17a400	; the I/O buffer of LOAD and SAVE
    56                          MLI_LTBUF = $17a800	; LOADTEXT: a line of the file (2048 bytes)
    57                          LTMAX = 2047	; (the longest line LOADTEXT takes)
    58                          BASTOP = MLI_FBUFS	; BASIC's memory (blocks, packs, listings) ends here: the
    59                          					; file, filer and LOAD/SAVE buffers are above it
    60                          
    61                          FP_INIT = IO+$40	; FP commands: bit 6 = 0 FACC / 1 FARG, $20 = 80 bit
    62                          FP_MUL = IO+$42
    63                          FP_DIV = IO+$43
    64                          FP_ADD = IO+$44
    65                          FP_SUB = IO+$45
    66                          FP_LN = IO+$46
    67                          FP_ILOAD = IO+$47
    68                          FP_EXP = IO+$49
    69                          FP_SIN = IO+$4a
    70                          FP_COS = IO+$4b
    71                          FP_TAN = IO+$4c
    72                          FP_ATN = IO+$4d
    73                          FP_POW = IO+$4e
    74                          FP_CMP = IO+$4f
    75                          FP_FROMA = IO+$50
    76                          FP_TOA = IO+$51
    77                          FP_FUNC = IO+$52	; low bits: 0 log10 1 sqrt 2 abs 3 neg 4 floor 5 ceil 6 trunc 7 round 8 asin 9 acos
    78                          FP_CLASS = IO+$53	; FPCOND: 1 zero, 2 negative, $10 NaN, $20 infinite
    79                          FP_ISAVEC = IO+$54	; to FPINT, FPCOND $20 if out of range
    80                          FP_TOAF = IO+$55	; fixed point text, low bits = decimals
    81                          FP_TOAE = IO+$56	; exponent text
    82                          FPCOND = $1bfcbf
    83                          FPASCII = $1bfcc0
    84                          FPINT = $1bfcd8
    85                          FPACC = $1bfce0
    86                          FPARG = $1bfcf0
    87                          X = $20	; extended (80 bit) operation on FACC
    88                          XA = $60	; extended operation on FARG
    89                          
    90                          BRKKEY = 26	; Ctrl-Z stops a program (Ctrl-C belongs to tconsole)
    91                          DEF_LOMEM = $10000
    92                          DEF_HIMEM = $16ffff
    93                          RAMTOP = $180000	; video memory starts here
    94                          X1CEND = $200000	; the end of memory (UNPACK can read the ROM too)
    95                          
    96                          ; ---------------------------------------------------------------- internal variables (at LOMEM, A6)
    97                          
    98                          D_MAGIC = 0
    99                          D_LOMEM = 4	; where this block was set up (checked by the warm start)
   100                          D_HIMEM = 8	; HIMEM as given (last usable byte)
   101                          D_MEMTOP = 12	; HIMEM+1, even: the variable table grows down from here
   102                          D_PRGEND = 16	; the zero word that ends the program
   103                          D_VARBOT = 20	; bottom of the variable table
   104                          D_STRBOT = 24	; string heap: start
   105                          D_STRTOP = 28	; string heap: next free byte
   106                          D_TMPPTR = 32	; temporary strings: grow down from VARBOT, reset every statement
   107                          D_GARBAGE = 36	; bytes of dead strings in the heap
   108                          D_CURLIN = 40	; line being run (D_DIRBUF for a direct command)
   109                          D_STMT = 44	; start of the statement being run
   110                          D_CSP = 48	; control stack pointer (grows down)
   111                          D_DATLIN = 52	; READ position: line,
   112                          D_DATPTR = 56	; and text pointer
   113                          D_CONTLIN = 60	; CONT: line,
   114                          D_CONTPTR = 64	; and text pointer (0 = can't continue)
   115                          D_GCROOT = 68	; garbage collection: one more string pointer to update
   116                          D_FORVAR = 72	; FOR: variable address
   117                          D_INSAVE = 76	; INPUT: start of the statement, to redo it
   118                          D_SWDEFP = 80	; SWITCH: DEFAULT text pointer (0 = none),
   119                          D_SWDEFL = 84	; and line
   120                          D_SLIF = 88	; .b running the THEN part of a one line IF
   121                          D_TRACE = 89	; .b TRON
   122                          D_DATIN = 90	; .b READ: 0 = find a DATA statement, 1 = at its first item, 2 = after an item
   123                          D_FORKIND = 92	; .w FOR: variable kind
   124                          D_NAMELEN = 94	; .w name just parsed
   125                          D_NAME = 96	; 32 bytes
   126                          D_VA = 128	; value accumulator (16 bytes)
   127                          D_VB = 144	; left operand
   128                          D_VC = 160	; scratch value
   129                          D_VZERO = 176	; 16 zero bytes: the value of a missing array element
   130                          D_SWVAL = 192	; SWITCH value
   131                          D_FORLIM = 208	; FOR limit
   132                          D_FORSTEP = 224	; FOR step
   133                          D_WORK = 240	; 8 bytes
   134                          D_NUMBUF = 256	; 64 bytes: number to text
   135                          D_SCRATCH = 320	; 64 bytes: text to number
   136                          D_WORD = 384	; 64 bytes: keyword being crunched
   137                          D_GARG = 448	; 8 longs: graphics statement arguments
   138                          D_GCNT = 480	; .w how many
   139                          D_GRCOLOR = 482	; .w GRCOLOR
   140                          D_GW = 484	; .w screen width in pixels
   141                          D_GH = 486	; .w height
   142                          D_GROW = 488	; .w bytes per row
   143                          D_GDEEP = 490	; .b 1 = 4096 colors (2 bytes per pixel)
   144                          D_SPRAREA = 492	; the sprite area: its start,
   145                          D_SPRLEN = 496	; and length
   146                          D_PMLO = 500	; ?Protected memory: what's in the way, from,
   147                          D_PMHI = 504	; to,
   148                          D_PMWHAT = 508	; and its name
   149                          D_INBUF = 512	; 256 bytes: input line
   150                          D_ONERR = 1800	; ON ERROR GOTO line
   151                          D_ERRLIN = 1804	; the line (pointer) of the last trapped error
   152                          D_ERRSTMT = 1808	; and its statement
   153                          D_FNFRAME = 1812	; the innermost FN call's parameters (0 = none)
   154                          D_UFMT = 1816	; PRINT USING: the format,
   155                          D_UFLEN = 1820	; its length,
   156                          D_UPOS = 1824	; where we are in it
   157                          D_ERRNUM = 1828	; ERR
   158                          D_ERRLINE = 1832	; ERL
   159                          D_ERRCODE = 1836	; .w the error (our number)
   160                          D_ONERRF = 1838	; .b ON ERROR is set
   161                          D_INERR = 1839	; .b running an error handler
   162                          D_UNL = 1840	; .b PRINT USING: no new line at the end
   163                          D_UTYPE = 1841	; .b field: 1 number, 2 !, 3 \ \, 4 &
   164                          D_UBEF = 1842	; .w positions before the point
   165                          D_UDIG = 1844	; .w # positions before the point
   166                          D_UDEC = 1846	; .w digits after the point
   167                          D_UPT = 1848	; .b there is a point
   168                          D_UCOMMA = 1849	; .b commas
   169                          D_UPLUS = 1850	; .b leading +
   170                          D_UTRAIL = 1851	; .b trailing sign: 1 -, 2 +
   171                          D_USTAR = 1852	; .b ** fill
   172                          D_UDOLLAR = 1853	; .b $
   173                          D_UEXP = 1854	; .b ^^^^
   174                          D_UWID = 1856	; .w \ \ width
   175                          D_RNEW = 1860	; RENUM: new first number,
   176                          D_RFROM = 1864	; from this old line,
   177                          D_RSTEP = 1868	; step
   178                          D_LBLCNT = 1872	; .w labels in the cache
   179                          D_LBLOK = 1874	; .b 0 = no cache, 1 = all labels in it, 2 = too many for it
   180                          D_STMTSP = 1876	; the stack pointer each statement starts with
   181                          D_TMPBASE = 1880	; temporary strings start here (0 = at VARBOT)
   182                          D_GCFLOOR = 1884	; garbage collection leaves the heap below this alone (0 = none)
   183                          D_CALLFR = 1888	; the innermost multi-line FN/PROC call's frame (0 = none)
   184                          D_PGROW = 1892	; .w HELP's pager: rows since the last pause
   185                          D_GRAD = 1894	; .b drawing a gradient: pset works out each pixel's color
   186                          D_GDX = 1896	; gradient: the change along x (fixed point, 4096 = 1)
   187                          D_GDY = 1898	; .w and along y
   188                          D_GMIN = 1924	; the value at the start color (64 bits)
   189                          D_GRANGE = 1932	; from there to the end color (64 bits)
   190                          D_ECX = 1940	; big ellipses: the middle x (a float, 10 bytes),
   191                          D_ECY = 1952	; the middle y,
   192                          D_EA = 1964	; half the width,
   193                          D_EB = 1976	; half the height,
   194                          D_ET = 1988	; and a scratch value
   195                          D_OUTPTR = 2000	; when not 0, putc writes here instead (MLIST)
   196                          D_INGP = 2004	; INGEST: where it is in the text,
   197                          D_INGN = 2008	; lines taken in,
   198                          D_INGL = 2012	; and the text line it's on
   199                          D_FREF = 2016	; 8 bytes: files #1-#8: the ProDOS ref_num (0 = not open)
   200                          D_FMODE = 2024	; 8 bytes: 0 closed, 1 INPUT, 2 OUTPUT or APPEND; bit 7 (INPUT):
   201                          					; the last line ended with a CR (a LF next is skipped)
   202                          D_FCOL = 2032	; 8 bytes: the column PRINT # is at in each file (stops at 255)
   203                          D_FOUT = 2040	; .b putc writes to this file (1-8; PRINT #, WRITE #), 0 = screen
   204                          D_LSREF = 2041	; .b LOADTEXT's file (its ref_num) while it reads it, else 0
   205                          D_EDP = 2042	; EDIT: where it is in the edited text (0 = not taking it in)
   206                          					; (2046-2047 free)
   207                          D_GSHIFT = 1908	; .w shift that brings the range under 65536
   208                          D_GRNG16 = 1910	; .w the range shifted
   209                          D_GC1 = 1912	; 3 bytes: the start color's red, green, blue
   210                          D_GDR = 1916	; .w end - start: red
   211                          D_GDG = 1918	; .w green
   212                          D_GDB = 1920	; .w blue
   213                          D_NODITHER = 1922	; .b DITHER 0 (zero, the start: gradients are dithered)
   214                          D_CRUNCH = 768	; 512 bytes: crunched program line
   215                          D_DIRBUF = 1280	; a direct command as a line: length, $ffff, text, then a zero word
   216                          D_CSTBOT = 2048	; control stack
   217                          D_CSTTOP = 10240
   218                          D_LBLTAB = 10240	; label cache: LBLMAX entries of LB_SIZE
   219                          D_SIZE = 16384	; the program starts here
   220                          
   221                          ; label cache entries (built when a label is first looked up, dropped when the program
   222                          ; or the variables are cleared)
   223                          LB_NAME = 0	; the name, in the program text (after the *)
   224                          LB_LINE = 4	; the line it starts
   225                          LB_HASH = 8	; .w
   226                          LB_LEN = 10	; .w
   227                          LB_SIZE = 12
   228                          LBLMAX = (D_SIZE-D_LBLTAB)/LB_SIZE
   229                          
   230                          MAXLINE = 500	; crunched line length limit
   231                          
   232                          ; an FN call's parameters, on the stack: entries are laid out like variables
   233                          FN_PREV = 0	; the call outside this one
   234                          FN_CNT = 4	; .w parameters
   235                          FN_KIND = 6	; .w the function's kind
   236                          FN_CALLER = 8	; the caller's text pointer
   237                          FN_EXPR = 12	; the definition's expression
   238                          FN_ENT = 16
   239                          FN_ESIZE = 56	; size.l, kind.b, namelen.b, name (32), data (16)
   240                          FN_MAX = 8
   241                          FN_SIZE = FN_ENT+FN_MAX*FN_ESIZE
   242                          
   243                          ; a program line: length.w (whole line, even), number.l, the crunched text, a zero
   244                          LNUM = 2	; offset of the line number
   245                          LH = 6	; offset of the text
   246                          DIRECT = $ffffffff	; the line number of a direct command
   247                          
   248                          ; values: a 16 byte block. +0 type.w, +4 data: int64 (hi.l, lo.l), 80 bit float (Intel
   249                          ; byte order, 10 bytes), or string (pointer.l, length.l)
   250                          T_INT = 1
   251                          T_FLT = 2
   252                          T_STR = 3
   253                          
   254                          ; variable kinds (the suffix): %, &, none, $. Bit 7 set = array
   255                          K_INT = 1	; 32 bit integer (4 bytes)
   256                          K_LONG = 2	; 64 bit integer (8 bytes)
   257                          K_FLT = 3	; 80 bit float (10 bytes)
   258                          K_STR = 4	; string descriptor: pointer.l, length.l (8 bytes)
   259                          
   260                          ; variable table entry: size.l, kind.b, namelen.b, name (padded to even), data
   261                          ; array data: ndims.w, count.l * ndims, elements
   262                          ; string heap block: owner.l (the descriptor), length.l, the characters (padded to even)
   263                          
   264                          ; control stack frames
   265                          FRAME = 52
   266                          F_FOR = 1
   267                          F_GOSUB = 2
   268                          F_WHILE = 3
   269                          F_REPEAT = 4
   270                          F_CALL = 5	; a multi-line FN/PROC is running (RETURN, NEXT, FOR stop here)
   271                          FR_TYPE = 0	; .w
   272                          FR_KIND = 2	; .w FOR: variable kind
   273                          FR_VAR = 4	; FOR: variable address
   274                          FR_LINE = 8
   275                          FR_TEXT = 12
   276                          FR_LIMIT = 16	; FOR: limit value (16)
   277                          FR_STEP = 32	; FOR: step value (16)
   278                          FR_SLIF = 48	; .b
   279                          
   280                          ; operators for binop
   281                          OP_ADD = 1
   282                          OP_SUB = 2
   283                          OP_MUL = 3
   284                          OP_DIV = 4
   285                          OP_IDIV = 5
   286                          OP_MOD = 6
   287                          OP_POW = 7
   288                          OP_AND = 8
   289                          OP_OR = 9
   290                          OP_XOR = 10
   291                          OP_REL = 16	; relational: OP_REL + mask of 1 = equal, 2 = less, 4 = greater
   292                          OP_EQ = OP_REL+1
   293                          OP_LT = OP_REL+2
   294                          OP_LE = OP_REL+3
   295                          OP_GT = OP_REL+4
   296                          OP_GE = OP_REL+5
   297                          OP_NE = OP_REL+6
   298                          
   299                          ; error numbers (index into errmsgs)
   300                          E_SN = 0	; syntax
   301                          E_OM = 1	; out of memory
   302                          E_US = 2	; undefined statement (line)
   303                          E_TM = 3	; type mismatch
   304                          E_OV = 4	; overflow
   305                          E_DZ = 5	; division by zero
   306                          E_FC = 6	; illegal function call
   307                          E_NF = 7	; NEXT without FOR
   308                          E_RG = 8	; RETURN without GOSUB
   309                          E_OD = 9	; out of data
   310                          E_BS = 10	; bad subscript
   311                          E_DD = 11	; redimensioned array
   312                          E_LS = 12	; string too long
   313                          E_CN = 13	; can't continue
   314                          E_ST = 14	; formula too complex
   315                          E_WW = 15	; WEND without WHILE
   316                          E_UR = 16	; UNTIL without REPEAT
   317                          E_WH = 17	; WHILE without WEND
   318                          E_IF = 18	; IF without ENDIF
   319                          E_SW = 19	; SWITCH without ENDSWITCH
   320                          E_LL = 20	; line too long
   321                          E_UF = 21	; undefined function
   322                          E_RW = 22	; RESUME without error
   323                          E_UP = 23	; unprintable error (ERROR n with a number BASIC doesn't use)
   324                          E_ID = 24	; illegal direct
   325                          E_UL = 25	; undefined label
   326                          E_AN = 26	; array not dimensioned
   327                          E_DF = 27	; DEF without END FN/END PROC
   328                          E_EF = 28	; END FN without RETURN
   329                          E_EP = 29	; END PROC without PROC
   330                          E_NP = 30	; not a packed program (or a damaged one)
   331                          E_PV = 31	; packed by a different version of BASIC
   332                          E_BN = 32	; bad file number (not 1-8, or not open)
   333                          E_FNF = 33	; file not found
   334                          E_BM = 34	; bad file mode (INPUT # from an output file, ...)
   335                          E_AO = 35	; file already open
   336                          E_IO = 36	; device I/O error (and any other ProDOS error)
   337                          E_FE = 37	; file already exists
   338                          E_DK = 38	; disk full
   339                          E_IE = 39	; input past end
   340                          E_NM = 40	; bad file name
   341                          E_TF = 41	; too many files
   342                          E_DU = 42	; device unavailable
   343                          E_PD = 43	; permission denied
   344                          E_PN = 44	; path not found
   345                          E_PM = 45	; protected memory (D_PMWHAT, D_PMLO, D_PMHI say what)
   346                          E_LAST = 45	; the last error number
   347                          
   348                          ; ---------------------------------------------------------------- tokens
   349                          
   350                          TK_END = $80	; statements, in the order of stmttab
   351                          TK_FOR = $81
   352                          TK_NEXT = $82
   353                          TK_DATA = $83
   354                          TK_INPUT = $84
   355                          TK_DIM = $85
   356                          TK_READ = $86
   357                          TK_LET = $87
   358                          TK_GOTO = $88
   359                          TK_RUN = $89
   360                          TK_IF = $8a
   361                          TK_RESTORE = $8b
   362                          TK_GOSUB = $8c
   363                          TK_RETURN = $8d
   364                          TK_REM = $8e
   365                          TK_STOP = $8f
   366                          TK_ON = $90
   367                          TK_POKE = $91
   368                          TK_PRINT = $92
   369                          TK_CONT = $93
   370                          TK_LIST = $94
   371                          TK_CLEAR = $95
   372                          TK_NEW = $96
   373                          TK_CLS = $97
   374                          TK_LOCATE = $98
   375                          TK_COLOR = $99
   376                          TK_WHILE = $9a
   377                          TK_WEND = $9b
   378                          TK_REPEAT = $9c
   379                          TK_UNTIL = $9d
   380                          TK_SWITCH = $9e
   381                          TK_CASE = $9f
   382                          TK_DEFAULT = $a0
   383                          TK_ENDSWITCH = $a1
   384                          TK_ELSE = $a2
   385                          TK_ENDIF = $a3
   386                          TK_CALL = $a4
   387                          TK_MONITOR = $a5
   388                          TK_BYE = $a6
   389                          TK_DELETE = $a7
   390                          TK_RANDOMIZE = $a8
   391                          TK_TRON = $a9
   392                          TK_TROFF = $aa
   393                          TK_LINE = $ab
   394                          TK_APOS = $ac	; ' (a REM)
   395                          TK_LOMEM = $ad
   396                          TK_HIMEM = $ae
   397                          TK_GR = $af
   398                          TK_TEXT = $b0
   399                          TK_GRCLS = $b1
   400                          TK_PLOT = $b2
   401                          TK_GRCOLOR = $b3
   402                          TK_RECTANGLE = $b4
   403                          TK_CIRCLE = $b5
   404                          TK_FILLRECT = $b6
   405                          TK_FILLCIRCLE = $b7
   406                          TK_DEF = $b8
   407                          TK_SWAP = $b9
   408                          TK_RENUM = $ba
   409                          TK_RESUME = $bb
   410                          TK_ERROR = $bc
   411                          TK_ELSEIF = $bd
   412                          TK_LABELS = $be
   413                          TK_ARRAYS = $bf
   414                          TK_PROC = $c0
   415                          TK_LASTST = $c0	; last statement token
   416                          TK_THEN = $c1	; other keywords
   417                          TK_TO = $c2
   418                          TK_STEP = $c3
   419                          TK_AND = $c4
   420                          TK_OR = $c5
   421                          TK_XOR = $c6
   422                          TK_NOT = $c7
   423                          TK_MOD = $c8
   424                          TK_TAB = $c9
   425                          TK_SPC = $ca
   426                          TK_USING = $cb
   427                          TK_FN = $cc
   428                          TK_FIRSTFN = $cd	; functions, in the order of fntab
   429                          TK_EXT = $ff	; a two byte token: $ff, then TX_... (1-32, so it never
   430                          					; looks like another token, a quote, a colon or an end of line)
   431                          TX_TIMEGET = 1	; the statement
   432                          TX_FIRSTFN = 2	; then functions, in the order of fntab2
   433                          TX_LASTFN = 11
   434                          TX_HELP = 12	; a statement
   435                          TX_PACK = 13	; a statement
   436                          TX_UNPACK = 14	; a statement
   437                          TX_GRADRECT = 15	; a statement
   438                          TX_GRADCIRCLE = 16	; a statement
   439                          TX_DITHER = 17	; a statement
   440                          TX_DRAWTEXT = 18	; a statement
   441                          TX_TEXTWIDTH = 19	; a function
   442                          TX_MLIST = 20	; a statement
   443                          TX_INGEST = 21	; a statement
   444                          TX_OPEN = 22	; statements: files (OPEN ... RMDIR, in the order of fsttab)
   445                          TX_CLOSE = 23
   446                          TX_WRITE = 24
   447                          TX_KILL = 25
   448                          TX_NAME = 26
   449                          TX_PREFIX = 27
   450                          TX_CATALOG = 28
   451                          TX_FILER = 29
   452                          TX_MKDIR = 30
   453                          TX_RMDIR = 31
   454                          TX_SLEEP = 32	; a statement (32: a space, never a quote, colon or token)
   455                          ; the sprites: 33, then 35-54 (34 is a quote: never used, a dummy in kwtab2). Up to 57:
   456                          ; never a quote, a colon, a zero or a token, so the scanners that step over a line byte by
   457                          ; byte (skipstmt and the rest) aren't fooled
   458                          TX_SPRITES = 33	; a statement
   459                          TX_SPRITE = 35	; statements, in the order of sprstab
   460                          TX_LOADSHAPES = 44
   461                          TX_SAVESHAPES = 45
   462                          TX_FRAME = 49
   463                          TX_SHAPESIZE = 50	; functions, in the order of sprftab
   464                          TX_TICKS = 54
   465                          
   466                          ; PACK/UNPACK: a packed program starts with "IMLBPROG", then this (change it whenever
   467                          ; keywords are renumbered, so a pack from an older BASIC isn't misread), the length of
   468                          ; the lines and their checksum, then the lines as they are stored
   469                          PACKVER = 2	; (2: the sprite keywords. Packs of 1 still unpack)
   470                          PK_HDR = 20	; header size
   471                          TK_MID = TK_FIRSTFN+27
   472                          TK_ERR = TK_FIRSTFN+38	; (ON ERR GOTO: ON ERROR GOTO, as Applesoft's ONERR)
   473                          TK_EOF = $f7
   474                          TK_LOF = $f8
   475                          TK_SAVE = $f9	; statements after the functions (newstmt checks for them)
   476                          TK_LOAD = $fa
   477                          TK_SAVETEXT = $fb
   478                          TK_LOADTEXT = $fc
   479                          TK_EDIT = $fd
   480                          TK_BEEP = $fe
   481                          TK_LASTFN = $f8
   482                          
   483                          ; the sprites (from the sprites section)
   484                          SPR_AREA = $170000	; the default sprite area
   485                          SPR_LEN = $8000
   486                          SPMAGIC = $53485053	; "SHPS"
   487                          SH_START = 4
   488                          SH_LEN = 8
   489                          SH_FLOOR = 12
   490                          SH_FREE = 16
   491                          SH_TAB = 32
   492                          SH_REC = 34
   493                          SH_DIR = 1168
   494                          SH_SIZE = 3216
   495                          NSPR = 63
   496                          SR_SIZE = 18
   497                          SPRMAXF = 2+64*(14+2048)	; the biggest sprite table file
   498                          SPRMINF = 2+14+128	; the smallest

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
     2                          font = $1c0000 + $e300
     3                          fontend = $1c0000 + $e6c0
     4                          dataend = $1c0000 + $e6c0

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
    35  0192 209590             	jsr mliclose0			; (files left open before a reset)
    36  0195 20ec0c             	jsr do_new
    37  0198 2025a9             	jsr sx_cold			; (the sprite area empty)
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
    59  01e2 2038a1             	jsr edmemtop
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
   378  0536 4c151b             	jmp newstmt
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
   454  0627 a900004ce91d       	+ERROR E_SN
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
   498  069b a919004ce91d       	+ERROR E_UL
   499                          @sn:
   500  06a1 a900004ce91d       	+ERROR E_SN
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
   810  094c 209838             	jsr vardata			; A1 = ndims.w, counts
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
   835  09a8 20f077             	jsr mul32lo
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
   856  09f7 bdb838             	lda ksize,x
   857  09fa 29ff00             	and #$ff
   858  09fd 8504               	sta d1
   859  09ff 6406               	stz d1+2
   860  0a01 a5188500a51a8502   	+MOV32 d6, d0
   861  0a09 20f077             	jsr mul32lo
   862  0a0c d402d400           	+PUSH32 d0			; (vardata changes D0)
   863  0a10 a51c8520a51e8522   	+MOV32 d7, a0
   864  0a18 209838             	jsr vardata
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
   889  0a61 208a1a             	jsr brkkey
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
   948  0b2a 208a1a             	jsr brkkey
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
  1091  0c71 a901004ce91d       	+ERROR E_OM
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
  1167  0d0c 2010a9             	jsr sx_clear			; (the sprites hidden and off)
  1168  0d0f 200193             	jsr closeall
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
  1238  0de8 202f93             	jsr fwrite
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
  1357  0ee6 202f93             	jsr fwrite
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
  1377  0f26 204f79             	jsr itoa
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
  1479  1010 a900004ce91d       +	+ERROR E_SN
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
    37  1139 a914004ce91d       +	+ERROR E_LL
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
   287  134d a29015             	ldx #kwtab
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
   352  13b3 a29015             	ldx #kwtab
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
   386  158f 00                 	!byte 0
   387                          
   388                          ; the keywords in token order (from $80). A word is a keyword only if it matches exactly
   389                          kwtab:
   390  1590 454e4400464f5200...	!tx "END",0,"FOR",0,"NEXT",0,"DATA",0,"INPUT",0,"DIM",0,"READ",0,"LET",0
   391  15b5 474f544f0052554e...	!tx "GOTO",0,"RUN",0,"IF",0,"RESTORE",0,"GOSUB",0,"RETURN",0,"REM",0,"STOP",0
   392  15df 4f4e00504f4b4500...	!tx "ON",0,"POKE",0,"PRINT",0,"CONT",0,"LIST",0,"CLEAR",0,"NEW",0,"CLS",0
   393  1605 4c4f434154450043...	!tx "LOCATE",0,"COLOR",0,"WHILE",0,"WEND",0,"REPEAT",0,"UNTIL",0,"SWITCH",0,"CASE",0
   394  1636 44454641554c5400...	!tx "DEFAULT",0,"ENDSWITCH",0,"ELSE",0,"ENDIF",0,"CALL",0,"MONITOR",0,"BYE",0,"DELETE",0
   395  166b 52414e444f4d495a...	!tx "RANDOMIZE",0,"TRON",0,"TROFF",0,"LINE",0,"'",0,"LOMEM",0,"HIMEM",0
   396  1693 4752005445585400...	!tx "GR",0,"TEXT",0,"GRCLS",0,"PLOT",0,"GRCOLOR",0,"RECTANGLE",0,"CIRCLE",0
   397  16bf 46494c4c52454354...	!tx "FILLRECTANGLE",0,"FILLCIRCLE",0
   398  16d8 4445460053574150...	!tx "DEF",0,"SWAP",0,"RENUM",0,"RESUME",0,"ERROR",0,"ELSEIF",0,"LABELS",0,"ARRAYS",0,"PROC",0
   399                          	; $c1
   400  170e 5448454e00544f00...	!tx "THEN",0,"TO",0,"STEP",0,"AND",0,"OR",0,"XOR",0,"NOT",0,"MOD",0,"TAB",0,"SPC",0
   401  1736 5553494e4700464e...	!tx "USING",0,"FN",0
   402                          	; $cd: functions
   403  173f 53474e00494e5400...	!tx "SGN",0,"INT",0,"FIX",0,"ABS",0,"SQR",0,"RND",0,"LOG",0,"LN",0
   404  175e 4c4f473130004558...	!tx "LOG10",0,"EXP",0,"SIN",0,"COS",0,"TAN",0,"ATN",0,"ASN",0,"ACS",0
   405  1780 504900524f4f5400...	!tx "PI",0,"ROOT",0,"PEEK",0,"FRE",0,"LEN",0,"ASC",0,"VAL",0,"CHR$",0
   406  17a2 53545224004c4546...	!tx "STR$",0,"LEFT$",0,"RIGHT$",0,"MID$",0,"HEX$",0,"DEC",0,"INSTR",0
   407  17c8 535452494e472400...	!tx "STRING$",0,"SPACE$",0,"UCASE$",0,"LCASE$",0,"INKEY$",0,"POS",0,"CINT",0
   408  17f5 4552520045524c00...	!tx "ERR",0,"ERL",0,"RNDBYTE",0,"IRND",0,"EOF",0,"LOF",0,"SAVE",0,"LOAD",0,"SAVETEXT",0,"LOADTEXT",0,"EDIT",0,"BEEP",0
   409  1838 00                 	!byte 0
   410                          
   411                          ; ---------------------------------------------------------------- LIST, DELETE
   412                          
   413                          ; parse a line range at A5: [n][-[m]] -> D6 = from, D7 = to. D5 = 1 if anything was given
   414                          range:
   415  1839 6418641a           	+CLR32 d6
   416  183d a9feff851ca9ffff...	+LDI32 DIRECT-1,d7
   417  1847 64146416           	+CLR32 d5
   418  184b 20ea0f             	jsr peek
   419  184e 203010             	jsr isdigit
   420  1851 b01b               	bcs @dash
   421  1853 20b505             	jsr linenum
   422  1856 a5008518a502851a   	+MOV32 d0,d6
   423  185e a500851ca502851e   	+MOV32 d0,d7
   424  1866 a90100             	lda #1
   425  1869 8514               	sta d5
   426  186b 20ea0f             	jsr peek
   427                          @dash:
   428  186e a500               	lda d0
   429  1870 29ff00             	and #$00ff
   430  1873 c92d00             	cmp #'-'
   431  1876 d028               	bne @r
   432  1878 e634d002e636       	+INC32 a5
   433  187e a90100             	lda #1
   434  1881 8514               	sta d5
   435  1883 a9feff851ca9ffff...	+LDI32 DIRECT-1,d7
   436  188d 20ea0f             	jsr peek
   437  1890 203010             	jsr isdigit
   438  1893 b00b               	bcs @r
   439  1895 20b505             	jsr linenum
   440  1898 a500851ca502851e   	+MOV32 d0,d7
   441                          @r:
   442  18a0 60                 	rts
   443                          
   444                          ; d0:d1 = 0:the number of line A0. Z set if it's DIRECT (a direct command)
   445                          tk_lnum:
   446  18a1 6400               	stz d0
   447  18a3 6402               	stz d0+2
   448  18a5 a00200             	ldy #LNUM
   449  18a8 b720               	lda [a0],y
   450  18aa 8504               	sta d1
   451  18ac c8                 	iny
   452  18ad c8                 	iny
   453  18ae b720               	lda [a0],y
   454  18b0 8506               	sta d1+2
   455  18b2 2504               	and d1
   456  18b4 c9ffff             	cmp #$ffff
   457  18b7 60                 	rts
   458                          
   459                          ; A0 = the next line (A0 + its length). A = the next line's length, Z set if it's the end
   460                          tk_nxl:
   461  18b8 18                 	clc
   462  18b9 a720               	lda [a0]
   463  18bb 6520               	adc a0
   464  18bd 8520               	sta a0
   465  18bf a522               	lda a0+2
   466  18c1 690000             	adc #0
   467  18c4 8522               	sta a0+2
   468  18c6 a720               	lda [a0]
   469  18c8 60                 	rts
   470                          
   471                          st_list:
   472  18c9 203918             	jsr range
   473  18cc a5188500a51a8502   	+MOV32 d6,d0
   474  18d4 203e0b             	jsr findline
   475  18d7 2018a7             	jsr pgstart
   476                          @l:
   477  18da a720               	lda [a0]
   478  18dc f054               	beq @done
   479  18de 20a118             	jsr tk_lnum
   480  18e1 a51ec506d004a51c...	+CMP32 d1,d7			; past the end of the range?
   481  18eb 9045               	bcc @done
   482  18ed 20061a             	jsr listline
   483  18f0 203519             	jsr linelen			; the rows it took (a long line wraps)
   484  18f3 a25000             	ldx #80
   485  18f6 af20fc1b           	lda IO_VIDMODE
   486  18fa 29ff00             	and #$00ff
   487  18fd c90900             	cmp #9
   488  1900 f003               	beq +
   489  1902 a22800             	ldx #40
   490  1905 8640               +	stx t0
   491  1907 a20100             	ldx #1
   492  190a a500               	lda d0
   493  190c c540               -	cmp t0
   494  190e 9005               	bcc +
   495  1910 e540               	sbc t0
   496  1912 e8                 	inx
   497  1913 80f7               	bra -
   498  1915 8600               +	stx d0
   499  1917 6402               	stz d0+2
   500  1919 d422d420           	+PUSH32 a0
   501  191d 200da8             	jsr pgrows			; a full screen: wait for space
   502  1920 688520688522       	+POP32 a0
   503  1926 a500               	lda d0				; (-1: stop)
   504  1928 3008               	bmi @done
   505  192a 20b818             	jsr tk_nxl
   506  192d 208a1a             	jsr brkkey
   507  1930 f0a8               	beq @l
   508                          @done:
   509  1932 4c9104             	jmp ready
   510                          
   511                          ; how many characters LIST prints for line A0 -> D0. keeps everything else
   512                          linelen:
   513  1935 d406d404           	+PUSH32 d1
   514  1939 d40ad408           	+PUSH32 d2
   515  193d d40ed40c           	+PUSH32 d3
   516  1941 d422d420           	+PUSH32 a0
   517  1945 d42ad428           	+PUSH32 a2
   518  1949 a5208528a522852a   	+MOV32 a0,a2
   519  1951 20a118             	jsr tk_lnum
   520  1954 204f79             	jsr itoa			; the number
   521  1957 a90100             	lda #1				; and the space after it
   522  195a 850c               	sta d3
   523  195c a00000             	ldy #0
   524                          @n:
   525  195f b720               	lda [a0],y
   526  1961 29ff00             	and #$00ff
   527  1964 f005               	beq @t
   528  1966 e60c               	inc d3
   529  1968 c8                 	iny
   530  1969 80f4               	bra @n
   531                          @t:
   532  196b a90600             	lda #LH
   533  196e 8544               	sta t1
   534  1970 6408               	stz d2				; in quotes
   535  1972 6404               	stz d1				; the last keyword
   536                          @l:
   537  1974 a444               	ldy t1
   538  1976 b728               	lda [a2],y
   539  1978 29ff00             	and #$00ff
   540  197b f064               	beq @e
   541  197d e644               	inc t1
   542  197f c92200             	cmp #'"'
   543  1982 d009               	bne @q
   544  1984 48                 	pha
   545  1985 a508               	lda d2
   546  1987 49ff00             	eor #$00ff
   547  198a 8508               	sta d2
   548  198c 68                 	pla
   549                          @q:
   550  198d a608               	ldx d2
   551  198f d04c               	bne @one
   552  1991 c98000             	cmp #$80
   553  1994 9047               	bcc @one
   554  1996 c9ff00             	cmp #TK_EXT
   555  1999 d00f               	bne @kw
   556  199b a444               	ldy t1
   557  199d b728               	lda [a2],y
   558  199f e644               	inc t1
   559  19a1 29ff00             	and #$00ff
   560  19a4 3a                 	dec
   561  19a5 a2d913             	ldx #kwtab2
   562  19a8 8008               	bra @kn
   563                          @kw:
   564  19aa 8504               	sta d1
   565  19ac 297f00             	and #$007f
   566  19af a29015             	ldx #kwtab
   567                          @kn:
   568  19b2 209e13             	jsr tk_nth
   569                          @kl:
   570  19b5 bd0000             	lda+2 0,x
   571  19b8 e8                 	inx
   572  19b9 29ff00             	and #$00ff
   573  19bc f004               	beq @kd
   574  19be e60c               	inc d3
   575  19c0 80f3               	bra @kl
   576                          @kd:
   577  19c2 a504               	lda d1
   578  19c4 c98e00             	cmp #TK_REM
   579  19c7 f005               	beq @raw
   580  19c9 c9ac00             	cmp #TK_APOS
   581  19cc d0a6               	bne @l
   582                          @raw:
   583  19ce a444               	ldy t1
   584  19d0 b728               	lda [a2],y
   585  19d2 29ff00             	and #$00ff
   586  19d5 f00a               	beq @e
   587  19d7 e644               	inc t1
   588  19d9 e60c               	inc d3
   589  19db 80f1               	bra @raw
   590                          @one:
   591  19dd e60c               	inc d3
   592  19df 8093               	bra @l
   593                          @e:
   594  19e1 a50c               	lda d3
   595  19e3 8500               	sta d0
   596  19e5 6402               	stz d0+2
   597  19e7 68852868852a       	+POP32 a2
   598  19ed 688520688522       	+POP32 a0
   599  19f3 68850c68850e       	+POP32 d3
   600  19f9 68850868850a       	+POP32 d2
   601  19ff 688504688506       	+POP32 d1
   602  1a05 60                 	rts
   603                          
   604                          ; print line A0 (number, a space, the text). keeps A0
   605                          listline:
   606  1a06 d422d420           	+PUSH32 a0
   607  1a0a d426d424           	+PUSH32 a1
   608  1a0e 18                 	clc
   609  1a0f a520               	lda a0
   610  1a11 690600             	adc #LH
   611  1a14 8524               	sta a1
   612  1a16 a522               	lda a0+2
   613  1a18 690000             	adc #0
   614  1a1b 8526               	sta a1+2
   615  1a1d 20a118             	jsr tk_lnum
   616  1a20 20260f             	jsr pint
   617  1a23 20350e             	jsr space
   618  1a26 6404               	stz d1				; in quotes
   619                          @l:
   620  1a28 202211             	jsr tk_g1
   621  1a2b f048               	beq @e
   622  1a2d c92200             	cmp #'"'
   623  1a30 d009               	bne @t
   624  1a32 48                 	pha
   625  1a33 a504               	lda d1
   626  1a35 49ff00             	eor #$00ff
   627  1a38 8504               	sta d1
   628  1a3a 68                 	pla
   629                          @t:
   630  1a3b a604               	ldx d1
   631  1a3d d027               	bne @c
   632  1a3f c98000             	cmp #$80
   633  1a42 9022               	bcc @c
   634  1a44 c9ff00             	cmp #TK_EXT
   635  1a47 d00a               	bne @k
   636  1a49 202211             	jsr tk_g1
   637  1a4c 8500               	sta d0
   638  1a4e 20b813             	jsr putkwx
   639  1a51 80d5               	bra @l
   640                          @k:
   641  1a53 8500               	sta d0
   642  1a55 20ae13             	jsr putkw
   643  1a58 a500               	lda d0
   644  1a5a c98e00             	cmp #TK_REM
   645  1a5d f00c               	beq @raw
   646  1a5f c9ac00             	cmp #TK_APOS
   647  1a62 f007               	beq @raw
   648  1a64 80c2               	bra @l
   649                          @c:
   650  1a66 20851a             	jsr tk_putc
   651  1a69 80bd               	bra @l
   652                          @raw:
   653  1a6b 202211             	jsr tk_g1
   654  1a6e f005               	beq @e
   655  1a70 20851a             	jsr tk_putc
   656  1a73 80f6               	bra @raw
   657                          @e:
   658  1a75 20300e             	jsr crlf
   659  1a78 688524688526       	+POP32 a1
   660  1a7e 688520688522       	+POP32 a0
   661  1a84 60                 	rts
   662                          
   663                          ; print the byte in A (d0 = it)
   664                          tk_putc:
   665  1a85 8500               	sta d0
   666  1a87 4c930d             	jmp putc
   667                          
   668                          ; Ctrl-Z (the break key) waiting? Z clear (and the key taken) if so
   669                          brkkey:
   670  1a8a af00fc1b           	lda IO_KEYQ_SIZE
   671  1a8e 29ff00             	and #$00ff
   672  1a91 f015               	beq @r
   673  1a93 e220               	+A8
   674  1a95 a91a               	lda #BRKKEY
   675  1a97 8f04fc1b           	sta IO_KEYQ_FIND		; anywhere in the queue
   676  1a9b c220               	+A16
   677  1a9d 6402               	stz d0+2
   678  1a9f af05fc1b           	lda IO_KEYQ_FOUND
   679  1aa3 29ff00             	and #$00ff
   680  1aa6 8500               	sta d0
   681                          @r:
   682  1aa8 60                 	rts
   683                          
   684                          st_delete:
   685  1aa9 203918             	jsr range
   686  1aac a5140516           	+TST32 d5
   687  1ab0 f05d               	beq @sn
   688                          @l:
   689  1ab2 a5188500a51a8502   	+MOV32 d6,d0
   690  1aba 203e0b             	jsr findline
   691  1abd a720               	lda [a0]
   692  1abf f03c               	beq @done
   693  1ac1 20a118             	jsr tk_lnum
   694  1ac4 a51ec506d004a51c...	+CMP32 d1,d7
   695  1ace 902d               	bcc @done
   696  1ad0 a5048518a506851a   	+MOV32 d1,d6			; delete this one
   697  1ad8 d41ad418           	+PUSH32 d6
   698  1adc d41ed41c           	+PUSH32 d7
   699  1ae0 a504851ca506851e   	+MOV32 d1,d7
   700  1ae8 6418641a           	+CLR32 d6
   701  1aec 20710b             	jsr edit_line
   702  1aef 68851c68851e       	+POP32 d7
   703  1af5 68851868851a       	+POP32 d6
   704  1afb 80b5               	bra @l
   705                          @done:
   706  1afd 200c0d             	jsr clear_all
   707  1b00 a04000a900009738...	+CLRD32 D_CONTPTR
   708  1b0c 4c9104             	jmp ready
   709                          @sn:
   710  1b0f a900004ce91d       	+ERROR E_SN
   711                          
   712                          ; ---------------------------------------------------------------- running
   713                          
   714                          ; start the statement at A5 (or the ':' or end of line before it)
   715                          newstmt:
   716  1b15 a05407             	ldy #D_STMTSP			; (STACKTOP, or the base of an FN/PROC call)
   717  1b18 b738               	lda [a6],y
   718  1b1a 1b                 	tcs
   719  1b1b 208a1a             	jsr brkkey			; Ctrl-Z? (even behind keys typed ahead)
   720  1b1e f003               	beq @nb
   721  1b20 4cc122             	jmp do_break
   722                          @nb:
   723  1b23 a01400b7388500c8...	+LDD32 D_VARBOT,d0		; temporaries start again (below the caller's, in a call)
   724  1b30 a05807b7388504c8...	+LDD32 D_TMPBASE,d1
   725  1b3d 0504               	ora d1
   726  1b3f f014               	beq @tb
   727  1b41 a506c502d004a504...	+CMP32 d0,d1
   728  1b4b b008               	bcs @tb
   729  1b4d a5048500a5068502   	+MOV32 d1,d0
   730                          @tb:
   731  1b55 a02000a5009738c8...	+STD32 d0,D_TMPPTR
   732                          	; low on space and some of the heap is dead: compact it now, while no temporary
   733                          	; string can be pointing into it
   734  1b62 a02400b738c8c817...	+TSTD32 D_GARBAGE
   735  1b6b f023               	beq @s
   736  1b6d a01c00             	ldy #D_STRTOP
   737  1b70 38                 	sec
   738  1b71 a500               	lda d0
   739  1b73 f738               	sbc [a6],y
   740  1b75 8500               	sta d0
   741  1b77 c8                 	iny
   742  1b78 c8                 	iny
   743  1b79 a502               	lda d0+2
   744  1b7b f738               	sbc [a6],y
   745  1b7d 8502               	sta d0+2
   746  1b7f a502c90200d005a5...	+CMPI32 $22000,d0
   747  1b8b b003               	bcs @s
   748  1b8d 205480             	jsr gc
   749                          @s:
   750  1b90 20ff10             	jsr tk_get5
   751  1b93 d003               	bne +
   752  1b95 4c4f1d             	jmp nextline
   753  1b98 c92000             +	cmp #' '
   754  1b9b f0f3               	beq @s
   755  1b9d c93a00             	cmp #':'
   756  1ba0 f0ee               	beq @s
   757  1ba2 a02c00             	ldy #D_STMT
   758  1ba5 a534               	lda a5
   759  1ba7 38                 	sec
   760  1ba8 e90100             	sbc #1
   761  1bab 9738               	sta [a6],y
   762  1bad c8                 	iny
   763  1bae c8                 	iny
   764  1baf a536               	lda a5+2
   765  1bb1 e90000             	sbc #0
   766  1bb4 9738               	sta [a6],y
   767  1bb6 a500               	lda d0
   768  1bb8 c98000             	cmp #$80
   769  1bbb b003               	bcs +
   770  1bbd 4c761c             	jmp ns_let
   771  1bc0 c9e800             +	cmp #TK_MID
   772  1bc3 d006               	bne @nm
   773  1bc5 208759             	jsr st_midset
   774  1bc8 828e00             	brl after_stmt
   775                          @nm:
   776  1bcb c9f900             	cmp #TK_SAVE
   777  1bce d006               	bne @nl
   778  1bd0 20369b             	jsr st_save
   779  1bd3 828300             	brl after_stmt
   780                          @nl:
   781  1bd6 c9fa00             	cmp #TK_LOAD
   782  1bd9 d006               	bne @nt
   783  1bdb 202aa2             	jsr st_load
   784  1bde 827800             	brl after_stmt
   785                          @nt:
   786  1be1 c9fb00             	cmp #TK_SAVETEXT
   787  1be4 d006               	bne @nu
   788  1be6 20079d             	jsr st_savetext
   789  1be9 826d00             	brl after_stmt
   790                          @nu:
   791  1bec c9fc00             	cmp #TK_LOADTEXT
   792  1bef d006               	bne @nk
   793  1bf1 20a29d             	jsr st_loadtext
   794  1bf4 826200             	brl after_stmt
   795                          @nk:
   796  1bf7 c9fd00             	cmp #TK_EDIT
   797  1bfa d003               	bne @nb2
   798  1bfc 4c209f             	jmp st_edit			; (it ends at ready)
   799                          @nb2:
   800  1bff c9fe00             	cmp #TK_BEEP
   801  1c02 d006               	bne @ne
   802  1c04 209785             	jsr st_beep
   803  1c07 824f00             	brl after_stmt
   804                          @ne:
   805  1c0a c9ff00             	cmp #TK_EXT
   806  1c0d d03d               	bne @nx
   807  1c0f 20ff10             	jsr tk_get5			; a two byte token: TIMEGET, HELP... are statements
   808  1c12 c91600             	cmp #TX_OPEN			; the file statements: from a table
   809  1c15 900f               	bcc @xs
   810  1c17 c92000             	cmp #TX_RMDIR+1
   811  1c1a b00a               	bcs @xs				; (SLEEP: from the table)
   812  1c1c e91500             	sbc #TX_OPEN-1			; (carry clear)
   813  1c1f 0a                 	asl
   814  1c20 aa                 	tax
   815  1c21 fc5190             	jsr (fsttab,x)
   816  1c24 8033               	bra after_stmt
   817                          @xs:
   818  1c26 c92100             	cmp #TX_SPRITES			; the sprites: b816sx.a
   819  1c29 900a               	bcc @xs0
   820  1c2b c93200             	cmp #TX_FRAME+1
   821  1c2e b005               	bcs @xs0
   822  1c30 20eca8             	jsr sx_stmt
   823  1c33 8024               	bra after_stmt
   824                          @xs0:
   825  1c35 a20000             	ldx #0
   826                          @xl:
   827  1c38 bd9f1c             	lda tk_xst,x
   828  1c3b f033               	beq ns_sn
   829  1c3d c500               	cmp d0
   830  1c3f f006               	beq @xf
   831  1c41 e8                 	inx
   832  1c42 e8                 	inx
   833  1c43 e8                 	inx
   834  1c44 e8                 	inx
   835  1c45 80f1               	bra @xl
   836                          @xf:
   837  1c47 fca11c             	jsr (tk_xst+2,x)
   838  1c4a 800d               	bra after_stmt
   839                          @nx:
   840  1c4c c9c100             	cmp #TK_LASTST+1
   841  1c4f b01f               	bcs ns_sn
   842  1c51 297f00             	and #$007f
   843  1c54 0a                 	asl
   844  1c55 aa                 	tax
   845  1c56 fccd1c             	jsr (stmttab,x)
   846                          after_stmt:
   847  1c59 20ea0f             	jsr peek
   848  1c5c f00f               	beq @ns
   849  1c5e a500               	lda d0
   850  1c60 29ff00             	and #$00ff
   851  1c63 c93a00             	cmp #':'
   852  1c66 f005               	beq @ns
   853  1c68 c9a200             	cmp #TK_ELSE
   854  1c6b d003               	bne ns_sn
   855                          @ns:
   856  1c6d 4c151b             	jmp newstmt
   857                          ns_sn:
   858  1c70 a900004ce91d       	+ERROR E_SN
   859                          ns_let:
   860  1c76 a500               	lda d0
   861  1c78 c92a00             	cmp #'*'			; *label: nothing to do
   862  1c7b d010               	bne @nl
   863                          @lb:
   864  1c7d 200d11             	jsr tk_peek5
   865  1c80 204a10             	jsr islabel
   866  1c83 b0d4               	bcs after_stmt
   867  1c85 e634d002e636       	+INC32 a5
   868  1c8b 80f0               	bra @lb
   869                          @nl:
   870  1c8d a534d002c636c634   	+DEC32 a5
   871  1c95 201610             	jsr isalpha
   872  1c98 b0d6               	bcs ns_sn
   873  1c9a 20b72f             	jsr st_let
   874  1c9d 80ba               	bra after_stmt
   875                          
   876                          ; the two byte statements: TX_ number, routine
   877                          tk_xst:
   878  1c9f 0c0051a40d00286d...	!word TX_HELP,st_help,TX_PACK,st_pack,TX_UNPACK,st_unpack
   879  1cab 0f00734c1000794c...	!word TX_GRADRECT,st_gradrect,TX_GRADCIRCLE,st_gradcircle,TX_DITHER,st_dither
   880  1cb7 12004c741400e168...	!word TX_DRAWTEXT,st_drawtext,TX_MLIST,st_mlist,TX_INGEST,st_ingest
   881  1cc3 0100368520003f85...	!word TX_TIMEGET,st_timeget,TX_SLEEP,st_sleep,0
   882                          
   883                          stmttab:
   884  1ccd e8247d2cbd2db325...	!word st_end,st_for,st_next,st_data,st_input,st_dim,st_read,st_let
   885  1cdd 61272727bc28b334...	!word st_goto,st_run,st_if,st_restore,st_gosub,st_return,st_rem,st_stop
   886  1ced 0e280227d72f5325...	!word st_on,st_poke,st_print,st_cont,st_list,st_clear,st_new,st_cls
   887  1cfd 3826aa26502acd2a...	!word st_locate,st_color,st_while,st_wend,st_repeat,st_until,st_switch,st_case
   888  1d0d 552c4f2a65294f2a...	!word st_case,st_endsw,st_else,st_endif,st_call,st_monitor,st_monitor,st_delete
   889  1d1d ee25d525e2254e33...	!word st_randomize,st_tron,st_troff,st_line,st_rem,st_lomem,st_himem
   890  1d2b 7444904416459848...	!word st_gr,st_text,st_grcls,st_plot,st_grcolor,st_rect,st_circle,st_fillrect,st_fillcircle
   891  1d3d b251d2582f62875b...	!word st_def,st_swap,st_renum,st_resume,st_error,st_elseif,st_labels,st_arrays,st_proc
   892                          
   893                          ; the end of a line: go on to the next one
   894                          nextline:
   895  1d4f a02800b7388520c8...	+LDD32 D_CURLIN,a0
   896  1d5c 20a118             	jsr tk_lnum
   897  1d5f f01f               	beq @direct
   898  1d61 20b818             	jsr tk_nxl
   899  1d64 f006               	beq @end
   900  1d66 20831d             	jsr enterline
   901  1d69 4c151b             	jmp newstmt
   902                          @end:
   903  1d6c a06007b738c8c817...	+TSTD32 D_CALLFR		; the end of the program in an FN/PROC body
   904  1d75 f006               	beq @pend
   905  1d77 a91b004ce91d       	+ERROR E_DF
   906                          @pend:
   907  1d7d 200193             	jsr closeall			; the program ended: as END
   908                          @direct:
   909  1d80 4c9104             	jmp ready
   910                          
   911                          ; make A0 the current line, A5 its start
   912                          enterline:
   913  1d83 a02800a5209738c8...	+STD32 a0,D_CURLIN
   914  1d90 18                 	clc
   915  1d91 a520               	lda a0
   916  1d93 690600             	adc #LH
   917  1d96 8534               	sta a5
   918  1d98 a522               	lda a0+2
   919  1d9a 690000             	adc #0
   920  1d9d 8536               	sta a5+2
   921  1d9f a05800e220a90097...	+CLRDB D_SLIF
   922  1daa a05900b73829ff00   	+LDDB D_TRACE
   923  1db2 f01f               	beq @r
   924  1db4 a95b00             	lda #'['
   925  1db7 20851a             	jsr tk_putc
   926  1dba 20a118             	jsr tk_lnum
   927  1dbd 20260f             	jsr pint
   928  1dc0 a95d00             	lda #']'
   929  1dc3 20851a             	jsr tk_putc
   930  1dc6 a02800b7388520c8...	+LDD32 D_CURLIN,a0
   931                          @r:
   932  1dd3 60                 	rts
   933                          
   934                          ; go to line D0
   935                          goline:
   936  1dd4 203e0b             	jsr findline
   937  1dd7 a5040506           	+TST32 d1
   938  1ddb f006               	beq @us
   939  1ddd 20831d             	jsr enterline
   940  1de0 4c151b             	jmp newstmt
   941                          @us:
   942  1de3 a902004ce91d       	+ERROR E_US
   943                          
   944                          ; ---------------------------------------------------------------- errors and break
   945                          
   946                          ; error A (16 bits)
   947                          error:
   948  1de9 a2ffdf             	ldx #STACKTOP
   949  1dec 9a                 	txs
   950  1ded 48                 	pha
   951  1dee 200ca2             	jsr lsabort			; (LOADTEXT's file, if it was reading one)
   952  1df1 a0fa07b738c8c817...	+TSTD32 D_EDP
   953  1dfa f004               	beq +
   954  1dfc 68                 	pla
   955  1dfd 4c90a1             	jmp ederr			; EDIT taking in its text: on to the next line
   956  1e00 68                 +	pla
   957  1e01 48                 	pha				; the error
   958  1e02 a06007b738c8c817...	+TSTD32 D_CALLFR		; inside an FN/PROC body: not trapped
   959  1e0b 48                 	pha
   960  1e0c 207d05             	jsr toplevel
   961  1e0f 68                 	pla
   962  1e10 8508               	sta d2
   963  1e12 68                 	pla
   964  1e13 8500               	sta d0
   965  1e15 6402               	stz d0+2
   966  1e17 c91700             	cmp #E_UP
   967  1e1a f013               	beq @num
   968  1e1c aa                 	tax
   969  1e1d bd9322             	lda gwnum,x
   970  1e20 29ff00             	and #$00ff
   971  1e23 a02407             	ldy #D_ERRNUM
   972  1e26 9738               	sta [a6],y
   973  1e28 c8                 	iny
   974  1e29 c8                 	iny
   975  1e2a a90000             	lda #0
   976  1e2d 9738               	sta [a6],y
   977                          @num:
   978  1e2f a500               	lda d0
   979  1e31 a02c079738         	+STD D_ERRCODE
   980  1e36 a02800b7388520c8...	+LDD32 D_CURLIN,a0
   981  1e43 20a118             	jsr tk_lnum
   982  1e46 08                 	php
   983  1e47 a02807a5049738c8...	+STD32 d1,D_ERRLINE
   984  1e54 28                 	plp
   985  1e55 d00e               	bne @p
   986  1e57 a02807a900009738...	+CLRD32 D_ERRLINE
   987  1e63 806f               	bra @show			; direct commands aren't trapped
   988                          @p:
   989  1e65 a508               	lda d2
   990  1e67 d06b               	bne @show
   991  1e69 a02e07b73829ff00   	+LDDB D_ONERRF
   992  1e71 f061               	beq @show
   993  1e73 a02f07b73829ff00   	+LDDB D_INERR
   994  1e7b d057               	bne @show			; an error in the handler stops the program
   995  1e7d a00c07a5209738c8...	+STD32 a0,D_ERRLIN
   996  1e8a a02c00b7388540c8...	+LDD32 D_STMT,t0
   997  1e97 a01007a5409738c8...	+STD32 t0,D_ERRSTMT
   998  1ea4 a500               	lda d0
   999  1ea6 851c               	sta d7
  1000  1ea8 a00807b7388500c8...	+LDD32 D_ONERR,d0
  1001  1eb5 203e0b             	jsr findline
  1002  1eb8 a5040506           	+TST32 d1
  1003  1ebc f012               	beq @nh
  1004  1ebe a9ff00             	lda #$ff
  1005  1ec1 a02f07e2209738c2...	+STDB D_INERR
  1006  1eca 20831d             	jsr enterline
  1007  1ecd 4c151b             	jmp newstmt
  1008                          @nh:
  1009  1ed0 a51c               	lda d7
  1010  1ed2 8500               	sta d0
  1011                          @show:
  1012  1ed4 a02f07e220a90097...	+CLRDB D_INERR
  1013  1edf a02c07b738         	+LDD D_ERRCODE			; (d0 was changed by tk_lnum)
  1014  1ee4 48                 	pha
  1015  1ee5 205e44             	jsr textback
  1016  1ee8 20430e             	jsr col0
  1017  1eeb a93f00             	lda #'?'
  1018  1eee 20851a             	jsr tk_putc
  1019  1ef1 68                 	pla
  1020  1ef2 a2841f             	ldx #errmsgs
  1021  1ef5 20c113             	jsr tk_putn
  1022  1ef8 a02c07b738         	+LDD D_ERRCODE
  1023  1efd c91700             	cmp #E_UP
  1024  1f00 d017               	bne @e
  1025  1f02 64006402           	+CLR32 d0
  1026  1f06 a02407b7388504c8...	+LDD32 D_ERRNUM,d1
  1027  1f13 20350e             	jsr space
  1028  1f16 20260f             	jsr pint
  1029                          @e:
  1030  1f19 204d0e             	jsr pstr
  1031  1f1c 206572726f7200     	!tx " error",0
  1032  1f23 20661f             	jsr inline
  1033  1f26 a02c07b738         	+LDD D_ERRCODE
  1034  1f2b c92d00             	cmp #E_PM
  1035  1f2e d008               	bne tk_stop2
  1036  1f30 2039a9             	jsr sx_pmshow			; (what was in the way)
  1037  1f33 8003               	bra tk_stop2
  1038                          ; " in <line>", a new line, no CONT, the control stack empty, and back to Ready
  1039                          tk_stop:
  1040  1f35 20661f             	jsr inline
  1041                          tk_stop2:
  1042  1f38 20300e             	jsr crlf
  1043  1f3b a04000a900009738...	+CLRD32 D_CONTPTR
  1044  1f47 18a5386900288540...	+LEAD D_CSTTOP,t0
  1045  1f56 a03000a5409738c8...	+STD32 t0,D_CSP
  1046  1f63 4c9104             	jmp ready
  1047                          
  1048                          ; print " in <line>" unless it was a direct command
  1049                          inline:
  1050  1f66 a02800b7388520c8...	+LDD32 D_CURLIN,a0
  1051  1f73 20a118             	jsr tk_lnum
  1052  1f76 f00b               	beq @r
  1053  1f78 204d0e             	jsr pstr
  1054  1f7b 20696e2000         	!tx " in ",0
  1055  1f80 4c260f             	jmp pint
  1056                          @r:
  1057  1f83 60                 	rts
  1058                          
  1059                          errmsgs:
  1060  1f84 53796e746178004f...	!tx "Syntax",0,"Out of memory",0,"Undefined line",0,"Type mismatch",0
  1061  1fb6 4f766572666c6f77...	!tx "Overflow",0,"Division by zero",0,"Illegal function call",0
  1062  1fe6 4e45585420776974...	!tx "NEXT without FOR",0,"RETURN without GOSUB",0,"Out of DATA",0
  1063  2018 4261642073756273...	!tx "Bad subscript",0,"Redimensioned array",0,"String too long",0
  1064  204a 43616e277420636f...	!tx "Can't continue",0,"Formula too complex",0,"WEND without WHILE",0
  1065  2080 554e54494c207769...	!tx "UNTIL without REPEAT",0,"WHILE without WEND",0,"IF without ENDIF",0
  1066  20b9 5357495443482077...	!tx "SWITCH without ENDSWITCH",0,"Line too long",0,"Undefined function",0
  1067  20f3 524553554d452077...	!tx "RESUME without",0,"Unprintable",0,"Illegal direct",0,"Undefined label",0,"Array not dimensioned",0
  1068  2143 4445462077697468...	!tx "DEF without END",0,"END FN without RETURN",0,"END PROC without PROC",0
  1069  217f 4e6f742061207061...	!tx "Not a packed program",0,"Packed by another BASIC version",0
  1070  21b4 4261642066696c65...	!tx "Bad file number",0,"File not found",0,"Bad file mode",0,"File already open",0
  1071  21f3 4465766963652049...	!tx "Device I/O error",0,"File already exists",0,"Disk full",0,"Input past end",0
  1072  2231 4261642066696c65...	!tx "Bad file name",0,"Too many files",0,"Device unavailable",0,"Permission denied",0
  1073  2273 50617468206e6f74...	!tx "Path not found",0,"Protected memory",0
  1074                          
  1075                          ; the error numbers ERR gives (the GW-BASIC numbers where there is one), by error
  1076                          gwnum:
  1077  2293 0207080d060b0501...	!byte 2,7,8,13,6,11,5,1,3,4,9,10,15,17,16,30,31,29,32,33,23,18,20,0,12,8,35,36,37,38
  1078  22b1 2728               	!byte 39,40
  1079  22b3 34353637393a3d3e...	!byte 52,53,54,55,57,58,61,62,64,67,68,70,76,41
  1080                          
  1081                          ; Ctrl-Z: stop, remembering where for CONT
  1082                          do_break:
  1083  22c1 205e44             	jsr textback
  1084  22c4 20430e             	jsr col0
  1085  22c7 a06007b738c8c817...	+TSTD32 D_CALLFR
  1086  22d0 f009               	beq @top
  1087  22d2 207d05             	jsr toplevel			; stopped inside an FN/PROC: no CONT
  1088  22d5 201f23             	jsr tk_break
  1089  22d8 4c351f             	jmp tk_stop
  1090                          @top:
  1091  22db a04000a5349738c8...	+STD32 a5,D_CONTPTR
  1092  22e8 a02800b7388520c8...	+LDD32 D_CURLIN,a0
  1093  22f5 a03c00a5209738c8...	+STD32 a0,D_CONTLIN
  1094  2302 20a118             	jsr tk_lnum
  1095  2305 d00c               	bne @p
  1096  2307 a04000a900009738...	+CLRD32 D_CONTPTR		; can't continue a direct command
  1097                          @p:
  1098  2313 201f23             	jsr tk_break
  1099  2316 20661f             	jsr inline
  1100  2319 20300e             	jsr crlf
  1101  231c 4c9104             	jmp ready
  1102                          
  1103                          tk_break:
  1104  231f 204d0e             	jsr pstr
  1105  2322 427265616b00       	!tx "Break",0
  1106  2328 60                 	rts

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
    12  2329 20ea0f             	jsr peek
    13  232c a500               	lda d0
    14  232e 29ff00             	and #$00ff
    15  2331 60                 	rts
    16                          
    17                          ; A = the byte at A0, A0 + 1, Z set if it's 0
    18                          fl_getb:
    19  2332 a720               	lda [a0]
    20  2334 e620d002e622       	+INC32 a0
    21  233a 29ff00             	and #$00ff
    22  233d 60                 	rts
    23                          
    24                          ; A0 to the next token outside strings: A = it, carry clear. carry set at the end of the
    25                          ; line, or at REM or '
    26                          fl_tok:
    27  233e 203223             	jsr fl_getb
    28  2341 f01d               	beq @no
    29  2343 c92200             	cmp #34
    30  2346 d00c               	bne @t
    31                          @q:
    32  2348 203223             	jsr fl_getb
    33  234b f013               	beq @no
    34  234d c92200             	cmp #34
    35  2350 d0f6               	bne @q
    36  2352 80ea               	bra fl_tok
    37                          @t:
    38  2354 c98e00             	cmp #TK_REM
    39  2357 f007               	beq @no
    40  2359 c9ac00             	cmp #TK_APOS
    41  235c f002               	beq @no
    42  235e 18                 	clc
    43  235f 60                 	rts
    44                          @no:
    45  2360 38                 	sec
    46  2361 60                 	rts
    47                          
    48                          ; t0 = the long at [A0],Y
    49                          fl_ld0:
    50  2362 b720               	lda [a0],y
    51  2364 8540               	sta t0
    52  2366 c8                 	iny
    53  2367 c8                 	iny
    54  2368 b720               	lda [a0],y
    55  236a 8542               	sta t0+2
    56  236c 60                 	rts
    57                          
    58                          ; the long at [A0],Y = t0
    59                          fl_st0:
    60  236d a540               	lda t0
    61  236f 9720               	sta [a0],y
    62  2371 c8                 	iny
    63  2372 c8                 	iny
    64  2373 a542               	lda t0+2
    65  2375 9720               	sta [a0],y
    66  2377 60                 	rts
    67                          
    68                          ; the long at [A2],Y to the pseudo register at X (a direct page address). Y + 4
    69                          fl_ldl:
    70  2378 b728               	lda [a2],y
    71  237a 9500               	sta 0,x
    72  237c c8                 	iny
    73  237d c8                 	iny
    74  237e b728               	lda [a2],y
    75  2380 9502               	sta 2,x
    76  2382 c8                 	iny
    77  2383 c8                 	iny
    78  2384 60                 	rts
    79                          
    80                          ; copy 16 bytes (fl_cpv) or A words (fl_cpn) in the block: from D_x (X) to D_y (Y)
    81                          fl_cpv:
    82  2385 a90800             	lda #8
    83                          fl_cpn:
    84  2388 8540               	sta t0
    85                          @l:
    86  238a 5a                 	phy
    87  238b 9b                 	txy
    88  238c b738               	lda [a6],y
    89  238e 7a                 	ply
    90  238f 9738               	sta [a6],y
    91  2391 e8                 	inx
    92  2392 e8                 	inx
    93  2393 c8                 	iny
    94  2394 c8                 	iny
    95  2395 c640               	dec t0
    96  2397 d0f1               	bne @l
    97  2399 60                 	rts
    98                          
    99                          ; A = the type of the innermost multi-line FN/PROC call (FN_TYPE), 0 if none. -> A0 frame
   100                          fl_calltype:
   101  239a a06007b7388520c8...	+LDD32 D_CALLFR, a0
   102  23a7 0520               	ora a0
   103  23a9 f005               	beq @r
   104  23ab a0d001             	ldy #FN_TYPE
   105  23ae b720               	lda [a0],y
   106                          @r:
   107  23b0 60                 	rts
   108                          
   109                          ; A0 = D_CSP, A1 = the top of the control stack
   110                          fl_csp:
   111  23b1 a03000b7388520c8...	+LDD32 D_CSP, a0
   112  23be 18a5386900288524...	+LEAD D_CSTTOP, a1
   113  23cd 60                 	rts
   114                          
   115                          ; A = the type of the frame on top of the control stack (A0), 0 (Z set) if it's empty
   116                          fl_toptype:
   117  23ce 20b123             	jsr fl_csp
   118                          ; A = the type of the frame at A0, 0 (Z set) if A0 is at the top (A1)
   119                          fl_type:
   120  23d1 a522c526d004a520...	+CMP32 a1, a0
   121  23db b003               	bcs @e
   122  23dd a720               	lda [a0]			; FR_TYPE
   123  23df 60                 	rts
   124                          @e:
   125  23e0 a90000             	lda #0
   126  23e3 60                 	rts
   127                          
   128                          ; A0 to the next frame
   129                          fl_skip:
   130  23e4 18a5206934008520...	+ADDI32 FRAME, a0
   131  23f3 60                 	rts
   132                          
   133                          ; drop the frame at A0 and everything above it: D_CSP = A0 + FRAME
   134                          fl_pop:
   135  23f4 20e423             	jsr fl_skip
   136  23f7 a03000a5209738c8...	+STD32 a0, D_CSP
   137  2404 60                 	rts
   138                          
   139                          ; the frame at A0 -> D_CURLIN, A5, D_SLIF
   140                          fl_resume:
   141  2405 a00800             	ldy #FR_LINE
   142  2408 206223             	jsr fl_ld0
   143  240b a02800a5409738c8...	+STD32 t0, D_CURLIN
   144  2418 a00c00             	ldy #FR_TEXT
   145  241b b720               	lda [a0],y
   146  241d 8534               	sta a5
   147  241f c8                 	iny
   148  2420 c8                 	iny
   149  2421 b720               	lda [a0],y
   150  2423 8536               	sta a5+2
   151  2425 a03000             	ldy #FR_SLIF
   152  2428 b720               	lda [a0],y
   153  242a a05800e2209738c2...	+STDB D_SLIF
   154  2433 60                 	rts
   155                          
   156                          ; push a frame of type A that comes back to A5 in this line -> A0
   157                          fl_pushf:
   158  2434 48                 	pha
   159  2435 208027             	jsr pushframe
   160  2438 68                 	pla
   161  2439 8720               	sta [a0]			; FR_TYPE
   162  243b a02800b7388540c8...	+LDD32 D_CURLIN, t0
   163  2448 a00800             	ldy #FR_LINE
   164  244b 206d23             	jsr fl_st0
   165  244e a5348540a5368542   	+MOV32 a5, t0
   166  2456 a00c00             	ldy #FR_TEXT
   167  2459 206d23             	jsr fl_st0
   168  245c a05800b73829ff00   	+LDDB D_SLIF
   169  2464 a03000             	ldy #FR_SLIF
   170  2467 e220               	+A8
   171  2469 9720               	sta [a0],y
   172  246b c220               	+A16
   173  246d 60                 	rts
   174                          
   175                          ; Z set if FR_VAR of the frame at A0 is D7
   176                          fl_isvar:
   177  246e a00400             	ldy #FR_VAR
   178  2471 b720               	lda [a0],y
   179  2473 c51c               	cmp d7
   180  2475 d006               	bne @r
   181  2477 c8                 	iny
   182  2478 c8                 	iny
   183  2479 b720               	lda [a0],y
   184  247b c51e               	cmp d7+2
   185                          @r:
   186  247d 60                 	rts
   187                          
   188                          ; start scanning statements: A0 = A5, A1 = D_CURLIN, D5 = 0 (nesting), past this statement
   189                          fl_scan0:
   190  247e a5348520a5368522   	+MOV32 a5, a0
   191  2486 a02800b7388524c8...	+LDD32 D_CURLIN, a1
   192  2493 6414               	stz d5
   193  2495 6416               	stz d5+2
   194  2497 4c5b10             	jmp skipstmt
   195                          
   196                          ; the next statement (nextstmt), then its first byte (peeka0): A = it, carry clear.
   197                          ; carry set at the end of the program
   198                          fl_nextpk:
   199  249a 20ad10             	jsr nextstmt
   200  249d 300a               	bmi @e
   201  249f 20ea10             	jsr peeka0
   202  24a2 a500               	lda d0
   203  24a4 29ff00             	and #$00ff
   204  24a7 18                 	clc
   205  24a8 60                 	rts
   206                          @e:
   207  24a9 38                 	sec
   208  24aa 60                 	rts
   209                          
   210                          ; carry on at A0 + 1 in line A1 (past the keyword found): after_stmt
   211                          fl_past:
   212  24ab e620d002e622       	+INC32 a0
   213  24b1 20b724             	jsr fl_go
   214  24b4 4c591c             	jmp after_stmt
   215                          
   216                          ; A5 = A0, D_CURLIN = A1, not in a one line IF
   217                          fl_go:
   218  24b7 a5208534a5228536   	+MOV32 a0, a5
   219  24bf a02800a5249738c8...	+STD32 a1, D_CURLIN
   220  24cc a05800e220a90097...	+CLRDB D_SLIF
   221  24d7 60                 	rts
   222                          
   223                          ; RUN: clear everything, no CONT
   224                          fl_clr:
   225  24d8 200c0d             	jsr clear_all
   226  24db a04000a900009738...	+CLRD32 D_CONTPTR
   227  24e7 60                 	rts
   228                          
   229                          ; ---------------------------------------------------------------- simple statements
   230                          
   231                          st_end:
   232  24e8 202923             	jsr fl_peek
   233  24eb c9c000             	cmp #TK_PROC
   234  24ee f017               	beq @proc
   235  24f0 c9cc00             	cmp #TK_FN
   236  24f3 f026               	beq @fn
   237  24f5 a04000a900009738...	+CLRD32 D_CONTPTR
   238  2501 200193             	jsr closeall
   239  2504 4c9104             	jmp ready
   240                          @proc:
   241  2507 e634d002e636       	+INC32 a5
   242  250d 209a23             	jsr fl_calltype
   243  2510 c90200             	cmp #2
   244  2513 f00c               	beq endcall
   245  2515 a91d004ce91d       	+ERROR E_EP
   246                          @fn:
   247  251b a91c004ce91d       	+ERROR E_EF			; an FN has to end with RETURN value
   248                          
   249                          ; the end of a multi-line FN/PROC: drop its control stack, back to ucall
   250                          endcall:
   251  2521 20b123             	jsr fl_csp
   252                          @l:
   253  2524 20d123             	jsr fl_type
   254  2527 f017               	beq @r
   255  2529 c90500             	cmp #F_CALL
   256  252c 08                 	php
   257  252d 20e423             	jsr fl_skip
   258  2530 28                 	plp
   259  2531 d0f1               	bne @l
   260  2533 a03000a5209738c8...	+STD32 a0, D_CSP
   261                          @r:
   262  2540 a05407             	ldy #D_STMTSP
   263  2543 b738               	lda [a6],y
   264  2545 1b                 	tcs
   265  2546 60                 	rts
   266                          
   267                          st_stop:
   268  2547 4cc122             	jmp do_break
   269                          
   270                          st_new:
   271  254a 20ec0c             	jsr do_new
   272  254d 4c9104             	jmp ready
   273                          
   274                          st_clear:
   275  2550 4c0c0d             	jmp clear_all
   276                          
   277                          st_cont:
   278  2553 a04000b7388540c8...	+LDD32 D_CONTPTR, t0
   279  2560 0540               	ora t0
   280  2562 f03c               	beq @cn
   281  2564 a5408534a5428536   	+MOV32 t0, a5
   282  256c a04000a900009738...	+CLRD32 D_CONTPTR
   283  2578 a03c00b7388540c8...	+LDD32 D_CONTLIN, t0
   284  2585 a02800a5409738c8...	+STD32 t0, D_CURLIN
   285  2592 a05800e220a90097...	+CLRDB D_SLIF
   286  259d 4c151b             	jmp newstmt
   287                          @cn:
   288  25a0 a90d004ce91d       	+ERROR E_CN
   289                          
   290                          st_rem:
   291  25a6 a5348520a5368522   	+MOV32 a5, a0
   292  25ae 209d10             	jsr skipeol
   293  25b1 800b               	bra fl_seta5
   294                          
   295                          st_data:
   296  25b3 a5348520a5368522   	+MOV32 a5, a0
   297  25bb 205b10             	jsr skipstmt
   298                          fl_seta5:
   299  25be a5208534a5228536   	+MOV32 a0, a5
   300  25c6 60                 	rts
   301                          
   302                          st_monitor:
   303  25c7 e220               	+A8
   304  25c9 a900               	lda #0
   305  25cb 8f7efc1b           	sta IO_SPRON			; (the sprites off)
   306  25cf c220               	+A16
   307  25d1 5c03001c           	jml $1c0003
   308                          
   309                          st_tron:
   310  25d5 a9ff00             	lda #$ff
   311  25d8 a05900e2209738c2...	+STDB D_TRACE
   312  25e1 60                 	rts
   313                          st_troff:
   314  25e2 a05900e220a90097...	+CLRDB D_TRACE
   315  25ed 60                 	rts
   316                          
   317                          st_randomize:
   318  25ee 202923             	jsr fl_peek			; the random numbers come from the machine: nothing to seed
   319  25f1 f008               	beq @r
   320  25f3 c93a00             	cmp #':'
   321  25f6 f003               	beq @r
   322  25f8 4c923d             	jmp eval
   323                          @r:
   324  25fb 60                 	rts
   325                          
   326                          st_cls:
   327  25fc e220               	+A8
   328  25fe a920               	lda #' '
   329  2600 8f12fc1b           	sta IO_CON_CHAROUT
   330  2604 a500               	lda d0
   331  2606 8f10fc1b           	sta IO_CON_CLS
   332  260a a900               	lda #0
   333  260c 8f14fc1b           	sta IO_CON_CURSORH
   334  2610 8f15fc1b           	sta IO_CON_CURSORV
   335  2614 c220               	+A16
   336  2616 60                 	rts
   337                          
   338                          ; D0 = 1, D1 = 2: gargs
   339                          fl_g12:
   340  2617 a90100             	lda #1
   341  261a 8500               	sta d0
   342  261c 6402               	stz d0+2
   343  261e 1a                 	inc
   344  261f 8504               	sta d1
   345  2621 6406               	stz d1+2
   346  2623 4ca943             	jmp gargs
   347                          
   348                          ; D1 must be below 16
   349                          fl_lt16:
   350  2626 a506               	lda d1+2
   351  2628 d008               	bne fl_fc
   352  262a a504               	lda d1
   353  262c c91000             	cmp #16
   354  262f b001               	bcs fl_fc
   355  2631 60                 	rts
   356                          
   357                          fl_fc:
   358  2632 a906004ce91d       	+ERROR E_FC
   359                          
   360                          ; LOCATE(column, row) or LOCATE(row): move the text cursor (0 based)
   361                          st_locate:
   362  2638 201726             	jsr fl_g12
   363  263b a0c001b738850cc8...	+LDD32 D_GARG, d3		; column
   364  2648 a0c401b7388508c8...	+LDD32 D_GARG+4, d2		; row
   365  2655 a0e001b738         	+LDD D_GCNT
   366  265a c90100             	cmp #1
   367  265d d00c               	bne @chk
   368  265f a50c8508a50e850a   	+MOV32 d3, d2			; just a row: column 0
   369  2667 640c640e           	+CLR32 d3
   370                          @chk:
   371  266b a25000             	ldx #80
   372  266e a02200             	ldy #34
   373  2671 e220               	+A8
   374  2673 af20fc1b           	lda IO_VIDMODE
   375  2677 c909               	cmp #9
   376  2679 c220               	+A16
   377  267b f006               	beq @s
   378  267d a22800             	ldx #40
   379  2680 a01100             	ldy #17
   380                          @s:
   381  2683 8640               	stx t0
   382  2685 8444               	sty t1
   383  2687 a50e               	lda d3+2
   384  2689 050a               	ora d2+2
   385  268b d0a5               	bne fl_fc
   386  268d a50c               	lda d3
   387  268f c540               	cmp t0
   388  2691 b09f               	bcs fl_fc
   389  2693 a508               	lda d2
   390  2695 c544               	cmp t1
   391  2697 b099               	bcs fl_fc
   392  2699 e220               	+A8
   393  269b a50c               	lda d3
   394  269d 8f14fc1b           	sta IO_CON_CURSORH
   395  26a1 a508               	lda d2
   396  26a3 8f15fc1b           	sta IO_CON_CURSORV
   397  26a7 c220               	+A16
   398  26a9 60                 	rts
   399                          
   400                          ; COLOR(foreground [, background]): text colors, 0-15
   401                          st_color:
   402  26aa 201726             	jsr fl_g12
   403  26ad a0c001b7388504c8...	+LDD32 D_GARG, d1
   404  26ba 202626             	jsr fl_lt16
   405  26bd e220               	+A8
   406  26bf af11fc1b           	lda IO_CON_COLOR
   407  26c3 c220               	+A16
   408  26c5 29f000             	and #$f0
   409  26c8 0504               	ora d1
   410  26ca 8508               	sta d2
   411  26cc a0e001b738         	+LDD D_GCNT
   412  26d1 c90200             	cmp #2
   413  26d4 d021               	bne @set
   414  26d6 a0c401b7388504c8...	+LDD32 D_GARG+4, d1
   415  26e3 202626             	jsr fl_lt16
   416  26e6 a504               	lda d1
   417  26e8 0a                 	asl
   418  26e9 0a                 	asl
   419  26ea 0a                 	asl
   420  26eb 0a                 	asl
   421  26ec 8540               	sta t0
   422  26ee a508               	lda d2
   423  26f0 290f00             	and #$0f
   424  26f3 0540               	ora t0
   425  26f5 8508               	sta d2
   426                          @set:
   427  26f7 e220               	+A8
   428  26f9 a508               	lda d2
   429  26fb 8f11fc1b           	sta IO_CON_COLOR
   430  26ff c220               	+A16
   431  2701 60                 	rts
   432                          
   433                          ; POKE address, byte
   434                          st_poke:
   435  2702 20fe81             	jsr evaladdr
   436  2705 d406d404           	+PUSH32 d1
   437  2709 a92c00850020fb0f   	+EXPECT ','
   438  2711 200882             	jsr evalbyte
   439  2714 688520688522       	+POP32 a0
   440  271a e220               	+A8
   441  271c a504               	lda d1
   442  271e 8720               	sta [a0]
   443  2720 c220               	+A16
   444  2722 60                 	rts
   445                          
   446                          ; CALL address [, D0 [, D1 ...]]
   447                          st_call:
   448  2723 20ab8a             	jsr docall
   449  2726 60                 	rts
   450                          
   451                          ; ---------------------------------------------------------------- RUN, GOTO, GOSUB, ON
   452                          
   453                          st_run:
   454  2727 202923             	jsr fl_peek
   455  272a 203e10             	jsr isjump
   456  272d b013               	bcs @top
   457  272f 202e06             	jsr jumpline
   458  2732 d402d400           	+PUSH32 d0
   459  2736 20d824             	jsr fl_clr
   460  2739 688500688502       	+POP32 d0
   461  273f 4cd41d             	jmp goline
   462                          @top:
   463  2742 20d824             	jsr fl_clr
   464  2745 18a5386900408520...	+LEAD D_SIZE, a0
   465  2754 a720               	lda [a0]
   466  2756 f006               	beq @r
   467  2758 20831d             	jsr enterline
   468  275b 4c151b             	jmp newstmt
   469                          @r:
   470  275e 4c9104             	jmp ready
   471                          
   472                          st_goto:
   473  2761 202e06             	jsr jumpline
   474  2764 4cd41d             	jmp goline
   475                          
   476                          st_gosub:
   477  2767 202e06             	jsr jumpline
   478  276a d402d400           	+PUSH32 d0
   479  276e 207a27             	jsr gosubframe
   480  2771 688500688502       	+POP32 d0
   481  2777 4cd41d             	jmp goline
   482                          
   483                          ; push a GOSUB frame returning to A5
   484                          gosubframe:
   485  277a a90200             	lda #F_GOSUB
   486  277d 4c3424             	jmp fl_pushf
   487                          
   488                          ; make room for a frame on the control stack -> A0
   489                          pushframe:
   490  2780 a03000b7388520c8...	+LDD32 D_CSP, a0
   491  278d 38a520e934008520...	+SUBI32 FRAME, a0
   492  279c 18a5386900088524...	+LEAD D_CSTBOT, a1
   493  27ab a522c526d004a520...	+CMP32 a1, a0
   494  27b5 900e               	bcc @om
   495  27b7 a03000a5209738c8...	+STD32 a0, D_CSP
   496  27c4 60                 	rts
   497                          @om:
   498  27c5 a901004ce91d       	+ERROR E_OM
   499                          
   500                          st_return:
   501  27cb 202923             	jsr fl_peek			; RETURN value: the end of an FN
   502  27ce f018               	beq @g
   503  27d0 c93a00             	cmp #':'
   504  27d3 f013               	beq @g
   505  27d5 c9a200             	cmp #TK_ELSE
   506  27d8 f00e               	beq @g
   507  27da 209a23             	jsr fl_calltype
   508  27dd c90100             	cmp #1
   509  27e0 d026               	bne @rg
   510  27e2 20923d             	jsr eval
   511  27e5 4c2125             	jmp endcall
   512                          @g:
   513  27e8 20b123             	jsr fl_csp
   514                          @l:
   515  27eb 20d123             	jsr fl_type
   516  27ee f018               	beq @rg
   517  27f0 c90200             	cmp #F_GOSUB
   518  27f3 f00a               	beq @f
   519  27f5 c90500             	cmp #F_CALL
   520  27f8 f00e               	beq @rg
   521  27fa 20e423             	jsr fl_skip
   522  27fd 80ec               	bra @l
   523                          @f:
   524  27ff 200524             	jsr fl_resume
   525  2802 20f423             	jsr fl_pop
   526  2805 4c591c             	jmp after_stmt
   527                          @rg:
   528  2808 a908004ce91d       	+ERROR E_RG
   529                          
   530                          ; ON expr GOTO/GOSUB line, line, ...
   531                          st_on:
   532  280e 202923             	jsr fl_peek
   533  2811 c9bc00             	cmp #TK_ERROR
   534  2814 f01e               	beq @oe
   535  2816 c9f300             	cmp #TK_ERR			; ON ERR GOTO line: the same as ON ERROR GOTO (ON (ERR)
   536  2819 d01c               	bne @ne				; GOTO ... is the computed GOTO)
   537  281b d436d434           	+PUSH32 a5
   538  281f e634d002e636       	+INC32 a5
   539  2825 202923             	jsr fl_peek
   540  2828 aa                 	tax
   541  2829 688534688536       	+POP32 a5
   542  282f e08800             	cpx #TK_GOTO
   543  2832 d003               	bne @ne
   544                          @oe:
   545  2834 4c075b             	jmp st_onerror
   546                          @ne:
   547  2837 20e981             	jsr evalint
   548  283a a504851ca506851e   	+MOV32 d1, d7			; the choice (only the low long matters if the high is 0)
   549  2842 a5000502           	+TST32 d0
   550  2846 f004               	beq @k
   551  2848 641c641e           	+CLR32 d7			; way out of range: nothing chosen
   552                          @k:
   553  284c 202923             	jsr fl_peek
   554  284f 8518               	sta d6
   555  2851 c98800             	cmp #TK_GOTO
   556  2854 f00b               	beq @ok
   557  2856 c98c00             	cmp #TK_GOSUB
   558  2859 f006               	beq @ok
   559  285b a900004ce91d       	+ERROR E_SN
   560                          @ok:
   561  2861 e634d002e636       	+INC32 a5
   562  2867 64146416           	+CLR32 d5			; the line chosen, if any
   563  286b 6410               	stz d4				; found one
   564                          @l:
   565  286d 202e06             	jsr jumpline
   566  2870 a51cd002c61ec61c   	+DEC32 d7
   567  2878 a51c051e           	+TST32 d7
   568  287c d00a               	bne @n
   569  287e a5008514a5028516   	+MOV32 d0, d5
   570  2886 e610               	inc d4
   571                          @n:
   572  2888 202923             	jsr fl_peek
   573  288b c92c00             	cmp #','
   574  288e d008               	bne @e
   575  2890 e634d002e636       	+INC32 a5
   576  2896 80d5               	bra @l
   577                          @e:
   578  2898 a510               	lda d4
   579  289a f01f               	beq @r
   580  289c a518               	lda d6
   581  289e c98c00             	cmp #TK_GOSUB
   582  28a1 d00d               	bne @g
   583  28a3 d416d414           	+PUSH32 d5
   584  28a7 207a27             	jsr gosubframe
   585  28aa 688514688516       	+POP32 d5
   586                          @g:
   587  28b0 a5148500a5168502   	+MOV32 d5, d0
   588  28b8 4cd41d             	jmp goline
   589                          @r:
   590  28bb 60                 	rts
   591                          
   592                          ; ---------------------------------------------------------------- IF, ELSE, ENDIF
   593                          
   594                          ; IF cond THEN stmts [ELSE stmts]      on one line
   595                          ; IF cond THEN line [ELSE line]
   596                          ; IF cond GOTO line [ELSE ...]
   597                          ; IF cond THEN                         with nothing after THEN: a block, up to ENDIF,
   598                          ;   ... [ELSE ...] ENDIF               with an optional ELSE on a line of its own
   599                          st_if:
   600  28bc 202082             	jsr evaltruth
   601  28bf a500               	lda d0
   602  28c1 0502               	ora d0+2
   603  28c3 851c               	sta d7				; not 0 if true
   604  28c5 202923             	jsr fl_peek
   605  28c8 c98800             	cmp #TK_GOTO
   606  28cb f038               	beq @goto
   607  28cd c9c100             	cmp #TK_THEN
   608  28d0 f006               	beq @then
   609  28d2 a900004ce91d       	+ERROR E_SN
   610                          @then:
   611  28d8 e634d002e636       	+INC32 a5
   612  28de 202923             	jsr fl_peek
   613  28e1 f032               	beq @block
   614  28e3 c98e00             	cmp #TK_REM
   615  28e6 f02d               	beq @block
   616  28e8 c9ac00             	cmp #TK_APOS
   617  28eb f028               	beq @block
   618  28ed a51c               	lda d7
   619  28ef f03d               	beq @false
   620  28f1 203e10             	jsr isjump
   621  28f4 9019               	bcc @jl
   622  28f6 a9ff00             	lda #$ff			; THEN statements
   623  28f9 a05800e2209738c2...	+STDB D_SLIF
   624  2902 4c151b             	jmp newstmt
   625                          @goto:
   626  2905 e634d002e636       	+INC32 a5
   627  290b a51c               	lda d7
   628  290d f01f               	beq @false
   629                          @jl:
   630  290f 202e06             	jsr jumpline
   631  2912 4cd41d             	jmp goline
   632                          @block:
   633  2915 a51c               	lda d7
   634  2917 f00e               	beq @bfalse
   635  2919 a5348520a5368522   	+MOV32 a5, a0			; true: on to the next line
   636  2921 209d10             	jsr skipeol
   637  2924 4cbe25             	jmp fl_seta5
   638                          @bfalse:
   639  2927 6418               	stz d6				; find ELSE or ENDIF
   640  2929 641a               	stz d6+2
   641  292b 4c8429             	jmp skipblock
   642                          @false:
   643                          	; find this IF's ELSE on the same line (IFs nested on the line have their own ELSEs)
   644  292e a5348520a5368522   	+MOV32 a5, a0
   645  2936 6404               	stz d1
   646                          @fl:
   647  2938 203e23             	jsr fl_tok
   648  293b b025               	bcs @none
   649  293d c98a00             	cmp #TK_IF
   650  2940 d004               	bne @fe
   651  2942 e604               	inc d1
   652  2944 80f2               	bra @fl
   653                          @fe:
   654  2946 c9a200             	cmp #TK_ELSE
   655  2949 d0ed               	bne @fl
   656  294b c604               	dec d1
   657  294d 10e9               	bpl @fl
   658  294f a5208534a5228536   	+MOV32 a0, a5			; after the ELSE
   659  2957 202923             	jsr fl_peek
   660  295a 203e10             	jsr isjump
   661  295d 90b0               	bcc @jl
   662  295f 4c151b             	jmp newstmt
   663                          @none:
   664  2962 4c4f1d             	jmp nextline
   665                          
   666                          ; ELSE reached by running: the end of a THEN part
   667                          st_else:
   668  2965 a05800b73829ff00   	+LDDB D_SLIF
   669  296d f00e               	beq @block
   670  296f a05800e220a90097...	+CLRDB D_SLIF
   671  297a 4c4f1d             	jmp nextline
   672                          @block:
   673  297d a90100             	lda #1				; find ENDIF
   674  2980 8518               	sta d6
   675  2982 641a               	stz d6+2
   676                          	; fall into skipblock
   677                          
   678                          ; skip the rest of an IF block from A5: D6 = 0 to stop after ELSE or ENDIF, 1 for ENDIF only
   679                          skipblock:
   680  2984 207e24             	jsr fl_scan0
   681                          @l:
   682  2987 209a24             	jsr fl_nextpk
   683  298a b078               	bcs @if
   684  298c c98a00             	cmp #TK_IF
   685  298f f04d               	beq @nif
   686  2991 c9a300             	cmp #TK_ENDIF
   687  2994 f054               	beq @end
   688  2996 c9a200             	cmp #TK_ELSE
   689  2999 f05d               	beq @else
   690  299b c9bd00             	cmp #TK_ELSEIF
   691  299e f005               	beq @elseif
   692                          @sk:
   693  29a0 205b10             	jsr skipstmt
   694  29a3 80e2               	bra @l
   695                          @elseif:
   696  29a5 a514               	lda d5
   697  29a7 0518               	ora d6
   698  29a9 d045               	bne @sk1
   699                          	; test it: true runs this part, false keeps looking
   700  29ab 200a2a             	jsr fl_past1
   701  29ae 202082             	jsr evaltruth
   702  29b1 a500               	lda d0
   703  29b3 0502               	ora d0+2
   704  29b5 851c               	sta d7
   705  29b7 202923             	jsr fl_peek
   706  29ba c9c100             	cmp #TK_THEN
   707  29bd d006               	bne @et
   708  29bf e634d002e636       	+INC32 a5
   709                          @et:
   710  29c5 a05800e220a90097...	+CLRDB D_SLIF
   711  29d0 a51c               	lda d7
   712  29d2 f003               	beq @ef
   713  29d4 4c151b             	jmp newstmt
   714                          @ef:
   715  29d7 6418               	stz d6
   716  29d9 207e24             	jsr fl_scan0			; (A0 = A5, A1 = the line, D5 = 0, skipstmt)
   717  29dc 80a9               	bra @l
   718                          @nif:
   719  29de 20132a             	jsr isblockif
   720  29e1 d002               	bne @nb
   721  29e3 e614               	inc d5
   722                          @nb:
   723  29e5 209d10             	jsr skipeol
   724  29e8 809d               	bra @l
   725                          @end:
   726  29ea c614               	dec d5
   727  29ec 1002               	bpl @sk1
   728  29ee 800e               	bra @fd				; found: carry on after ENDIF
   729                          @sk1:
   730  29f0 e620d002e622       	+INC32 a0
   731  29f6 80a8               	bra @sk
   732                          @else:
   733  29f8 a514               	lda d5
   734  29fa 0518               	ora d6
   735  29fc d0f2               	bne @sk1
   736                          @fd:
   737  29fe 200a2a             	jsr fl_past1
   738  2a01 4c151b             	jmp newstmt
   739                          @if:
   740  2a04 a912004ce91d       	+ERROR E_IF
   741                          
   742                          ; A5 = A0 + 1, D_CURLIN = A1, not in a one line IF
   743                          fl_past1:
   744  2a0a e620d002e622       	+INC32 a0
   745  2a10 4cb724             	jmp fl_go
   746                          
   747                          ; is the IF at A0 the start of a block (nothing after its THEN)? Z set if so. keeps A0
   748                          isblockif:
   749  2a13 a5208528a522852a   	+MOV32 a0, a2
   750                          @l:
   751  2a1b 203e23             	jsr fl_tok
   752  2a1e b019               	bcs @no
   753  2a20 c9c100             	cmp #TK_THEN
   754  2a23 d0f6               	bne @l
   755                          @s:
   756  2a25 203223             	jsr fl_getb
   757  2a28 f014               	beq @yes
   758  2a2a c92000             	cmp #' '
   759  2a2d f0f6               	beq @s
   760  2a2f c98e00             	cmp #TK_REM
   761  2a32 f00a               	beq @yes
   762  2a34 c9ac00             	cmp #TK_APOS
   763  2a37 f005               	beq @yes
   764                          @no:
   765  2a39 a20100             	ldx #1
   766  2a3c 8003               	bra @r
   767                          @yes:
   768  2a3e a20000             	ldx #0
   769                          @r:
   770  2a41 a5288520a52a8522   	+MOV32 a2, a0
   771  2a49 6402               	stz d0+2
   772  2a4b 8600               	stx d0
   773  2a4d 8a                 	txa
   774  2a4e 60                 	rts
   775                          
   776                          st_endif:
   777                          st_endsw:
   778  2a4f 60                 	rts
   779                          
   780                          ; ---------------------------------------------------------------- WHILE, REPEAT
   781                          
   782                          st_while:
   783  2a50 202082             	jsr evaltruth
   784  2a53 a500               	lda d0
   785  2a55 0502               	ora d0+2
   786  2a57 f01f               	beq @skip
   787                          	; true: push a frame that comes back to this WHILE, unless it's already there
   788  2a59 20a82a             	jsr fl_topwh
   789  2a5c f019               	beq @r
   790  2a5e a90300             	lda #F_WHILE
   791  2a61 203424             	jsr fl_pushf
   792  2a64 a02c00b7388540c8...	+LDD32 D_STMT, t0
   793  2a71 a00c00             	ldy #FR_TEXT
   794  2a74 4c6d23             	jmp fl_st0
   795                          @r:
   796  2a77 60                 	rts
   797                          @skip:
   798                          	; false: drop this WHILE's frame if it's on top, then go past the matching WEND
   799  2a78 20a82a             	jsr fl_topwh
   800  2a7b d003               	bne @s
   801  2a7d 20f423             	jsr fl_pop
   802                          @s:
   803  2a80 207e24             	jsr fl_scan0
   804                          @l:
   805  2a83 209a24             	jsr fl_nextpk
   806  2a86 b01a               	bcs @wh
   807  2a88 c99a00             	cmp #TK_WHILE
   808  2a8b d004               	bne @w
   809  2a8d e614               	inc d5
   810  2a8f 800c               	bra @n
   811                          @w:
   812  2a91 c99b00             	cmp #TK_WEND
   813  2a94 d007               	bne @n
   814  2a96 c614               	dec d5
   815  2a98 1003               	bpl @n
   816  2a9a 4cab24             	jmp fl_past
   817                          @n:
   818  2a9d 205b10             	jsr skipstmt
   819  2aa0 80e1               	bra @l
   820                          @wh:
   821  2aa2 a911004ce91d       	+ERROR E_WH
   822                          
   823                          ; Z set if the frame on top of the control stack (A0) is this WHILE's (FR_TEXT = D_STMT)
   824                          fl_topwh:
   825  2aa8 20ce23             	jsr fl_toptype
   826  2aab c90300             	cmp #F_WHILE
   827  2aae d01c               	bne @r
   828  2ab0 a02c00b7388540c8...	+LDD32 D_STMT, t0
   829  2abd a00c00             	ldy #FR_TEXT
   830  2ac0 b720               	lda [a0],y
   831  2ac2 c540               	cmp t0
   832  2ac4 d006               	bne @r
   833  2ac6 c8                 	iny
   834  2ac7 c8                 	iny
   835  2ac8 b720               	lda [a0],y
   836  2aca c542               	cmp t0+2
   837                          @r:
   838  2acc 60                 	rts
   839                          
   840                          ; WEND: back to the WHILE, which tests again
   841                          st_wend:
   842  2acd 20ce23             	jsr fl_toptype
   843  2ad0 c90300             	cmp #F_WHILE
   844  2ad3 d006               	bne @ww
   845  2ad5 200524             	jsr fl_resume
   846  2ad8 4c151b             	jmp newstmt
   847                          @ww:
   848  2adb a90f004ce91d       	+ERROR E_WW
   849                          
   850                          st_repeat:
   851  2ae1 a90400             	lda #F_REPEAT
   852  2ae4 4c3424             	jmp fl_pushf
   853                          
   854                          st_until:
   855  2ae7 20ce23             	jsr fl_toptype
   856  2aea c90400             	cmp #F_REPEAT
   857  2aed d01f               	bne @ur
   858  2aef 202082             	jsr evaltruth
   859  2af2 a03000b7388520c8...	+LDD32 D_CSP, a0
   860  2aff a500               	lda d0
   861  2b01 0502               	ora d0+2
   862  2b03 f003               	beq @again
   863  2b05 4cf423             	jmp fl_pop
   864                          @again:
   865  2b08 200524             	jsr fl_resume
   866  2b0b 4c151b             	jmp newstmt
   867                          @ur:
   868  2b0e a910004ce91d       	+ERROR E_UR
   869                          
   870                          ; ---------------------------------------------------------------- SWITCH
   871                          
   872                          ; SWITCH expr
   873                          ; CASE value [, value ...]     (statements for the case; the next CASE/DEFAULT ends them)
   874                          ; DEFAULT                      (statements when no CASE matches)
   875                          ; ENDSWITCH
   876                          st_switch:
   877  2b14 20923d             	jsr eval
   878  2b17 a28000             	ldx #D_VA
   879  2b1a a0c000             	ldy #D_SWVAL
   880  2b1d 208523             	jsr fl_cpv
   881  2b20 a05000a900009738...	+CLRD32 D_SWDEFP
   882  2b2c 207e24             	jsr fl_scan0
   883                          @l:
   884  2b2f 209a24             	jsr fl_nextpk
   885  2b32 9006               	bcc @c
   886  2b34 a913004ce91d       	+ERROR E_SW
   887                          @c:
   888  2b3a c99e00             	cmp #TK_SWITCH
   889  2b3d f018               	beq @nest
   890  2b3f c9a100             	cmp #TK_ENDSWITCH
   891  2b42 f017               	beq @endsw
   892  2b44 a614               	ldx d5
   893  2b46 d00a               	bne @n
   894  2b48 c9a000             	cmp #TK_DEFAULT
   895  2b4b f04c               	beq @def
   896  2b4d c99f00             	cmp #TK_CASE
   897  2b50 f07c               	beq @case
   898                          @n:
   899  2b52 205b10             	jsr skipstmt
   900  2b55 80d8               	bra @l
   901                          @nest:
   902  2b57 e614               	inc d5
   903  2b59 80f7               	bra @n
   904                          @endsw:
   905  2b5b c614               	dec d5
   906  2b5d 1032               	bpl @n1
   907                          	; no CASE matched
   908  2b5f a05000b7388540c8...	+LDD32 D_SWDEFP, t0
   909  2b6c 0540               	ora t0
   910  2b6e f01b               	beq @past
   911  2b70 a5408520a5428522   	+MOV32 t0, a0
   912  2b78 a05400b7388524c8...	+LDD32 D_SWDEFL, a1
   913  2b85 20b724             	jsr fl_go
   914  2b88 4c151b             	jmp newstmt
   915                          @past:
   916  2b8b 200a2a             	jsr fl_past1
   917  2b8e 4c151b             	jmp newstmt
   918                          @n1:
   919  2b91 e620d002e622       	+INC32 a0
   920  2b97 80b9               	bra @n
   921                          @def:
   922  2b99 a05000b738c8c817...	+TSTD32 D_SWDEFP
   923  2ba2 d0ed               	bne @n1
   924  2ba4 a5208540a5228542   	+MOV32 a0, t0
   925  2bac e640d002e642       	+INC32 t0
   926  2bb2 a05000a5409738c8...	+STD32 t0, D_SWDEFP
   927  2bbf a05400a5249738c8...	+STD32 a1, D_SWDEFL
   928  2bcc 80c3               	bra @n1
   929                          @case:
   930  2bce a5208534a5228536   	+MOV32 a0, a5
   931  2bd6 e634d002e636       	+INC32 a5
   932  2bdc a02800a5249738c8...	+STD32 a1, D_CURLIN		; for errors in the values
   933                          @cl:
   934  2be9 20923d             	jsr eval
   935  2bec a2c000             	ldx #D_SWVAL
   936  2bef a09000             	ldy #D_VB
   937  2bf2 208523             	jsr fl_cpv
   938  2bf5 a91100             	lda #OP_EQ
   939  2bf8 8500               	sta d0
   940  2bfa 6402               	stz d0+2
   941  2bfc 208241             	jsr binop
   942  2bff a08800b738c8c817...	+TSTD32 D_VA+8
   943  2c08 d02a               	bne @match
   944  2c0a 202923             	jsr fl_peek
   945  2c0d c92c00             	cmp #','
   946  2c10 d008               	bne @cn
   947  2c12 e634d002e636       	+INC32 a5
   948  2c18 80cf               	bra @cl
   949                          @cn:
   950  2c1a a5348520a5368522   	+MOV32 a5, a0
   951  2c22 a02800b7388524c8...	+LDD32 D_CURLIN, a1
   952  2c2f 6414               	stz d5
   953  2c31 821eff             	brl @n
   954                          @match:
   955  2c34 a5348520a5368522   	+MOV32 a5, a0
   956  2c3c 205b10             	jsr skipstmt			; past the rest of the values
   957  2c3f a5208534a5228536   	+MOV32 a0, a5
   958  2c47 a05800e220a90097...	+CLRDB D_SLIF
   959  2c52 4c151b             	jmp newstmt
   960                          
   961                          ; CASE or DEFAULT reached by running: the end of a case. Go past ENDSWITCH
   962                          st_case:
   963  2c55 207e24             	jsr fl_scan0
   964                          @l:
   965  2c58 209a24             	jsr fl_nextpk
   966  2c5b b01a               	bcs @sw
   967  2c5d c99e00             	cmp #TK_SWITCH
   968  2c60 d004               	bne @e
   969  2c62 e614               	inc d5
   970  2c64 800c               	bra @n
   971                          @e:
   972  2c66 c9a100             	cmp #TK_ENDSWITCH
   973  2c69 d007               	bne @n
   974  2c6b c614               	dec d5
   975  2c6d 1003               	bpl @n
   976  2c6f 4cab24             	jmp fl_past
   977                          @n:
   978  2c72 205b10             	jsr skipstmt
   979  2c75 80e1               	bra @l
   980                          @sw:
   981  2c77 a913004ce91d       	+ERROR E_SW
   982                          
   983                          ; ---------------------------------------------------------------- FOR, NEXT
   984                          
   985                          st_for:
   986  2c7d 200d37             	jsr getname
   987  2c80 a73429ff00         	+GETC a5
   988  2c85 c92800             	cmp #'('
   989  2c88 f04e               	beq @sn
   990  2c8a a51c               	lda d7
   991  2c8c c90400             	cmp #K_STR
   992  2c8f d006               	bne @nt
   993  2c91 a903004ce91d       	+ERROR E_TM
   994                          @nt:
   995  2c97 20bd38             	jsr scalar			; -> A1
   996  2c9a a04800a5249738c8...	+STD32 a1, D_FORVAR
   997  2ca7 a51c               	lda d7
   998  2ca9 a05c009738         	+STD D_FORKIND
   999  2cae a93d00850020fb0f   	+EXPECT '='
  1000  2cb6 20c781             	jsr evalnum
  1001  2cb9 a04800b7388524c8...	+LDD32 D_FORVAR, a1
  1002  2cc6 a05c00b738         	+LDD D_FORKIND
  1003  2ccb 851c               	sta d7
  1004  2ccd 20953c             	jsr assign
  1005  2cd0 202923             	jsr fl_peek
  1006  2cd3 c9c200             	cmp #TK_TO
  1007  2cd6 f006               	beq @to
  1008                          @sn:
  1009  2cd8 a900004ce91d       	+ERROR E_SN
  1010                          @to:
  1011  2cde e634d002e636       	+INC32 a5
  1012  2ce4 20c781             	jsr evalnum
  1013  2ce7 209e2d             	jsr forconv
  1014  2cea a28000             	ldx #D_VA
  1015  2ced a0d000             	ldy #D_FORLIM
  1016  2cf0 208523             	jsr fl_cpv
  1017  2cf3 202923             	jsr fl_peek
  1018  2cf6 c9c300             	cmp #TK_STEP
  1019  2cf9 d00b               	bne @one
  1020  2cfb e634d002e636       	+INC32 a5
  1021  2d01 20c781             	jsr evalnum
  1022  2d04 8028               	bra @st
  1023                          @one:
  1024  2d06 a90100             	lda #T_INT
  1025  2d09 a080009738         	+STD D_VA
  1026  2d0e a08400a900009738...	+CLRD32 D_VA+4
  1027  2d1a a08800a900009738...	+CLRD32 D_VA+8
  1028  2d26 a90100             	lda #1
  1029  2d29 a088009738         	+STD D_VA+8
  1030                          @st:
  1031  2d2e 209e2d             	jsr forconv
  1032  2d31 a28000             	ldx #D_VA
  1033  2d34 a0e000             	ldy #D_FORSTEP
  1034  2d37 208523             	jsr fl_cpv
  1035                          	; a FOR for the same variable that's still on the stack goes, with everything above it
  1036  2d3a 20b123             	jsr fl_csp
  1037  2d3d a04800b738851cc8...	+LDD32 D_FORVAR, d7
  1038                          @fl:
  1039  2d4a 20d123             	jsr fl_type
  1040  2d4d f019               	beq @push
  1041  2d4f c90500             	cmp #F_CALL
  1042  2d52 f014               	beq @push
  1043  2d54 c90100             	cmp #F_FOR
  1044  2d57 d00a               	bne @fn
  1045  2d59 206e24             	jsr fl_isvar
  1046  2d5c d005               	bne @fn
  1047  2d5e 20f423             	jsr fl_pop
  1048  2d61 8005               	bra @push
  1049                          @fn:
  1050  2d63 20e423             	jsr fl_skip
  1051  2d66 80e2               	bra @fl
  1052                          @push:
  1053  2d68 a90100             	lda #F_FOR
  1054  2d6b 203424             	jsr fl_pushf
  1055  2d6e a05c00b738         	+LDD D_FORKIND
  1056  2d73 a00200             	ldy #FR_KIND
  1057  2d76 9720               	sta [a0],y
  1058  2d78 a04800b7388540c8...	+LDD32 D_FORVAR, t0
  1059  2d85 a00400             	ldy #FR_VAR
  1060  2d88 206d23             	jsr fl_st0
  1061  2d8b 38                 	sec				; limit and step (they're next to each other)
  1062  2d8c a520               	lda a0
  1063  2d8e e538               	sbc a6
  1064  2d90 18                 	clc
  1065  2d91 691000             	adc #FR_LIMIT
  1066  2d94 a8                 	tay
  1067  2d95 a2d000             	ldx #D_FORLIM
  1068  2d98 a91000             	lda #16
  1069  2d9b 4c8823             	jmp fl_cpn
  1070                          
  1071                          ; the FOR limit or step in VA to the type of the loop variable
  1072                          forconv:
  1073  2d9e 18a5386980008520...	+LEAD D_VA, a0
  1074  2dad a05c00b738         	+LDD D_FORKIND
  1075  2db2 c90300             	cmp #K_FLT
  1076  2db5 d003               	bne @i
  1077  2db7 4c0b77             	jmp toflt
  1078                          @i:
  1079  2dba 4cb376             	jmp toint
  1080                          
  1081                          st_next:
  1082  2dbd 641c641e           	+CLR32 d7			; variable address, 0 = any
  1083  2dc1 202923             	jsr fl_peek
  1084  2dc4 201610             	jsr isalpha
  1085  2dc7 b017               	bcs @find
  1086  2dc9 200d37             	jsr getname
  1087  2dcc 20ea37             	jsr findvar
  1088  2dcf a5200522           	+TST32 a0
  1089  2dd3 f034               	beq @nf
  1090  2dd5 209838             	jsr vardata
  1091  2dd8 a524851ca526851e   	+MOV32 a1, d7
  1092                          @find:
  1093  2de0 20b123             	jsr fl_csp
  1094                          @l:
  1095  2de3 20d123             	jsr fl_type
  1096  2de6 f021               	beq @nf
  1097  2de8 c90100             	cmp #F_FOR
  1098  2deb d00b               	bne @skip
  1099  2ded a51c051e           	+TST32 d7
  1100  2df1 f01c               	beq @found
  1101  2df3 206e24             	jsr fl_isvar
  1102  2df6 f017               	beq @found
  1103                          @skip:
  1104  2df8 a720               	lda [a0]
  1105  2dfa c90200             	cmp #F_GOSUB
  1106  2dfd f00a               	beq @nf
  1107  2dff c90500             	cmp #F_CALL
  1108  2e02 f005               	beq @nf
  1109  2e04 20e423             	jsr fl_skip
  1110  2e07 80da               	bra @l
  1111                          @nf:
  1112  2e09 a907004ce91d       	+ERROR E_NF
  1113                          @found:
  1114  2e0f a03000a5209738c8...	+STD32 a0, D_CSP
  1115  2e1c a5208528a522852a   	+MOV32 a0, a2			; the frame
  1116  2e24 a00400             	ldy #FR_VAR
  1117  2e27 a22400             	ldx #a1
  1118  2e2a 207823             	jsr fl_ldl
  1119  2e2d a00200             	ldy #FR_KIND
  1120  2e30 b728               	lda [a2],y
  1121  2e32 c90300             	cmp #K_FLT
  1122  2e35 d003               	bne @int
  1123  2e37 4cc22e             	jmp @flt
  1124                          @int:
  1125                          	; integer: var += step, compare with the limit
  1126  2e3a c90100             	cmp #K_INT
  1127  2e3d d010               	bne @long
  1128  2e3f a724               	lda [a1]
  1129  2e41 8504               	sta d1
  1130  2e43 a00200             	ldy #2
  1131  2e46 b724               	lda [a1],y
  1132  2e48 8506               	sta d1+2
  1133  2e4a 20902f             	jsr fl_sx
  1134  2e4d 800f               	bra @ia
  1135                          @long:
  1136  2e4f a00000             	ldy #0
  1137  2e52 a20000             	ldx #d0
  1138  2e55 209d2f             	jsr fl_lda1
  1139  2e58 a20400             	ldx #d1
  1140  2e5b 209d2f             	jsr fl_lda1
  1141                          @ia:
  1142  2e5e 18                 	clc
  1143  2e5f a02800             	ldy #FR_STEP+8
  1144  2e62 a504               	lda d1
  1145  2e64 7728               	adc [a2],y
  1146  2e66 8504               	sta d1
  1147  2e68 c8                 	iny
  1148  2e69 c8                 	iny
  1149  2e6a a506               	lda d1+2
  1150  2e6c 7728               	adc [a2],y
  1151  2e6e 8506               	sta d1+2
  1152  2e70 a02400             	ldy #FR_STEP+4
  1153  2e73 a500               	lda d0
  1154  2e75 7728               	adc [a2],y
  1155  2e77 8500               	sta d0
  1156  2e79 c8                 	iny
  1157  2e7a c8                 	iny
  1158  2e7b a502               	lda d0+2
  1159  2e7d 7728               	adc [a2],y
  1160  2e7f 8502               	sta d0+2
  1161  2e81 a00200             	ldy #FR_KIND
  1162  2e84 b728               	lda [a2],y
  1163  2e86 c90100             	cmp #K_INT
  1164  2e89 d010               	bne @sl
  1165  2e8b a504               	lda d1
  1166  2e8d 8724               	sta [a1]
  1167  2e8f a00200             	ldy #2
  1168  2e92 a506               	lda d1+2
  1169  2e94 9724               	sta [a1],y
  1170  2e96 20902f             	jsr fl_sx			; compare the 32 bit value, sign extended
  1171  2e99 800f               	bra @ic
  1172                          @sl:
  1173  2e9b a00000             	ldy #0
  1174  2e9e a20000             	ldx #d0
  1175  2ea1 20aa2f             	jsr fl_sta1
  1176  2ea4 a20400             	ldx #d1
  1177  2ea7 20aa2f             	jsr fl_sta1
  1178                          @ic:
  1179  2eaa a01400             	ldy #FR_LIMIT+4
  1180  2ead a20800             	ldx #d2
  1181  2eb0 207823             	jsr fl_ldl
  1182  2eb3 a20c00             	ldx #d3
  1183  2eb6 207823             	jsr fl_ldl
  1184  2eb9 204e77             	jsr cmp64			; D4 = 1 equal, 2 less, 4 greater (var vs limit)
  1185  2ebc a02600             	ldy #FR_STEP+6			; the sign of the step
  1186  2ebf 829700             	brl @test
  1187                          @flt:
  1188  2ec2 a5248520a5268522   	+MOV32 a1, a0
  1189  2eca a9e0fc852ca91b00...	+LDI32 FPACC, a3
  1190  2ed4 20e375             	jsr fcopy
  1191  2ed7 a5288520a52a8522   	+MOV32 a2, a0
  1192  2edf 18a5206924008520...	+ADDI32 FR_STEP+4, a0
  1193  2eee a9f0fc852ca91b00...	+LDI32 FPARG, a3
  1194  2ef8 20e375             	jsr fcopy
  1195  2efb e220               	+A8
  1196  2efd a920               	lda #X
  1197  2eff 8f44fc1b           	sta FP_ADD
  1198  2f03 c220               	+A16
  1199  2f05 205576             	jsr fcheck
  1200  2f08 a9e0fc8520a91b00...	+LDI32 FPACC, a0
  1201  2f12 a524852ca526852e   	+MOV32 a1, a3
  1202  2f1a 20e375             	jsr fcopy
  1203  2f1d a5288520a52a8522   	+MOV32 a2, a0
  1204  2f25 18a5206914008520...	+ADDI32 FR_LIMIT+4, a0
  1205  2f34 a9f0fc852ca91b00...	+LDI32 FPARG, a3
  1206  2f3e 20e375             	jsr fcopy
  1207  2f41 e220               	+A8
  1208  2f43 a920               	lda #X
  1209  2f45 8f4ffc1b           	sta FP_CMP
  1210  2f49 afbffc1b           	lda FPCOND
  1211  2f4d c220               	+A16
  1212  2f4f 29ff00             	and #$00ff
  1213  2f52 8510               	sta d4
  1214  2f54 6412               	stz d4+2
  1215  2f56 a02c00             	ldy #FR_STEP+12			; the sign of the step (the byte at +13)
  1216                          @test:
  1217  2f59 b728               	lda [a2],y
  1218  2f5b 3007               	bmi @neg
  1219  2f5d a510               	lda d4
  1220  2f5f 290300             	and #3				; step >= 0: go on while var <= limit
  1221  2f62 8005               	bra @t
  1222                          @neg:
  1223  2f64 a510               	lda d4
  1224  2f66 290500             	and #5				; step < 0: go on while var >= limit
  1225                          @t:
  1226  2f69 aa                 	tax
  1227  2f6a a5288520a52a8522   	+MOV32 a2, a0
  1228  2f72 8a                 	txa
  1229  2f73 f006               	beq @done
  1230  2f75 200524             	jsr fl_resume
  1231  2f78 4c151b             	jmp newstmt
  1232                          @done:
  1233  2f7b 20f423             	jsr fl_pop
  1234  2f7e 202923             	jsr fl_peek
  1235  2f81 c92c00             	cmp #','
  1236  2f84 d009               	bne @r
  1237  2f86 e634d002e636       	+INC32 a5
  1238  2f8c 4cbd2d             	jmp st_next
  1239                          @r:
  1240  2f8f 60                 	rts
  1241                          
  1242                          ; D0 = the sign of D1, extended
  1243                          fl_sx:
  1244  2f90 a20000             	ldx #0
  1245  2f93 a506               	lda d1+2
  1246  2f95 1001               	bpl @p
  1247  2f97 ca                 	dex
  1248                          @p:
  1249  2f98 8600               	stx d0
  1250  2f9a 8602               	stx d0+2
  1251  2f9c 60                 	rts
  1252                          
  1253                          ; the long at [A1],Y to the pseudo register at X (fl_lda1), or back (fl_sta1). Y + 4
  1254                          fl_lda1:
  1255  2f9d b724               	lda [a1],y
  1256  2f9f 9500               	sta 0,x
  1257  2fa1 c8                 	iny
  1258  2fa2 c8                 	iny
  1259  2fa3 b724               	lda [a1],y
  1260  2fa5 9502               	sta 2,x
  1261  2fa7 c8                 	iny
  1262  2fa8 c8                 	iny
  1263  2fa9 60                 	rts
  1264                          fl_sta1:
  1265  2faa b500               	lda 0,x
  1266  2fac 9724               	sta [a1],y
  1267  2fae c8                 	iny
  1268  2faf c8                 	iny
  1269  2fb0 b502               	lda 2,x
  1270  2fb2 9724               	sta [a1],y
  1271  2fb4 c8                 	iny
  1272  2fb5 c8                 	iny
  1273  2fb6 60                 	rts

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
    11  2fb7 20fa3a             	jsr target			; -> A1, D7
    12  2fba d426d424           	+PUSH32 a1
    13  2fbe d41c               	pei (d7)
    14  2fc0 a93d00850020fb0f   	+EXPECT '='
    15  2fc8 20923d             	jsr eval
    16  2fcb 68                 	pla
    17  2fcc 851c               	sta d7
    18  2fce 688524688526       	+POP32 a1
    19  2fd4 4c953c             	jmp assign
    20                          
    21                          ; PRINT [#n,] items: to file n if there's a #n (D_FOUT, for putc), else to the screen
    22                          st_print:
    23  2fd7 205591             	jsr pfile
    24  2fda 203e31             	jsr io_peek
    25  2fdd c9cb00             	cmp #TK_USING
    26  2fe0 d005               	bne @p
    27  2fe2 20425c             	jsr st_using
    28  2fe5 800f               	bra @r
    29                          @p:
    30  2fe7 641c               	stz d7				; 1: the last item was ; or , (no new line)
    31  2fe9 641e               	stz d7+2
    32  2feb 8015               	bra @l
    33                          @end:
    34  2fed a51c051e           	+TST32 d7
    35  2ff1 d003               	bne @r
    36  2ff3 20300e             	jsr crlf
    37                          @r:
    38  2ff6 a0f807e220a90097...	+CLRDB D_FOUT			; output back on the screen
    39  3001 60                 	rts
    40                          @l:
    41  3002 203e31             	jsr io_peek
    42  3005 f0e6               	beq @end
    43  3007 c93a00             	cmp #':'
    44  300a f0e1               	beq @end
    45  300c c9a200             	cmp #TK_ELSE
    46  300f f0dc               	beq @end
    47  3011 a20100             	ldx #1
    48  3014 861c               	stx d7
    49  3016 641e               	stz d7+2
    50  3018 c93b00             	cmp #';'
    51  301b d008               	bne @c
    52  301d e634d002e636       	+INC32 a5
    53  3023 80dd               	bra @l
    54                          @c:
    55  3025 c92c00             	cmp #','
    56  3028 d04a               	bne @t
    57  302a e634d002e636       	+INC32 a5
    58  3030 a0f807b73829ff00   	+LDDB D_FOUT
    59  3038 d019               	bne @fz
    60                          @z:
    61  303a 20350e             	jsr space			; to the next 14 column zone
    62  303d af14fc1b           	lda IO_CON_CURSORH
    63  3041 29ff00             	and #$00ff
    64                          @m:
    65  3044 c90e00             	cmp #14
    66  3047 9005               	bcc @mz
    67  3049 e90e00             	sbc #14
    68  304c 80f6               	bra @m
    69                          @mz:
    70  304e aa                 	tax
    71  304f d0e9               	bne @z
    72  3051 80af               	bra @l
    73                          @fz:
    74  3053 209291             	jsr outcol			; a file: 14 - column MOD 14 spaces
    75  3056 a500               	lda d0
    76                          @fm:
    77  3058 c90e00             	cmp #14
    78  305b 9005               	bcc @fmz
    79  305d e90e00             	sbc #14
    80  3060 80f6               	bra @fm
    81                          @fmz:
    82  3062 49ffff             	eor #$ffff
    83  3065 38                 	sec
    84  3066 690e00             	adc #14
    85  3069 8504               	sta d1
    86                          @fzl:
    87  306b 20350e             	jsr space
    88  306e c604               	dec d1
    89  3070 d0f9               	bne @fzl
    90  3072 808e               	bra @l
    91                          @t:
    92  3074 c9c900             	cmp #TK_TAB
    93  3077 d017               	bne @s
    94  3079 e634d002e636       	+INC32 a5
    95  307f 20d030             	jsr parenbytep			; TAB(0) is the first column
    96                          @tl:
    97  3082 209291             	jsr outcol
    98  3085 a500               	lda d0
    99  3087 c504               	cmp d1
   100  3089 b021               	bcs @gl
   101  308b 20350e             	jsr space
   102  308e 80f2               	bra @tl
   103                          @s:
   104  3090 c9ca00             	cmp #TK_SPC
   105  3093 d01a               	bne @e
   106  3095 e634d002e636       	+INC32 a5
   107  309b 20d030             	jsr parenbytep
   108                          @sl:
   109  309e a504               	lda d1
   110  30a0 29ff00             	and #$00ff
   111  30a3 f007               	beq @gl
   112  30a5 20350e             	jsr space
   113  30a8 c604               	dec d1
   114  30aa 80f2               	bra @sl
   115                          @gl:
   116  30ac 8253ff             	brl @l
   117                          @e:
   118  30af 20d830             	jsr evalp
   119  30b2 200131             	jsr printva
   120  30b5 641c               	stz d7
   121  30b7 641e               	stz d7+2
   122  30b9 8246ff             	brl @l
   123                          
   124                          ; ( byte expression ) -> D1
   125                          parenbyte:
   126  30bc a92800850020fb0f   	+EXPECT '('
   127  30c4 200882             	jsr evalbyte
   128  30c7 a92900850020fb0f   	+EXPECT ')'
   129  30cf 60                 	rts
   130                          
   131                          ; parenbyte while printing to a file: as evalp
   132                          parenbytep:
   133  30d0 20e930             	jsr io_fsave
   134  30d3 20bc30             	jsr parenbyte
   135  30d6 8006               	bra io_frest
   136                          
   137                          ; eval while printing (PRINT, WRITE): the expression could call a function that prints
   138                          ; (to the screen or another file), so D_FOUT is 0 while it runs and put back after it
   139                          evalp:
   140  30d8 20e930             	jsr io_fsave
   141  30db 20923d             	jsr eval
   142                          	; fall into io_frest
   143                          
   144                          ; (branch here) D_FOUT = what io_fsave kept on the stack, then return
   145                          io_frest:
   146  30de 68                 	pla
   147  30df a0f807e2209738c2...	+STDB D_FOUT
   148  30e8 60                 	rts
   149                          
   150                          ; D_FOUT on the stack (under the return address: the caller pulls it with io_frest), then 0
   151                          io_fsave:
   152  30e9 a0f807b73829ff00   	+LDDB D_FOUT
   153  30f1 aa                 	tax
   154  30f2 68                 	pla
   155  30f3 da                 	phx
   156  30f4 48                 	pha
   157  30f5 a0f807e220a90097...	+CLRDB D_FOUT
   158  3100 60                 	rts
   159                          
   160                          ; print VA: strings as they are, numbers with a space (or -) in front and a space after
   161                          printva:
   162  3101 a08000b738         	+LDD D_VA
   163  3106 c90300             	cmp #T_STR
   164  3109 d01d               	bne @n
   165  310b a08400b7388520c8...	+LDD32 D_VA+4, a0
   166  3118 a08800b7388504c8...	+LDD32 D_VA+8, d1
   167  3125 4cc70e             	jmp putn
   168                          @n:
   169  3128 20cb79             	jsr numtext			; -> A0
   170  312b a720               	lda [a0]
   171  312d 29ff00             	and #$00ff
   172  3130 c92d00             	cmp #'-'
   173  3133 f003               	beq @p
   174  3135 20350e             	jsr space
   175                          @p:
   176  3138 207c0e             	jsr puts
   177  313b 4c350e             	jmp space
   178                          
   179                          ; peek, -> A = the character (high byte 0), Z set at the end of the line
   180                          io_peek:
   181  313e 20ea0f             	jsr peek
   182  3141 a500               	lda d0
   183  3143 29ff00             	and #$00ff
   184  3146 60                 	rts
   185                          
   186                          ; peeka0 (skip spaces at A0) for the text at A3: A0 = A3 first
   187                          io_pka3:
   188  3147 a52c8520a52e8522   	+MOV32 a3, a0
   189                          ; skip spaces at A0 -> A = the next byte (high byte 0), Z set if it's 0. keeps all but A0
   190                          io_pka0:
   191  314f a720               	lda [a0]
   192  3151 29ff00             	and #$00ff
   193  3154 c92000             	cmp #' '
   194  3157 d008               	bne @r
   195  3159 e620d002e622       	+INC32 a0
   196  315f 80ee               	bra io_pka0
   197                          @r:
   198  3161 29ff00             	and #$00ff			; Z
   199  3164 60                 	rts
   200                          
   201                          ; ---------------------------------------------------------------- INPUT, LINE INPUT
   202                          
   203                          ; an optional "prompt" followed by ; or , : print it. carry set if it ended with a comma
   204                          io_prompt:
   205  3165 203e31             	jsr io_peek
   206  3168 c92200             	cmp #'"'
   207  316b d01e               	bne @n
   208  316d 20923d             	jsr eval			; the prompt
   209  3170 200131             	jsr printva
   210  3173 203e31             	jsr io_peek
   211  3176 c92c00             	cmp #','
   212  3179 d008               	bne @s
   213  317b e634d002e636       	+INC32 a5
   214  3181 38                 	sec
   215  3182 60                 	rts
   216                          @s:
   217  3183 a93b00850020fb0f   	+EXPECT ';'
   218                          @n:
   219  318b 18                 	clc
   220  318c 60                 	rts
   221                          
   222                          ; Ctrl-Z in INPUT / LINE INPUT
   223                          io_brk:
   224  318d a02c00b7388534c8...	+LDD32 D_STMT, a5
   225  319a 4cc122             	jmp do_break
   226                          
   227                          st_input:
   228  319d 203e31             	jsr io_peek
   229  31a0 c92300             	cmp #'#'
   230  31a3 d003               	bne @nf
   231  31a5 4cdf97             	jmp st_finput
   232                          @nf:
   233  31a8 a04c00a5349738c8...	+STD32 a5, D_INSAVE
   234                          @again:
   235  31b5 206531             	jsr io_prompt
   236  31b8 b006               	bcs @read
   237  31ba 204d0e             	jsr pstr
   238  31bd 3f2000             	!tx "? ",0
   239                          @read:
   240  31c0 d436d434           	+PUSH32 a5
   241  31c4 20490f             	jsr inputline
   242  31c7 a500               	lda d0
   243  31c9 30c2               	bmi io_brk
   244  31cb 688534688536       	+POP32 a5
   245  31d1 a520852ca522852e   	+MOV32 a0, a3			; the typed line
   246                          @var:
   247  31d9 d42ed42c           	+PUSH32 a3
   248  31dd 20fa3a             	jsr target			; -> A1, D7
   249  31e0 68852c68852e       	+POP32 a3
   250  31e6 a52c8520a52e8522   	+MOV32 a3, a0
   251  31ee 20ab32             	jsr field			; -> A0 = text, D1 = length, A3 after the field (keeps A1, D7)
   252  31f1 205632             	jsr io_val
   253  31f4 d03b               	bne @redo
   254  31f6 d42ed42c           	+PUSH32 a3
   255  31fa 20953c             	jsr assign
   256  31fd 68852c68852e       	+POP32 a3
   257  3203 203e31             	jsr io_peek
   258  3206 c92c00             	cmp #','
   259  3209 d00d               	bne @done
   260  320b e634d002e636       	+INC32 a5
   261  3211 204731             	jsr io_pka3
   262  3214 f01b               	beq @redo			; not enough typed
   263  3216 80c1               	bra @var
   264                          @done:
   265  3218 204731             	jsr io_pka3
   266  321b f013               	beq @r
   267  321d 204d0e             	jsr pstr
   268  3220 3f45787472612069...	!tx "?Extra ignored",13,0
   269                          @r:
   270  3230 60                 	rts
   271                          @redo:
   272  3231 204d0e             	jsr pstr
   273  3234 3f5265646f206672...	!tx "?Redo from start",13,0
   274  3246 a04c00b7388534c8...	+LDD32 D_INSAVE, a5
   275  3253 825fff             	brl @again
   276                          
   277                          ; the text at A0 (length D1) into VA for a variable of kind D7: a string as it is, or a
   278                          ; number (strnum). Z set if fine, clear if the text isn't a number. keeps A1, A3, D7
   279                          io_val:
   280  3256 a51c               	lda d7
   281  3258 c90400             	cmp #K_STR
   282  325b f029               	beq io_vstr
   283  325d a5048500a5068502   	+MOV32 d1, d0
   284  3265 d426d424           	+PUSH32 a1
   285  3269 d42ed42c           	+PUSH32 a3
   286  326d d41c               	pei (d7)
   287  326f 20737c             	jsr strnum
   288  3272 68                 	pla
   289  3273 851c               	sta d7
   290  3275 68852c68852e       	+POP32 a3
   291  327b 688524688526       	+POP32 a1
   292  3281 a5000502           	+TST32 d0
   293  3285 60                 	rts
   294                          ; VA = the string at A0, length D1. Z set
   295                          io_vstr:
   296  3286 a08400             	ldy #D_VA+4
   297  3289 a520               	lda a0
   298  328b 9738               	sta [a6],y
   299  328d c8                 	iny
   300  328e c8                 	iny
   301  328f a522               	lda a0+2
   302  3291 9738               	sta [a6],y
   303  3293 c8                 	iny
   304  3294 c8                 	iny
   305  3295 a504               	lda d1
   306  3297 9738               	sta [a6],y
   307  3299 c8                 	iny
   308  329a c8                 	iny
   309  329b a506               	lda d1+2
   310  329d 9738               	sta [a6],y
   311  329f a90300             	lda #T_STR
   312  32a2 a080009738         	+STD D_VA
   313  32a7 a90000             	lda #0
   314  32aa 60                 	rts
   315                          
   316                          ; the next field of an INPUT line at A0: a quoted string, or text up to a comma (spaces
   317                          ; around it removed). -> A0 = start, D1 = length, A3 = after it (and after its comma)
   318                          field:
   319  32ab 204f31             	jsr io_pka0
   320  32ae c92200             	cmp #'"'
   321  32b1 d00e               	bne @u
   322  32b3 e620d002e622       	+INC32 a0
   323  32b9 20e832             	jsr io_scanq
   324  32bc 204f31             	jsr io_pka0
   325  32bf 8006               	bra @comma
   326                          @u:
   327  32c1 a92c00             	lda #','
   328  32c4 201733             	jsr io_scanu
   329                          @comma:
   330  32c7 a720               	lda [a0]
   331  32c9 29ff00             	and #$00ff
   332  32cc c92c00             	cmp #','
   333  32cf d006               	bne @r
   334  32d1 e620d002e622       	+INC32 a0
   335                          @r:
   336  32d7 a520852ca522852e   	+MOV32 a0, a3
   337  32df a5288520a52a8522   	+MOV32 a2, a0
   338  32e7 60                 	rts
   339                          
   340                          ; A0 just after an opening quote: A2 = A0, D1 = the length up to the closing quote (or the
   341                          ; end of the line), A0 after the closing quote (or at the zero)
   342                          io_scanq:
   343  32e8 a5208528a522852a   	+MOV32 a0, a2
   344  32f0 a00000             	ldy #0
   345                          @l:
   346  32f3 b728               	lda [a2],y
   347  32f5 29ff00             	and #$00ff
   348  32f8 f00a               	beq @e
   349  32fa c8                 	iny
   350  32fb c92200             	cmp #'"'
   351  32fe d0f3               	bne @l
   352  3300 98                 	tya
   353  3301 3a                 	dec
   354  3302 8001               	bra @s
   355                          @e:
   356  3304 98                 	tya
   357                          @s:
   358  3305 8504               	sta d1
   359  3307 6406               	stz d1+2
   360                          ; A0 = A2 + Y
   361                          io_a0y:
   362  3309 98                 	tya
   363  330a 18                 	clc
   364  330b 6528               	adc a2
   365  330d 8520               	sta a0
   366  330f a52a               	lda a2+2
   367  3311 690000             	adc #0
   368  3314 8522               	sta a0+2
   369  3316 60                 	rts
   370                          
   371                          ; text at A0 up to a zero, a comma or the character A: A2 = A0, A0 at the end, D1 = the
   372                          ; length without the spaces at the end
   373                          io_scanu:
   374  3317 8580               	sta io_stop
   375  3319 a5208528a522852a   	+MOV32 a0, a2
   376  3321 a00000             	ldy #0
   377                          @l:
   378  3324 b728               	lda [a2],y
   379  3326 29ff00             	and #$00ff
   380  3329 f00c               	beq @e
   381  332b c92c00             	cmp #','
   382  332e f007               	beq @e
   383  3330 c580               	cmp io_stop
   384  3332 f003               	beq @e
   385  3334 c8                 	iny
   386  3335 80ed               	bra @l
   387                          @e:
   388  3337 200933             	jsr io_a0y
   389                          @t:
   390  333a 98                 	tya				; trim spaces off the end
   391  333b f00c               	beq @z
   392  333d 88                 	dey
   393  333e b728               	lda [a2],y
   394  3340 29ff00             	and #$00ff
   395  3343 c92000             	cmp #' '
   396  3346 f0f2               	beq @t
   397  3348 c8                 	iny
   398                          @z:
   399  3349 8404               	sty d1
   400  334b 6406               	stz d1+2
   401  334d 60                 	rts
   402                          
   403                          ; LINE INPUT ["prompt";] string variable: the whole line
   404                          st_line:
   405  334e 203e31             	jsr io_peek
   406  3351 c98400             	cmp #TK_INPUT
   407  3354 f003               	beq @i
   408  3356 4ca448             	jmp st_gline
   409                          @i:
   410  3359 e634d002e636       	+INC32 a5
   411  335f 203e31             	jsr io_peek
   412  3362 c92300             	cmp #'#'
   413  3365 d003               	bne @nf
   414  3367 4cd298             	jmp st_flinput
   415                          @nf:
   416  336a 206531             	jsr io_prompt
   417  336d 20fa3a             	jsr target
   418  3370 a51c               	lda d7
   419  3372 c90400             	cmp #K_STR
   420  3375 d03c               	bne @tm
   421  3377 d426d424           	+PUSH32 a1
   422  337b d436d434           	+PUSH32 a5
   423  337f 20490f             	jsr inputline
   424  3382 a500               	lda d0
   425  3384 1003               	bpl @ok
   426  3386 4c8d31             	jmp io_brk
   427                          @ok:
   428  3389 688534688536       	+POP32 a5
   429  338f 688524688526       	+POP32 a1
   430  3395 a00000             	ldy #0
   431                          @len:
   432  3398 b720               	lda [a0],y
   433  339a 29ff00             	and #$00ff
   434  339d f003               	beq @le
   435  339f c8                 	iny
   436  33a0 80f6               	bra @len
   437                          @le:
   438  33a2 8404               	sty d1
   439  33a4 6406               	stz d1+2
   440  33a6 208632             	jsr io_vstr
   441  33a9 a90400             	lda #K_STR
   442  33ac 851c               	sta d7
   443  33ae 641e               	stz d7+2
   444  33b0 4c953c             	jmp assign
   445                          @tm:
   446  33b3 a903004ce91d       	+ERROR E_TM
   447                          
   448                          ; ---------------------------------------------------------------- READ, DATA, RESTORE
   449                          
   450                          st_read:
   451                          @l:
   452  33b9 20fa3a             	jsr target			; -> A1, D7
   453  33bc d426d424           	+PUSH32 a1
   454  33c0 d41c               	pei (d7)
   455  33c2 200734             	jsr dataitem			; -> A0, D1
   456  33c5 68                 	pla
   457  33c6 851c               	sta d7
   458  33c8 688524688526       	+POP32 a1
   459  33ce 205632             	jsr io_val
   460  33d1 d014               	bne @sn
   461  33d3 20953c             	jsr assign
   462  33d6 203e31             	jsr io_peek
   463  33d9 c92c00             	cmp #','
   464  33dc d008               	bne @r
   465  33de e634d002e636       	+INC32 a5
   466  33e4 80d3               	bra @l
   467                          @r:
   468  33e6 60                 	rts
   469                          @sn:
   470  33e7 a03400b7388540c8...	+LDD32 D_DATLIN, t0		; the error is in the DATA line
   471  33f4 a02800a5409738c8...	+STD32 t0, D_CURLIN
   472  3401 a900004ce91d       	+ERROR E_SN
   473                          
   474                          ; the next DATA item -> A0 = text, D1 = length
   475                          dataitem:
   476  3407 a03800b7388520c8...	+LDD32 D_DATPTR, a0
   477  3414 a03400b7388524c8...	+LDD32 D_DATLIN, a1
   478  3421 a05a00b73829ff00   	+LDDB D_DATIN
   479  3429 f015               	beq @search
   480  342b c90100             	cmp #1
   481  342e f035               	beq @item
   482  3430 204f31             	jsr io_pka0			; after an item: a comma, or the end of the statement
   483  3433 c92c00             	cmp #','
   484  3436 d008               	bne @search
   485  3438 e620d002e622       	+INC32 a0
   486  343e 8025               	bra @item
   487                          @search:
   488  3440 a724               	lda [a1]			; no program at all
   489  3442 f069               	beq @od
   490                          @sl:
   491  3444 204f31             	jsr io_pka0
   492  3447 f00d               	beq @next
   493  3449 c93a00             	cmp #':'
   494  344c f008               	beq @next
   495  344e c98300             	cmp #TK_DATA
   496  3451 f00c               	beq @found
   497  3453 205b10             	jsr skipstmt
   498                          @next:
   499  3456 20ad10             	jsr nextstmt
   500  3459 a500               	lda d0
   501  345b 3050               	bmi @od
   502  345d 80e5               	bra @sl
   503                          @found:
   504  345f e620d002e622       	+INC32 a0
   505                          @item:
   506  3465 204f31             	jsr io_pka0
   507  3468 c92200             	cmp #'"'
   508  346b d00b               	bne @u
   509  346d e620d002e622       	+INC32 a0
   510  3473 20e832             	jsr io_scanq
   511  3476 8006               	bra @save
   512                          @u:
   513  3478 a93a00             	lda #':'
   514  347b 201733             	jsr io_scanu
   515                          @save:
   516  347e a03800a5209738c8...	+STD32 a0, D_DATPTR
   517  348b a03400a5249738c8...	+STD32 a1, D_DATLIN
   518  3498 a90200             	lda #2
   519  349b a05a00e2209738c2...	+STDB D_DATIN
   520  34a4 a5288520a52a8522   	+MOV32 a2, a0
   521  34ac 60                 	rts
   522                          @od:
   523  34ad a909004ce91d       	+ERROR E_OD
   524                          
   525                          ; RESTORE [line]
   526                          st_restore:
   527  34b3 20ea0f             	jsr peek
   528  34b6 203e10             	jsr isjump
   529  34b9 b00f               	bcs @top
   530  34bb 202e06             	jsr jumpline
   531  34be 203e0b             	jsr findline
   532  34c1 a5040506           	+TST32 d1
   533  34c5 f015               	beq @us
   534  34c7 4c6c0d             	jmp restore_at
   535                          @top:
   536  34ca 18a5386900408520...	+LEAD D_SIZE, a0
   537  34d9 4c6c0d             	jmp restore_at
   538                          @us:
   539  34dc a902004ce91d       	+ERROR E_US
   540                          
   541                          ; ---------------------------------------------------------------- DIM
   542                          
   543                          ; the SUBBLK bytes on the stack (as the caller sees them at S+1) are at A2 (bank 0)
   544                          st_dim:
   545  34e2 200d37             	jsr getname
   546  34e5 a734               	lda [a5]
   547  34e7 29ff00             	and #$00ff
   548  34ea c92800             	cmp #'('
   549  34ed d054               	bne @sn
   550  34ef 3b                 	tsc
   551  34f0 38                 	sec
   552  34f1 e94800             	sbc #SUBBLK
   553  34f4 1b                 	tcs
   554  34f5 20173a             	jsr subscripts			; -> D6 = number of dimensions, the largest indexes at S+1
   555  34f8 204f35             	jsr io_sub
   556  34fb a618               	ldx d6
   557  34fd a00000             	ldy #0
   558                          @c:
   559  3500 18                 	clc				; counts are one more than the largest index
   560  3501 b728               	lda [a2],y
   561  3503 690100             	adc #1
   562  3506 9728               	sta [a2],y
   563  3508 c8                 	iny
   564  3509 c8                 	iny
   565  350a b728               	lda [a2],y
   566  350c 690000             	adc #0
   567  350f 9728               	sta [a2],y
   568  3511 c8                 	iny
   569  3512 c8                 	iny
   570  3513 ca                 	dex
   571  3514 d0ea               	bne @c
   572  3516 a51c               	lda d7
   573  3518 098000             	ora #$80
   574  351b 851c               	sta d7
   575  351d 20ea37             	jsr findvar
   576  3520 a5200522           	+TST32 a0
   577  3524 d023               	bne @dd
   578  3526 204f35             	jsr io_sub
   579  3529 20d63b             	jsr makearray
   580  352c 3b                 	tsc
   581  352d 18                 	clc
   582  352e 694800             	adc #SUBBLK
   583  3531 1b                 	tcs
   584  3532 203e31             	jsr io_peek
   585  3535 c92c00             	cmp #','
   586  3538 d008               	bne @r
   587  353a e634d002e636       	+INC32 a5
   588  3540 80a0               	bra st_dim
   589                          @r:
   590  3542 60                 	rts
   591                          @sn:
   592  3543 a900004ce91d       	+ERROR E_SN
   593                          @dd:
   594  3549 a90b004ce91d       	+ERROR E_DD
   595                          
   596                          ; A2 = the caller's S+1 (S+3 here)
   597                          io_sub:
   598  354f 3b                 	tsc
   599  3550 1a                 	inc
   600  3551 1a                 	inc
   601  3552 1a                 	inc
   602  3553 8528               	sta a2
   603  3555 642a               	stz a2+2
   604  3557 60                 	rts
   605                          
   606                          ; ---------------------------------------------------------------- LOMEM, HIMEM
   607                          
   608                          ; HIMEM address: the last byte the variables can use. Clears the variables
   609                          st_himem:
   610  3558 20fe81             	jsr evaladdr
   611  355b a5048500a5068502   	+MOV32 d1, d0
   612  3563 a502c91700d005a5...	+CMPI32 BASTOP, d0		; (below the file buffers)
   613  356f b06d               	bcs io_fc
   614  3571 a01000b7388508c8...	+LDD32 D_PRGEND, d2
   615  357e 18a5086900048508...	+ADDI32 1024, d2
   616  358d a502c50ad004a500...	+CMP32 d2, d0
   617  3597 9045               	bcc io_fc
   618  3599 a5008504a5028506   	+MOV32 d0, d1			; not over the sprite area or shapes in use
   619  35a1 a5388500a53a8502   	+MOV32 a6, d0
   620  35a9 202fa9             	jsr sx_block
   621  35ac a5048500a5068502   	+MOV32 d1, d0
   622  35b4 a00800a5009738c8...	+STD32 d0, D_HIMEM
   623  35c1 e600d002e602       	+INC32 d0
   624  35c7 a500               	lda d0
   625  35c9 29feff             	and #$fffe
   626  35cc 8500               	sta d0
   627  35ce a00c00a5009738c8...	+STD32 d0, D_MEMTOP
   628  35db 4c0c0d             	jmp clear_all
   629                          io_fc:
   630  35de a906004ce91d       	+ERROR E_FC
   631                          
   632                          ; LOMEM address: use the BASIC buffer there, or start a new empty one there
   633                          st_lomem:
   634  35e4 20fe81             	jsr evaladdr
   635  35e7 a5048500a5068502   	+MOV32 d1, d0
   636  35ef a500               	lda d0
   637  35f1 4a                 	lsr
   638  35f2 b0ea               	bcs io_fc
   639  35f4 a502c90100d005a5...	+CMPI32 DEF_LOMEM, d0
   640  3600 90dc               	bcc io_fc
   641  3602 200193             	jsr closeall			; (the files belong to this block)
   642  3605 d43ad438           	+PUSH32 a6
   643  3609 a5008538a502853a   	+MOV32 d0, a6
   644  3611 208102             	jsr checkblock
   645  3614 d003               	bne +
   646  3616 82a500             	brl @use
   647                          +	; nothing there: a new buffer, up to the same HIMEM (or the default HIMEM if the
   648                          	; current one is below the new buffer)
   649  3619 a301               	lda 1,s
   650  361b 8520               	sta a0
   651  361d a303               	lda 3,s
   652  361f 8522               	sta a0+2
   653  3621 a00800             	ldy #D_HIMEM
   654  3624 b720               	lda [a0],y
   655  3626 8500               	sta d0
   656  3628 c8                 	iny
   657  3629 c8                 	iny
   658  362a b720               	lda [a0],y
   659  362c 8502               	sta d0+2
   660  362e a502c91700d005a5...	+CMPI32 BASTOP, d0
   661  363a 900a               	bcc @hb
   662  363c a9ffff8500a91600...	+LDI32 DEF_HIMEM, d0
   663                          @hb:
   664  3646 a5388504a53a8506   	+MOV32 a6, d1
   665  364e 18a5046900448504...	+ADDI32 D_SIZE+1024, d1
   666  365d a502c506d004a500...	+CMP32 d1, d0
   667  3667 b01f               	bcs @hm
   668  3669 a9ffff8500a91600...	+LDI32 DEF_HIMEM, d0
   669  3673 a502c506d004a500...	+CMP32 d1, d0
   670  367d b009               	bcs @hm
   671  367f 68853868853a       	+POP32 a6
   672  3685 8256ff             	brl io_fc
   673                          @hm:
   674  3688 a5008504a5028506   	+MOV32 d0, d1			; not over the sprite area or shapes in use (an
   675  3690 a5388500a53a8502   	+MOV32 a6, d0			; error goes back to the old block)
   676  3698 a301               	lda 1,s
   677  369a 8538               	sta a6
   678  369c a303               	lda 3,s
   679  369e 853a               	sta a6+2
   680  36a0 202fa9             	jsr sx_block
   681  36a3 a5008538a502853a   	+MOV32 d0, a6
   682  36ab a5048500a5068502   	+MOV32 d1, d0
   683  36b3 207d03             	jsr setup
   684  36b6 20ec0c             	jsr do_new
   685  36b9 68                 	pla
   686  36ba 68                 	pla
   687  36bb 4c9104             	jmp ready
   688                          @use:
   689  36be 68                 	pla
   690  36bf 68                 	pla
   691  36c0 a538               	lda a6
   692  36c2 8f001000           	sta+3 BPTR
   693  36c6 a53a               	lda a6+2
   694  36c8 8f021000           	sta+3 BPTR+2
   695  36cc 206d03             	jsr nofiles			; (closed with the old block: none of its files are open)
   696  36cf a05207e220a90097...	+CLRDB D_LBLOK
   697  36da 20dc02             	jsr checkprog
   698  36dd f003               	beq @ok
   699  36df 200c0d             	jsr clear_all
   700                          @ok:
   701  36e2 a04000a900009738...	+CLRD32 D_CONTPTR
   702  36ee 18a5386900288520...	+LEAD D_CSTTOP, a0
   703  36fd a03000a5209738c8...	+STD32 a0, D_CSP
   704  370a 4c9104             	jmp ready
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
    13  370d 20ea0f             	jsr peek
    14  3710 a500               	lda d0
    15  3712 29ff00             	and #$00ff
    16  3715 209137             	jsr xp_alpha
    17  3718 b071               	bcs @sn
    18  371a a06000             	ldy #D_NAME
    19                          @l:
    20  371d a734               	lda [a5]
    21  371f 29ff00             	and #$00ff
    22  3722 209137             	jsr xp_alpha
    23  3725 9005               	bcc @c
    24  3727 209e37             	jsr xp_digit
    25  372a b01c               	bcs @sfx
    26                          @c:
    27  372c c96100             	cmp #'a'			; (crunch made it upper case already, apart from DATA/INPUT text)
    28  372f 9003               	bcc @u
    29  3731 e92000             	sbc #$20
    30                          @u:
    31  3734 e634d002e636       	+INC32 a5
    32  373a c08000             	cpy #D_NAME+32
    33  373d b04c               	bcs @sn
    34  373f e220               	+A8
    35  3741 9738               	sta [a6],y
    36  3743 c220               	+A16
    37  3745 c8                 	iny
    38  3746 80d5               	bra @l
    39                          @sfx:
    40  3748 aa                 	tax				; the character after the name
    41  3749 98                 	tya
    42  374a 38                 	sec
    43  374b e96000             	sbc #D_NAME
    44  374e a05e009738         	+STD D_NAMELEN
    45  3753 8a                 	txa
    46  3754 a20300             	ldx #K_FLT
    47  3757 c92400             	cmp #'$'
    48  375a d005               	bne @i
    49  375c a20400             	ldx #K_STR
    50  375f 801f               	bra @t
    51                          @i:
    52  3761 c92500             	cmp #'%'
    53  3764 d005               	bne @lg
    54  3766 a20100             	ldx #K_INT
    55  3769 8015               	bra @t
    56                          @lg:
    57  376b c92600             	cmp #'&'
    58  376e d016               	bne @r
    59  3770 a00100             	ldy #1
    60  3773 b734               	lda [a5],y
    61  3775 29ff00             	and #$00ff
    62  3778 c94800             	cmp #'H'			; &H after a name starts a number, not a suffix
    63  377b f009               	beq @r
    64  377d a20200             	ldx #K_LONG
    65                          @t:
    66  3780 e634d002e636       	+INC32 a5
    67                          @r:
    68  3786 861c               	stx d7
    69  3788 641e               	stz d7+2
    70  378a 60                 	rts
    71                          @sn:
    72  378b a900004ce91d       	+ERROR E_SN
    73                          
    74                          ; A = a character (high byte 0): carry clear if it's a letter. keeps A, X and Y
    75                          xp_alpha:
    76  3791 48                 	pha
    77  3792 29dfff             	and #$ffdf
    78  3795 38                 	sec
    79  3796 e94100             	sbc #'A'
    80  3799 c91a00             	cmp #26
    81  379c 68                 	pla
    82  379d 60                 	rts
    83                          
    84                          ; A = a character (high byte 0): carry clear if it's a digit. keeps A, X and Y
    85                          xp_digit:
    86  379e 48                 	pha
    87  379f 38                 	sec
    88  37a0 e93000             	sbc #'0'
    89  37a3 c90a00             	cmp #10
    90  37a6 68                 	pla
    91  37a7 60                 	rts
    92                          
    93                          ; xp_key = D7.b | D_NAMELEN.b << 8, t0 = A6+D_NAME-6 (so [t0],y lines up with [entry],y)
    94                          ; -> X = the name length
    95                          xp_mkkey:
    96  37a8 a05e00b738         	+LDD D_NAMELEN
    97  37ad aa                 	tax
    98  37ae eb                 	xba
    99  37af 8580               	sta xp_key
   100  37b1 a51c               	lda d7
   101  37b3 29ff00             	and #$00ff
   102  37b6 0580               	ora xp_key
   103  37b8 8580               	sta xp_key
   104  37ba 18a538695a008540...	+LEAD D_NAME-6, t0
   105  37c9 60                 	rts
   106                          
   107                          ; the entry at A0: Z set if it's D7/D_NAME (xp_mkkey made the key)
   108                          xp_match:
   109  37ca a00400             	ldy #4
   110  37cd b720               	lda [a0],y
   111  37cf c580               	cmp xp_key
   112  37d1 d016               	bne @r
   113  37d3 eb                 	xba
   114  37d4 29ff00             	and #$00ff
   115  37d7 aa                 	tax
   116  37d8 a00600             	ldy #6
   117  37db e220               	+A8
   118                          @c:
   119  37dd b720               	lda [a0],y
   120  37df d740               	cmp [t0],y
   121  37e1 d004               	bne @x
   122  37e3 c8                 	iny
   123  37e4 ca                 	dex
   124  37e5 d0f6               	bne @c
   125                          @x:
   126  37e7 c220               	+A16
   127                          @r:
   128  37e9 60                 	rts
   129                          
   130                          ; find the variable D_NAME of kind D7 (bit 7 = array) -> A0 entry, or 0 (Z set if 0).
   131                          ; keeps D7
   132                          findvar:
   133  37ea 20a837             	jsr xp_mkkey
   134  37ed a01407b738c8c817...	+TSTD32 D_FNFRAME
   135  37f6 f059               	beq @vars
   136  37f8 a51c               	lda d7
   137  37fa 29ff00             	and #$00ff
   138  37fd c94000             	cmp #$40
   139  3800 b04f               	bcs @vars
   140  3802 a01407b7388528c8...	+LDD32 D_FNFRAME, a2
   141                          @fr:
   142  380f a00400             	ldy #FN_CNT
   143  3812 b728               	lda [a2],y
   144  3814 8582               	sta xp_cnt
   145  3816 18                 	clc
   146  3817 a528               	lda a2
   147  3819 691000             	adc #FN_ENT
   148  381c 8520               	sta a0
   149  381e a52a               	lda a2+2
   150  3820 690000             	adc #0
   151  3823 8522               	sta a0+2
   152                          @fl:
   153  3825 a582               	lda xp_cnt
   154  3827 f018               	beq @fn
   155  3829 c682               	dec xp_cnt
   156  382b 20ca37             	jsr xp_match
   157  382e f063               	beq @ok				; a parameter: A0 is laid out like a variable
   158  3830 18a5206938008520...	+ADDI32 FN_ESIZE, a0
   159  383f 80e4               	bra @fl
   160                          @fn:
   161  3841 a00200             	ldy #FN_PREV+2			; the next call out
   162  3844 b728               	lda [a2],y
   163  3846 aa                 	tax
   164  3847 a728               	lda [a2]
   165  3849 8528               	sta a2
   166  384b 862a               	stx a2+2
   167  384d 052a               	ora a2+2
   168  384f d0be               	bne @fr
   169                          @vars:
   170  3851 a01400b7388520c8...	+LDD32 D_VARBOT, a0
   171  385e a00c00b7388528c8...	+LDD32 D_MEMTOP, a2
   172                          @l:
   173  386b a522c52ad004a520...	+CMP32 a2, a0
   174  3875 b018               	bcs @nf
   175  3877 20ca37             	jsr xp_match
   176  387a f017               	beq @ok
   177  387c 18                 	clc
   178  387d a520               	lda a0
   179  387f 6720               	adc [a0]
   180  3881 aa                 	tax
   181  3882 a00200             	ldy #2
   182  3885 a522               	lda a0+2
   183  3887 7720               	adc [a0],y
   184  3889 8522               	sta a0+2
   185  388b 8620               	stx a0
   186  388d 80dc               	bra @l
   187                          @nf:
   188  388f 64206422           	+CLR32 a0
   189                          @ok:
   190  3893 a5200522           	+TST32 a0
   191  3897 60                 	rts
   192                          
   193                          ; A0 = a variable entry -> A1 = its data (D0 = the name length rounded up to even)
   194                          vardata:
   195  3898 a00500             	ldy #5
   196  389b b720               	lda [a0],y
   197  389d 29ff00             	and #$00ff
   198  38a0 1a                 	inc
   199  38a1 29feff             	and #$fffe
   200  38a4 8500               	sta d0
   201  38a6 6402               	stz d0+2
   202  38a8 18                 	clc
   203  38a9 690600             	adc #6
   204  38ac 6520               	adc a0				; (no carry out of the add above)
   205  38ae 8524               	sta a1
   206  38b0 a522               	lda a0+2
   207  38b2 690000             	adc #0
   208  38b5 8526               	sta a1+2
   209  38b7 60                 	rts
   210                          
   211                          ; sizes of the kinds
   212                          ksize:
   213  38b8 0004080a08         	!byte 0,4,8,10,8
   214                          
   215                          ; the scalar D_NAME of kind D7: find it or make it -> A1 data. keeps D7
   216                          scalar:
   217  38bd 20ea37             	jsr findvar
   218  38c0 f003               	beq @new
   219  38c2 4c9838             	jmp vardata
   220                          @new:
   221  38c5 a51c               	lda d7
   222  38c7 29ff00             	and #$00ff
   223  38ca aa                 	tax
   224  38cb bdb838             	lda ksize,x
   225  38ce 29ff00             	and #$00ff
   226  38d1 8518               	sta d6
   227  38d3 641a               	stz d6+2
   228                          	; fall into newvar
   229                          
   230                          ; make a variable D_NAME of kind D7 with D6 bytes of data (even) -> A0 entry, A1 data
   231                          ; (zeroed). Only done when no temporary strings are in use. keeps D7
   232                          newvar:
   233  38d5 a05e00b738         	+LDD D_NAMELEN
   234  38da 1a                 	inc
   235  38db 29feff             	and #$fffe
   236  38de 18                 	clc
   237  38df 690600             	adc #6
   238  38e2 8500               	sta d0
   239  38e4 6402               	stz d0+2
   240  38e6 18a50065188500a5...	+ADD32 d6, d0			; entry size
   241  38f3 20d739             	jsr @room
   242  38f6 9037               	bcc @ok
   243  38f8 a02400b738c8c817...	+TSTD32 D_GARBAGE
   244  3901 f026               	beq @om
   245  3903 d402d400           	+PUSH32 d0
   246  3907 d41ad418           	+PUSH32 d6
   247  390b d41ed41c           	+PUSH32 d7
   248  390f 205480             	jsr gc
   249  3912 68851c68851e       	+POP32 d7
   250  3918 68851868851a       	+POP32 d6
   251  391e 688500688502       	+POP32 d0
   252  3924 20d739             	jsr @room
   253  3927 9006               	bcc @ok
   254                          @om:
   255  3929 a901004ce91d       	+ERROR E_OM
   256                          @ok:
   257                          	; the new entry goes below any temporary strings still in use (an FN body making a
   258                          	; variable while the caller is half way through an expression); its size then covers
   259                          	; them too, so the table can still be walked
   260  392f a02000b7388520c8...	+LDD32 D_TMPPTR, a0
   261  393c 38a520e5008520a5...	+SUB32 d0, a0
   262  3949 a01400b7388504c8...	+LDD32 D_VARBOT, d1
   263  3956 38a504e5208504a5...	+SUB32 a0, d1
   264  3963 a01400a5209738c8...	+STD32 a0, D_VARBOT
   265  3970 a02000a5209738c8...	+STD32 a0, D_TMPPTR
   266  397d a504               	lda d1
   267  397f 8720               	sta [a0]
   268  3981 a00200             	ldy #2
   269  3984 a506               	lda d1+2
   270  3986 9720               	sta [a0],y
   271  3988 20a837             	jsr xp_mkkey			; -> X = the name length
   272  398b a00400             	ldy #4
   273  398e a580               	lda xp_key
   274  3990 9720               	sta [a0],y			; kind, name length
   275  3992 a00600             	ldy #6
   276  3995 e220               	+A8
   277                          @n:
   278  3997 b740               	lda [t0],y
   279  3999 9720               	sta [a0],y
   280  399b c8                 	iny
   281  399c ca                 	dex
   282  399d d0f8               	bne @n
   283  399f c220               	+A16
   284  39a1 209838             	jsr vardata
   285  39a4 a5248540a5268542   	+MOV32 a1, t0
   286  39ac a5188544a51a8546   	+MOV32 d6, t1			; bytes to clear
   287  39b4 a00000             	ldy #0
   288                          @z:
   289  39b7 a90000             	lda #0
   290  39ba a646               	ldx t1+2
   291  39bc f00c               	beq @lo
   292                          @zk:					; 64K at a time
   293  39be 9740               	sta [t0],y
   294  39c0 c8                 	iny
   295  39c1 c8                 	iny
   296  39c2 d0fa               	bne @zk
   297  39c4 e642               	inc t0+2
   298  39c6 c646               	dec t1+2
   299  39c8 80ed               	bra @z
   300                          @lo:
   301  39ca a644               	ldx t1
   302  39cc f008               	beq @r
   303                          @zl:
   304  39ce 9740               	sta [t0],y
   305  39d0 c8                 	iny
   306  39d1 c8                 	iny
   307  39d2 ca                 	dex
   308  39d3 ca                 	dex
   309  39d4 d0f8               	bne @zl
   310                          @r:
   311  39d6 60                 	rts
   312                          @room:					; carry set if D0 bytes don't fit below the variables
   313  39d7 a02000b7388504c8...	+LDD32 D_TMPPTR, d1
   314  39e4 a01c00             	ldy #D_STRTOP
   315  39e7 38                 	sec
   316  39e8 a504               	lda d1
   317  39ea f738               	sbc [a6],y
   318  39ec 8504               	sta d1
   319  39ee c8                 	iny
   320  39ef c8                 	iny
   321  39f0 a506               	lda d1+2
   322  39f2 f738               	sbc [a6],y
   323  39f4 8506               	sta d1+2
   324  39f6 38a504e900018504...	+SUBI32 256, d1
   325  3a05 900e               	bcc @no
   326  3a07 a506c502d004a504...	+CMP32 d0, d1
   327  3a11 9002               	bcc @no
   328  3a13 18                 	clc
   329  3a14 60                 	rts
   330                          @no:
   331  3a15 38                 	sec
   332  3a16 60                 	rts
   333                          
   334                          ; subscripts in parentheses at A5, for the array D_NAME of kind D7. The caller makes
   335                          ; SUBBLK bytes on the stack: the values go there (up to 8, longs, at S+1 for the caller).
   336                          ; D6 = how many. Keeps the name and D7 (expressions in the subscripts can use other
   337                          ; variables). Block: +0 the values, +32 name length, +34 kind, +36 name, +68 count
   338                          SUBBLK		= 72
   339                          subscripts:
   340  3a17 a05e00b738         	+LDD D_NAMELEN
   341  3a1c 8323               	sta 3+32,s
   342  3a1e a51c               	lda d7
   343  3a20 8325               	sta 3+34,s
   344  3a22 20c53a             	jsr xp_blk
   345  3a25 a02400             	ldy #36
   346                          @sv:
   347  3a28 b744               	lda [t1],y
   348  3a2a 9740               	sta [t0],y
   349  3a2c c8                 	iny
   350  3a2d c8                 	iny
   351  3a2e c04400             	cpy #68
   352  3a31 d0f5               	bne @sv
   353  3a33 a90000             	lda #0
   354  3a36 8347               	sta 3+68,s
   355  3a38 e634d002e636       	+INC32 a5			; the (
   356                          @l:
   357  3a3e 20923d             	jsr eval
   358  3a41 18a5386980008520...	+LEAD D_VA, a0
   359  3a50 20b376             	jsr toint
   360  3a53 a5000502           	+TST32 d0
   361  3a57 d00e               	bne @bs
   362  3a59 a506               	lda d1+2
   363  3a5b c90001             	cmp #$0100
   364  3a5e b007               	bcs @bs
   365  3a60 a347               	lda 3+68,s
   366  3a62 c90800             	cmp #8
   367  3a65 9006               	bcc @k
   368                          @bs:
   369  3a67 a90a004ce91d       	+ERROR E_BS
   370                          @k:
   371  3a6d 20c53a             	jsr xp_blk
   372  3a70 a347               	lda 3+68,s
   373  3a72 0a                 	asl
   374  3a73 0a                 	asl
   375  3a74 a8                 	tay
   376  3a75 a504               	lda d1
   377  3a77 9740               	sta [t0],y
   378  3a79 c8                 	iny
   379  3a7a c8                 	iny
   380  3a7b a506               	lda d1+2
   381  3a7d 9740               	sta [t0],y
   382  3a7f a347               	lda 3+68,s
   383  3a81 1a                 	inc
   384  3a82 8347               	sta 3+68,s
   385  3a84 20ea0f             	jsr peek
   386  3a87 e634d002e636       	+INC32 a5
   387  3a8d a500               	lda d0
   388  3a8f 29ff00             	and #$00ff
   389  3a92 c92c00             	cmp #','
   390  3a95 f0a7               	beq @l
   391  3a97 c92900             	cmp #')'
   392  3a9a d023               	bne @sn
   393  3a9c a323               	lda 3+32,s
   394  3a9e a05e009738         	+STD D_NAMELEN
   395  3aa3 a325               	lda 3+34,s
   396  3aa5 851c               	sta d7
   397  3aa7 20c53a             	jsr xp_blk
   398  3aaa a02400             	ldy #36
   399                          @rs:
   400  3aad b740               	lda [t0],y
   401  3aaf 9744               	sta [t1],y
   402  3ab1 c8                 	iny
   403  3ab2 c8                 	iny
   404  3ab3 c04400             	cpy #68
   405  3ab6 d0f5               	bne @rs
   406  3ab8 a347               	lda 3+68,s
   407  3aba 8518               	sta d6
   408  3abc 641a               	stz d6+2
   409  3abe 60                 	rts
   410                          @sn:
   411  3abf a900004ce91d       	+ERROR E_SN
   412                          
   413                          ; (called by subscripts only) t0 = subscripts' block on the stack, t1 = A6+D_NAME-36
   414                          xp_blk:
   415  3ac5 3b                 	tsc
   416  3ac6 18                 	clc
   417  3ac7 690500             	adc #5
   418  3aca 8540               	sta t0
   419  3acc 6442               	stz t0+2
   420  3ace 18a538693c008544...	+LEAD D_NAME-36, t1
   421  3add 60                 	rts
   422                          
   423                          ; D0 = D0 * D1 (the low 32 bits). keeps the other registers
   424                          xp_mullo:
   425  3ade a5008560a5028562   	+MOV32 d0, rt_x
   426  3ae6 a5048564a5068566   	+MOV32 d1, rt_y
   427  3aee 20f600             	jsr rt_mulu32
   428  3af1 a5688500a56a8502   	+MOV32 rt_r, d0
   429  3af9 60                 	rts
   430                          
   431                          ; an assignment target at A5 (variable or array element) -> A1 data, D7 kind
   432                          target:
   433  3afa 200d37             	jsr getname
   434  3afd a734               	lda [a5]
   435  3aff 29ff00             	and #$00ff
   436  3b02 c92800             	cmp #'('
   437  3b05 f003               	beq @a
   438  3b07 4cbd38             	jmp scalar
   439                          @a:
   440  3b0a a90100             	lda #1				; make the array if it isn't there
   441  3b0d 8514               	sta d5
   442  3b0f 6416               	stz d5+2
   443                          	; fall into arrayref
   444                          
   445                          ; an array element: D_NAME, kind D7, A5 at the (. The array has to have been made with
   446                          ; DIM (D5 isn't used any more)
   447                          ; -> A1 element, D7 kind
   448                          arrayref:
   449  3b11 a514               	lda d5
   450  3b13 48                 	pha
   451  3b14 3b                 	tsc
   452  3b15 38                 	sec
   453  3b16 e94800             	sbc #SUBBLK
   454  3b19 1b                 	tcs
   455  3b1a 20173a             	jsr subscripts
   456  3b1d a349               	lda SUBBLK+1,s
   457  3b1f 8514               	sta d5
   458  3b21 a51c               	lda d7
   459  3b23 098000             	ora #$80
   460  3b26 851c               	sta d7
   461  3b28 20ea37             	jsr findvar
   462  3b2b d006               	bne @have
   463  3b2d a91a004ce91d       	+ERROR E_AN			; no DIM for it
   464                          @have:
   465  3b33 209838             	jsr vardata			; A1 = ndims.w, counts
   466  3b36 a724               	lda [a1]
   467  3b38 c518               	cmp d6
   468  3b3a f006               	beq @nd
   469                          @bs:
   470  3b3c a90a004ce91d       	+ERROR E_BS
   471                          @nd:
   472  3b42 18a5246902008524...	+ADDI32 2, a1
   473                          	; offset = ((i0 * c1 + i1) * c2 + i2) ...
   474  3b51 64006402           	+CLR32 d0
   475  3b55 3b                 	tsc
   476  3b56 1a                 	inc
   477  3b57 8548               	sta t2				; the indexes
   478  3b59 644a               	stz t2+2
   479  3b5b 644c               	stz t3
   480                          @o:
   481  3b5d a724               	lda [a1]			; count
   482  3b5f 8504               	sta d1
   483  3b61 a00200             	ldy #2
   484  3b64 b724               	lda [a1],y
   485  3b66 8506               	sta d1+2
   486  3b68 18a5246904008524...	+ADDI32 4, a1
   487  3b77 a44c               	ldy t3				; index
   488  3b79 b748               	lda [t2],y
   489  3b7b 8508               	sta d2
   490  3b7d c8                 	iny
   491  3b7e c8                 	iny
   492  3b7f b748               	lda [t2],y
   493  3b81 850a               	sta d2+2
   494  3b83 a50ac506d004a508...	+CMP32 d1, d2
   495  3b8d b0ad               	bcs @bs
   496  3b8f 20de3a             	jsr xp_mullo
   497  3b92 18a50065088500a5...	+ADD32 d2, d0
   498  3b9f a54c               	lda t3
   499  3ba1 18                 	clc
   500  3ba2 690400             	adc #4
   501  3ba5 854c               	sta t3
   502  3ba7 4a                 	lsr
   503  3ba8 4a                 	lsr
   504  3ba9 c518               	cmp d6
   505  3bab d0b0               	bne @o
   506  3bad a51c               	lda d7
   507  3baf 297f00             	and #$007f
   508  3bb2 851c               	sta d7
   509  3bb4 aa                 	tax
   510  3bb5 bdb838             	lda ksize,x
   511  3bb8 29ff00             	and #$00ff
   512  3bbb 8504               	sta d1
   513  3bbd 6406               	stz d1+2
   514  3bbf 20de3a             	jsr xp_mullo
   515  3bc2 18a52465008524a5...	+ADD32 d0, a1
   516  3bcf 3b                 	tsc
   517  3bd0 18                 	clc
   518  3bd1 694a00             	adc #SUBBLK+2
   519  3bd4 1b                 	tcs
   520  3bd5 60                 	rts
   521                          
   522                          ; make array D_NAME of kind D7 (bit 7 set or not) with D6 dimensions, counts at A2
   523                          makearray:
   524  3bd6 a51c               	lda d7
   525  3bd8 098000             	ora #$80
   526  3bdb 851c               	sta d7
   527  3bdd a90100             	lda #1				; elements
   528  3be0 8510               	sta d4
   529  3be2 6412               	stz d4+2
   530  3be4 644c               	stz t3
   531                          @t:
   532  3be6 a44c               	ldy t3
   533  3be8 b728               	lda [a2],y
   534  3bea 8564               	sta rt_y
   535  3bec c8                 	iny
   536  3bed c8                 	iny
   537  3bee b728               	lda [a2],y
   538  3bf0 8566               	sta rt_y+2
   539  3bf2 0564               	ora rt_y
   540  3bf4 f018               	beq @fc
   541  3bf6 a5108560a5128562   	+MOV32 d4, rt_x
   542  3bfe 20f600             	jsr rt_mulu32
   543  3c01 a56c               	lda rt_r+4
   544  3c03 056e               	ora rt_r+6
   545  3c05 d007               	bne @fc
   546  3c07 a56a               	lda rt_r+2
   547  3c09 c90001             	cmp #$0100
   548  3c0c 9006               	bcc @k
   549                          @fc:
   550  3c0e a906004ce91d       	+ERROR E_FC
   551                          @k:
   552  3c14 a5688510a56a8512   	+MOV32 rt_r, d4
   553  3c1c a54c               	lda t3
   554  3c1e 18                 	clc
   555  3c1f 690400             	adc #4
   556  3c22 854c               	sta t3
   557  3c24 4a                 	lsr
   558  3c25 4a                 	lsr
   559  3c26 c518               	cmp d6
   560  3c28 d0bc               	bne @t
   561  3c2a a51c               	lda d7
   562  3c2c 297f00             	and #$007f
   563  3c2f aa                 	tax
   564  3c30 bdb838             	lda ksize,x
   565  3c33 29ff00             	and #$00ff
   566  3c36 8504               	sta d1
   567  3c38 6406               	stz d1+2
   568  3c3a a5108500a5128502   	+MOV32 d4, d0
   569  3c42 20de3a             	jsr xp_mullo			; bytes of elements
   570  3c45 d41ad418           	+PUSH32 d6
   571  3c49 d42ad428           	+PUSH32 a2
   572  3c4d a518               	lda d6
   573  3c4f 0a                 	asl
   574  3c50 0a                 	asl
   575  3c51 1a                 	inc
   576  3c52 1a                 	inc
   577  3c53 18                 	clc
   578  3c54 6500               	adc d0
   579  3c56 8518               	sta d6				; data size
   580  3c58 a502               	lda d0+2
   581  3c5a 690000             	adc #0
   582  3c5d 851a               	sta d6+2
   583  3c5f 20d538             	jsr newvar
   584  3c62 68852868852a       	+POP32 a2
   585  3c68 68851868851a       	+POP32 d6
   586  3c6e a518               	lda d6
   587  3c70 8724               	sta [a1]
   588  3c72 18a5246902008524...	+ADDI32 2, a1
   589  3c81 a518               	lda d6
   590  3c83 0a                 	asl
   591  3c84 0a                 	asl
   592  3c85 854c               	sta t3
   593  3c87 a00000             	ldy #0
   594                          @c:
   595  3c8a b728               	lda [a2],y
   596  3c8c 9724               	sta [a1],y
   597  3c8e c8                 	iny
   598  3c8f c8                 	iny
   599  3c90 c44c               	cpy t3
   600  3c92 d0f6               	bne @c
   601  3c94 60                 	rts
   602                          
   603                          ; store VA in the variable at A1 of kind D7
   604                          assign:
   605  3c95 a51c               	lda d7
   606  3c97 c90400             	cmp #K_STR
   607  3c9a f079               	beq @str
   608  3c9c a08000b738         	+LDD D_VA
   609  3ca1 c90300             	cmp #T_STR
   610  3ca4 f07c               	beq @tm
   611  3ca6 18a5386980008520...	+LEAD D_VA, a0
   612  3cb5 a51c               	lda d7
   613  3cb7 c90300             	cmp #K_FLT
   614  3cba f03a               	beq @flt
   615  3cbc d426d424           	+PUSH32 a1
   616  3cc0 d41ed41c           	+PUSH32 d7
   617  3cc4 20b376             	jsr toint
   618  3cc7 68851c68851e       	+POP32 d7
   619  3ccd 688524688526       	+POP32 a1
   620  3cd3 a00000             	ldy #0
   621  3cd6 a51c               	lda d7
   622  3cd8 c90100             	cmp #K_INT
   623  3cdb f00e               	beq @i32
   624  3cdd a500               	lda d0
   625  3cdf 8724               	sta [a1]
   626  3ce1 a00200             	ldy #2
   627  3ce4 a502               	lda d0+2
   628  3ce6 9724               	sta [a1],y
   629  3ce8 a00400             	ldy #4
   630                          @i32:
   631  3ceb a504               	lda d1
   632  3ced 9724               	sta [a1],y
   633  3cef c8                 	iny
   634  3cf0 c8                 	iny
   635  3cf1 a506               	lda d1+2
   636  3cf3 9724               	sta [a1],y
   637  3cf5 60                 	rts
   638                          @flt:
   639  3cf6 d426d424           	+PUSH32 a1
   640  3cfa 200b77             	jsr toflt
   641  3cfd 68852c68852e       	+POP32 a3
   642  3d03 18a5386984008520...	+LEAD D_VA+4, a0
   643  3d12 4ce375             	jmp fcopy
   644                          @str:
   645  3d15 a08000b738         	+LDD D_VA
   646  3d1a c90300             	cmp #T_STR
   647  3d1d d003               	bne @tm
   648  3d1f 4cb27e             	jmp strassign
   649                          @tm:
   650  3d22 a903004ce91d       	+ERROR E_TM
   651                          
   652                          ; load the variable at A1 of kind D7 into VA
   653                          loadvar:
   654  3d28 18a5386980008520...	+LEAD D_VA, a0
   655  3d37 a51c               	lda d7
   656  3d39 c90100             	cmp #K_INT
   657  3d3c f039               	beq @i32
   658  3d3e a20800             	ldx #8
   659  3d41 a00100             	ldy #T_INT
   660  3d44 c90400             	cmp #K_STR
   661  3d47 d003               	bne @nf
   662  3d49 a00300             	ldy #T_STR
   663                          @nf:
   664  3d4c c90300             	cmp #K_FLT
   665  3d4f d006               	bne @cp
   666  3d51 a00200             	ldy #T_FLT
   667  3d54 a20a00             	ldx #10
   668                          @cp:
   669  3d57 98                 	tya
   670  3d58 8720               	sta [a0]			; the type
   671  3d5a 18a5386984008540...	+LEAD D_VA+4, t0
   672  3d69 a00000             	ldy #0
   673                          @l:
   674  3d6c b724               	lda [a1],y
   675  3d6e 9740               	sta [t0],y
   676  3d70 c8                 	iny
   677  3d71 c8                 	iny
   678  3d72 ca                 	dex
   679  3d73 ca                 	dex
   680  3d74 d0f6               	bne @l
   681  3d76 60                 	rts
   682                          @i32:
   683  3d77 a724               	lda [a1]
   684  3d79 8504               	sta d1
   685  3d7b a00200             	ldy #2
   686  3d7e b724               	lda [a1],y
   687  3d80 8506               	sta d1+2
   688  3d82 a20000             	ldx #0
   689  3d85 c90080             	cmp #$8000
   690  3d88 9001               	bcc @p
   691  3d8a ca                 	dex
   692                          @p:
   693  3d8b 8600               	stx d0
   694  3d8d 8602               	stx d0+2
   695  3d8f 4c8082             	jmp setint
   696                          
   697                          ; ---------------------------------------------------------------- expressions
   698                          
   699                          ; evaluate the expression at A5 into VA
   700                          eval:
   701  3d92 3b                 	tsc
   702  3d93 c90020             	cmp #STKLIMIT
   703  3d96 b006               	bcs ex_xor
   704  3d98 a90e004ce91d       	+ERROR E_ST
   705                          
   706                          ex_xor:
   707  3d9e a20000             	ldx #xp_dxor-xp_d
   708  3da1 8021               	bra xp_level
   709                          ex_or:
   710  3da3 a20800             	ldx #xp_dor-xp_d
   711  3da6 801c               	bra xp_level
   712                          ex_and:
   713  3da8 a21000             	ldx #xp_dand-xp_d
   714  3dab 8017               	bra xp_level
   715                          ex_add:
   716  3dad a21800             	ldx #xp_dadd-xp_d
   717  3db0 8012               	bra xp_level
   718                          ex_mod:
   719  3db2 a22000             	ldx #xp_dmod-xp_d
   720  3db5 800d               	bra xp_level
   721                          ex_idiv:
   722  3db7 a22800             	ldx #xp_didiv-xp_d
   723  3dba 8008               	bra xp_level
   724                          ex_mul:
   725  3dbc a23000             	ldx #xp_dmul-xp_d
   726  3dbf 8003               	bra xp_level
   727                          ex_pow:
   728  3dc1 a23800             	ldx #xp_dpow-xp_d
   729                          	; fall into xp_level
   730                          
   731                          ; a level of binary operators: X = its descriptor in xp_d. left operand, then while one of
   732                          ; the level's operators follows: push VA, the right operand, VA = VB op VA
   733                          xp_level:
   734  3dc4 da                 	phx
   735  3dc5 fc273e             	jsr (xp_d,x)
   736                          @l:
   737  3dc8 20ea0f             	jsr peek
   738  3dcb a301               	lda 1,s
   739  3dcd aa                 	tax
   740  3dce a500               	lda d0
   741  3dd0 29ff00             	and #$00ff
   742  3dd3 8540               	sta t0
   743  3dd5 bd2b3e             	lda xp_d+4,x
   744  3dd8 29ff00             	and #$00ff
   745  3ddb c540               	cmp t0
   746  3ddd f00f               	beq @o1
   747  3ddf bd2d3e             	lda xp_d+6,x
   748  3de2 29ff00             	and #$00ff
   749  3de5 c540               	cmp t0
   750  3de7 d03c               	bne @r
   751  3de9 bd2e3e             	lda xp_d+7,x
   752  3dec 8003               	bra @o
   753                          @o1:
   754  3dee bd2c3e             	lda xp_d+5,x
   755                          @o:
   756  3df1 29ff00             	and #$00ff
   757  3df4 48                 	pha				; the operator
   758  3df5 e634d002e636       	+INC32 a5
   759  3dfb a08e00b738488888...	+PUSHVA
   760  3e08 a313               	lda 16+2+1,s			; the level (under VA and the operator)
   761  3e0a aa                 	tax
   762  3e0b fc293e             	jsr (xp_d+2,x)
   763  3e0e a09000689738c8c8...	+POPVB
   764  3e1b 68                 	pla
   765  3e1c 8500               	sta d0
   766  3e1e 6402               	stz d0+2
   767  3e20 208241             	jsr binop
   768  3e23 80a3               	bra @l
   769                          @r:
   770  3e25 fa                 	plx
   771  3e26 60                 	rts
   772                          
   773                          ; the levels: left operand, right operand, then two operator characters with their
   774                          ; OP_ codes (the same one twice when the level has one operator)
   775                          xp_d:
   776                          xp_dxor:
   777  3e27 a33da33d           	!word ex_or, ex_or
   778  3e2b c60ac60a           	!byte TK_XOR, OP_XOR, TK_XOR, OP_XOR
   779                          xp_dor:
   780  3e2f a83da83d           	!word ex_and, ex_and
   781  3e33 c509c509           	!byte TK_OR, OP_OR, TK_OR, OP_OR
   782                          xp_dand:
   783  3e37 673e673e           	!word ex_not, ex_not
   784  3e3b c408c408           	!byte TK_AND, OP_AND, TK_AND, OP_AND
   785                          xp_dadd:
   786  3e3f b23db23d           	!word ex_mod, ex_mod
   787  3e43 2b012d02           	!byte '+', OP_ADD, '-', OP_SUB
   788                          xp_dmod:
   789  3e47 b73db73d           	!word ex_idiv, ex_idiv
   790  3e4b c806c806           	!byte TK_MOD, OP_MOD, TK_MOD, OP_MOD
   791                          xp_didiv:
   792  3e4f bc3dbc3d           	!word ex_mul, ex_mul
   793  3e53 5c055c05           	!byte 92, OP_IDIV, 92, OP_IDIV	; backslash
   794                          xp_dmul:
   795  3e57 213f213f           	!word ex_neg, ex_neg
   796  3e5b 2a032f04           	!byte '*', OP_MUL, '/', OP_DIV
   797                          xp_dpow:
   798  3e5f a93f263f           	!word primary, powarg		; the right side of ^ can have a sign (2^-1)
   799  3e63 5e075e07           	!byte '^', OP_POW, '^', OP_POW
   800                          
   801                          ex_not:
   802  3e67 20ea0f             	jsr peek
   803  3e6a a500               	lda d0
   804  3e6c 29ff00             	and #$00ff
   805  3e6f c9c700             	cmp #TK_NOT
   806  3e72 d03a               	bne ex_rel
   807  3e74 e634d002e636       	+INC32 a5
   808  3e7a 20673e             	jsr ex_not
   809  3e7d 18a5386980008520...	+LEAD D_VA, a0
   810  3e8c 20b376             	jsr toint
   811  3e8f a50049ffff8500a5...	+NOT32 d0
   812  3e9d a50449ffff8504a5...	+NOT32 d1
   813  3eab 4c8082             	jmp setint
   814                          
   815                          ex_rel:
   816  3eae 20ad3d             	jsr ex_add
   817                          @l:
   818  3eb1 20ea0f             	jsr peek
   819  3eb4 a20000             	ldx #0				; mask
   820  3eb7 a500               	lda d0
   821                          @o:
   822  3eb9 29ff00             	and #$00ff
   823  3ebc c93d00             	cmp #'='
   824  3ebf d006               	bne @lt
   825  3ec1 8a                 	txa
   826  3ec2 090100             	ora #1
   827  3ec5 8014               	bra @n
   828                          @lt:
   829  3ec7 c93c00             	cmp #'<'
   830  3eca d006               	bne @gt
   831  3ecc 8a                 	txa
   832  3ecd 090200             	ora #2
   833  3ed0 8009               	bra @n
   834                          @gt:
   835  3ed2 c93e00             	cmp #'>'
   836  3ed5 d00f               	bne @e
   837  3ed7 8a                 	txa
   838  3ed8 090400             	ora #4
   839                          @n:
   840  3edb aa                 	tax
   841  3edc e634d002e636       	+INC32 a5
   842  3ee2 a734               	lda [a5]
   843  3ee4 80d3               	bra @o
   844                          @e:
   845  3ee6 8a                 	txa
   846  3ee7 f031               	beq @r
   847  3ee9 c90700             	cmp #7				; <=> isn't an operator
   848  3eec f02d               	beq @sn
   849  3eee 48                 	pha
   850  3eef a08e00b738488888...	+PUSHVA
   851  3efc 20ad3d             	jsr ex_add
   852  3eff a09000689738c8c8...	+POPVB
   853  3f0c 68                 	pla
   854  3f0d 18                 	clc
   855  3f0e 691000             	adc #OP_REL
   856  3f11 8500               	sta d0
   857  3f13 6402               	stz d0+2
   858  3f15 208241             	jsr binop
   859  3f18 8097               	bra @l
   860                          @r:
   861  3f1a 60                 	rts
   862                          @sn:
   863  3f1b a900004ce91d       	+ERROR E_SN
   864                          
   865                          ; unary minus binds less tightly than ^ (-2^2 is -4)
   866                          ex_neg:
   867  3f21 a2c13d             	ldx #ex_pow
   868  3f24 8003               	bra xp_sign
   869                          powarg:					; the right side of ^ can have a sign (2^-1)
   870  3f26 a2a93f             	ldx #primary
   871                          	; fall into xp_sign
   872                          
   873                          ; signs, then the operand: X = the routine for the operand without a sign
   874                          xp_sign:
   875  3f29 ca                 	dex
   876  3f2a da                 	phx				; rts goes to it
   877                          @l:
   878  3f2b 20ea0f             	jsr peek
   879  3f2e a500               	lda d0
   880  3f30 29ff00             	and #$00ff
   881  3f33 c92b00             	cmp #'+'
   882  3f36 d008               	bne @m
   883  3f38 e634d002e636       	+INC32 a5
   884  3f3e 80eb               	bra @l
   885                          @m:
   886  3f40 c92d00             	cmp #'-'
   887  3f43 f001               	beq @n
   888  3f45 60                 	rts				; to the routine
   889                          @n:
   890  3f46 e634d002e636       	+INC32 a5
   891  3f4c a301               	lda 1,s
   892  3f4e aa                 	tax
   893  3f4f e8                 	inx
   894  3f50 20293f             	jsr xp_sign
   895  3f53 68                 	pla
   896                          	; fall into negva
   897                          
   898                          ; VA = -VA
   899                          negva:
   900  3f54 a08000b738         	+LDD D_VA
   901  3f59 c90100             	cmp #T_INT
   902  3f5c d032               	bne @f
   903  3f5e 18a5386980008520...	+LEAD D_VA, a0
   904  3f6d 20b376             	jsr toint
   905  3f70 38                 	sec
   906  3f71 a90000             	lda #0
   907  3f74 e504               	sbc d1
   908  3f76 8504               	sta d1
   909  3f78 a90000             	lda #0
   910  3f7b e506               	sbc d1+2
   911  3f7d 8506               	sta d1+2
   912  3f7f a90000             	lda #0
   913  3f82 e500               	sbc d0
   914  3f84 8500               	sta d0
   915  3f86 a90000             	lda #0
   916  3f89 e502               	sbc d0+2
   917  3f8b 8502               	sta d0+2
   918  3f8d 4c8082             	jmp setint
   919                          @f:
   920  3f90 c90200             	cmp #T_FLT
   921  3f93 d00e               	bne @tm
   922  3f95 a08d00             	ldy #D_VA+13			; the sign is the top bit of the last byte
   923  3f98 e220               	+A8
   924  3f9a b738               	lda [a6],y
   925  3f9c 4980               	eor #$80
   926  3f9e 9738               	sta [a6],y
   927  3fa0 c220               	+A16
   928  3fa2 60                 	rts
   929                          @tm:
   930  3fa3 a903004ce91d       	+ERROR E_TM
   931                          
   932                          primary:
   933  3fa9 3b                 	tsc
   934  3faa c90020             	cmp #STKLIMIT
   935  3fad 9029               	bcc @st
   936  3faf 20ea0f             	jsr peek
   937  3fb2 a500               	lda d0
   938  3fb4 29ff00             	and #$00ff
   939  3fb7 209e37             	jsr xp_digit
   940  3fba 9028               	bcc @num
   941  3fbc c92e00             	cmp #'.'
   942  3fbf f023               	beq @num
   943  3fc1 c92600             	cmp #'&'
   944  3fc4 f01e               	beq @num
   945  3fc6 c92200             	cmp #34
   946  3fc9 f031               	beq @str
   947  3fcb c92800             	cmp #'('
   948  3fce f067               	beq @par
   949  3fd0 209137             	jsr xp_alpha
   950  3fd3 9073               	bcc @var
   951  3fd5 4c7c40             	jmp xp_ptok
   952                          @st:
   953  3fd8 a90e004ce91d       	+ERROR E_ST
   954                          @sn:
   955  3fde a900004ce91d       	+ERROR E_SN
   956                          @num:
   957  3fe4 a5348520a5368522   	+MOV32 a5, a0
   958  3fec 20b67a             	jsr parsenum
   959  3fef a500               	lda d0
   960  3ff1 30eb               	bmi @sn				; D0 = -1: not a number
   961  3ff3 a5208534a5228536   	+MOV32 a0, a5
   962  3ffb 60                 	rts
   963                          @str:
   964  3ffc e634d002e636       	+INC32 a5
   965  4002 a5348500a5368502   	+MOV32 a5, d0			; the pointer
   966  400a a00000             	ldy #0
   967                          @sl:
   968  400d b734               	lda [a5],y
   969  400f 29ff00             	and #$00ff
   970  4012 f00c               	beq @se
   971  4014 c8                 	iny
   972  4015 c92200             	cmp #34
   973  4018 d0f3               	bne @sl
   974  401a 88                 	dey				; the closing quote isn't part of it
   975  401b 8404               	sty d1
   976  401d c8                 	iny
   977  401e 8002               	bra @sz
   978                          @se:
   979  4020 8404               	sty d1
   980                          @sz:
   981  4022 6406               	stz d1+2
   982  4024 98                 	tya
   983  4025 18                 	clc
   984  4026 6534               	adc a5
   985  4028 8534               	sta a5
   986  402a a536               	lda a5+2
   987  402c 690000             	adc #0
   988  402f 8536               	sta a5+2
   989  4031 a90300             	lda #T_STR
   990  4034 4cfd40             	jmp xp_setv
   991                          @par:
   992  4037 e634d002e636       	+INC32 a5
   993  403d 20923d             	jsr eval
   994  4040 a92900             	lda #')'
   995  4043 8500               	sta d0
   996  4045 4cfb0f             	jmp expect
   997                          @var:
   998  4048 200d37             	jsr getname
   999  404b a734               	lda [a5]
  1000  404d 29ff00             	and #$00ff
  1001  4050 c92800             	cmp #'('
  1002  4053 d00a               	bne @scalar
  1003  4055 6414               	stz d5
  1004  4057 6416               	stz d5+2
  1005  4059 20113b             	jsr arrayref
  1006  405c 4c283d             	jmp loadvar
  1007                          @scalar:
  1008  405f 20ea37             	jsr findvar
  1009  4062 f006               	beq @zero
  1010  4064 209838             	jsr vardata
  1011  4067 4c283d             	jmp loadvar
  1012                          @zero:
  1013  406a 18a53869b0008524...	+LEAD D_VZERO, a1		; a variable that doesn't exist yet reads as 0 or ""
  1014  4079 4c283d             	jmp loadvar
  1015                          
  1016                          ; primary: a token (a function, CALL, LOMEM, HIMEM, FN, a two byte token)
  1017                          xp_ptok:
  1018  407c c9cd00             	cmp #TK_FIRSTFN
  1019  407f 9013               	bcc @kw
  1020  4081 c9f900             	cmp #TK_LASTFN+1
  1021  4084 b03a               	bcs @ext
  1022  4086 e634d002e636       	+INC32 a5
  1023  408c e9cc00             	sbc #TK_FIRSTFN-1		; carry is clear
  1024  408f 0a                 	asl
  1025  4090 aa                 	tax
  1026  4091 7c2a41             	jmp (fntab,x)
  1027                          @kw:
  1028  4094 e634d002e636       	+INC32 a5
  1029  409a c9a400             	cmp #TK_CALL
  1030  409d d003               	bne @k1
  1031  409f 4cb08a             	jmp fn_call
  1032                          @k1:
  1033  40a2 c9ad00             	cmp #TK_LOMEM
  1034  40a5 d003               	bne @k2
  1035  40a7 4c908a             	jmp fn_lomem
  1036                          @k2:
  1037  40aa c9ae00             	cmp #TK_HIMEM
  1038  40ad d003               	bne @k3
  1039  40af 4c9b8a             	jmp fn_himem
  1040                          @k3:
  1041  40b2 c9cc00             	cmp #TK_FN
  1042  40b5 d003               	bne @sn
  1043  40b7 4c9554             	jmp fn_user
  1044                          @sn:
  1045  40ba a900004ce91d       	+ERROR E_SN
  1046                          ; a two byte token in an expression
  1047                          @ext:
  1048  40c0 c9ff00             	cmp #TK_EXT
  1049  40c3 d0f5               	bne @sn
  1050  40c5 e634d002e636       	+INC32 a5
  1051  40cb a734               	lda [a5]
  1052  40cd 29ff00             	and #$00ff
  1053  40d0 e634d002e636       	+INC32 a5
  1054  40d6 c91300             	cmp #TX_TEXTWIDTH
  1055  40d9 d003               	bne @x0
  1056  40db 4c8375             	jmp fn_textwidth
  1057                          @x0:
  1058  40de c93200             	cmp #TX_SHAPESIZE		; the sprites: b816sx.a
  1059  40e1 9008               	bcc @x1
  1060  40e3 c93700             	cmp #TX_TICKS+1
  1061  40e6 b0d2               	bcs @sn
  1062  40e8 4c06a9             	jmp sx_fn
  1063                          @x1:
  1064  40eb c90200             	cmp #TX_FIRSTFN
  1065  40ee 90ca               	bcc @sn
  1066  40f0 c90c00             	cmp #TX_LASTFN+1
  1067  40f3 b0c5               	bcs @sn
  1068  40f5 e90100             	sbc #TX_FIRSTFN-1		; carry is clear
  1069  40f8 0a                 	asl
  1070  40f9 aa                 	tax
  1071  40fa 7c1641             	jmp (fntab2,x)
  1072                          
  1073                          
  1074                          ; VA = type A, data D0:D1 (8 bytes)
  1075                          xp_setv:
  1076  40fd a08000             	ldy #D_VA
  1077  4100 9738               	sta [a6],y
  1078  4102 a20000             	ldx #0
  1079  4105 a08400             	ldy #D_VA+4
  1080                          @l:
  1081  4108 b500               	lda d0,x
  1082  410a 9738               	sta [a6],y
  1083  410c c8                 	iny
  1084  410d c8                 	iny
  1085  410e e8                 	inx
  1086  410f e8                 	inx
  1087  4110 e00800             	cpx #8
  1088  4113 d0f3               	bne @l
  1089  4115 60                 	rts
  1090                          
  1091                          fntab2:
  1092  4116 8188f38701880888...	!word fn_time,fn_tyear,fn_tmonth,fn_tdom,fn_tdow,fn_thour,fn_tminute,fn_tsecond
  1093  4126 fa872b88           	!word fn_tms,fn_tepoch
  1094                          
  1095                          fntab:
  1096  412a 9083d58328843284...	!word fn_sgn,fn_int,fn_fix,fn_abs,fn_sqr,fn_rnd,fn_log,fn_log
  1097  413a 7584808488849084...	!word fn_log10,fn_exp,fn_sin,fn_cos,fn_tan,fn_atn,fn_asn,fn_acs
  1098  414a b2846e89518a698a...	!word fn_pi,fn_root,fn_peek,fn_fre,fn_len,fn_asc,fn_val,fn_chr
  1099  415a 9a8b368c458c718c...	!word fn_str,fn_left,fn_right,fn_mid,fn_hex,fn_dec,fn_instr
  1100  4168 608fd08fe28fe78f...	!word fn_string,fn_space,fn_ucase,fn_lcase,fn_inkey,fn_pos,fn_cint,fn_err,fn_erl,fn_rndbyte,fn_irnd
  1101  417e 1199bb99           	!word fn_eof,fn_lof
  1102                          
  1103                          ; ---------------------------------------------------------------- operators
  1104                          
  1105                          ; VA = VB op VA, D0 = the operator (D7 = it too, as on the 68000). The operator stays on
  1106                          ; the stack (3,s in xp_bop) so no callee has to keep D7
  1107                          binop:
  1108  4182 a500               	lda d0
  1109  4184 851c               	sta d7
  1110  4186 641e               	stz d7+2
  1111  4188 48                 	pha
  1112  4189 208e41             	jsr xp_bop
  1113  418c 68                 	pla
  1114  418d 60                 	rts
  1115                          
  1116                          xp_bop:
  1117  418e a08000b738         	+LDD D_VA
  1118  4193 aa                 	tax
  1119  4194 a09000b738         	+LDD D_VB
  1120  4199 c90300             	cmp #T_STR
  1121  419c d003               	bne @ns
  1122  419e 4cd842             	jmp @str
  1123                          @ns:
  1124  41a1 e00300             	cpx #T_STR
  1125  41a4 d003               	bne @nt
  1126  41a6 4cf842             	jmp @tm
  1127                          @nt:
  1128  41a9 8544               	sta t1				; VB's type
  1129  41ab 8640               	stx t0				; VA's
  1130  41ad a303               	lda 3,s
  1131  41af c91000             	cmp #OP_REL
  1132  41b2 b00e               	bcs @mixed
  1133  41b4 aa                 	tax
  1134  41b5 bd1143             	lda xp_cls-1,x
  1135  41b8 29ff00             	and #$00ff
  1136  41bb f005               	beq @mixed
  1137  41bd 4a                 	lsr
  1138  41be b06d               	bcs @float
  1139  41c0 800e               	bra @int
  1140                          @mixed:
  1141  41c2 a540               	lda t0				; + - * and comparisons: integers if both are
  1142  41c4 c90100             	cmp #T_INT
  1143  41c7 d064               	bne @float
  1144  41c9 a544               	lda t1
  1145  41cb c90100             	cmp #T_INT
  1146  41ce d05d               	bne @float
  1147                          @int:
  1148  41d0 18a5386990008520...	+LEAD D_VB, a0
  1149  41df 20b376             	jsr toint
  1150  41e2 d402d400           	+PUSH32 d0
  1151  41e6 d406d404           	+PUSH32 d1
  1152  41ea 18a5386980008520...	+LEAD D_VA, a0
  1153  41f9 20b376             	jsr toint
  1154  41fc a5008508a502850a   	+MOV32 d0, d2
  1155  4204 a504850ca506850e   	+MOV32 d1, d3
  1156  420c 688504688506       	+POP32 d1
  1157  4212 688500688502       	+POP32 d0
  1158                          	; D0:D1 = left, D2:D3 = right
  1159  4218 a303               	lda 3,s
  1160  421a c91000             	cmp #OP_REL
  1161  421d b008               	bcs @icmp
  1162  421f 0a                 	asl
  1163  4220 aa                 	tax
  1164  4221 fc2143             	jsr (xp_it-2,x)
  1165  4224 4c8082             	jmp setint
  1166                          @icmp:
  1167  4227 204e77             	jsr cmp64
  1168  422a 829300             	brl @relres
  1169                          @float:
  1170  422d 18a5386990008520...	+LEAD D_VB, a0
  1171  423c 200b77             	jsr toflt
  1172  423f 18a5386980008520...	+LEAD D_VA, a0
  1173  424e 200b77             	jsr toflt
  1174  4251 a09400             	ldy #D_VB+4
  1175  4254 a20000             	ldx #0
  1176  4257 20fe42             	jsr xp_tofp
  1177  425a a08400             	ldy #D_VA+4
  1178  425d a21000             	ldx #FPARG-FPACC
  1179  4260 20fe42             	jsr xp_tofp
  1180  4263 a303               	lda 3,s
  1181  4265 c91000             	cmp #OP_REL
  1182  4268 b043               	bcs @fcmp
  1183  426a aa                 	tax
  1184  426b bd1b43             	lda xp_ft-1,x
  1185  426e 29ff00             	and #$00ff
  1186  4271 aa                 	tax
  1187  4272 e220               	+A8
  1188  4274 a920               	lda #X
  1189  4276 9f00fc1b           	sta IO,x
  1190  427a c220               	+A16
  1191  427c a303               	lda 3,s
  1192  427e c90400             	cmp #OP_DIV
  1193  4281 d009               	bne @fk
  1194  4283 afbffc1b           	lda FPCOND
  1195  4287 298000             	and #$0080
  1196  428a d066               	bne @dz
  1197                          @fk:
  1198  428c 205576             	jsr fcheck
  1199  428f a20000             	ldx #0
  1200  4292 a08400             	ldy #D_VA+4
  1201                          @fc:
  1202  4295 bfe0fc1b           	lda FPACC,x
  1203  4299 9738               	sta [a6],y
  1204  429b c8                 	iny
  1205  429c c8                 	iny
  1206  429d e8                 	inx
  1207  429e e8                 	inx
  1208  429f e00a00             	cpx #10
  1209  42a2 d0f1               	bne @fc
  1210  42a4 a90200             	lda #T_FLT
  1211  42a7 a080009738         	+STD D_VA
  1212  42ac 60                 	rts
  1213                          @fcmp:
  1214  42ad e220               	+A8
  1215  42af a920               	lda #X
  1216  42b1 8f4ffc1b           	sta FP_CMP
  1217  42b5 c220               	+A16
  1218  42b7 afbffc1b           	lda FPCOND
  1219  42bb 29ff00             	and #$00ff
  1220  42be 8510               	sta d4
  1221                          @relres:
  1222                          	; D4 = what was found (1 equal, 2 less, 4 greater); the operator wants op-OP_REL
  1223  42c0 a303               	lda 3,s
  1224  42c2 38                 	sec
  1225  42c3 e91000             	sbc #OP_REL
  1226  42c6 2510               	and d4
  1227  42c8 f003               	beq @z
  1228  42ca a9ffff             	lda #$ffff
  1229                          @z:
  1230  42cd 8500               	sta d0
  1231  42cf 8502               	sta d0+2
  1232  42d1 8504               	sta d1
  1233  42d3 8506               	sta d1+2
  1234  42d5 4c8082             	jmp setint
  1235                          @str:
  1236  42d8 e00300             	cpx #T_STR
  1237  42db d01b               	bne @tm
  1238  42dd a303               	lda 3,s
  1239  42df c90100             	cmp #OP_ADD
  1240  42e2 d003               	bne @s1
  1241  42e4 4ce87d             	jmp concat
  1242                          @s1:
  1243  42e7 c91000             	cmp #OP_REL
  1244  42ea 900c               	bcc @tm
  1245  42ec 208477             	jsr strcmp
  1246  42ef 82ceff             	brl @relres
  1247                          @dz:
  1248  42f2 a905004ce91d       	+ERROR E_DZ
  1249                          @tm:
  1250  42f8 a903004ce91d       	+ERROR E_TM
  1251                          
  1252                          ; 10 bytes from D_xx(A6) (Y) to FPACC+X (X = 0 or 16 for FPARG)
  1253                          xp_tofp:
  1254  42fe b738               	lda [a6],y
  1255  4300 9fe0fc1b           	sta FPACC,x
  1256  4304 c8                 	iny
  1257  4305 c8                 	iny
  1258  4306 e8                 	inx
  1259  4307 e8                 	inx
  1260  4308 8a                 	txa
  1261  4309 290f00             	and #$000f
  1262  430c c90a00             	cmp #10
  1263  430f d0ed               	bne xp_tofp
  1264  4311 60                 	rts
  1265                          
  1266                          ; how each operator 1-10 is done: 0 integers if both are, 1 float, 2 integers
  1267                          xp_cls:
  1268  4312 0000000102020102...	!byte 0,0,0,1,2,2,1,2,2,2
  1269                          
  1270                          ; the FP command for + - * / and ^ (the low byte of its address)
  1271                          xp_ft:
  1272  431c 4445424300004e     	!byte <FP_ADD,<FP_SUB,<FP_MUL,<FP_DIV,0,0,<FP_POW
  1273                          
  1274                          ; integer operations: D0:D1 = D0:D1 op D2:D3
  1275                          xp_it:
  1276  4323 3743514323780000...	!word xp_iadd,xp_isub,mul64,0,divs64,xp_imod,0,xp_iand,xp_ior,xp_ixor
  1277                          
  1278                          xp_iadd:
  1279  4337 18                 	clc
  1280  4338 a504               	lda d1
  1281  433a 650c               	adc d3
  1282  433c 8504               	sta d1
  1283  433e a506               	lda d1+2
  1284  4340 650e               	adc d3+2
  1285  4342 8506               	sta d1+2
  1286  4344 a500               	lda d0
  1287  4346 6508               	adc d2
  1288  4348 8500               	sta d0
  1289  434a a502               	lda d0+2
  1290  434c 650a               	adc d2+2
  1291  434e 8502               	sta d0+2
  1292  4350 60                 	rts
  1293                          xp_isub:
  1294  4351 38                 	sec
  1295  4352 a504               	lda d1
  1296  4354 e50c               	sbc d3
  1297  4356 8504               	sta d1
  1298  4358 a506               	lda d1+2
  1299  435a e50e               	sbc d3+2
  1300  435c 8506               	sta d1+2
  1301  435e a500               	lda d0
  1302  4360 e508               	sbc d2
  1303  4362 8500               	sta d0
  1304  4364 a502               	lda d0+2
  1305  4366 e50a               	sbc d2+2
  1306  4368 8502               	sta d0+2
  1307  436a 60                 	rts
  1308                          xp_imod:
  1309  436b 20a778             	jsr divs64
  1310  436e a5088500a50a8502   	+MOV32 d2, d0
  1311  4376 a50c8504a50e8506   	+MOV32 d3, d1
  1312  437e 60                 	rts
  1313                          xp_iand:
  1314  437f a20600             	ldx #6
  1315                          @l:
  1316  4382 b500               	lda d0,x
  1317  4384 3508               	and d2,x
  1318  4386 9500               	sta d0,x
  1319  4388 ca                 	dex
  1320  4389 ca                 	dex
  1321  438a 10f6               	bpl @l
  1322  438c 60                 	rts
  1323                          xp_ior:
  1324  438d a20600             	ldx #6
  1325                          @l:
  1326  4390 b500               	lda d0,x
  1327  4392 1508               	ora d2,x
  1328  4394 9500               	sta d0,x
  1329  4396 ca                 	dex
  1330  4397 ca                 	dex
  1331  4398 10f6               	bpl @l
  1332  439a 60                 	rts
  1333                          xp_ixor:
  1334  439b a20600             	ldx #6
  1335                          @l:
  1336  439e b500               	lda d0,x
  1337  43a0 5508               	eor d2,x
  1338  43a2 9500               	sta d0,x
  1339  43a4 ca                 	dex
  1340  43a5 ca                 	dex
  1341  43a6 10f6               	bpl @l
  1342  43a8 60                 	rts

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
    65  43a9 a504               	lda d1
    66  43ab 48                 	pha
    67  43ac a500               	lda d0
    68  43ae 48                 	pha
    69  43af a90000             	lda #0
    70  43b2 a0e001             	ldy #D_GCNT
    71  43b5 9738               	sta [a6],y
    72  43b7 a92800             	lda #'('
    73  43ba 20fc43             	jsr gf_skip
    74  43bd 48                 	pha				; S+1 parentheses?, S+3 fewest, S+5 most
    75                          @l:
    76  43be 201644             	jsr gf_int32
    77  43c1 a0e001             	ldy #D_GCNT
    78  43c4 b738               	lda [a6],y
    79  43c6 c305               	cmp 5,s
    80  43c8 b02c               	bcs @sn				; too many
    81  43ca 1a                 	inc
    82  43cb 9738               	sta [a6],y
    83  43cd 3a                 	dec
    84  43ce 0a                 	asl
    85  43cf 0a                 	asl
    86  43d0 69c001             	adc #D_GARG
    87  43d3 a8                 	tay
    88  43d4 202e44             	jsr gf_std1
    89  43d7 a92c00             	lda #','
    90  43da 20fc43             	jsr gf_skip
    91  43dd d0df               	bne @l
    92  43df 68                 	pla
    93  43e0 f008               	beq @c
    94  43e2 a92900850020fb0f   	+EXPECT ')'
    95                          @c:
    96  43ea a0e001             	ldy #D_GCNT
    97  43ed b738               	lda [a6],y
    98  43ef c301               	cmp 1,s
    99  43f1 fa                 	plx
   100  43f2 fa                 	plx
   101  43f3 9001               	bcc @sn
   102  43f5 60                 	rts
   103                          @sn:
   104  43f6 a900004ce91d       	+ERROR E_SN
   105                          
   106                          ; A = a character: if it's next (after spaces), take it and return A = 1 (Z clear),
   107                          ; otherwise A = 0 (Z set)
   108                          gf_skip:
   109  43fc 48                 	pha
   110  43fd 20ea0f             	jsr peek
   111  4400 68                 	pla
   112  4401 4500               	eor d0
   113  4403 29ff00             	and #$00ff
   114  4406 d00a               	bne @n
   115  4408 e634d002e636       	+INC32 a5
   116  440e a90100             	lda #1
   117  4411 60                 	rts
   118                          @n:
   119  4412 a90000             	lda #0
   120  4415 60                 	rts
   121                          
   122                          ; a whole number that fits in 32 bits (signed) -> D1
   123                          gf_int32:
   124  4416 20e981             	jsr evalint
   125  4419 a506               	lda d1+2
   126  441b 0a                 	asl
   127  441c a90000             	lda #0
   128  441f 9001               	bcc @p
   129  4421 3a                 	dec
   130                          @p:
   131  4422 c500               	cmp d0
   132  4424 d005               	bne @fc
   133  4426 c502               	cmp d0+2
   134  4428 d001               	bne @fc
   135  442a 60                 	rts
   136                          @fc:
   137  442b 4c0383             	jmp fcerr
   138                          
   139                          ; the long at D_xx(A6) (Y = xx) = D1
   140                          gf_std1:
   141  442e a504               	lda d1
   142  4430 9738               	sta [a6],y
   143  4432 c8                 	iny
   144  4433 c8                 	iny
   145  4434 a506               	lda d1+2
   146  4436 9738               	sta [a6],y
   147  4438 60                 	rts
   148                          
   149                          ; gargs with D0 = A, D1 = X
   150                          gf_ga:
   151  4439 8500               	sta d0
   152  443b 8604               	stx d1
   153  443d 4ca943             	jmp gargs
   154                          
   155                          ; one argument -> D0
   156                          gf_arg1:
   157  4440 a90100             	lda #1
   158  4443 aa                 	tax
   159  4444 203944             	jsr gf_ga
   160  4447 a0c001b7388500c8...	+LDD32 D_GARG,d0
   161  4454 60                 	rts
   162                          
   163                          ; the video mode = A
   164                          gf_setmode:
   165  4455 e220               	+A8
   166  4457 8f20fc1b           	sta IO_VIDMODE
   167  445b c220               	+A16
   168  445d 60                 	rts
   169                          
   170                          ; after an error or Ctrl-Z in a graphics mode, go back to text so the message shows
   171                          textback:
   172  445e af20fc1b           	lda IO_VIDMODE
   173  4462 29ff00             	and #$00ff
   174  4465 c90800             	cmp #8
   175  4468 b009               	bcs @r
   176  446a a90900             	lda #9
   177  446d 205544             	jsr gf_setmode
   178  4470 4cfc25             	jmp st_cls
   179                          @r:
   180  4473 60                 	rts
   181                          
   182                          ; GR(mode): 0, 1, 2 (16 colors) or 4, 5, 6 (4096 colors). Clears the screen
   183                          st_gr:
   184  4474 204044             	jsr gf_arg1
   185  4477 a502               	lda d0+2
   186  4479 d012               	bne @fc
   187  447b a500               	lda d0
   188  447d c90700             	cmp #7
   189  4480 b00b               	bcs @fc
   190  4482 c90300             	cmp #3
   191  4485 f006               	beq @fc
   192  4487 205544             	jsr gf_setmode
   193  448a 4c1645             	jmp st_grcls
   194                          @fc:
   195  448d 4c0383             	jmp fcerr
   196                          
   197                          ; TEXT(mode): 8 (40 columns) or 9 (80 columns). Clears the screen
   198                          st_text:
   199  4490 204044             	jsr gf_arg1
   200  4493 a502               	lda d0+2
   201  4495 d012               	bne @fc
   202  4497 a500               	lda d0
   203  4499 c90800             	cmp #8
   204  449c f005               	beq @ok
   205  449e c90900             	cmp #9
   206  44a1 d006               	bne @fc
   207                          @ok:
   208  44a3 205544             	jsr gf_setmode
   209  44a6 4cfc25             	jmp st_cls
   210                          @fc:
   211  44a9 4c0383             	jmp fcerr
   212                          
   213                          ; the size of the graphics mode now in use -> D_GW, D_GH, D_GROW, D_GDEEP. Not a
   214                          ; graphics mode: Illegal function call
   215                          gsetup:
   216  44ac af20fc1b           	lda IO_VIDMODE
   217  44b0 29ff00             	and #$00ff
   218  44b3 c90700             	cmp #7
   219  44b6 b023               	bcs @fc
   220  44b8 c90300             	cmp #3
   221  44bb f01e               	beq @fc
   222  44bd 0a                 	asl
   223  44be 0a                 	asl
   224  44bf 0a                 	asl
   225  44c0 aa                 	tax
   226  44c1 a0e401             	ldy #D_GW
   227                          @l:
   228  44c4 bdde44             	lda gf_modes,x
   229  44c7 c0ea01             	cpy #D_GDEEP
   230  44ca f008               	beq @b
   231  44cc 9738               	sta [a6],y
   232  44ce e8                 	inx
   233  44cf e8                 	inx
   234  44d0 c8                 	iny
   235  44d1 c8                 	iny
   236  44d2 80f0               	bra @l
   237                          @b:
   238  44d4 e220               	+A8
   239  44d6 9738               	sta [a6],y
   240  44d8 c220               	+A16
   241  44da 60                 	rts
   242                          @fc:
   243  44db 4c0383             	jmp fcerr
   244                          gf_modes:
   245  44de 780044003c000000...	!word 120,68,60,0, 240,136,120,0, 480,272,240,0, 0,0,0,0
   246  44fe 78004400f0000100...	!word 120,68,240,1, 240,136,480,1, 480,272,960,1
   247                          
   248                          ; GRCLS: clear the graphics screen to black
   249                          st_grcls:
   250  4516 20ac44             	jsr gsetup
   251  4519 a0e601             	ldy #D_GH
   252  451c b738               	lda [a6],y
   253  451e 8560               	sta rt_x
   254  4520 a0e801             	ldy #D_GROW
   255  4523 b738               	lda [a6],y
   256  4525 8564               	sta rt_y
   257  4527 200800             	jsr rt_mulu16
   258  452a a5688540a56a8542   	+MOV32 rt_r,t0
   259  4532 46426640           	+LSR32 t0			; words
   260  4536 a900008520a91800...	+LDI32 VIDSTART,a0
   261  4540 a00000             	ldy #0
   262                          @c:
   263  4543 a90000             	lda #0
   264  4546 9720               	sta [a0],y
   265  4548 c8                 	iny
   266  4549 c8                 	iny
   267  454a d002               	bne @n
   268  454c e622               	inc a0+2
   269                          @n:
   270  454e a540d002c642c640   	+DEC32 t0
   271  4556 a5400542           	+TST32 t0
   272  455a d0e7               	bne @c
   273  455c 60                 	rts
   274                          
   275                          ; GRCOLOR(color): the color for drawing when none is given
   276                          st_grcolor:
   277  455d 204044             	jsr gf_arg1
   278  4560 a502               	lda d0+2
   279  4562 d008               	bne @fc
   280  4564 a500               	lda d0
   281  4566 a0e201             	ldy #D_GRCOLOR
   282  4569 9738               	sta [a6],y
   283  456b 60                 	rts
   284                          @fc:
   285  456c 4c0383             	jmp fcerr
   286                          
   287                          ; D7 = the color to draw with: argument D0 if there are more than D0 arguments, otherwise
   288                          ; GRCOLOR. 16 color modes: 0-15 (GRCOLOR uses its low 4 bits), put in both nibbles.
   289                          ; 4096 color modes: 16 bits (not swapped here: see the top)
   290                          gcolor:
   291  456f a500               	lda d0
   292  4571 a0e001             	ldy #D_GCNT
   293  4574 d738               	cmp [a6],y
   294  4576 b025               	bcs @def
   295  4578 0a                 	asl
   296  4579 0a                 	asl
   297  457a 69c001             	adc #D_GARG
   298  457d a8                 	tay
   299  457e b738               	lda [a6],y
   300  4580 851c               	sta d7
   301  4582 c8                 	iny
   302  4583 c8                 	iny
   303  4584 b738               	lda [a6],y
   304  4586 851e               	sta d7+2
   305  4588 d036               	bne @fc
   306  458a a0ea01b73829ff00   	+LDDB D_GDEEP
   307  4592 d02b               	bne @r
   308  4594 a51c               	lda d7
   309  4596 c91000             	cmp #16
   310  4599 b025               	bcs @fc
   311  459b 801a               	bra @nib
   312                          @def:
   313  459d 641e               	stz d7+2
   314  459f a0e201             	ldy #D_GRCOLOR
   315  45a2 b738               	lda [a6],y
   316  45a4 851c               	sta d7
   317  45a6 a0ea01b73829ff00   	+LDDB D_GDEEP
   318  45ae d00f               	bne @r
   319  45b0 a51c               	lda d7
   320  45b2 290f00             	and #15
   321  45b5 851c               	sta d7
   322                          @nib:
   323  45b7 0a                 	asl
   324  45b8 0a                 	asl
   325  45b9 0a                 	asl
   326  45ba 0a                 	asl
   327  45bb 051c               	ora d7
   328  45bd 851c               	sta d7
   329                          @r:
   330  45bf 60                 	rts
   331                          @fc:
   332  45c0 4c0383             	jmp fcerr
   333                          
   334                          ; coordinates in D_GARG must be within -32768..32767
   335                          gcoords:
   336  45c3 a0e001             	ldy #D_GCNT
   337  45c6 b738               	lda [a6],y
   338  45c8 aa                 	tax
   339  45c9 a0c001             	ldy #D_GARG
   340                          @l:
   341  45cc b738               	lda [a6],y
   342  45ce 0a                 	asl
   343  45cf a90000             	lda #0
   344  45d2 9001               	bcc @p
   345  45d4 3a                 	dec
   346                          @p:
   347  45d5 c8                 	iny
   348  45d6 c8                 	iny
   349  45d7 d738               	cmp [a6],y
   350  45d9 d006               	bne @fc
   351  45db c8                 	iny
   352  45dc c8                 	iny
   353  45dd ca                 	dex
   354  45de d0ec               	bne @l
   355  45e0 60                 	rts
   356                          @fc:
   357  45e1 4c0383             	jmp fcerr
   358                          
   359                          ; plot (D2, D3) in color D7 (off the screen: nothing). keeps everything but D0/D1/A0
   360                          pset:
   361  45e4 a50a               	lda d2+2			; whole coordinates: anything off the screen (however
   362  45e6 d053               	bne @r				; far) is left out, never wrapped around onto it
   363  45e8 a50e               	lda d3+2
   364  45ea d04f               	bne @r
   365  45ec a0e401             	ldy #D_GW
   366  45ef a508               	lda d2
   367  45f1 d738               	cmp [a6],y
   368  45f3 b046               	bcs @r
   369  45f5 a0e601             	ldy #D_GH
   370  45f8 a50c               	lda d3
   371  45fa d738               	cmp [a6],y
   372  45fc b03d               	bcs @r
   373  45fe 8560               	sta rt_x
   374  4600 a0e801             	ldy #D_GROW
   375  4603 b738               	lda [a6],y
   376  4605 8564               	sta rt_y
   377  4607 200800             	jsr rt_mulu16
   378  460a a568               	lda rt_r
   379  460c 8520               	sta a0
   380  460e a56a               	lda rt_r+2
   381  4610 18                 	clc
   382  4611 691800             	adc #VIDSTART >> 16
   383  4614 8522               	sta a0+2
   384  4616 a0ea01b73829ff00   	+LDDB D_GDEEP
   385  461e f01c               	beq @n
   386  4620 a06607b73829ff00   	+LDDB D_GRAD
   387  4628 f007               	beq @p
   388  462a 206c50             	jsr gradpix			; -> D0, the pixel
   389  462d a500               	lda d0
   390  462f 8002               	bra @s
   391                          @p:
   392  4631 a51c               	lda d7
   393                          @s:
   394  4633 48                 	pha
   395  4634 a508               	lda d2
   396  4636 0a                 	asl
   397  4637 a8                 	tay
   398  4638 68                 	pla
   399  4639 9720               	sta [a0],y
   400                          @r:
   401  463b 60                 	rts
   402                          @n:
   403  463c a508               	lda d2
   404  463e 4a                 	lsr
   405  463f a8                 	tay				; carry: the odd pixel
   406  4640 e220               	+A8
   407  4642 a9f0               	lda #$f0			; the even pixel is the high nibble
   408  4644 9002               	bcc @e
   409  4646 a90f               	lda #$0f
   410                          @e:
   411  4648 8582               	sta gf_m
   412  464a b720               	lda [a0],y
   413  464c 451c               	eor d7
   414  464e 2582               	and gf_m
   415  4650 5720               	eor [a0],y
   416  4652 9720               	sta [a0],y
   417  4654 c220               	+A16
   418  4656 60                 	rts
   419                          
   420                          ; the long at X (d2 or d3) at least 0 and the one at X+8 (d4 or d5) at most the word at
   421                          ; D_xx(A6) - 1 (Y = xx: D_GW or D_GH)
   422                          gf_clip:
   423  4657 b502               	lda 2,x
   424  4659 1004               	bpl @a
   425  465b 7400               	stz 0,x
   426  465d 7402               	stz 2,x
   427                          @a:
   428  465f b738               	lda [a6],y
   429  4661 3a                 	dec
   430  4662 8540               	sta t0
   431  4664 d508               	cmp 8,x
   432  4666 a90000             	lda #0
   433  4669 f50a               	sbc 10,x
   434  466b 5003               	bvc @v
   435  466d 490080             	eor #$8000
   436                          @v:
   437  4670 1006               	bpl @r
   438  4672 a540               	lda t0
   439  4674 9508               	sta 8,x
   440  4676 740a               	stz 10,x
   441                          @r:
   442  4678 60                 	rts
   443                          
   444                          ; a horizontal line from D2 to D4 on row D3 (D2 <= D4). keeps D2-D7
   445                          hline:
   446  4679 a50e               	lda d3+2			; (unsigned: a row above the screen is huge)
   447  467b d040               	bne @r
   448  467d a0e601             	ldy #D_GH
   449  4680 a50c               	lda d3
   450  4682 d738               	cmp [a6],y
   451  4684 b037               	bcs @r
   452  4686 d40ad408           	+PUSH32 d2
   453  468a d412d410           	+PUSH32 d4
   454  468e a20800             	ldx #d2
   455  4691 a0e401             	ldy #D_GW
   456  4694 205746             	jsr gf_clip
   457                          @b:
   458  4697 a510c508a512e50a...	+gf_slt d4,d2
   459  46a4 300b               	bmi @e
   460  46a6 20e445             	jsr pset
   461  46a9 e608d002e60a       	+INC32 d2
   462  46af 80e6               	bra @b
   463                          @e:
   464  46b1 688510688512       	+POP32 d4
   465  46b7 68850868850a       	+POP32 d2
   466                          @r:
   467  46bd 60                 	rts
   468                          
   469                          ; carry set if the longs at X and X+8 are both negative, or both at least the word at
   470                          ; D_xx(A6) (Y = xx)
   471                          gf_off:
   472  46be b738               	lda [a6],y
   473  46c0 8580               	sta gf_k
   474  46c2 b502               	lda 2,x
   475  46c4 350a               	and 10,x
   476  46c6 3016               	bmi @y
   477  46c8 20d346             	jsr @ge
   478  46cb 9014               	bcc @r
   479  46cd 8a                 	txa
   480  46ce 18                 	clc
   481  46cf 690800             	adc #8
   482  46d2 aa                 	tax
   483                          @ge:
   484  46d3 b502               	lda 2,x
   485  46d5 3009               	bmi @n
   486  46d7 d005               	bne @y
   487  46d9 b500               	lda 0,x
   488  46db c580               	cmp gf_k
   489  46dd 60                 	rts
   490                          @y:
   491  46de 38                 	sec
   492  46df 60                 	rts
   493                          @n:
   494  46e0 18                 	clc
   495                          @r:
   496  46e1 60                 	rts
   497                          
   498                          ; D0 = the middle of the longs at X and X+8, worked out without overflowing
   499                          gf_mid:
   500  46e2 b502               	lda 2,x
   501  46e4 c90080             	cmp #$8000
   502  46e7 6a                 	ror
   503  46e8 8502               	sta d0+2
   504  46ea b500               	lda 0,x
   505  46ec 6a                 	ror
   506  46ed 8500               	sta d0
   507  46ef b50a               	lda 10,x
   508  46f1 c90080             	cmp #$8000
   509  46f4 6a                 	ror
   510  46f5 8542               	sta t0+2
   511  46f7 b508               	lda 8,x
   512  46f9 6a                 	ror
   513  46fa 8540               	sta t0
   514  46fc b500               	lda 0,x
   515  46fe 3508               	and 8,x
   516  4700 290100             	and #1
   517  4703 18                 	clc
   518  4704 6540               	adc t0
   519  4706 8540               	sta t0
   520  4708 9002               	bcc @n
   521  470a e642               	inc t0+2
   522                          @n:
   523  470c 18a50065408500a5...	+ADD32 t0,d0
   524  4719 60                 	rts
   525                          
   526                          ; Z set if the longs at X and X+8 are equal
   527                          gf_eq:
   528  471a b500               	lda 0,x
   529  471c d508               	cmp 8,x
   530  471e d004               	bne @r
   531  4720 b502               	lda 2,x
   532  4722 d50a               	cmp 10,x
   533                          @r:
   534  4724 60                 	rts
   535                          
   536                          ; a line from (D2, D3) to (D4, D5) in color D7 (Bresenham)
   537                          dline:
   538                          	; wholly to one side of the screen: nothing to draw
   539  4725 a20800             	ldx #d2
   540  4728 a0e401             	ldy #D_GW
   541  472b 20be46             	jsr gf_off
   542  472e b075               	bcs @r
   543  4730 a20c00             	ldx #d3
   544  4733 a0e601             	ldy #D_GH
   545  4736 20be46             	jsr gf_off
   546  4739 b06a               	bcs @r
   547                          	; short enough to step along (every end within +-16384)?
   548  473b a20800             	ldx #d2
   549                          @k:
   550  473e b500               	lda 0,x
   551  4740 18                 	clc
   552  4741 690040             	adc #16384
   553  4744 a8                 	tay
   554  4745 b502               	lda 2,x
   555  4747 690000             	adc #0
   556  474a d00f               	bne @split
   557  474c 98                 	tya
   558  474d 300c               	bmi @split
   559  474f e8                 	inx
   560  4750 e8                 	inx
   561  4751 e8                 	inx
   562  4752 e8                 	inx
   563  4753 e01800             	cpx #d5+4
   564  4756 d0e6               	bne @k
   565  4758 4cc847             	jmp dline_raw
   566                          @split:
   567                          	; in two at the middle (worked out without overflowing)
   568  475b d416d414           	+PUSH32 d5
   569  475f d412d410           	+PUSH32 d4
   570  4763 a20c00             	ldx #d3
   571  4766 20e246             	jsr gf_mid
   572  4769 a5008514a5028516   	+MOV32 d0,d5			; the middle y
   573  4771 d402d400           	+PUSH32 d0
   574  4775 a20800             	ldx #d2
   575  4778 20e246             	jsr gf_mid
   576  477b a5008510a5028512   	+MOV32 d0,d4			; the middle x
   577  4783 d402d400           	+PUSH32 d0
   578  4787 202547             	jsr dline			; (x0, y0) to the middle
   579  478a 68850868850a       	+POP32 d2
   580  4790 68850c68850e       	+POP32 d3
   581  4796 688510688512       	+POP32 d4
   582  479c 688514688516       	+POP32 d5
   583  47a2 4c2547             	jmp dline			; the middle to (x1, y1)
   584                          @r:
   585  47a5 60                 	rts
   586                          
   587                          ; the long at X = its absolute value, the long at X+8 = 1 or -1 (its sign)
   588                          gf_abss:
   589  47a6 a90100             	lda #1
   590  47a9 9508               	sta 8,x
   591  47ab 740a               	stz 10,x
   592  47ad b502               	lda 2,x
   593  47af 1016               	bpl @r
   594  47b1 a9ffff             	lda #$ffff
   595  47b4 9508               	sta 8,x
   596  47b6 950a               	sta 10,x
   597  47b8 38                 	sec
   598  47b9 a90000             	lda #0
   599  47bc f500               	sbc 0,x
   600  47be 9500               	sta 0,x
   601  47c0 a90000             	lda #0
   602  47c3 f502               	sbc 2,x
   603  47c5 9502               	sta 2,x
   604                          @r:
   605  47c7 60                 	rts
   606                          
   607                          ; a line from (D2, D3) to (D4, D5), every end within +-16384 (Bresenham)
   608                          dline_raw:
   609  47c8 38                 	sec
   610  47c9 a510               	lda d4
   611  47cb e508               	sbc d2
   612  47cd 8524               	sta a1
   613  47cf a512               	lda d4+2
   614  47d1 e50a               	sbc d2+2
   615  47d3 8526               	sta a1+2
   616  47d5 a22400             	ldx #a1
   617  47d8 20a647             	jsr gf_abss			; a1 = dx, a3 = sx
   618  47db 38                 	sec
   619  47dc a514               	lda d5
   620  47de e50c               	sbc d3
   621  47e0 8528               	sta a2
   622  47e2 a516               	lda d5+2
   623  47e4 e50e               	sbc d3+2
   624  47e6 852a               	sta a2+2
   625  47e8 a22800             	ldx #a2
   626  47eb 20a647             	jsr gf_abss			; a4 = sy
   627  47ee 38a90000e5288528...	+NEG32 a2			; -dy
   628  47fd a5248518a526851a   	+MOV32 a1,d6
   629  4805 18a51865288518a5...	+ADD32 a2,d6			; err
   630                          @l:
   631  4812 20e445             	jsr pset
   632  4815 a20800             	ldx #d2
   633  4818 201a47             	jsr gf_eq
   634  481b d008               	bne @s
   635  481d a20c00             	ldx #d3
   636  4820 201a47             	jsr gf_eq
   637  4823 f05e               	beq @r
   638                          @s:
   639  4825 a518               	lda d6
   640  4827 0a                 	asl
   641  4828 8500               	sta d0
   642  482a a51a               	lda d6+2
   643  482c 2a                 	rol
   644  482d 8502               	sta d0+2			; e2
   645  482f a500c528a502e52a...	+gf_slt d0,a2
   646  483c 301a               	bmi @n1
   647  483e 18a51865288518a5...	+ADD32 a2,d6
   648  484b 18a508652c8508a5...	+ADD32 a3,d2
   649                          @n1:
   650  4858 a524c500a526e502...	+gf_slt a1,d0
   651  4865 30ab               	bmi @l
   652  4867 18a51865248518a5...	+ADD32 a1,d6
   653  4874 18a50c6530850ca5...	+ADD32 a4,d3
   654  4881 808f               	bra @l
   655                          @r:
   656  4883 60                 	rts
   657                          
   658                          ; d2-d5 = the first four arguments
   659                          gf_ldargs:
   660  4884 a20000             	ldx #0
   661  4887 a0c001             	ldy #D_GARG
   662                          @l:
   663  488a b738               	lda [a6],y
   664  488c 9508               	sta d2,x
   665  488e c8                 	iny
   666  488f c8                 	iny
   667  4890 e8                 	inx
   668  4891 e8                 	inx
   669  4892 e01000             	cpx #16
   670  4895 d0f3               	bne @l
   671  4897 60                 	rts
   672                          
   673                          ; PLOT(x, y [, color])
   674                          st_plot:
   675  4898 a90200             	lda #2
   676  489b a20300             	ldx #3
   677  489e 20b048             	jsr gf_gac
   678  48a1 4ce445             	jmp pset
   679                          
   680                          ; LINE(x1, y1, x2, y2 [, color])
   681                          st_gline:
   682  48a4 20aa48             	jsr gfour
   683  48a7 4c2547             	jmp dline
   684                          
   685                          ; the four corners and the color of LINE, RECTANGLE and CIRCLE -> D2-D5, D7
   686                          gfour:
   687  48aa a90400             	lda #4
   688  48ad a20500             	ldx #5
   689                          ; A to X arguments, the last one the color: gsetup, D7 = the color, D2-D5 = the arguments
   690                          gf_gac:
   691  48b0 48                 	pha
   692  48b1 203944             	jsr gf_ga
   693  48b4 20ac44             	jsr gsetup
   694  48b7 68                 	pla
   695  48b8 8500               	sta d0
   696  48ba 206f45             	jsr gcolor
   697  48bd 4c8448             	jmp gf_ldargs
   698                          
   699                          ; put the corners in order: D2 <= D4, D3 <= D5
   700                          gorder:
   701  48c0 a20800             	ldx #d2
   702  48c3 20c948             	jsr gf_ord
   703  48c6 a20c00             	ldx #d3
   704                          ; swap the longs at X and X+8 if the one at X+8 is less (signed)
   705                          gf_ord:
   706  48c9 b508               	lda 8,x
   707  48cb d500               	cmp 0,x
   708  48cd b50a               	lda 10,x
   709  48cf f502               	sbc 2,x
   710  48d1 5003               	bvc @v
   711  48d3 490080             	eor #$8000
   712                          @v:
   713  48d6 3001               	bmi gf_swap
   714  48d8 60                 	rts
   715                          ; swap the longs at X and X+8
   716                          gf_swap:
   717  48d9 b500               	lda 0,x
   718  48db b408               	ldy 8,x
   719  48dd 9508               	sta 8,x
   720  48df 9400               	sty 0,x
   721  48e1 b502               	lda 2,x
   722  48e3 b40a               	ldy 10,x
   723  48e5 950a               	sta 10,x
   724  48e7 9402               	sty 2,x
   725  48e9 60                 	rts
   726                          
   727                          ; RECTANGLE(x1, y1, x2, y2 [, color])
   728                          st_rect:
   729  48ea 20aa48             	jsr gfour
   730  48ed 20c048             	jsr gorder
   731  48f0 207946             	jsr hline			; top
   732  48f3 a20c00             	ldx #d3
   733  48f6 20d948             	jsr gf_swap
   734  48f9 207946             	jsr hline			; bottom
   735  48fc a20c00             	ldx #d3
   736  48ff 20d948             	jsr gf_swap
   737  4902 d416d414           	+PUSH32 d5
   738  4906 d412d410           	+PUSH32 d4
   739  490a d40ed40c           	+PUSH32 d3
   740  490e d40ad408           	+PUSH32 d2
   741  4912 a5088510a50a8512   	+MOV32 d2,d4
   742  491a 202547             	jsr dline			; left
   743  491d 68850868850a       	+POP32 d2
   744  4923 68850c68850e       	+POP32 d3
   745  4929 688510688512       	+POP32 d4
   746  492f 688514688516       	+POP32 d5
   747  4935 a5108508a512850a   	+MOV32 d4,d2
   748  493d 4c2547             	jmp dline			; right
   749                          
   750                          ; FILLRECTANGLE(x1, y1, x2, y2 [, color])
   751                          st_fillrect:
   752  4940 20aa48             	jsr gfour
   753                          fillrect_core:
   754  4943 20c048             	jsr gorder
   755  4946 a20c00             	ldx #d3				; only the rows on the screen
   756  4949 a0e601             	ldy #D_GH
   757  494c 205746             	jsr gf_clip
   758                          @l:
   759  494f a514c50ca516e50e...	+gf_slt d5,d3
   760  495c 300b               	bmi @r
   761  495e 207946             	jsr hline
   762  4961 e60cd002e60e       	+INC32 d3
   763  4967 80e6               	bra @l
   764                          @r:
   765  4969 60                 	rts
   766                          
   767                          ; CIRCLE(x1, y1, x2, y2 [, color]): the circle (or ellipse) that fits in the rectangle
   768                          st_circle:
   769  496a 6418               	stz d6
   770  496c 641a               	stz d6+2
   771  496e 8007               	bra ellipse
   772                          ; FILLCIRCLE(x1, y1, x2, y2 [, color])
   773                          st_fillcircle:
   774  4970 a90100             	lda #1
   775  4973 8518               	sta d6
   776  4975 641a               	stz d6+2
   777                          
   778                          ; Alois Zingl's ellipse in a rectangle. D6 = 1 to fill. The rectangle can be at most 512
   779                          ; pixels wide and high (to keep the arithmetic in 32 bits)
   780                          ellipse:
   781  4977 d41ad418           	+PUSH32 d6
   782  497b 20aa48             	jsr gfour
   783  497e 68851868851a       	+POP32 d6
   784                          ellipse_core:
   785  4984 20c048             	jsr gorder
   786  4987 a518               	lda d6
   787  4989 85d8               	sta gf_efill
   788  498b 38                 	sec
   789  498c a510               	lda d4
   790  498e e508               	sbc d2
   791  4990 85c0               	sta gf_ea			; a
   792  4992 a512               	lda d4+2
   793  4994 e50a               	sbc d2+2
   794  4996 d01f               	bne @big
   795  4998 a5c0               	lda gf_ea
   796  499a c90102             	cmp #513
   797  499d b018               	bcs @big
   798  499f 38                 	sec
   799  49a0 a514               	lda d5
   800  49a2 e50c               	sbc d3
   801  49a4 85c4               	sta gf_eb			; b
   802  49a6 a516               	lda d5+2
   803  49a8 e50e               	sbc d3+2
   804  49aa d00b               	bne @big
   805  49ac 64c2               	stz gf_ea+2
   806  49ae 64c6               	stz gf_eb+2
   807  49b0 a5c4               	lda gf_eb
   808  49b2 c90102             	cmp #513
   809  49b5 9003               	bcc @ok
   810                          @big:
   811  49b7 4c0171             	jmp bigellipse			; more than 512 across: row by row instead
   812                          @ok:
   813  49ba 290100             	and #1
   814  49bd 8518               	sta d6				; b1 = b & 1
   815  49bf 641a               	stz d6+2
   816                          	; dx = 4*(1-a)*b*b
   817  49c1 a5c4               	lda gf_eb
   818  49c3 8560               	sta rt_x
   819  49c5 8564               	sta rt_y
   820  49c7 200800             	jsr rt_mulu16			; b*b
   821  49ca a56885c8a56a85ca   	+MOV32 rt_r,gf_eb1
   822  49d2 a5688560a56a8562   	+MOV32 rt_r,rt_x
   823  49da a5c0               	lda gf_ea
   824  49dc 38                 	sec
   825  49dd e90100             	sbc #1
   826  49e0 8564               	sta rt_y
   827  49e2 a90000             	lda #0
   828  49e5 e90000             	sbc #0
   829  49e8 8566               	sta rt_y+2			; a-1
   830  49ea 20f600             	jsr rt_mulu32			; (the low 32 bits)
   831  49ed a56885cca56a85ce   	+MOV32 rt_r,gf_edx
   832  49f5 06cc26ce           	+LSL32 gf_edx
   833  49f9 06cc26ce           	+LSL32 gf_edx
   834  49fd 38a90000e5cc85cc...	+NEG32 gf_edx
   835                          	; dy = 4*(b1+1)*a*a
   836  4a0c a5c0               	lda gf_ea
   837  4a0e 8560               	sta rt_x
   838  4a10 8564               	sta rt_y
   839  4a12 200800             	jsr rt_mulu16			; a*a
   840  4a15 a56885dca56a85de   	+MOV32 rt_r,gf_eaa
   841  4a1d a56885d0a56a85d2   	+MOV32 rt_r,gf_edy
   842  4a25 06d026d2           	+LSL32 gf_edy
   843  4a29 06d026d2           	+LSL32 gf_edy
   844  4a2d a518               	lda d6
   845  4a2f f004               	beq @d1
   846  4a31 06d026d2           	+LSL32 gf_edy
   847                          @d1:
   848                          	; err = dx + dy + b1*a*a
   849  4a35 a5cc85d4a5ce85d6   	+MOV32 gf_edx,gf_eerr
   850  4a3d 18a5d465d085d4a5...	+ADD32 gf_edy,gf_eerr
   851  4a4a a518               	lda d6
   852  4a4c f00d               	beq @e1
   853  4a4e 18a5d465dc85d4a5...	+ADD32 gf_eaa,gf_eerr
   854                          @e1:
   855                          	; y0 += (b+1)/2, y1 = y0 - b1
   856  4a5b a5c4               	lda gf_eb
   857  4a5d 1a                 	inc
   858  4a5e 4a                 	lsr
   859  4a5f 18                 	clc
   860  4a60 650c               	adc d3
   861  4a62 850c               	sta d3
   862  4a64 a50e               	lda d3+2
   863  4a66 690000             	adc #0
   864  4a69 850e               	sta d3+2
   865  4a6b 38                 	sec
   866  4a6c a50c               	lda d3
   867  4a6e e518               	sbc d6
   868  4a70 8514               	sta d5
   869  4a72 a50e               	lda d3+2
   870  4a74 e90000             	sbc #0
   871  4a77 8516               	sta d5+2
   872                          	; a = 8*a*a, b1 = 8*b*b
   873  4a79 a5dc85c0a5de85c2   	+MOV32 gf_eaa,gf_ea
   874  4a81 a20300             	ldx #3
   875                          @sh:
   876  4a84 06c026c2           	+LSL32 gf_ea
   877  4a88 06c826ca           	+LSL32 gf_eb1
   878  4a8c ca                 	dex
   879  4a8d d0f5               	bne @sh
   880  4a8f a20e00             	ldx #14
   881                          @c:
   882  4a92 b508               	lda d2,x
   883  4a94 95b0               	sta gf_ex0,x
   884  4a96 ca                 	dex
   885  4a97 ca                 	dex
   886  4a98 10f8               	bpl @c
   887                          @loop:
   888  4a9a 209a4b             	jsr gf_eld			; d2 = x0, d3 = y0, d4 = x1
   889  4a9d 20a64b             	jsr gf_row
   890  4aa0 a5bc850ca5be850e   	+MOV32 gf_ey1,d3
   891  4aa8 20a64b             	jsr gf_row
   892  4aab a5d4               	lda gf_eerr
   893  4aad 0a                 	asl
   894  4aae 8500               	sta d0
   895  4ab0 a5d6               	lda gf_eerr+2
   896  4ab2 2a                 	rol
   897  4ab3 8502               	sta d0+2			; e2
   898  4ab5 a5d0c500a5d2e502...	+gf_slt gf_edy,d0
   899  4ac2 3028               	bmi @nx
   900  4ac4 e6b4d002e6b6       	+INC32 gf_ey0			; y step
   901  4aca a5bcd002c6bec6bc   	+DEC32 gf_ey1
   902  4ad2 18a5d065c085d0a5...	+ADD32 gf_ea,gf_edy
   903  4adf 18a5d465d085d4a5...	+ADD32 gf_edy,gf_eerr
   904                          @nx:
   905  4aec a500c5cca502e5ce...	+gf_slt d0,gf_edx
   906  4af9 1019               	bpl @xs
   907  4afb a5d4               	lda gf_eerr
   908  4afd 0a                 	asl
   909  4afe 8504               	sta d1
   910  4b00 a5d6               	lda gf_eerr+2
   911  4b02 2a                 	rol
   912  4b03 8506               	sta d1+2
   913  4b05 a5d0c504a5d2e506...	+gf_slt gf_edy,d1
   914  4b12 1028               	bpl @ny
   915                          @xs:
   916  4b14 e6b0d002e6b2       	+INC32 gf_ex0			; x step
   917  4b1a a5b8d002c6bac6b8   	+DEC32 gf_ex1
   918  4b22 18a5cc65c885cca5...	+ADD32 gf_eb1,gf_edx
   919  4b2f 18a5d465cc85d4a5...	+ADD32 gf_edx,gf_eerr
   920                          @ny:
   921  4b3c a5b8c5b0a5bae5b2...	+gf_slt gf_ex1,gf_ex0
   922  4b49 3003               	bmi @tip
   923  4b4b 4c9a4a             	jmp @loop
   924                          	; flat ellipses: finish the tips
   925                          @tip:
   926  4b4e 38                 	sec
   927  4b4f a5b4               	lda gf_ey0
   928  4b51 e5bc               	sbc gf_ey1
   929  4b53 8500               	sta d0
   930  4b55 a5b6               	lda gf_ey0+2
   931  4b57 e5be               	sbc gf_ey1+2
   932  4b59 8502               	sta d0+2
   933  4b5b a500c5c4a502e5c6...	+gf_slt d0,gf_eb
   934  4b68 102f               	bpl @done
   935  4b6a 209a4b             	jsr gf_eld
   936  4b6d a508d002c60ac608   	+DEC32 d2
   937  4b75 e610d002e612       	+INC32 d4
   938  4b7b 20a64b             	jsr gf_row
   939  4b7e e6b4d002e6b6       	+INC32 gf_ey0
   940  4b84 a5bc850ca5be850e   	+MOV32 gf_ey1,d3
   941  4b8c 20a64b             	jsr gf_row
   942  4b8f a5bcd002c6bec6bc   	+DEC32 gf_ey1
   943  4b97 80b5               	bra @tip
   944                          @done:
   945  4b99 60                 	rts
   946                          
   947                          ; d2-d5 = the ellipse's x0, y0, x1, y1
   948                          gf_eld:
   949  4b9a a20e00             	ldx #14
   950                          @l:
   951  4b9d b5b0               	lda gf_ex0,x
   952  4b9f 9508               	sta d2,x
   953  4ba1 ca                 	dex
   954  4ba2 ca                 	dex
   955  4ba3 10f8               	bpl @l
   956  4ba5 60                 	rts
   957                          
   958                          ; row D3: the points D2 and D4, or everything between them
   959                          gf_row:
   960  4ba6 a5d8               	lda gf_efill
   961  4ba8 f003               	beq @p
   962  4baa 4c7946             	jmp hline
   963                          @p:
   964  4bad 20e445             	jsr pset
   965  4bb0 a20800             	ldx #d2
   966  4bb3 20d948             	jsr gf_swap
   967  4bb6 20e445             	jsr pset
   968  4bb9 a20800             	ldx #d2
   969  4bbc 4cd948             	jmp gf_swap
   970                          
   971                          ; ---------------------------------------------------------------- FP unit helpers
   972                          
   973                          ; FARG = A (a positive integer)
   974                          gf_argn:
   975  4bbf 8504               	sta d1
   976  4bc1 6406               	stz d1+2
   977  4bc3 20ce4b             	jsr gf_wri
   978  4bc6 a96000             	lda #XA
   979  4bc9 a24700             	ldx #FP_ILOAD-IO
   980  4bcc 8021               	bra gf_fa
   981                          ; FPINT = D1, sign extended
   982                          gf_wri:
   983  4bce a504               	lda d1
   984  4bd0 8fd8fc1b           	sta FPINT
   985  4bd4 a506               	lda d1+2
   986  4bd6 8fdafc1b           	sta FPINT+2
   987  4bda c90080             	cmp #$8000
   988  4bdd a90000             	lda #0
   989  4be0 9001               	bcc @p
   990  4be2 3a                 	dec
   991                          @p:
   992  4be3 8fdcfc1b           	sta FPINT+4
   993  4be7 8fdefc1b           	sta FPINT+6
   994  4beb 60                 	rts
   995                          
   996                          ; FP command: X = the soft switch (FP_xxx - IO), the command X (gf_fx) or A (gf_fa)
   997                          gf_fx:
   998  4bec a92000             	lda #X
   999                          gf_fa:
  1000  4bef e220               	+A8
  1001  4bf1 9f00fc1b           	sta IO,x
  1002  4bf5 c220               	+A16
  1003  4bf7 60                 	rts
  1004                          
  1005                          ; FARG (A = xx) = the float at D_xx(A6)
  1006                          gf_argD:
  1007  4bf8 202c4c             	jsr gf_ptr
  1008  4bfb a91000             	lda #FPARG-FPACC
  1009  4bfe 8006               	bra gf_get
  1010                          ; FACC = the float at D_xx(A6) (A = xx)
  1011                          gf_accD:
  1012  4c00 202c4c             	jsr gf_ptr
  1013  4c03 a90000             	lda #0
  1014                          ; FACC (A = 0) or FARG (A = 16) = the float at (gf_p)
  1015                          gf_get:
  1016  4c06 8580               	sta gf_k
  1017  4c08 a00800             	ldy #8
  1018                          @l:
  1019  4c0b 98                 	tya
  1020  4c0c 0580               	ora gf_k
  1021  4c0e aa                 	tax
  1022  4c0f b798               	lda [gf_p],y
  1023  4c11 9fe0fc1b           	sta FPACC,x
  1024  4c15 88                 	dey
  1025  4c16 88                 	dey
  1026  4c17 10f2               	bpl @l
  1027  4c19 60                 	rts
  1028                          
  1029                          ; the float at D_xx(A6) (A = xx) = FACC
  1030                          gf_stD:
  1031  4c1a 202c4c             	jsr gf_ptr
  1032  4c1d a00800             	ldy #8
  1033                          @l:
  1034  4c20 bb                 	tyx
  1035  4c21 bfe0fc1b           	lda FPACC,x
  1036  4c25 9798               	sta [gf_p],y
  1037  4c27 88                 	dey
  1038  4c28 88                 	dey
  1039  4c29 10f5               	bpl @l
  1040  4c2b 60                 	rts
  1041                          
  1042                          ; gf_p = the address of D_xx(A6) (A = xx)
  1043                          gf_ptr:
  1044  4c2c 18                 	clc
  1045  4c2d 6538               	adc a6
  1046  4c2f 8598               	sta gf_p
  1047  4c31 a53a               	lda a6+2
  1048  4c33 690000             	adc #0
  1049  4c36 859a               	sta gf_p+2
  1050  4c38 60                 	rts
  1051                          
  1052                          ; FARG = FACC
  1053                          gf_a2r:
  1054  4c39 a20800             	ldx #8
  1055                          @l:
  1056  4c3c bfe0fc1b           	lda FPACC,x
  1057  4c40 9ff0fc1b           	sta FPARG,x
  1058  4c44 ca                 	dex
  1059  4c45 ca                 	dex
  1060  4c46 10f4               	bpl @l
  1061  4c48 60                 	rts
  1062                          
  1063                          ; Z clear if FACC is negative
  1064                          gf_neg:
  1065  4c49 a25300             	ldx #FP_CLASS-IO
  1066  4c4c 20ec4b             	jsr gf_fx
  1067  4c4f afbffc1b           	lda FPCOND
  1068  4c53 290200             	and #2
  1069  4c56 60                 	rts
  1070                          
  1071                          ; ---------------------------------------------------------------- gradients
  1072                          
  1073                          ; DITHER(0 or 1): gradients dithered (1, the start) or in plain bands (0)
  1074                          st_dither:
  1075  4c57 204044             	jsr gf_arg1
  1076  4c5a a502               	lda d0+2
  1077  4c5c d012               	bne @fc
  1078  4c5e a500               	lda d0
  1079  4c60 c90200             	cmp #2
  1080  4c63 b00b               	bcs @fc
  1081  4c65 3a                 	dec				; 0: $ff, no dither
  1082  4c66 a08207e2209738c2...	+STDB D_NODITHER
  1083  4c6f 60                 	rts
  1084                          @fc:
  1085  4c70 4c0383             	jmp fcerr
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
  1096  4c73 6418               	stz d6
  1097  4c75 641a               	stz d6+2
  1098  4c77 8007               	bra grad
  1099                          st_gradcircle:
  1100  4c79 a90100             	lda #1
  1101  4c7c 8518               	sta d6
  1102  4c7e 641a               	stz d6+2
  1103                          grad:
  1104  4c80 a518               	lda d6
  1105  4c82 48                 	pha
  1106  4c83 a92800             	lda #'('
  1107  4c86 20fc43             	jsr gf_skip
  1108  4c89 48                 	pha				; parentheses?
  1109  4c8a a90000             	lda #0
  1110  4c8d 48                 	pha				; the argument
  1111                          @al:
  1112  4c8e 201644             	jsr gf_int32
  1113  4c91 a301               	lda 1,s
  1114  4c93 c90400             	cmp #4
  1115  4c96 900d               	bcc @st				; a coordinate
  1116  4c98 a506               	lda d1+2			; a color: 12 bits, $RGB
  1117  4c9a d076               	bne @fc
  1118  4c9c a504               	lda d1
  1119  4c9e c90010             	cmp #$1000
  1120  4ca1 b06f               	bcs @fc
  1121  4ca3 a301               	lda 1,s
  1122                          @st:
  1123  4ca5 0a                 	asl
  1124  4ca6 0a                 	asl
  1125  4ca7 69c001             	adc #D_GARG
  1126  4caa a8                 	tay
  1127  4cab 202e44             	jsr gf_std1
  1128  4cae a92c00850020fb0f   	+EXPECT ','
  1129  4cb6 68                 	pla
  1130  4cb7 1a                 	inc
  1131  4cb8 48                 	pha
  1132  4cb9 c90600             	cmp #6
  1133  4cbc 90d0               	bcc @al
  1134  4cbe 68                 	pla
  1135                          	; the angle: 0-360
  1136  4cbf 20c781             	jsr evalnum
  1137  4cc2 18a5386980008520...	+LEAD D_VA,a0
  1138  4cd1 200b77             	jsr toflt
  1139  4cd4 a98400             	lda #D_VA+4
  1140  4cd7 20004c             	jsr gf_accD
  1141  4cda 20494c             	jsr gf_neg
  1142  4cdd d033               	bne @fc				; negative
  1143  4cdf a96801             	lda #360
  1144  4ce2 20bf4b             	jsr gf_argn
  1145  4ce5 a24f00             	ldx #FP_CMP-IO
  1146  4ce8 20ec4b             	jsr gf_fx
  1147  4ceb afbffc1b           	lda FPCOND
  1148  4cef 290400             	and #4
  1149  4cf2 d01e               	bne @fc				; over 360
  1150  4cf4 68                 	pla
  1151  4cf5 f008               	beq @np
  1152  4cf7 a92900850020fb0f   	+EXPECT ')'
  1153                          @np:
  1154  4cff 20ac44             	jsr gsetup			; (not a graphics mode: Illegal function call)
  1155  4d02 68                 	pla
  1156  4d03 8518               	sta d6
  1157  4d05 641a               	stz d6+2
  1158  4d07 a0ea01b73829ff00   	+LDDB D_GDEEP
  1159  4d0f d004               	bne @go
  1160  4d11 60                 	rts				; modes 0-2: nothing to do
  1161                          @fc:
  1162  4d12 4c0383             	jmp fcerr
  1163                          @go:
  1164                          	; the direction: the start color at bearing a (0 = up, clockwise) means values grow
  1165                          	; toward the opposite side, along (-sin a, cos a) on the screen (y goes down). In
  1166                          	; fixed point, 4096 = 1
  1167  4d15 a98400             	lda #D_VA+4
  1168  4d18 20004c             	jsr gf_accD
  1169  4d1b a97000             	lda #XA+16			; FARG = pi
  1170  4d1e a24000             	ldx #FP_INIT-IO
  1171  4d21 20ef4b             	jsr gf_fa
  1172  4d24 a24200             	ldx #FP_MUL-IO
  1173  4d27 20ec4b             	jsr gf_fx
  1174  4d2a a9b400             	lda #180
  1175  4d2d 20bf4b             	jsr gf_argn
  1176  4d30 a24300             	ldx #FP_DIV-IO
  1177  4d33 20ec4b             	jsr gf_fx			; radians
  1178  4d36 a9a400             	lda #D_VC+4
  1179  4d39 201a4c             	jsr gf_stD
  1180  4d3c a24a00             	ldx #FP_SIN-IO
  1181  4d3f 20ec4b             	jsr gf_fx
  1182  4d42 20fe4e             	jsr @fix
  1183  4d45 a90000             	lda #0
  1184  4d48 38                 	sec
  1185  4d49 e504               	sbc d1
  1186  4d4b a06807             	ldy #D_GDX
  1187  4d4e 9738               	sta [a6],y
  1188  4d50 a9a400             	lda #D_VC+4
  1189  4d53 20004c             	jsr gf_accD
  1190  4d56 a24b00             	ldx #FP_COS-IO
  1191  4d59 20ec4b             	jsr gf_fx
  1192  4d5c 20fe4e             	jsr @fix
  1193  4d5f a504               	lda d1
  1194  4d61 a06a07             	ldy #D_GDY
  1195  4d64 9738               	sta [a6],y
  1196                          	; the colors: $RGB, each channel 0-15 made 0-255 (so the blend can be dithered)
  1197  4d66 a0d001             	ldy #D_GARG+16
  1198  4d69 b738               	lda [a6],y
  1199  4d6b 8592               	sta gf_c0			; start
  1200  4d6d a0d401             	ldy #D_GARG+20
  1201  4d70 b738               	lda [a6],y
  1202  4d72 8594               	sta gf_c1			; end
  1203  4d74 a20000             	ldx #0				; red, then green, then blue
  1204                          @cl:
  1205  4d77 a592               	lda gf_c0
  1206  4d79 20264f             	jsr @n17
  1207  4d7c 8580               	sta gf_k
  1208  4d7e 8a                 	txa
  1209  4d7f 18                 	clc
  1210  4d80 697807             	adc #D_GC1
  1211  4d83 a8                 	tay
  1212  4d84 a580               	lda gf_k
  1213  4d86 e220               	+A8
  1214  4d88 9738               	sta [a6],y
  1215  4d8a c220               	+A16
  1216  4d8c a594               	lda gf_c1
  1217  4d8e 20264f             	jsr @n17
  1218  4d91 38                 	sec
  1219  4d92 e580               	sbc gf_k
  1220  4d94 48                 	pha
  1221  4d95 8a                 	txa
  1222  4d96 0a                 	asl
  1223  4d97 697c07             	adc #D_GDR
  1224  4d9a a8                 	tay
  1225  4d9b 68                 	pla
  1226  4d9c 9738               	sta [a6],y
  1227  4d9e a00400             	ldy #4
  1228                          @c4:
  1229  4da1 0692               	asl gf_c0
  1230  4da3 0694               	asl gf_c1
  1231  4da5 88                 	dey
  1232  4da6 d0f9               	bne @c4
  1233  4da8 e8                 	inx
  1234  4da9 e00300             	cpx #3
  1235  4dac d0c9               	bne @cl
  1236                          	; the corners, in order
  1237  4dae 208448             	jsr gf_ldargs
  1238  4db1 20c048             	jsr gorder
  1239                          	; x and y parts of the value at the corners, 64 bits each: x0*dx x1*dx y0*dy y1*dy
  1240  4db4 a20800             	ldx #d2
  1241  4db7 a06807             	ldy #D_GDX
  1242  4dba 20734f             	jsr gf_m64
  1243  4dbd a2b000             	ldx #gf_p0
  1244  4dc0 20de4f             	jsr gf_stq
  1245  4dc3 a21000             	ldx #d4
  1246  4dc6 a06807             	ldy #D_GDX
  1247  4dc9 20734f             	jsr gf_m64
  1248  4dcc a2b800             	ldx #gf_p1
  1249  4dcf 20de4f             	jsr gf_stq
  1250  4dd2 a20c00             	ldx #d3
  1251  4dd5 a06a07             	ldy #D_GDY
  1252  4dd8 20734f             	jsr gf_m64
  1253  4ddb a2c000             	ldx #gf_p2
  1254  4dde 20de4f             	jsr gf_stq
  1255  4de1 a21400             	ldx #d5
  1256  4de4 a06a07             	ldy #D_GDY
  1257  4de7 20734f             	jsr gf_m64
  1258  4dea a2c800             	ldx #gf_p3
  1259  4ded 20de4f             	jsr gf_stq
  1260  4df0 a518               	lda d6
  1261  4df2 d016               	bne @ell
  1262                          	; a rectangle: the smallest and largest of the corners' sums
  1263  4df4 6496               	stz gf_mf
  1264  4df6 20334f             	jsr @mm
  1265  4df9 a2d000             	ldx #gf_mn
  1266  4dfc 20de4f             	jsr gf_stq			; the min
  1267  4dff a90080             	lda #$8000
  1268  4e02 8596               	sta gf_mf
  1269  4e04 20334f             	jsr @mm				; the max
  1270  4e07 829400             	brl @range
  1271                          @ell:
  1272                          	; an ellipse: the middle +- sqrt(A^2 + B^2), A and B half the x and y spans
  1273  4e0a a2b800             	ldx #gf_p1
  1274  4e0d 20cd4f             	jsr gf_ldq
  1275  4e10 a2b000             	ldx #gf_p0
  1276  4e13 200950             	jsr gf_subq
  1277  4e16 203a50             	jsr gf_asrq			; A
  1278  4e19 20574f             	jsr @sq
  1279  4e1c a9a400             	lda #D_VC+4
  1280  4e1f 201a4c             	jsr gf_stD
  1281  4e22 a2c800             	ldx #gf_p3
  1282  4e25 20cd4f             	jsr gf_ldq
  1283  4e28 a2c000             	ldx #gf_p2
  1284  4e2b 200950             	jsr gf_subq
  1285  4e2e 203a50             	jsr gf_asrq			; B
  1286  4e31 20574f             	jsr @sq
  1287  4e34 a9a400             	lda #D_VC+4
  1288  4e37 20f84b             	jsr gf_argD
  1289  4e3a a24400             	ldx #FP_ADD-IO
  1290  4e3d 20ec4b             	jsr gf_fx
  1291  4e40 a92100             	lda #X+1			; sqrt
  1292  4e43 a25200             	ldx #FP_FUNC-IO
  1293  4e46 20ef4b             	jsr gf_fa
  1294  4e49 a92700             	lda #X+7			; rounded
  1295  4e4c a25200             	ldx #FP_FUNC-IO
  1296  4e4f 20ef4b             	jsr gf_fa
  1297  4e52 a25400             	ldx #FP_ISAVEC-IO
  1298  4e55 20ec4b             	jsr gf_fx
  1299  4e58 a20600             	ldx #6
  1300                          @fq:
  1301  4e5b bfd8fc1b           	lda FPINT,x
  1302  4e5f 95a8               	sta gf_t,x			; e
  1303  4e61 ca                 	dex
  1304  4e62 ca                 	dex
  1305  4e63 10f6               	bpl @fq
  1306  4e65 a2b000             	ldx #gf_p0			; the middle: the sum of all four, halved
  1307  4e68 20cd4f             	jsr gf_ldq
  1308  4e6b a2b800             	ldx #gf_p1
  1309  4e6e 20ef4f             	jsr gf_addq
  1310  4e71 a2c000             	ldx #gf_p2
  1311  4e74 20ef4f             	jsr gf_addq
  1312  4e77 a2c800             	ldx #gf_p3
  1313  4e7a 20ef4f             	jsr gf_addq
  1314  4e7d 203a50             	jsr gf_asrq
  1315  4e80 a2d800             	ldx #gf_mx
  1316  4e83 20de4f             	jsr gf_stq
  1317  4e86 a2a800             	ldx #gf_t
  1318  4e89 200950             	jsr gf_subq			; middle - e
  1319  4e8c a2d000             	ldx #gf_mn
  1320  4e8f 20de4f             	jsr gf_stq
  1321  4e92 a2d800             	ldx #gf_mx
  1322  4e95 20cd4f             	jsr gf_ldq
  1323  4e98 a2a800             	ldx #gf_t
  1324  4e9b 20ef4f             	jsr gf_addq			; middle + e
  1325                          @range:
  1326                          	; Q = the max: the range is max - min
  1327  4e9e a2d000             	ldx #gf_mn
  1328  4ea1 200950             	jsr gf_subq
  1329  4ea4 a08c07             	ldy #D_GRANGE
  1330  4ea7 a2a000             	ldx #gf_q
  1331  4eaa 204850             	jsr gf_xput
  1332  4ead a08407             	ldy #D_GMIN
  1333  4eb0 a2d000             	ldx #gf_mn
  1334  4eb3 204850             	jsr gf_xput
  1335  4eb6 6480               	stz gf_k			; the shift that brings it under 65536
  1336                          @sh:
  1337  4eb8 a5a2               	lda gf_q+2
  1338  4eba 05a4               	ora gf_q+4
  1339  4ebc 05a6               	ora gf_q+6
  1340  4ebe f00c               	beq @sd
  1341  4ec0 46a6               	lsr gf_q+6
  1342  4ec2 66a4               	ror gf_q+4
  1343  4ec4 66a2               	ror gf_q+2
  1344  4ec6 66a0               	ror gf_q
  1345  4ec8 e680               	inc gf_k
  1346  4eca 80ec               	bra @sh
  1347                          @sd:
  1348  4ecc a580               	lda gf_k
  1349  4ece a07407             	ldy #D_GSHIFT
  1350  4ed1 9738               	sta [a6],y
  1351  4ed3 a5a0               	lda gf_q
  1352  4ed5 a07607             	ldy #D_GRNG16
  1353  4ed8 9738               	sta [a6],y
  1354  4eda a9ff00             	lda #$ff
  1355  4edd a06607e2209738c2...	+STDB D_GRAD
  1356  4ee6 a518               	lda d6
  1357  4ee8 d005               	bne @c
  1358  4eea 204349             	jsr fillrect_core
  1359  4eed 8003               	bra @done
  1360                          @c:
  1361  4eef 208449             	jsr ellipse_core		; (D6 = 1: filled)
  1362                          @done:
  1363  4ef2 a06607e220a90097...	+CLRDB D_GRAD
  1364  4efd 60                 	rts
  1365                          ; FACC * 4096, rounded -> D1
  1366                          @fix:
  1367  4efe a90010             	lda #4096
  1368  4f01 20bf4b             	jsr gf_argn
  1369  4f04 a24200             	ldx #FP_MUL-IO
  1370  4f07 20ec4b             	jsr gf_fx
  1371  4f0a a92700             	lda #X+7
  1372  4f0d a25200             	ldx #FP_FUNC-IO
  1373  4f10 20ef4b             	jsr gf_fa
  1374  4f13 a25400             	ldx #FP_ISAVEC-IO
  1375  4f16 20ec4b             	jsr gf_fx
  1376  4f19 afd8fc1b           	lda FPINT
  1377  4f1d 8504               	sta d1
  1378  4f1f afdafc1b           	lda FPINT+2
  1379  4f23 8506               	sta d1+2
  1380  4f25 60                 	rts
  1381                          ; the channel in bits 8-11 of A, 0-15, made 0-255
  1382                          @n17:
  1383  4f26 eb                 	xba
  1384  4f27 290f00             	and #15
  1385  4f2a 8584               	sta gf_sg
  1386  4f2c 0a                 	asl
  1387  4f2d 0a                 	asl
  1388  4f2e 0a                 	asl
  1389  4f2f 0a                 	asl
  1390  4f30 0584               	ora gf_sg
  1391  4f32 60                 	rts
  1392                          ; Q = the min (gf_mf = 0) or max ($8000) of x0*dx and x1*dx, plus that of y0*dy and y1*dy
  1393                          @mm:
  1394  4f33 a2b000             	ldx #gf_p0
  1395  4f36 20cd4f             	jsr gf_ldq
  1396  4f39 a2b800             	ldx #gf_p1
  1397  4f3c 20c54f             	jsr gf_mmq
  1398  4f3f a2a800             	ldx #gf_t
  1399  4f42 20de4f             	jsr gf_stq
  1400  4f45 a2c000             	ldx #gf_p2
  1401  4f48 20cd4f             	jsr gf_ldq
  1402  4f4b a2c800             	ldx #gf_p3
  1403  4f4e 20c54f             	jsr gf_mmq
  1404  4f51 a2a800             	ldx #gf_t
  1405  4f54 4cef4f             	jmp gf_addq
  1406                          ; Q (a 64 bit integer) squared, as a float in FACC
  1407                          @sq:
  1408  4f57 a20600             	ldx #6
  1409                          @sl:
  1410  4f5a b5a0               	lda gf_q,x
  1411  4f5c 9fd8fc1b           	sta FPINT,x
  1412  4f60 ca                 	dex
  1413  4f61 ca                 	dex
  1414  4f62 10f6               	bpl @sl
  1415  4f64 a24700             	ldx #FP_ILOAD-IO
  1416  4f67 20ec4b             	jsr gf_fx
  1417  4f6a 20394c             	jsr gf_a2r
  1418  4f6d a24200             	ldx #FP_MUL-IO
  1419  4f70 4cec4b             	jmp gf_fx
  1420                          
  1421                          ; Q (gf_q, 64 bits) = the long at X (32 bits, signed) * the word at D_yy(A6) (Y = yy,
  1422                          ; signed)
  1423                          gf_m64:
  1424  4f73 6484               	stz gf_sg
  1425  4f75 b500               	lda 0,x
  1426  4f77 8560               	sta rt_x
  1427  4f79 b502               	lda 2,x
  1428  4f7b 8562               	sta rt_x+2
  1429  4f7d 1011               	bpl @a
  1430  4f7f 38a90000e5608560...	+NEG32 rt_x
  1431  4f8e e684               	inc gf_sg
  1432                          @a:
  1433  4f90 6466               	stz rt_y+2
  1434  4f92 b738               	lda [a6],y
  1435  4f94 1006               	bpl @b
  1436  4f96 49ffff             	eor #$ffff
  1437  4f99 1a                 	inc
  1438  4f9a e684               	inc gf_sg
  1439                          @b:
  1440  4f9c 8564               	sta rt_y
  1441  4f9e 20f600             	jsr rt_mulu32
  1442  4fa1 a20600             	ldx #6
  1443                          @c:
  1444  4fa4 b568               	lda rt_r,x
  1445  4fa6 95a0               	sta gf_q,x
  1446  4fa8 ca                 	dex
  1447  4fa9 ca                 	dex
  1448  4faa 10f8               	bpl @c
  1449  4fac a584               	lda gf_sg
  1450  4fae 4a                 	lsr
  1451  4faf 9013               	bcc @r
  1452  4fb1 a20000             	ldx #0				; Q = -Q
  1453  4fb4 38                 	sec
  1454                          @n:
  1455  4fb5 a90000             	lda #0
  1456  4fb8 f5a0               	sbc gf_q,x
  1457  4fba 95a0               	sta gf_q,x
  1458  4fbc e8                 	inx
  1459  4fbd e8                 	inx
  1460  4fbe 8a                 	txa
  1461  4fbf 290800             	and #8
  1462  4fc2 f0f1               	beq @n
  1463                          @r:
  1464  4fc4 60                 	rts
  1465                          
  1466                          ; Q = the smaller (gf_mf = 0) or the larger (gf_mf = $8000) of Q and the 64 bits at X
  1467                          ; (signed)
  1468                          gf_mmq:
  1469  4fc5 202350             	jsr gf_cmpq
  1470  4fc8 4596               	eor gf_mf
  1471  4fca 1001               	bpl gf_ldq
  1472  4fcc 60                 	rts
  1473                          ; Q = the 64 bits at X (direct page)
  1474                          gf_ldq:
  1475  4fcd b500               	lda 0,x
  1476  4fcf 85a0               	sta gf_q
  1477  4fd1 b502               	lda 2,x
  1478  4fd3 85a2               	sta gf_q+2
  1479  4fd5 b504               	lda 4,x
  1480  4fd7 85a4               	sta gf_q+4
  1481  4fd9 b506               	lda 6,x
  1482  4fdb 85a6               	sta gf_q+6
  1483  4fdd 60                 	rts
  1484                          ; the 64 bits at X = Q
  1485                          gf_stq:
  1486  4fde a5a0               	lda gf_q
  1487  4fe0 9500               	sta 0,x
  1488  4fe2 a5a2               	lda gf_q+2
  1489  4fe4 9502               	sta 2,x
  1490  4fe6 a5a4               	lda gf_q+4
  1491  4fe8 9504               	sta 4,x
  1492  4fea a5a6               	lda gf_q+6
  1493  4fec 9506               	sta 6,x
  1494  4fee 60                 	rts
  1495                          ; Q = Q + the 64 bits at X
  1496                          gf_addq:
  1497  4fef 18                 	clc
  1498  4ff0 a5a0               	lda gf_q
  1499  4ff2 7500               	adc 0,x
  1500  4ff4 85a0               	sta gf_q
  1501  4ff6 a5a2               	lda gf_q+2
  1502  4ff8 7502               	adc 2,x
  1503  4ffa 85a2               	sta gf_q+2
  1504  4ffc a5a4               	lda gf_q+4
  1505  4ffe 7504               	adc 4,x
  1506  5000 85a4               	sta gf_q+4
  1507  5002 a5a6               	lda gf_q+6
  1508  5004 7506               	adc 6,x
  1509  5006 85a6               	sta gf_q+6
  1510  5008 60                 	rts
  1511                          ; Q = Q - the 64 bits at X
  1512                          gf_subq:
  1513  5009 38                 	sec
  1514  500a a5a0               	lda gf_q
  1515  500c f500               	sbc 0,x
  1516  500e 85a0               	sta gf_q
  1517  5010 a5a2               	lda gf_q+2
  1518  5012 f502               	sbc 2,x
  1519  5014 85a2               	sta gf_q+2
  1520  5016 a5a4               	lda gf_q+4
  1521  5018 f504               	sbc 4,x
  1522  501a 85a4               	sta gf_q+4
  1523  501c a5a6               	lda gf_q+6
  1524  501e f506               	sbc 6,x
  1525  5020 85a6               	sta gf_q+6
  1526  5022 60                 	rts
  1527                          ; N set (and bit 15 of A) if Q < the 64 bits at X (signed)
  1528                          gf_cmpq:
  1529  5023 38                 	sec
  1530  5024 a5a0               	lda gf_q
  1531  5026 f500               	sbc 0,x
  1532  5028 a5a2               	lda gf_q+2
  1533  502a f502               	sbc 2,x
  1534  502c a5a4               	lda gf_q+4
  1535  502e f504               	sbc 4,x
  1536  5030 a5a6               	lda gf_q+6
  1537  5032 f506               	sbc 6,x
  1538  5034 5003               	bvc @v
  1539  5036 490080             	eor #$8000
  1540                          @v:
  1541  5039 60                 	rts
  1542                          ; Q = Q / 2 (signed)
  1543                          gf_asrq:
  1544  503a a5a6               	lda gf_q+6
  1545  503c c90080             	cmp #$8000
  1546  503f 66a6               	ror gf_q+6
  1547  5041 66a4               	ror gf_q+4
  1548  5043 66a2               	ror gf_q+2
  1549  5045 66a0               	ror gf_q
  1550  5047 60                 	rts
  1551                          ; the 64 bits at D_yy(A6) (Y = yy) = the 64 bits at X (direct page)
  1552                          gf_xput:
  1553  5048 a90400             	lda #4
  1554  504b 8584               	sta gf_sg
  1555                          @l:
  1556  504d b500               	lda 0,x
  1557  504f 9738               	sta [a6],y
  1558  5051 e8                 	inx
  1559  5052 e8                 	inx
  1560  5053 c8                 	iny
  1561  5054 c8                 	iny
  1562  5055 c684               	dec gf_sg
  1563  5057 d0f4               	bne @l
  1564  5059 60                 	rts
  1565                          ; the 64 bits at X (direct page) = the 64 bits at D_yy(A6) (Y = yy)
  1566                          gf_xget:
  1567  505a a90400             	lda #4
  1568  505d 8584               	sta gf_sg
  1569                          @l:
  1570  505f b738               	lda [a6],y
  1571  5061 9500               	sta 0,x
  1572  5063 e8                 	inx
  1573  5064 e8                 	inx
  1574  5065 c8                 	iny
  1575  5066 c8                 	iny
  1576  5067 c684               	dec gf_sg
  1577  5069 d0f4               	bne @l
  1578  506b 60                 	rts
  1579                          
  1580                          ; the gradient's color at (D2, D3) -> D0 (a 4096 color pixel, not swapped: see the top).
  1581                          ; keeps everything else
  1582                          gradpix:
  1583  506c a508               	lda d2
  1584  506e 8560               	sta rt_x
  1585  5070 a06807             	ldy #D_GDX
  1586  5073 b738               	lda [a6],y
  1587  5075 8564               	sta rt_y
  1588  5077 203100             	jsr rt_muls16
  1589  507a a56885a0a56a85a2   	+MOV32 rt_r,gf_q
  1590  5082 a50c               	lda d3
  1591  5084 8560               	sta rt_x
  1592  5086 a06a07             	ldy #D_GDY
  1593  5089 b738               	lda [a6],y
  1594  508b 8564               	sta rt_y
  1595  508d 203100             	jsr rt_muls16
  1596  5090 18a5a0656885a0a5...	+ADD32 rt_r,gf_q		; the value here (64 bits)
  1597  509d a5a2               	lda gf_q+2
  1598  509f c90080             	cmp #$8000
  1599  50a2 a90000             	lda #0
  1600  50a5 9001               	bcc @x
  1601  50a7 3a                 	dec
  1602                          @x:
  1603  50a8 85a4               	sta gf_q+4
  1604  50aa 85a6               	sta gf_q+6
  1605  50ac a20000             	ldx #0				; how far along from the start
  1606  50af a08407             	ldy #D_GMIN
  1607  50b2 38                 	sec
  1608                          @s:
  1609  50b3 b5a0               	lda gf_q,x
  1610  50b5 f738               	sbc [a6],y
  1611  50b7 95a0               	sta gf_q,x
  1612  50b9 c8                 	iny
  1613  50ba c8                 	iny
  1614  50bb e8                 	inx
  1615  50bc e8                 	inx
  1616  50bd 8a                 	txa
  1617  50be 290800             	and #8
  1618  50c1 f0f0               	beq @s
  1619  50c3 a5a6               	lda gf_q+6
  1620  50c5 1008               	bpl @p
  1621  50c7 64a0               	stz gf_q
  1622  50c9 64a2               	stz gf_q+2
  1623  50cb 64a4               	stz gf_q+4
  1624  50cd 64a6               	stz gf_q+6
  1625                          @p:
  1626  50cf a20000             	ldx #0				; no further than the end
  1627  50d2 a08c07             	ldy #D_GRANGE
  1628  50d5 38                 	sec
  1629                          @c:
  1630  50d6 b738               	lda [a6],y
  1631  50d8 f5a0               	sbc gf_q,x
  1632  50da c8                 	iny
  1633  50db c8                 	iny
  1634  50dc e8                 	inx
  1635  50dd e8                 	inx
  1636  50de 8a                 	txa
  1637  50df 290800             	and #8
  1638  50e2 f0f2               	beq @c
  1639  50e4 b009               	bcs @q
  1640  50e6 a08c07             	ldy #D_GRANGE
  1641  50e9 a2a000             	ldx #gf_q
  1642  50ec 205a50             	jsr gf_xget
  1643                          @q:
  1644  50ef 6486               	stz gf_f			; the fraction, 0-256
  1645  50f1 a07607             	ldy #D_GRNG16
  1646  50f4 b738               	lda [a6],y
  1647  50f6 f033               	beq @f
  1648  50f8 8564               	sta rt_y
  1649  50fa a07407             	ldy #D_GSHIFT			; shift right: then it's under 65536
  1650  50fd b738               	lda [a6],y
  1651  50ff aa                 	tax
  1652                          @sl:
  1653  5100 ca                 	dex
  1654  5101 300a               	bmi @sd
  1655  5103 46a6               	lsr gf_q+6
  1656  5105 66a4               	ror gf_q+4
  1657  5107 66a2               	ror gf_q+2
  1658  5109 66a0               	ror gf_q
  1659  510b 80f3               	bra @sl
  1660                          @sd:
  1661  510d a5a0               	lda gf_q			; (that, 16 bits) << 8 / the range
  1662  510f eb                 	xba
  1663  5110 aa                 	tax
  1664  5111 2900ff             	and #$ff00
  1665  5114 8560               	sta rt_x
  1666  5116 8a                 	txa
  1667  5117 29ff00             	and #$00ff
  1668  511a 8562               	sta rt_x+2
  1669  511c 206300             	jsr rt_divu16
  1670  511f a568               	lda rt_r
  1671  5121 c90101             	cmp #257
  1672  5124 9003               	bcc @fs
  1673  5126 a90001             	lda #256
  1674                          @fs:
  1675  5129 8586               	sta gf_f
  1676                          @f:
  1677                          	; the dither for this pixel
  1678  512b a50c               	lda d3
  1679  512d 290300             	and #3
  1680  5130 0a                 	asl
  1681  5131 0a                 	asl
  1682  5132 8580               	sta gf_k
  1683  5134 a508               	lda d2
  1684  5136 290300             	and #3
  1685  5139 0580               	ora gf_k
  1686  513b aa                 	tax
  1687  513c a90800             	lda #8				; no dither: round to the nearest level
  1688  513f 8588               	sta gf_dt
  1689  5141 a08207b73829ff00   	+LDDB D_NODITHER
  1690  5149 d008               	bne @nd
  1691  514b bda251             	lda gf_bayer,x
  1692  514e 29ff00             	and #$00ff
  1693  5151 8588               	sta gf_dt
  1694                          @nd:
  1695                          	; each channel: start + (end - start) * f / 256, then 8 bits -> 4
  1696  5153 6400               	stz d0				; the pixel
  1697  5155 6402               	stz d0+2
  1698  5157 a20000             	ldx #0
  1699                          @ch:
  1700  515a da                 	phx
  1701  515b 8a                 	txa
  1702  515c 0a                 	asl
  1703  515d 697c07             	adc #D_GDR
  1704  5160 a8                 	tay
  1705  5161 b738               	lda [a6],y
  1706  5163 8560               	sta rt_x
  1707  5165 a586               	lda gf_f
  1708  5167 8564               	sta rt_y
  1709  5169 203100             	jsr rt_muls16
  1710  516c a569               	lda rt_r+1			; (asr 8, the low word)
  1711  516e 8580               	sta gf_k
  1712  5170 a301               	lda 1,s
  1713  5172 18                 	clc
  1714  5173 697807             	adc #D_GC1
  1715  5176 a8                 	tay
  1716  5177 b738               	lda [a6],y
  1717  5179 29ff00             	and #$00ff
  1718  517c 18                 	clc
  1719  517d 6580               	adc gf_k
  1720  517f 18                 	clc
  1721  5180 6588               	adc gf_dt			; dither
  1722  5182 4a                 	lsr
  1723  5183 4a                 	lsr
  1724  5184 4a                 	lsr
  1725  5185 4a                 	lsr
  1726  5186 c91000             	cmp #16
  1727  5189 9003               	bcc @cc
  1728  518b a90f00             	lda #15
  1729                          @cc:
  1730  518e 8580               	sta gf_k
  1731  5190 a500               	lda d0
  1732  5192 0a                 	asl
  1733  5193 0a                 	asl
  1734  5194 0a                 	asl
  1735  5195 0a                 	asl
  1736  5196 0580               	ora gf_k
  1737  5198 8500               	sta d0
  1738  519a fa                 	plx
  1739  519b e8                 	inx
  1740  519c e00300             	cpx #3
  1741  519f d0b9               	bne @ch
  1742  51a1 60                 	rts
  1743                          gf_bayer:
  1744  51a2 0008020a0c040e06...	!byte 0,8,2,10, 12,4,14,6, 3,11,1,9, 15,7,13,5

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
    37  51b2 a02800b7388520c8...	+LDD32 D_CURLIN,a0
    38  51bf a00200             	ldy #LNUM
    39  51c2 b720               	lda [a0],y
    40  51c4 c8                 	iny
    41  51c5 c8                 	iny
    42  51c6 3720               	and [a0],y
    43  51c8 1a                 	inc				; DIRECT ($ffffffff)?
    44  51c9 d006               	bne +
    45  51cb a918004ce91d       	+ERROR E_ID
    46  51d1 20c058             +	jsr df_peek
    47  51d4 a2cc00             	ldx #TK_FN
    48  51d7 c9cc00             	cmp #TK_FN
    49  51da f00e               	beq @ok
    50  51dc a2c000             	ldx #TK_PROC
    51  51df c9c000             	cmp #TK_PROC
    52  51e2 f006               	beq @ok
    53                          @sn:
    54  51e4 a900004ce91d       	+ERROR E_SN
    55                          @ok:
    56  51ea 8618               	stx d6
    57  51ec 641a               	stz d6+2
    58  51ee e634d002e636       	+INC32 a5
    59  51f4 d418               	pei (d6)
    60  51f6 200d37             	jsr getname
    61  51f9 68                 	pla
    62  51fa 8518               	sta d6
    63  51fc 641a               	stz d6+2
    64  51fe c9c000             	cmp #TK_PROC
    65  5201 d007               	bne @k
    66  5203 a90500             	lda #K_PROC
    67  5206 851c               	sta d7
    68  5208 641e               	stz d7+2
    69                          @k:
    70  520a a51c               	lda d7
    71  520c 094000             	ora #$40
    72  520f 851c               	sta d7
    73  5211 d418               	pei (d6)
    74  5213 20ea37             	jsr findvar
    75  5216 a5200522           	+TST32 a0
    76  521a f005               	beq @new
    77  521c 209838             	jsr vardata
    78  521f 800d               	bra @set
    79                          @new:
    80  5221 a908008518a90000...	+LDI32 8,d6
    81  522b 20d538             	jsr newvar
    82                          @set:
    83  522e 68                 	pla
    84  522f 8518               	sta d6
    85  5231 641a               	stz d6+2
    86  5233 a534               	lda a5				; the parameters, then = expression or the body
    87  5235 8724               	sta [a1]
    88  5237 a00200             	ldy #2
    89  523a a536               	lda a5+2
    90  523c 9724               	sta [a1],y
    91  523e a02800             	ldy #D_CURLIN
    92  5241 b738               	lda [a6],y
    93  5243 aa                 	tax
    94  5244 c8                 	iny
    95  5245 c8                 	iny
    96  5246 b738               	lda [a6],y
    97  5248 a00600             	ldy #6
    98  524b 9724               	sta [a1],y
    99  524d 88                 	dey
   100  524e 88                 	dey
   101  524f 8a                 	txa
   102  5250 9724               	sta [a1],y
   103                          	; past the parameters
   104  5252 20c058             	jsr df_peek
   105  5255 c92800             	cmp #'('
   106  5258 d014               	bne @np
   107                          @pp:
   108  525a a73429ff00         	+GETC a5
   109  525f aa                 	tax
   110  5260 e634d002e636       	+INC32 a5
   111  5266 8a                 	txa
   112  5267 f028               	beq @sn1
   113  5269 c92900             	cmp #')'
   114  526c d0ec               	bne @pp
   115                          @np:
   116  526e 20c058             	jsr df_peek
   117  5271 c93d00             	cmp #'='
   118  5274 d021               	bne @multi
   119  5276 a518               	lda d6
   120  5278 c9c000             	cmp #TK_PROC
   121  527b f014               	beq @sn1
   122  527d a5348520a5368522   	+MOV32 a5,a0			; one line: nothing to run here
   123  5285 205b10             	jsr skipstmt
   124  5288 a5208534a5228536   	+MOV32 a0,a5
   125  5290 60                 	rts
   126                          @sn1:
   127  5291 a900004ce91d       	+ERROR E_SN
   128                          @multi:
   129                          	; running into a multi-line definition: go past its END FN / END PROC
   130  5297 a5348520a5368522   	+MOV32 a5,a0
   131  529f a02800b7388524c8...	+LDD32 D_CURLIN,a1
   132  52ac 64146416           	+CLR32 d5			; block IF depth
   133  52b0 205b10             	jsr skipstmt
   134                          @l:
   135  52b3 20ad10             	jsr nextstmt
   136  52b6 a500               	lda d0
   137  52b8 3077               	bmi @df
   138  52ba 20c958             	jsr df_pk0
   139  52bd c98a00             	cmp #TK_IF
   140  52c0 f04a               	beq @if
   141  52c2 c9a300             	cmp #TK_ENDIF
   142  52c5 f057               	beq @endif
   143  52c7 c98000             	cmp #TK_END
   144  52ca d060               	bne @n
   145  52cc a5140516           	+TST32 d5
   146  52d0 d05a               	bne @n
   147  52d2 a00100             	ldy #1
   148                          @e:
   149  52d5 b720               	lda [a0],y
   150  52d7 29ff00             	and #$00ff
   151  52da c8                 	iny
   152  52db c92000             	cmp #' '
   153  52de f0f5               	beq @e
   154  52e0 c518               	cmp d6
   155  52e2 d048               	bne @n
   156  52e4 98                 	tya				; found: carry on after it
   157  52e5 18                 	clc
   158  52e6 6520               	adc a0
   159  52e8 8534               	sta a5
   160  52ea a522               	lda a0+2
   161  52ec 690000             	adc #0
   162  52ef 8536               	sta a5+2
   163  52f1 a02800a5249738c8...	+STD32 a1,D_CURLIN
   164  52fe a05800e220a90097...	+CLRDB D_SLIF
   165  5309 4c591c             	jmp after_stmt
   166                          @if:
   167  530c 20132a             	jsr isblockif
   168  530f a500               	lda d0
   169  5311 d006               	bne @ie
   170  5313 e614d002e616       	+INC32 d5
   171                          @ie:
   172  5319 209d10             	jsr skipeol
   173  531c 8095               	bra @l
   174                          @endif:
   175  531e a5140516           	+TST32 d5
   176  5322 f008               	beq @n
   177  5324 a514d002c616c614   	+DEC32 d5
   178                          @n:
   179  532c 205b10             	jsr skipstmt
   180  532f 8082               	bra @l
   181                          @df:
   182  5331 a91b004ce91d       	+ERROR E_DF
   183                          
   184                          ; the definition of FN/PROC D_NAME of kind D7 ($40 set) -> A1 = its data (pointer to the
   185                          ; parameters, line). If it hasn't been DEFined yet, it's looked for in the program
   186                          udef:
   187  5337 20ea37             	jsr findvar
   188  533a a5200522           	+TST32 a0
   189  533e f003               	beq +
   190  5340 4c9838             	jmp vardata
   191  5343 d41ad418           +	+PUSH32 d6
   192  5347 d41ed41c           	+PUSH32 d7
   193  534b a9cc00             	lda #TK_FN
   194  534e a61c               	ldx d7
   195  5350 e04500             	cpx #$40+K_PROC
   196  5353 d003               	bne +
   197  5355 a9c000             	lda #TK_PROC
   198  5358 8518               +	sta d6
   199  535a 641a               	stz d6+2
   200  535c 18a5386900408524...	+LEAD D_SIZE,a1
   201                          @l:
   202  536b a724               	lda [a1]
   203  536d d012               	bne +
   204  536f 68851c68851e       	+POP32 d7
   205  5375 68851868851a       	+POP32 d6
   206  537b a915004ce91d       	+ERROR E_UF
   207  5381 18                 +	clc
   208  5382 a524               	lda a1
   209  5384 690600             	adc #LH
   210  5387 8520               	sta a0
   211  5389 a526               	lda a1+2
   212  538b 690000             	adc #0
   213  538e 8522               	sta a0+2
   214  5390 20c958             	jsr df_pk0
   215  5393 c9b800             	cmp #TK_DEF
   216  5396 d018               	bne @nx
   217  5398 e620d002e622       	+INC32 a0
   218  539e 20c958             	jsr df_pk0
   219  53a1 c518               	cmp d6
   220  53a3 d00b               	bne @nx
   221  53a5 e620d002e622       	+INC32 a0
   222  53ab 20c958             	jsr df_pk0
   223  53ae 800e               	bra @nm
   224                          @nx:
   225  53b0 a724               	lda [a1]
   226  53b2 18                 	clc
   227  53b3 6524               	adc a1
   228  53b5 8524               	sta a1
   229  53b7 9002               	bcc +
   230  53b9 e626               	inc a1+2
   231  53bb 4c6b53             +	jmp @l
   232                          @nm:
   233                          	; the same name? (a3 = a0 - D_NAME, so [a3],y and [a6],y go side by side)
   234  53be 38                 	sec
   235  53bf a520               	lda a0
   236  53c1 e96000             	sbc #D_NAME
   237  53c4 852c               	sta a3
   238  53c6 a522               	lda a0+2
   239  53c8 e90000             	sbc #0
   240  53cb 852e               	sta a3+2
   241  53cd a05e00b738         	+LDD D_NAMELEN
   242  53d2 18                 	clc
   243  53d3 696000             	adc #D_NAME
   244  53d6 858e               	sta df_t
   245  53d8 a06000             	ldy #D_NAME
   246                          @c:
   247  53db b72c               	lda [a3],y
   248  53dd 5738               	eor [a6],y
   249  53df 29ff00             	and #$00ff
   250  53e2 d0cc               	bne @nx
   251  53e4 c8                 	iny
   252  53e5 c48e               	cpy df_t
   253  53e7 d0f2               	bne @c
   254  53e9 98                 	tya
   255  53ea 18                 	clc
   256  53eb 652c               	adc a3
   257  53ed 8520               	sta a0
   258  53ef a52e               	lda a3+2
   259  53f1 690000             	adc #0
   260  53f4 8522               	sta a0+2
   261  53f6 a72029ff00         	+GETC a0			; the name has to end here
   262  53fb 8500               	sta d0
   263  53fd 201610             	jsr isalpha
   264  5400 90ae               	bcc @nx
   265  5402 a72029ff00         	+GETC a0
   266  5407 8500               	sta d0
   267  5409 203010             	jsr isdigit
   268  540c 90a2               	bcc @nx
   269                          	; and have the same type
   270  540e a72029ff00         	+GETC a0
   271  5413 a20400             	ldx #K_STR
   272  5416 c92400             	cmp #'$'
   273  5419 f015               	beq @s3
   274  541b a20100             	ldx #K_INT
   275  541e c92500             	cmp #'%'
   276  5421 f00d               	beq @s3
   277  5423 a20200             	ldx #K_LONG
   278  5426 c92600             	cmp #'&'
   279  5429 f005               	beq @s3
   280  542b a20300             	ldx #K_FLT
   281  542e 8006               	bra @s4
   282                          @s3:
   283  5430 e620d002e622       	+INC32 a0			; past the suffix
   284                          @s4:
   285  5436 a518               	lda d6
   286  5438 c9c000             	cmp #TK_PROC
   287  543b d008               	bne @s5
   288  543d e00300             	cpx #K_FLT			; a PROC name has no suffix
   289  5440 d00b               	bne @nx2
   290  5442 a20500             	ldx #K_PROC
   291                          @s5:
   292  5445 8a                 	txa
   293  5446 094000             	ora #$40
   294  5449 c51c               	cmp d7
   295  544b f003               	beq +
   296                          @nx2:
   297  544d 4cb053             	jmp @nx
   298                          +	; found: remember it
   299  5450 d422d420           	+PUSH32 a0
   300  5454 d426d424           	+PUSH32 a1
   301  5458 a908008518a90000...	+LDI32 8,d6
   302  5462 20d538             	jsr newvar
   303  5465 68852868852a       	+POP32 a2
   304  546b 688520688522       	+POP32 a0
   305  5471 a520               	lda a0
   306  5473 8724               	sta [a1]
   307  5475 a00200             	ldy #2
   308  5478 a522               	lda a0+2
   309  547a 9724               	sta [a1],y
   310  547c c8                 	iny
   311  547d c8                 	iny
   312  547e a528               	lda a2
   313  5480 9724               	sta [a1],y
   314  5482 c8                 	iny
   315  5483 c8                 	iny
   316  5484 a52a               	lda a2+2
   317  5486 9724               	sta [a1],y
   318  5488 68851c68851e       	+POP32 d7
   319  548e 68851868851a       	+POP32 d6
   320  5494 60                 	rts
   321                          
   322                          ; FNname[(arg, ...)]: a user function
   323                          fn_user:
   324  5495 200d37             	jsr getname
   325  5498 a51c               	lda d7
   326  549a 094000             	ora #$40
   327  549d 851c               	sta d7
   328  549f a90100             	lda #1
   329  54a2 801a               	bra df_uc
   330                          
   331                          ; PROCname[(arg, ...)]: run a procedure
   332                          st_proc:
   333  54a4 200d37             	jsr getname
   334  54a7 a51c               	lda d7
   335  54a9 c90300             	cmp #K_FLT			; no suffix
   336  54ac f006               	beq +
   337  54ae a900004ce91d       	+ERROR E_SN
   338  54b4 a94500             +	lda #$40+K_PROC
   339  54b7 851c               	sta d7
   340  54b9 641e               	stz d7+2
   341  54bb a90200             	lda #2
   342                          df_uc:
   343  54be 8514               	sta d5
   344  54c0 6416               	stz d5+2
   345                          	; fall into ucall
   346                          
   347                          ; call FN/PROC D_NAME (kind D7, $40 set; D5 = 1 FN, 2 PROC), A5 at its arguments
   348                          ucall:
   349  54c2 d414               	pei (d5)
   350  54c4 203753             	jsr udef			; -> A1
   351  54c7 68                 	pla
   352  54c8 8514               	sta d5
   353  54ca 3b                 	tsc				; the frame
   354  54cb 38                 	sec
   355  54cc e98802             	sbc #FN_XSIZE
   356  54cf 1b                 	tcs
   357  54d0 20f757             	jsr df_setfp
   358  54d3 a0d001             	ldy #FN_TYPE
   359  54d6 a514               	lda d5
   360  54d8 9780               	sta [df_fp],y
   361  54da a00400             	ldy #FN_CNT
   362  54dd a90000             	lda #0
   363  54e0 9780               	sta [df_fp],y
   364  54e2 a51c               	lda d7
   365  54e4 293f00             	and #$3f
   366  54e7 a00600             	ldy #FN_KIND
   367  54ea 9780               	sta [df_fp],y
   368  54ec a23400             	ldx #a5
   369  54ef a00800             	ldy #FN_CALLER
   370  54f2 202158             	jsr df_putl
   371  54f5 a00400             	ldy #4
   372  54f8 b724               	lda [a1],y
   373  54fa 8540               	sta t0
   374  54fc c8                 	iny
   375  54fd c8                 	iny
   376  54fe b724               	lda [a1],y
   377  5500 8542               	sta t0+2
   378  5502 a24000             	ldx #t0
   379  5505 a0d401             	ldy #FN_LINE
   380  5508 202158             	jsr df_putl
   381  550b a724               	lda [a1]			; the definition
   382  550d 8534               	sta a5
   383  550f a00200             	ldy #2
   384  5512 b724               	lda [a1],y
   385  5514 8536               	sta a5+2
   386                          	; the parameter names
   387  5516 20c058             	jsr df_peek
   388  5519 c92800             	cmp #'('
   389  551c d064               	bne @np
   390  551e e634d002e636       	+INC32 a5
   391                          @pl:
   392  5524 200558             	jsr df_cnt
   393  5527 c90800             	cmp #FN_MAX
   394  552a b078               	bcs @sn
   395  552c 200d37             	jsr getname
   396  552f 20f757             	jsr df_setfp
   397  5532 200558             	jsr df_cnt
   398  5535 200b58             	jsr df_ent			; A0 = the entry
   399  5538 a05e00b738         	+LDD D_NAMELEN
   400  553d eb                 	xba				; kind.b, namelen.b
   401  553e 051c               	ora d7
   402  5540 a00400             	ldy #4
   403  5543 9720               	sta [a0],y
   404  5545 a05e00b738         	+LDD D_NAMELEN			; the name (padded to even: the pad is before the data)
   405  554a 18                 	clc
   406  554b 696000             	adc #D_NAME
   407  554e 858e               	sta df_t
   408  5550 18                 	clc
   409  5551 a520               	lda a0
   410  5553 69a6ff             	adc #6-D_NAME
   411  5556 852c               	sta a3
   412  5558 642e               	stz a3+2
   413  555a a06000             	ldy #D_NAME
   414  555d b738               -	lda [a6],y
   415  555f 972c               	sta [a3],y
   416  5561 c8                 	iny
   417  5562 c8                 	iny
   418  5563 c48e               	cpy df_t
   419  5565 90f6               	bcc -
   420  5567 200558             	jsr df_cnt
   421  556a 1a                 	inc
   422  556b 9780               	sta [df_fp],y
   423  556d 20c058             	jsr df_peek
   424  5570 aa                 	tax
   425  5571 e634d002e636       	+INC32 a5
   426  5577 8a                 	txa
   427  5578 c92c00             	cmp #','
   428  557b f0a7               	beq @pl
   429  557d c92900             	cmp #')'
   430  5580 d022               	bne @sn
   431                          @np:
   432  5582 a0d201             	ldy #FN_MULTI
   433  5585 a90000             	lda #0
   434  5588 9780               	sta [df_fp],y
   435  558a 20c058             	jsr df_peek
   436  558d c93d00             	cmp #'='
   437  5590 d01e               	bne @mul
   438  5592 a0d001             	ldy #FN_TYPE
   439  5595 b780               	lda [df_fp],y
   440  5597 c90200             	cmp #2
   441  559a f008               	beq @sn
   442  559c e634d002e636       	+INC32 a5
   443  55a2 8014               	bra @ex
   444                          @sn:
   445  55a4 a900004ce91d       	+ERROR E_SN
   446                          @tm:
   447  55aa a903004ce91d       	+ERROR E_TM
   448                          @mul:
   449  55b0 a90100             	lda #1				; the body starts after the DEF statement
   450  55b3 a0d201             	ldy #FN_MULTI
   451  55b6 9780               	sta [df_fp],y
   452                          @ex:
   453  55b8 a23400             	ldx #a5
   454  55bb a00c00             	ldy #FN_EXPR
   455  55be 202158             	jsr df_putl
   456                          	; the arguments, worked out where the function is used
   457  55c1 a23400             	ldx #a5
   458  55c4 a00800             	ldy #FN_CALLER
   459  55c7 202c58             	jsr df_getl
   460  55ca 200558             	jsr df_cnt
   461  55cd d003               	bne +
   462  55cf 4c5756             	jmp @go
   463  55d2 a92800850020fb0f   +	+EXPECT '('
   464  55da a90000             	lda #0
   465                          @al:
   466  55dd 48                 	pha				; the argument's number
   467  55de 20923d             	jsr eval
   468  55e1 20f257             	jsr df_setfp2
   469  55e4 a301               	lda 1,s
   470  55e6 200b58             	jsr df_ent			; A0 = the parameter
   471  55e9 a00400             	ldy #4
   472  55ec b720               	lda [a0],y
   473  55ee 29ff00             	and #$00ff
   474  55f1 851c               	sta d7
   475  55f3 641e               	stz d7+2
   476  55f5 209838             	jsr vardata			; A1 = the parameter's data
   477  55f8 a90000             	lda #0				; (a fresh parameter: nothing to free)
   478  55fb a00600             	ldy #6
   479  55fe 9724               -	sta [a1],y
   480  5600 88                 	dey
   481  5601 88                 	dey
   482  5602 10fa               	bpl -
   483  5604 a51c               	lda d7
   484  5606 c90400             	cmp #K_STR
   485  5609 d029               	bne @an
   486  560b a08000b738         	+LDD D_VA
   487  5610 c90300             	cmp #T_STR
   488  5613 d095               	bne @tm
   489  5615 38                 	sec				; strings are passed as they are
   490  5616 a524               	lda a1
   491  5618 e98400             	sbc #D_VA+4
   492  561b 852c               	sta a3
   493  561d a526               	lda a1+2
   494  561f e90000             	sbc #0
   495  5622 852e               	sta a3+2
   496  5624 a08400             	ldy #D_VA+4
   497  5627 b738               -	lda [a6],y
   498  5629 972c               	sta [a3],y
   499  562b c8                 	iny
   500  562c c8                 	iny
   501  562d c08c00             	cpy #D_VA+12
   502  5630 d0f5               	bne -
   503  5632 8003               	bra @ad
   504                          @an:
   505  5634 20953c             	jsr assign
   506                          @ad:
   507  5637 20f257             	jsr df_setfp2
   508  563a 68                 	pla
   509  563b 1a                 	inc
   510  563c a00400             	ldy #FN_CNT
   511  563f d780               	cmp [df_fp],y
   512  5641 f00c               	beq @ae
   513  5643 48                 	pha
   514  5644 a92c00850020fb0f   	+EXPECT ','
   515  564c 68                 	pla
   516  564d 808e               	bra @al
   517                          @ae:
   518  564f a92900850020fb0f   	+EXPECT ')'
   519                          @go:
   520  5657 20f757             	jsr df_setfp
   521  565a a01407b7388540c8...	+LDD32 D_FNFRAME,t0
   522  5667 a24000             	ldx #t0
   523  566a a00000             	ldy #FN_PREV
   524  566d 202158             	jsr df_putl
   525  5670 a01407a5809738c8...	+STD32 df_fp,D_FNFRAME
   526  567d a23400             	ldx #a5
   527  5680 a00800             	ldy #FN_CALLER
   528  5683 202158             	jsr df_putl
   529  5686 a0d201             	ldy #FN_MULTI
   530  5689 b780               	lda [df_fp],y
   531  568b d01c               	bne @body
   532                          	; one line: the expression
   533  568d a23400             	ldx #a5
   534  5690 a00c00             	ldy #FN_EXPR
   535  5693 202c58             	jsr df_getl
   536  5696 20923d             	jsr eval
   537  5699 20c058             	jsr df_peek			; the definition has to end there
   538  569c f008               	beq +
   539  569e c93a00             	cmp #':'
   540  56a1 f003               	beq +
   541  56a3 82fefe             	brl @sn
   542  56a6 82a700             +	brl @end
   543                          @body:
   544                          	; run the body like a program, until RETURN value or END PROC
   545  56a9 a90000             	lda #0
   546  56ac 207158             	jsr df_xfer			; save the caller's state
   547  56af 208027             	jsr pushframe
   548  56b2 a90500             	lda #F_CALL
   549  56b5 a00000             	ldy #FR_TYPE
   550  56b8 9720               	sta [a0],y
   551  56ba 20f757             	jsr df_setfp
   552  56bd a06007a5809738c8...	+STD32 df_fp,D_CALLFR
   553  56ca a22000             	ldx #D_TMPPTR			; the caller's temporaries stay put
   554  56cd a05807             	ldy #D_TMPBASE
   555  56d0 203758             	jsr df_dd
   556  56d3 a21c00             	ldx #D_STRTOP			; and so do the strings it can see
   557  56d6 a05c07             	ldy #D_GCFLOOR
   558  56d9 203758             	jsr df_dd
   559  56dc a24000             	ldx #t0
   560  56df a0d401             	ldy #FN_LINE
   561  56e2 202c58             	jsr df_getl
   562  56e5 a02800a5409738c8...	+STD32 t0,D_CURLIN
   563  56f2 a23400             	ldx #a5
   564  56f5 a00c00             	ldy #FN_EXPR
   565  56f8 202c58             	jsr df_getl
   566  56fb a05800e220a90097...	+CLRDB D_SLIF
   567  5706 20e257             	jsr @run			; comes back at RETURN value / END PROC
   568  5709 20f757             	jsr df_setfp
   569  570c a90100             	lda #1
   570  570f 207158             	jsr df_xfer			; and put it back
   571                          	; string parameters given new values in the body own heap blocks: let them go
   572  5712 a00400             	ldy #FN_CNT
   573  5715 b780               	lda [df_fp],y
   574  5717 850c               	sta d3
   575  5719 18                 	clc
   576  571a a580               	lda df_fp
   577  571c 691000             	adc #FN_ENT
   578  571f 8520               	sta a0
   579  5721 6422               	stz a0+2
   580                          @fp:
   581  5723 c60c               	dec d3
   582  5725 3029               	bmi @end
   583  5727 a00400             	ldy #4
   584  572a b720               	lda [a0],y
   585  572c 29ff00             	and #$00ff
   586  572f c90400             	cmp #K_STR
   587  5732 d012               	bne @fx
   588  5734 d40c               	pei (d3)
   589  5736 d420               	pei (a0)
   590  5738 209838             	jsr vardata
   591  573b 20ba7f             	jsr freestr
   592  573e 68                 	pla
   593  573f 8520               	sta a0
   594  5741 6422               	stz a0+2
   595  5743 68                 	pla
   596  5744 850c               	sta d3
   597                          @fx:
   598  5746 18                 	clc
   599  5747 a520               	lda a0
   600  5749 693800             	adc #FN_ESIZE
   601  574c 8520               	sta a0
   602  574e 80d3               	bra @fp
   603                          @end:
   604  5750 20f757             	jsr df_setfp
   605  5753 a24000             	ldx #t0
   606  5756 a00000             	ldy #FN_PREV
   607  5759 202c58             	jsr df_getl
   608  575c a01407a5409738c8...	+STD32 t0,D_FNFRAME
   609  5769 a23400             	ldx #a5
   610  576c a00800             	ldy #FN_CALLER
   611  576f 202c58             	jsr df_getl
   612  5772 a00600             	ldy #FN_KIND
   613  5775 b780               	lda [df_fp],y
   614  5777 851c               	sta d7
   615  5779 641e               	stz d7+2
   616  577b a0d001             	ldy #FN_TYPE
   617  577e b780               	lda [df_fp],y
   618  5780 8514               	sta d5
   619  5782 6416               	stz d5+2
   620  5784 3b                 	tsc				; drop the frame
   621  5785 18                 	clc
   622  5786 698802             	adc #FN_XSIZE
   623  5789 1b                 	tcs
   624  578a a514               	lda d5
   625  578c c90200             	cmp #2
   626  578f f04a               	beq @rts			; a PROC gives nothing back
   627                          	; the result as the function's type
   628  5791 a08000b738         	+LDD D_VA
   629  5796 a61c               	ldx d7
   630  5798 e00400             	cpx #K_STR
   631  579b d006               	bne @rn
   632  579d c90300             	cmp #T_STR
   633  57a0 d03a               	bne @tm2
   634  57a2 60                 	rts
   635                          @rn:
   636  57a3 c90300             	cmp #T_STR
   637  57a6 f034               	beq @tm2
   638  57a8 18a5386980008520...	+LEAD D_VA,a0
   639  57b7 a51c               	lda d7
   640  57b9 c90300             	cmp #K_FLT
   641  57bc d003               	bne +
   642  57be 4c0b77             	jmp toflt
   643  57c1 d41c               +	pei (d7)
   644  57c3 20b376             	jsr toint
   645  57c6 68                 	pla
   646  57c7 c90100             	cmp #K_INT
   647  57ca d00f               	bne @rts
   648  57cc a90000             	lda #0				; 32 bits
   649  57cf a606               	ldx d1+2
   650  57d1 1001               	bpl +
   651  57d3 3a                 	dec
   652  57d4 8500               +	sta d0
   653  57d6 8502               	sta d0+2
   654  57d8 4c8082             	jmp setint
   655                          @rts:
   656  57db 60                 	rts
   657                          @tm2:
   658  57dc a903004ce91d       	+ERROR E_TM
   659                          @run:
   660  57e2 3b                 	tsc				; each statement in the body starts from here
   661  57e3 a05407             	ldy #D_STMTSP
   662  57e6 9738               	sta [a6],y
   663  57e8 c8                 	iny
   664  57e9 c8                 	iny
   665  57ea a90000             	lda #0
   666  57ed 9738               	sta [a6],y
   667  57ef 4c151b             	jmp newstmt
   668                          
   669                          ; df_fp = the frame of the call being set up: called from ucall with nothing else on the
   670                          ; stack (df_setfp), or with one word on it (df_setfp2)
   671                          df_setfp2:
   672  57f2 a90500             	lda #5
   673  57f5 8003               	bra +
   674                          df_setfp:
   675  57f7 a90300             	lda #3
   676  57fa 8580               +	sta df_fp
   677  57fc 3b                 	tsc
   678  57fd 18                 	clc
   679  57fe 6580               	adc df_fp
   680  5800 8580               	sta df_fp
   681  5802 6482               	stz df_fp+2
   682  5804 60                 	rts
   683                          
   684                          ; A = FN_CNT of the frame at df_fp (Z set if 0; Y = FN_CNT)
   685                          df_cnt:
   686  5805 a00400             	ldy #FN_CNT
   687  5808 b780               	lda [df_fp],y
   688  580a 60                 	rts
   689                          
   690                          ; A = a parameter's number -> A0 = its entry in the frame at df_fp
   691                          df_ent:
   692  580b 0a                 	asl
   693  580c 0a                 	asl
   694  580d 0a                 	asl
   695  580e 858e               	sta df_t			; * 8
   696  5810 0a                 	asl
   697  5811 0a                 	asl
   698  5812 0a                 	asl				; * 64
   699  5813 38                 	sec
   700  5814 e58e               	sbc df_t			; * 56
   701  5816 18                 	clc
   702  5817 691000             	adc #FN_ENT
   703  581a 6580               	adc df_fp
   704  581c 8520               	sta a0
   705  581e 6422               	stz a0+2
   706  5820 60                 	rts
   707                          
   708                          ; the long at frame offset Y = the direct page long at X / the other way round
   709                          df_putl:
   710  5821 b500               	lda 0,x
   711  5823 9780               	sta [df_fp],y
   712  5825 c8                 	iny
   713  5826 c8                 	iny
   714  5827 b502               	lda 2,x
   715  5829 9780               	sta [df_fp],y
   716  582b 60                 	rts
   717                          df_getl:
   718  582c b780               	lda [df_fp],y
   719  582e 9500               	sta 0,x
   720  5830 c8                 	iny
   721  5831 c8                 	iny
   722  5832 b780               	lda [df_fp],y
   723  5834 9502               	sta 2,x
   724  5836 60                 	rts
   725                          
   726                          ; the long at D_x(A6) (X = x) to D_y(A6) (Y = y)
   727                          df_dd:
   728  5837 848e               	sty df_t
   729  5839 9b                 	txy
   730  583a b738               	lda [a6],y
   731  583c aa                 	tax
   732  583d c8                 	iny
   733  583e c8                 	iny
   734  583f b738               	lda [a6],y
   735  5841 a48e               	ldy df_t
   736  5843 c8                 	iny
   737  5844 c8                 	iny
   738  5845 9738               	sta [a6],y
   739  5847 88                 	dey
   740  5848 88                 	dey
   741  5849 8a                 	txa
   742  584a 9738               	sta [a6],y
   743  584c 60                 	rts
   744                          
   745                          ; what a multi-line call saves: D_xxx offset, frame offset, bytes
   746                          df_xtab:
   747  584d 2800d8010800       	!word D_CURLIN, FN_SCURL, 8	; D_CURLIN, D_STMT
   748  5853 5407e0011000       	!word D_STMTSP, FN_SSP, 16	; D_STMTSP, D_TMPBASE, D_GCFLOOR, D_CALLFR
   749  5859 5800f0010100       	!word D_SLIF, FN_SSLIF, 1
   750  585f 4800f4013800       	!word 72, FN_SAVE1, 56
   751  5865 c0002c023000       	!word D_SWVAL, FN_SAVE2, 48
   752  586b 18075c022c00       	!word D_UFMT, FN_SAVE3, 44
   753                          df_xend:
   754                          
   755                          ; A = 0: copy the caller's state (df_xtab) into the frame at df_fp; A <> 0: put it back
   756                          df_xfer:
   757  5871 858c               	sta df_dir
   758  5873 a20000             	ldx #0
   759                          @e:
   760  5876 18                 	clc
   761  5877 a538               	lda a6
   762  5879 7d4d58             	adc df_xtab,x
   763  587c 8584               	sta df_src
   764  587e a53a               	lda a6+2
   765  5880 690000             	adc #0
   766  5883 8586               	sta df_src+2
   767  5885 18                 	clc
   768  5886 a580               	lda df_fp
   769  5888 7d4f58             	adc df_xtab+2,x
   770  588b 8588               	sta df_dst
   771  588d 648a               	stz df_dst+2
   772  588f a58c               	lda df_dir
   773  5891 f010               	beq @c
   774  5893 a584               	lda df_src			; the other way round
   775  5895 a488               	ldy df_dst
   776  5897 8588               	sta df_dst
   777  5899 8484               	sty df_src
   778  589b a586               	lda df_src+2
   779  589d a48a               	ldy df_dst+2
   780  589f 858a               	sta df_dst+2
   781  58a1 8486               	sty df_src+2
   782                          @c:
   783  58a3 bc5158             	ldy df_xtab+4,x
   784  58a6 e220               	+A8
   785  58a8 88                 -	dey
   786  58a9 b784               	lda [df_src],y
   787  58ab 9788               	sta [df_dst],y
   788  58ad c00000             	cpy #0
   789  58b0 d0f6               	bne -
   790  58b2 c220               	+A16
   791  58b4 8a                 	txa
   792  58b5 18                 	clc
   793  58b6 690600             	adc #6
   794  58b9 aa                 	tax
   795  58ba e02400             	cpx #df_xend-df_xtab
   796  58bd d0b7               	bne @e
   797  58bf 60                 	rts
   798                          
   799                          ; peek, with A = the character (high byte 0, Z set if it's 0)
   800                          df_peek:
   801  58c0 20ea0f             	jsr peek
   802  58c3 a500               	lda d0
   803  58c5 29ff00             	and #$00ff
   804  58c8 60                 	rts
   805                          
   806                          ; peeka0, the same way
   807                          df_pk0:
   808  58c9 20ea10             	jsr peeka0
   809  58cc a500               	lda d0
   810  58ce 29ff00             	and #$00ff
   811  58d1 60                 	rts
   812                          
   813                          ; ---------------------------------------------------------------- SWAP, MID$ =
   814                          
   815                          ; SWAP var, var (the same type)
   816                          st_swap:
   817  58d2 20fa3a             	jsr target
   818  58d5 d426d424           	+PUSH32 a1
   819  58d9 d41c               	pei (d7)
   820  58db a92c00850020fb0f   	+EXPECT ','
   821  58e3 20fa3a             	jsr target
   822  58e6 68                 	pla
   823  58e7 8518               	sta d6
   824  58e9 68852868852a       	+POP32 a2
   825  58ef a518               	lda d6
   826  58f1 c51c               	cmp d7
   827  58f3 d07c               	bne @tm
   828  58f5 a61c               	ldx d7
   829  58f7 bdb838             	lda ksize,x
   830  58fa 29ff00             	and #$00ff
   831  58fd aa                 	tax
   832  58fe a00000             	ldy #0
   833                          @s:
   834  5901 b724               	lda [a1],y
   835  5903 48                 	pha
   836  5904 b728               	lda [a2],y
   837  5906 9724               	sta [a1],y
   838  5908 68                 	pla
   839  5909 9728               	sta [a2],y
   840  590b c8                 	iny
   841  590c c8                 	iny
   842  590d ca                 	dex
   843  590e ca                 	dex
   844  590f d0f0               	bne @s
   845  5911 a51c               	lda d7
   846  5913 c90400             	cmp #K_STR
   847  5916 d058               	bne @r
   848                          	; the heap blocks know who owns them
   849  5918 a5248520a5268522   	+MOV32 a1,a0
   850  5920 a528852ca52a852e   	+MOV32 a2,a3
   851  5928 203b59             	jsr @own
   852  592b a5288520a52a8522   	+MOV32 a2,a0
   853  5933 a524852ca526852e   	+MOV32 a1,a3
   854                          @own:					; A0 now holds what A3 had
   855  593b a720               	lda [a0]
   856  593d 8530               	sta a4
   857  593f a00200             	ldy #2
   858  5942 b720               	lda [a0],y
   859  5944 8532               	sta a4+2
   860  5946 0530               	ora a4
   861  5948 f026               	beq @r
   862  594a 38a530e908008530...	+SUBI32 8,a4
   863  5959 a730               	lda [a4]
   864  595b c52c               	cmp a3
   865  595d d011               	bne @r
   866  595f a00200             	ldy #2
   867  5962 b730               	lda [a4],y
   868  5964 c52e               	cmp a3+2
   869  5966 d008               	bne @r
   870  5968 a520               	lda a0
   871  596a 8730               	sta [a4]
   872  596c a522               	lda a0+2
   873  596e 9730               	sta [a4],y
   874                          @r:
   875  5970 60                 	rts
   876                          @tm:
   877  5971 a903004ce91d       	+ERROR E_TM
   878                          
   879                          ; evalint, which has to fit in 32 bits (D0 = 0) -> D1
   880                          df_eint:
   881  5977 20e981             	jsr evalint
   882  597a a5000502           	+TST32 d0
   883  597e d001               	bne df_fc
   884  5980 60                 	rts
   885                          df_fc:
   886  5981 a906004ce91d       	+ERROR E_FC
   887                          
   888                          ; MID$(var$, start [, n]) = string: replace characters (the length doesn't change)
   889                          st_midset:
   890  5987 a92800850020fb0f   	+EXPECT '('
   891  598f 20fa3a             	jsr target
   892  5992 a51c               	lda d7
   893  5994 c90400             	cmp #K_STR
   894  5997 f006               	beq +
   895  5999 a903004ce91d       	+ERROR E_TM
   896  599f d426d424           +	+PUSH32 a1
   897  59a3 a92c00850020fb0f   	+EXPECT ','
   898  59ab 207759             	jsr df_eint
   899  59ae a5040506           	+TST32 d1
   900  59b2 f0cd               	beq df_fc
   901  59b4 d406d404           	+PUSH32 d1
   902  59b8 a9ffff8504a90000...	+LDI32 65535,d1
   903  59c2 20c058             	jsr df_peek
   904  59c5 c92c00             	cmp #','
   905  59c8 d009               	bne @nn
   906  59ca e634d002e636       	+INC32 a5
   907  59d0 207759             	jsr df_eint
   908                          @nn:
   909  59d3 d406d404           	+PUSH32 d1
   910  59d7 a92900850020fb0f   	+EXPECT ')'
   911  59df a93d00850020fb0f   	+EXPECT '='
   912  59e7 20d881             	jsr evalstr
   913  59ea 68850868850a       	+POP32 d2			; n
   914  59f0 688504688506       	+POP32 d1			; start
   915  59f6 688524688526       	+POP32 a1			; the variable
   916  59fc a00400             	ldy #4				; its length
   917  59ff b724               	lda [a1],y
   918  5a01 850c               	sta d3
   919  5a03 c8                 	iny
   920  5a04 c8                 	iny
   921  5a05 b724               	lda [a1],y
   922  5a07 850e               	sta d3+2
   923  5a09 a50ec506d004a50c...	+CMP32 d1,d3
   924  5a13 b003               	bcs +
   925  5a15 4c8159             	jmp df_fc
   926  5a18 38a50ce504850ca5...+	+SUB32 d1,d3
   927  5a25 e60cd002e60e       	+INC32 d3			; room from start to the end
   928  5a2b a08800b7388500c8...	+LDD32 D_VA+8,d0
   929  5a38 a502c50ad004a500...	+CMP32 d2,d0
   930  5a42 9008               	bcc +
   931  5a44 a5088500a50a8502   	+MOV32 d2,d0
   932  5a4c a502c50ed004a500...+	+CMP32 d3,d0
   933  5a56 9008               	bcc +
   934  5a58 a50c8500a50e8502   	+MOV32 d3,d0
   935  5a60 a724               +	lda [a1]
   936  5a62 18                 	clc
   937  5a63 6504               	adc d1
   938  5a65 aa                 	tax
   939  5a66 a00200             	ldy #2
   940  5a69 b724               	lda [a1],y
   941  5a6b 6506               	adc d1+2
   942  5a6d 8526               	sta a1+2
   943  5a6f 8624               	stx a1
   944  5a71 a524d002c626c624   	+DEC32 a1
   945  5a79 a08400b7388520c8...	+LDD32 D_VA+4,a0
   946  5a86 4c895a             	jmp movebytes
   947                          
   948                          ; copy D0 bytes from A0 to A1, the right way round if they overlap
   949                          movebytes:
   950  5a89 a5000502           	+TST32 d0
   951  5a8d f06d               	beq @r
   952  5a8f a526c522d004a524...	+CMP32 a0,a1
   953  5a99 b003               	bcs +
   954  5a9b 4c757d             	jmp copyb
   955  5a9e f05c               +	beq @r
   956  5aa0 18a52065008520a5...	+ADD32 d0,a0
   957  5aad 18a52465008524a5...	+ADD32 d0,a1
   958                          @c:					; backwards, up to 32K at a time
   959  5aba a500               	lda d0
   960  5abc a602               	ldx d0+2
   961  5abe f003               	beq +
   962  5ac0 a90080             	lda #$8000
   963  5ac3 8590               +	sta df_n
   964  5ac5 38                 	sec
   965  5ac6 a520               	lda a0
   966  5ac8 e590               	sbc df_n
   967  5aca 8520               	sta a0
   968  5acc b002               	bcs +
   969  5ace c622               	dec a0+2
   970  5ad0 38                 +	sec
   971  5ad1 a524               	lda a1
   972  5ad3 e590               	sbc df_n
   973  5ad5 8524               	sta a1
   974  5ad7 b002               	bcs +
   975  5ad9 c626               	dec a1+2
   976  5adb 38                 +	sec
   977  5adc a500               	lda d0
   978  5ade e590               	sbc df_n
   979  5ae0 8500               	sta d0
   980  5ae2 b002               	bcs +
   981  5ae4 c602               	dec d0+2
   982  5ae6 a490               +	ldy df_n
   983  5ae8 e220               	+A8
   984  5aea 88                 -	dey
   985  5aeb b720               	lda [a0],y
   986  5aed 9724               	sta [a1],y
   987  5aef c00000             	cpy #0
   988  5af2 d0f6               	bne -
   989  5af4 c220               	+A16
   990  5af6 a5000502           	+TST32 d0
   991  5afa d0be               	bne @c
   992                          @r:
   993  5afc 60                 	rts
   994                          
   995                          ; ELSEIF reached by running: the end of a THEN part, go past ENDIF
   996                          st_elseif:
   997  5afd a90100             	lda #1
   998  5b00 8518               	sta d6
   999  5b02 641a               	stz d6+2
  1000  5b04 4c8429             	jmp skipblock
  1001                          
  1002                          ; ---------------------------------------------------------------- ON ERROR, RESUME, ERROR
  1003                          
  1004                          ; ON ERROR GOTO line (0 = off)
  1005                          st_onerror:
  1006  5b07 e634d002e636       	+INC32 a5
  1007  5b0d 20c058             	jsr df_peek
  1008  5b10 c98800             	cmp #TK_GOTO
  1009  5b13 d04a               	bne @sn
  1010  5b15 e634d002e636       	+INC32 a5
  1011  5b1b 202e06             	jsr jumpline
  1012  5b1e a5000502           	+TST32 d0
  1013  5b22 f01a               	beq @off
  1014  5b24 a00807a5009738c8...	+STD32 d0,D_ONERR
  1015  5b31 a9ff00             	lda #$ff
  1016  5b34 a02e07e2209738c2...	+STDB D_ONERRF
  1017  5b3d 60                 	rts
  1018                          @off:
  1019  5b3e a02e07e220a90097...	+CLRDB D_ONERRF
  1020  5b49 a02f07b73829ff00   	+LDDB D_INERR
  1021  5b51 f00b               	beq @r
  1022                          	; inside the handler: stop with the error after all
  1023  5b53 20655b             	jsr df_rsm
  1024  5b56 a02c07b738         	+LDD D_ERRCODE
  1025  5b5b 4ce91d             	jmp error
  1026                          @r:
  1027  5b5e 60                 	rts
  1028                          @sn:
  1029  5b5f a900004ce91d       	+ERROR E_SN
  1030                          
  1031                          ; leave the handler: back in the line of the error -> A0 = its statement
  1032                          df_rsm:
  1033  5b65 a02f07e220a90097...	+CLRDB D_INERR
  1034  5b70 a20c07             	ldx #D_ERRLIN
  1035  5b73 a02800             	ldy #D_CURLIN
  1036  5b76 203758             	jsr df_dd
  1037  5b79 a01007b7388520c8...	+LDD32 D_ERRSTMT,a0
  1038  5b86 60                 	rts
  1039                          
  1040                          ; RESUME [0 | NEXT | line]
  1041                          st_resume:
  1042  5b87 a02f07b73829ff00   	+LDDB D_INERR
  1043  5b8f f04c               	beq @rw
  1044  5b91 20c058             	jsr df_peek
  1045  5b94 f026               	beq @same
  1046  5b96 c93a00             	cmp #':'
  1047  5b99 f021               	beq @same
  1048  5b9b c9a200             	cmp #TK_ELSE
  1049  5b9e f01c               	beq @same
  1050  5ba0 c98200             	cmp #TK_NEXT
  1051  5ba3 f01c               	beq @next
  1052  5ba5 202e06             	jsr jumpline
  1053  5ba8 a5000502           	+TST32 d0
  1054  5bac f00e               	beq @same
  1055  5bae a02f07e220a90097...	+CLRDB D_INERR
  1056  5bb9 4cd41d             	jmp goline
  1057                          @same:
  1058  5bbc 20655b             	jsr df_rsm
  1059  5bbf 8006               	bra @go
  1060                          @next:
  1061  5bc1 20655b             	jsr df_rsm
  1062  5bc4 205b10             	jsr skipstmt
  1063                          @go:
  1064  5bc7 a5208534a5228536   	+MOV32 a0,a5
  1065  5bcf a05800e220a90097...	+CLRDB D_SLIF
  1066  5bda 4c151b             	jmp newstmt
  1067                          @rw:
  1068  5bdd a916004ce91d       	+ERROR E_RW
  1069                          
  1070                          ; ERROR n: cause error n (1-255)
  1071                          st_error:
  1072  5be3 a0fc01             	ldy #D_PMWHAT			; ERROR 41 has no range to show
  1073  5be6 a90000             	lda #0
  1074  5be9 9738               	sta [a6],y
  1075  5beb c8                 	iny
  1076  5bec c8                 	iny
  1077  5bed 9738               	sta [a6],y
  1078  5bef 207759             	jsr df_eint
  1079  5bf2 a506               	lda d1+2
  1080  5bf4 d030               	bne @fc
  1081  5bf6 a504               	lda d1
  1082  5bf8 f02c               	beq @fc
  1083  5bfa c90001             	cmp #256
  1084  5bfd b027               	bcs @fc
  1085  5bff a20000             	ldx #0
  1086                          @l:
  1087  5c02 bd9322             	lda gwnum,x
  1088  5c05 29ff00             	and #$00ff
  1089  5c08 c504               	cmp d1
  1090  5c0a f016               	beq @e
  1091  5c0c e8                 	inx
  1092  5c0d e02e00             	cpx #E_LAST+1
  1093  5c10 90f0               	bcc @l
  1094  5c12 a02407a5049738c8...	+STD32 d1,D_ERRNUM
  1095  5c1f a21700             	ldx #E_UP
  1096                          @e:
  1097  5c22 8a                 	txa
  1098  5c23 4ce91d             	jmp error
  1099                          @fc:
  1100  5c26 4c8159             	jmp df_fc
  1101                          
  1102                          fn_err:
  1103  5c29 a02407             	ldy #D_ERRNUM
  1104  5c2c 8003               	bra +
  1105                          fn_erl:
  1106  5c2e a02807             	ldy #D_ERRLINE
  1107  5c31 b738               +	lda [a6],y
  1108  5c33 8504               	sta d1
  1109  5c35 c8                 	iny
  1110  5c36 c8                 	iny
  1111  5c37 b738               	lda [a6],y
  1112  5c39 8506               	sta d1+2
  1113  5c3b 64006402           	+CLR32 d0
  1114  5c3f 4c8082             	jmp setint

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
    24  5c42 e634d002e636       	+INC32 a5
    25  5c48 a0f807b73829ff00   	+LDDB D_FOUT			; (as evalp)
    26  5c50 48                 	pha
    27  5c51 a0f807e220a90097...	+CLRDB D_FOUT
    28  5c5c 20d881             	jsr evalstr
    29  5c5f 68                 	pla
    30  5c60 a0f807e2209738c2...	+STDB D_FOUT
    31  5c69 a08400b7388540c8...	+LDD32 D_VA+4, t0
    32  5c76 a01807a5409738c8...	+STD32 t0, D_UFMT
    33  5c83 a08800b7388540c8...	+LDD32 D_VA+8, t0
    34  5c90 a01c07a5409738c8...	+STD32 t0, D_UFLEN
    35  5c9d a5400542           	+TST32 t0
    36  5ca1 d006               	bne +
    37  5ca3 a906004ce91d       	+ERROR E_FC
    38  5ca9 a02007a900009738...+	+CLRD32 D_UPOS
    39  5cb5 a03007e220a90097...	+CLRDB D_UNL
    40  5cc0 20615d             	jsr us_peek
    41  5cc3 c93b00             	cmp #';'
    42  5cc6 f00b               	beq @s
    43  5cc8 c92c00             	cmp #','
    44  5ccb f006               	beq @s
    45  5ccd a900004ce91d       	+ERROR E_SN
    46                          @s:
    47  5cd3 e634d002e636       	+INC32 a5
    48                          @item:
    49  5cd9 20615d             	jsr us_peek
    50  5cdc f06a               	beq @fin
    51  5cde c93a00             	cmp #':'
    52  5ce1 f065               	beq @fin
    53  5ce3 c9a200             	cmp #TK_ELSE
    54  5ce6 f060               	beq @fin
    55  5ce8 a90100             	lda #1				; print up to the next field, going round if need be
    56  5ceb 8500               	sta d0
    57  5ced 20735d             	jsr ufield
    58  5cf0 20d830             	jsr evalp
    59  5cf3 a03107b73829ff00   	+LDDB D_UTYPE
    60  5cfb c90100             	cmp #1
    61  5cfe f00f               	beq @num
    62  5d00 a08000b738         	+LDD D_VA
    63  5d05 c90300             	cmp #T_STR
    64  5d08 d051               	bne @tm
    65  5d0a 20d65f             	jsr ustr
    66  5d0d 800d               	bra @sep
    67                          @num:
    68  5d0f a08000b738         	+LDD D_VA
    69  5d14 c90300             	cmp #T_STR
    70  5d17 f042               	beq @tm
    71  5d19 205460             	jsr unum
    72                          @sep:
    73  5d1c a03007e220a90097...	+CLRDB D_UNL
    74  5d27 20615d             	jsr us_peek
    75  5d2a c93b00             	cmp #';'
    76  5d2d f005               	beq @more
    77  5d2f c92c00             	cmp #','
    78  5d32 d014               	bne @fin
    79                          @more:
    80  5d34 e634d002e636       	+INC32 a5
    81  5d3a a9ff00             	lda #$ff
    82  5d3d a03007e2209738c2...	+STDB D_UNL
    83  5d46 8091               	bra @item
    84                          @fin:
    85  5d48 6400               	stz d0				; the text after the last field
    86  5d4a 20735d             	jsr ufield
    87  5d4d a03007b73829ff00   	+LDDB D_UNL
    88  5d55 d003               	bne @r
    89  5d57 20300e             	jsr crlf
    90                          @r:
    91  5d5a 60                 	rts
    92                          @tm:
    93  5d5b a903004ce91d       	+ERROR E_TM
    94                          
    95                          ; peek, then A = the character (high byte 0), Z set at the end of the line
    96                          us_peek:
    97  5d61 20ea0f             	jsr peek
    98  5d64 a500               	lda d0
    99  5d66 29ff00             	and #$00ff
   100  5d69 60                 	rts
   101                          
   102                          ; D_UPOS = D_UPOS + 1 -> A (the format is at most 65535 bytes: the high word stays 0)
   103                          us_incpos:
   104  5d6a a02007             	ldy #D_UPOS
   105  5d6d b738               	lda [a6],y
   106  5d6f 1a                 	inc
   107  5d70 9738               	sta [a6],y
   108  5d72 60                 	rts
   109                          
   110                          ; print the format's text from D_UPOS up to the next field and read that field into D_U...
   111                          ; D0 = 1: go round to the start at the end (there must be a field somewhere); 0: stop at
   112                          ; the end
   113                          ufield:
   114  5d73 a500               	lda d0
   115  5d75 8510               	sta d4
   116  5d77 6414               	stz d5				; went round already
   117  5d79 a01807b7388528c8...	+LDD32 D_UFMT, a2
   118                          @l:
   119  5d86 a02007b738         	+LDD D_UPOS
   120  5d8b 850c               	sta d3
   121  5d8d a01c07             	ldy #D_UFLEN
   122  5d90 d738               	cmp [a6],y
   123  5d92 9018               	bcc @c
   124  5d94 a510               	lda d4
   125  5d96 f052               	beq @none
   126  5d98 a514               	lda d5
   127  5d9a d05a               	bne @fc
   128  5d9c e614               	inc d5
   129  5d9e a02007a900009738...	+CLRD32 D_UPOS
   130  5daa 80da               	bra @l
   131                          @c:
   132  5dac 18                 	clc				; A0 = the format + D_UPOS
   133  5dad a528               	lda a2
   134  5daf 650c               	adc d3
   135  5db1 8520               	sta a0
   136  5db3 a52a               	lda a2+2
   137  5db5 690000             	adc #0
   138  5db8 8522               	sta a0+2
   139  5dba 20125e             	jsr ustart			; a field here?
   140  5dbd a03107b73829ff00   	+LDDB D_UTYPE
   141  5dc5 d02e               	bne @r
   142  5dc7 a72029ff00         	+GETC a0
   143  5dcc c95f00             	cmp #'_'			; _ prints the next character as it is
   144  5dcf d00f               	bne @p
   145  5dd1 206a5d             	jsr us_incpos
   146  5dd4 a01c07             	ldy #D_UFLEN
   147  5dd7 d738               	cmp [a6],y
   148  5dd9 b0ab               	bcs @l
   149  5ddb a00100             	ldy #1
   150  5dde b720               	lda [a0],y
   151                          @p:
   152  5de0 8500               	sta d0
   153  5de2 20930d             	jsr putc
   154  5de5 206a5d             	jsr us_incpos
   155  5de8 809c               	bra @l
   156                          @none:
   157  5dea a03107e220a90097...	+CLRDB D_UTYPE
   158                          @r:
   159  5df5 60                 	rts
   160                          @fc:
   161  5df6 a906004ce91d       	+ERROR E_FC
   162                          
   163                          ; D_UTYPE = A, D_UPOS = D_UPOS + Y
   164                          us_settype:
   165  5dfc 8482               	sty us_tmp
   166  5dfe a03107e2209738c2...	+STDB D_UTYPE
   167  5e07 a02007             	ldy #D_UPOS
   168  5e0a b738               	lda [a6],y
   169  5e0c 18                 	clc
   170  5e0d 6582               	adc us_tmp
   171  5e0f 9738               	sta [a6],y
   172  5e11 60                 	rts
   173                          
   174                          ; is there a field at A0 (position D_UPOS)? sets D_UTYPE (0 = no) and moves D_UPOS past it
   175                          ; (Y below is the 68000's A3 - A0, us_rem is A1 - A0)
   176                          ustart:
   177  5e12 a03107e220a90097...	+CLRDB D_UTYPE
   178  5e1d a01c07             	ldy #D_UFLEN
   179  5e20 b738               	lda [a6],y
   180  5e22 a02007             	ldy #D_UPOS
   181  5e25 38                 	sec
   182  5e26 f738               	sbc [a6],y
   183  5e28 8580               	sta us_rem
   184  5e2a a72029ff00         	+GETC a0
   185  5e2f c92100             	cmp #'!'
   186  5e32 d005               	bne @bs
   187  5e34 a90200             	lda #2
   188  5e37 8008               	bra @one
   189                          @bs:
   190  5e39 c92600             	cmp #'&'
   191  5e3c d008               	bne @bk
   192  5e3e a90400             	lda #4
   193                          @one:
   194  5e41 a00100             	ldy #1
   195  5e44 80b6               	bra us_settype
   196                          @bk:
   197  5e46 c95c00             	cmp #92				; backslash
   198  5e49 d023               	bne @n
   199  5e4b a00100             	ldy #1
   200                          @bl:
   201  5e4e 20795f             	jsr us_chr
   202  5e51 b01a               	bcs @no				; no closing \: just text
   203  5e53 c92000             	cmp #' '
   204  5e56 d003               	bne @be
   205  5e58 c8                 	iny
   206  5e59 80f3               	bra @bl
   207                          @be:
   208  5e5b c95c00             	cmp #92
   209  5e5e d00d               	bne @no
   210  5e60 c8                 	iny
   211  5e61 98                 	tya
   212  5e62 a040079738         	+STD D_UWID
   213  5e67 a8                 	tay
   214  5e68 a90300             	lda #3
   215  5e6b 808f               	bra us_settype
   216                          @no:
   217  5e6d 60                 	rts
   218                          @n:
   219                          	; a number field? + # . $$ ** **$
   220  5e6e a20c00             	ldx #12
   221  5e71 7484               -	stz us_f,x			; UBEF UDIG UDEC UPT UCOMMA UPLUS UTRAIL USTAR UDOLLAR UEXP
   222  5e73 ca                 	dex
   223  5e74 ca                 	dex
   224  5e75 10fa               	bpl -
   225  5e77 a00000             	ldy #0
   226  5e7a c92b00             	cmp #'+'
   227  5e7d d00e               	bne @st
   228                          	; + only starts a field if # or . (then #) or $$ or ** follows
   229  5e7f c8                 	iny
   230  5e80 208d5f             	jsr us_numahead
   231  5e83 b0e8               	bcs @no
   232  5e85 a28c00             	ldx #us_plus
   233  5e88 20835f             	jsr us_setff
   234  5e8b e684               	inc us_bef
   235                          @st:
   236  5e8d 20c65f             	jsr us_is2star
   237  5e90 d018               	bne @dl
   238  5e92 a28e00             	ldx #us_star
   239  5e95 20835f             	jsr us_setff
   240  5e98 e684               	inc us_bef
   241  5e9a e684               	inc us_bef
   242  5e9c c8                 	iny
   243  5e9d c8                 	iny
   244  5e9e 20795f             	jsr us_chr
   245  5ea1 b02c               	bcs @digs
   246  5ea3 c92400             	cmp #'$'
   247  5ea6 d027               	bne @digs
   248  5ea8 8015               	bra @dol1
   249                          @dl:
   250  5eaa 20795f             	jsr us_chr
   251  5ead c92400             	cmp #'$'
   252  5eb0 d018               	bne @digs0
   253  5eb2 c8                 	iny
   254  5eb3 20795f             	jsr us_chr
   255  5eb6 b0b5               	bcs @no
   256  5eb8 c92400             	cmp #'$'
   257  5ebb d0b0               	bne @no
   258  5ebd e684               	inc us_bef
   259                          @dol1:
   260  5ebf a28f00             	ldx #us_dollar
   261  5ec2 20835f             	jsr us_setff
   262  5ec5 e684               	inc us_bef
   263  5ec7 c8                 	iny
   264  5ec8 8005               	bra @digs
   265                          @digs0:
   266                          	; it has to start with # or .#
   267  5eca 208d5f             	jsr us_numahead
   268  5ecd b09e               	bcs @no
   269                          @digs:
   270  5ecf 20795f             	jsr us_chr
   271  5ed2 9003               	bcc +
   272  5ed4 828700             	brl @end
   273  5ed7 c92300             +	cmp #'#'
   274  5eda d007               	bne @cm
   275  5edc e684               	inc us_bef
   276  5ede e686               	inc us_dig
   277  5ee0 c8                 	iny
   278  5ee1 80ec               	bra @digs
   279                          @cm:
   280  5ee3 c92c00             	cmp #','
   281  5ee6 d00f               	bne @pt
   282  5ee8 a584               	lda us_bef			; a comma only counts inside the digits
   283  5eea f072               	beq @end
   284  5eec a28b00             	ldx #us_comma
   285  5eef 20835f             	jsr us_setff
   286  5ef2 e684               	inc us_bef
   287  5ef4 c8                 	iny
   288  5ef5 80d8               	bra @digs
   289                          @pt:
   290  5ef7 c92e00             	cmp #'.'
   291  5efa d016               	bne @ex
   292  5efc a28a00             	ldx #us_pt
   293  5eff 20835f             	jsr us_setff
   294  5f02 c8                 	iny
   295                          @dd:
   296  5f03 20795f             	jsr us_chr
   297  5f06 b056               	bcs @end
   298  5f08 c92300             	cmp #'#'
   299  5f0b d005               	bne @ex
   300  5f0d e688               	inc us_dec
   301  5f0f c8                 	iny
   302  5f10 80f1               	bra @dd
   303                          @ex:
   304                          	; ^^^^
   305  5f12 98                 	tya
   306  5f13 18                 	clc
   307  5f14 690400             	adc #4
   308  5f17 c580               	cmp us_rem
   309  5f19 f002               	beq +
   310  5f1b b01c               	bcs @tr
   311  5f1d bb                 +	tyx
   312  5f1e b720               	lda [a0],y
   313  5f20 c95e5e             	cmp #'^'+'^'*256
   314  5f23 d013               	bne @tr0
   315  5f25 c8                 	iny
   316  5f26 c8                 	iny
   317  5f27 b720               	lda [a0],y
   318  5f29 c95e5e             	cmp #'^'+'^'*256
   319  5f2c d00a               	bne @tr0
   320  5f2e a29000             	ldx #us_exp
   321  5f31 20835f             	jsr us_setff
   322  5f34 c8                 	iny
   323  5f35 c8                 	iny
   324  5f36 8001               	bra @tr
   325                          @tr0:
   326  5f38 9b                 	txy
   327                          @tr:
   328  5f39 20795f             	jsr us_chr
   329  5f3c b020               	bcs @end
   330  5f3e c92d00             	cmp #'-'
   331  5f41 d005               	bne @tp
   332  5f43 a90100             	lda #1
   333  5f46 800f               	bra @tset
   334                          @tp:
   335  5f48 c92b00             	cmp #'+'
   336  5f4b d011               	bne @end
   337  5f4d a58c               	lda us_plus
   338  5f4f 29ff00             	and #$00ff
   339  5f52 d00a               	bne @end
   340  5f54 a90200             	lda #2
   341                          @tset:
   342  5f57 a28d00             	ldx #us_trail
   343  5f5a 20865f             	jsr us_setb
   344  5f5d c8                 	iny
   345                          @end:
   346  5f5e a20000             	ldx #0				; the field's description to D_UBEF..D_UEXP
   347  5f61 5a                 	phy
   348  5f62 a03207             	ldy #D_UBEF
   349  5f65 b584               -	lda us_f,x
   350  5f67 9738               	sta [a6],y
   351  5f69 e8                 	inx
   352  5f6a e8                 	inx
   353  5f6b c8                 	iny
   354  5f6c c8                 	iny
   355  5f6d e00e00             	cpx #14
   356  5f70 d0f3               	bne -
   357  5f72 7a                 	ply
   358  5f73 a90100             	lda #1
   359  5f76 4cfc5d             	jmp us_settype
   360                          
   361                          ; the format byte at A0+Y -> A (carry clear), or carry set at the end of the format
   362                          us_chr:
   363  5f79 c480               	cpy us_rem
   364  5f7b b005               	bcs +
   365  5f7d b720               	lda [a0],y
   366  5f7f 29ff00             	and #$00ff
   367  5f82 60                 +	rts
   368                          
   369                          ; the byte at direct page X = $ff (us_setff) or A (us_setb)
   370                          us_setff:
   371  5f83 a9ff00             	lda #$ff
   372                          us_setb:
   373  5f86 e220               	+A8
   374  5f88 9500               	sta 0,x
   375  5f8a c220               	+A16
   376  5f8c 60                 	rts
   377                          
   378                          ; does a number field start at A0+Y? (# or .# or $$ or **) carry clear if so. keeps Y
   379                          us_numahead:
   380  5f8d 5a                 	phy
   381  5f8e 20795f             	jsr us_chr
   382  5f91 b02d               	bcs @nah
   383  5f93 c92300             	cmp #'#'
   384  5f96 f02b               	beq @yes
   385  5f98 c92e00             	cmp #'.'
   386  5f9b d00d               	bne @na2
   387  5f9d c8                 	iny
   388  5f9e 20795f             	jsr us_chr
   389  5fa1 b01d               	bcs @nah
   390  5fa3 c92300             	cmp #'#'
   391  5fa6 f01b               	beq @yes
   392  5fa8 8016               	bra @nah
   393                          @na2:
   394  5faa c92400             	cmp #'$'
   395  5fad f005               	beq @na3
   396  5faf c92a00             	cmp #'*'
   397  5fb2 d00c               	bne @nah
   398                          @na3:
   399  5fb4 8582               	sta us_tmp
   400  5fb6 c8                 	iny
   401  5fb7 20795f             	jsr us_chr
   402  5fba b004               	bcs @nah
   403  5fbc c582               	cmp us_tmp
   404  5fbe f003               	beq @yes
   405                          @nah:
   406  5fc0 7a                 	ply
   407  5fc1 38                 	sec
   408  5fc2 60                 	rts
   409                          @yes:
   410  5fc3 7a                 	ply
   411  5fc4 18                 	clc
   412  5fc5 60                 	rts
   413                          
   414                          ; ** at A0+Y? Z set if so. keeps Y
   415                          us_is2star:
   416  5fc6 98                 	tya
   417  5fc7 1a                 	inc
   418  5fc8 c580               	cmp us_rem
   419  5fca b006               	bcs +
   420  5fcc b720               	lda [a0],y
   421  5fce c92a2a             	cmp #'*'+'*'*256
   422  5fd1 60                 	rts
   423  5fd2 a90100             +	lda #1
   424  5fd5 60                 	rts
   425                          
   426                          ; print the string VA in the field just read
   427                          ustr:
   428  5fd6 a08400b7388520c8...	+LDD32 D_VA+4, a0
   429  5fe3 a08800b7388504c8...	+LDD32 D_VA+8, d1
   430  5ff0 a03107b73829ff00   	+LDDB D_UTYPE
   431  5ff8 c90400             	cmp #4
   432  5ffb d003               	bne +
   433  5ffd 4cc70e             	jmp putn			; & all of it
   434  6000 a20100             +	ldx #1				; ! one character
   435  6003 c90200             	cmp #2
   436  6006 f006               	beq @w
   437  6008 a04007b738         	+LDD D_UWID
   438  600d aa                 	tax
   439                          @w:
   440  600e 8608               	stx d2
   441  6010 640a               	stz d2+2
   442  6012 a50ac506d004a508...	+CMP32 d1, d2			; D1 <= D2: all of it
   443  601c b008               	bcs @p
   444  601e a5088504a50a8506   	+MOV32 d2, d1
   445                          @p:
   446  6026 38a508e5048508a5...	+SUB32 d1, d2			; padding
   447  6033 d408               	pei (d2)
   448  6035 20c70e             	jsr putn
   449  6038 68                 	pla
   450  6039 8508               	sta d2
   451                          @sp:
   452  603b a508               	lda d2
   453  603d f007               	beq @r
   454  603f 20350e             	jsr space
   455  6042 c608               	dec d2
   456  6044 80f5               	bra @sp
   457                          @r:
   458  6046 60                 	rts
   459                          
   460                          ; A (low byte) to (A1)+, for unum. keeps X and Y
   461                          us_out:
   462  6047 e220               	+A8
   463  6049 8724               	sta [a1]
   464  604b c220               	+A16
   465  604d e624d002e626       	+INC32 a1
   466  6053 60                 	rts
   467                          
   468                          ; print the number VA in the field just read
   469                          unum:
   470  6054 18a5386980008520...	+LEAD D_VA, a0
   471  6063 200b77             	jsr toflt
   472  6066 a20000             	ldx #0				; the float to FPACC (both little endian)
   473  6069 a08400             	ldy #D_VA+4
   474  606c b738               -	lda [a6],y
   475  606e 9fe0fc1b           	sta FPACC,x
   476  6072 c8                 	iny
   477  6073 c8                 	iny
   478  6074 e8                 	inx
   479  6075 e8                 	inx
   480  6076 e00a00             	cpx #10
   481  6079 d0f1               	bne -
   482  607b e220               	+A8
   483  607d a920               	lda #X
   484  607f 8f53fc1b           	sta FP_CLASS
   485  6083 c220               	+A16
   486  6085 afbffc1b           	lda FPCOND
   487  6089 290200             	and #2
   488  608c 851c               	sta d7				; D7 = negative
   489  608e 641e               	stz d7+2
   490  6090 e220               	+A8
   491  6092 a922               	lda #X+2			; |x|
   492  6094 8f52fc1b           	sta FP_FUNC
   493  6098 c220               	+A16
   494  609a a03e07b73829ff00   	+LDDB D_UEXP
   495  60a2 aa                 	tax
   496  60a3 a03607b738         	+LDD D_UDEC
   497  60a8 c91400             	cmp #20
   498  60ab 9003               	bcc +
   499  60ad a91300             	lda #19
   500  60b0 092000             +	ora #X
   501  60b3 e220               	+A8
   502  60b5 e00000             	cpx #0
   503  60b8 d006               	bne @e
   504  60ba 8f55fc1b           	sta FP_TOAF
   505  60be 8004               	bra @t
   506                          @e:
   507  60c0 8f56fc1b           	sta FP_TOAE
   508                          @t:
   509  60c4 afbffc1b           	lda FPCOND
   510  60c8 c220               	+A16
   511  60ca 292000             	and #$20
   512  60cd f003               	beq +
   513  60cf 824f01             	brl @over
   514                          +	; the digits before the point (or the mantissa's one digit), then the rest
   515  60d2 a20000             	ldx #0				; integer digits
   516  60d5 a04001             	ldy #D_SCRATCH
   517  60d8 e220               	+A8
   518                          @i:
   519  60da bfc0fc1b           	lda FPASCII,x
   520  60de f00e               	beq @ie
   521  60e0 c92e               	cmp #'.'
   522  60e2 f00a               	beq @ie
   523  60e4 c945               	cmp #'E'
   524  60e6 f006               	beq @ie
   525  60e8 9738               	sta [a6],y
   526  60ea e8                 	inx
   527  60eb c8                 	iny
   528  60ec 80ec               	bra @i
   529                          @ie:
   530  60ee c220               	+A16
   531  60f0 860c               	stx d3
   532  60f2 8a                 	txa				; A4 = the rest: .digits and/or E+nn
   533  60f3 18                 	clc
   534  60f4 69c0fc             	adc #FPASCII & $ffff
   535  60f7 8530               	sta a4
   536  60f9 a91b00             	lda #FPASCII >> 16
   537  60fc 8532               	sta a4+2
   538                          	; "0" with no # before the point prints nothing there
   539  60fe e00100             	cpx #1
   540  6101 d016               	bne @bl
   541  6103 a04001b73829ff00   	+LDDB D_SCRATCH
   542  610b c93000             	cmp #'0'
   543  610e d009               	bne @bl
   544  6110 a03407b738         	+LDD D_UDIG
   545  6115 d002               	bne @bl
   546  6117 640c               	stz d3
   547                          @bl:
   548                          	; build the left part at D_NUMBUF: sign, $, digits with commas
   549  6119 18a5386900018524...	+LEAD D_NUMBUF, a1
   550  6128 a03a07b73829ff00   	+LDDB D_UPLUS
   551  6130 f00f               	beq @ns
   552  6132 a92b00             	lda #'+'
   553  6135 a61c               	ldx d7
   554  6137 f003               	beq @ps
   555  6139 a92d00             	lda #'-'
   556                          @ps:
   557  613c 204760             	jsr us_out
   558  613f 8014               	bra @dol
   559                          @ns:
   560  6141 a03b07b73829ff00   	+LDDB D_UTRAIL
   561  6149 d00a               	bne @dol
   562  614b a51c               	lda d7
   563  614d f006               	beq @dol
   564  614f a92d00             	lda #'-'
   565  6152 204760             	jsr us_out
   566                          @dol:
   567  6155 a03d07b73829ff00   	+LDDB D_UDOLLAR
   568  615d f006               	beq @dg
   569  615f a92400             	lda #'$'
   570  6162 204760             	jsr us_out
   571                          @dg:
   572  6165 a03907b73829ff00   	+LDDB D_UCOMMA
   573  616d 8544               	sta t1
   574  616f a50c               	lda d3
   575  6171 8510               	sta d4				; digits left
   576  6173 a04001             	ldy #D_SCRATCH
   577  6176 8020               	bra @de
   578                          @dl:
   579  6178 b738               	lda [a6],y
   580  617a c8                 	iny
   581  617b 204760             	jsr us_out
   582  617e c610               	dec d4
   583  6180 f016               	beq @de
   584  6182 a544               	lda t1
   585  6184 f012               	beq @de
   586  6186 a510               	lda d4				; a comma when the digits left are a multiple of 3
   587  6188 38                 	sec
   588  6189 e90300             -	sbc #3
   589  618c f004               	beq +
   590  618e b0f9               	bcs -
   591  6190 8006               	bra @de
   592  6192 a92c00             +	lda #','
   593  6195 204760             	jsr us_out
   594                          @de:
   595  6198 a510               	lda d4
   596  619a d0dc               	bne @dl
   597                          	; pad to the width
   598  619c a524               	lda a1
   599  619e 38                 	sec
   600  619f e538               	sbc a6
   601  61a1 38                 	sec
   602  61a2 e90001             	sbc #D_NUMBUF
   603  61a5 8540               	sta t0				; length
   604  61a7 a90000             	lda #0
   605  61aa 204760             	jsr us_out
   606  61ad a03207b738         	+LDD D_UBEF
   607  61b2 38                 	sec
   608  61b3 e540               	sbc t0
   609  61b5 b00b               	bcs @pad
   610  61b7 a92500             	lda #'%'			; too wide: % and all of it
   611  61ba 8500               	sta d0
   612  61bc 20930d             	jsr putc
   613  61bf a90000             	lda #0
   614                          @pad:
   615  61c2 8508               	sta d2
   616  61c4 a22000             	ldx #' '
   617  61c7 a03c07b73829ff00   	+LDDB D_USTAR
   618  61cf f003               	beq +
   619  61d1 a22a00             	ldx #'*'
   620  61d4 8600               +	stx d0
   621                          @pl:
   622  61d6 a508               	lda d2
   623  61d8 f007               	beq @pp
   624  61da 20930d             	jsr putc
   625  61dd c608               	dec d2
   626  61df 80f5               	bra @pl
   627                          @pp:
   628  61e1 18a5386900018520...	+LEAD D_NUMBUF, a0
   629  61f0 207c0e             	jsr puts
   630                          	; the point, the decimals and the exponent
   631  61f3 a5308520a5328522   	+MOV32 a4, a0
   632  61fb 207c0e             	jsr puts
   633                          	; a trailing sign
   634  61fe a03b07b73829ff00   	+LDDB D_UTRAIL
   635  6206 f018               	beq @r
   636  6208 aa                 	tax
   637  6209 a92d00             	lda #'-'
   638  620c a41c               	ldy d7
   639  620e d00b               	bne @tc
   640  6210 a92000             	lda #' '
   641  6213 e00200             	cpx #2
   642  6216 d003               	bne @tc
   643  6218 a92b00             	lda #'+'
   644                          @tc:
   645  621b 8500               	sta d0
   646  621d 4c930d             	jmp putc
   647                          @r:
   648  6220 60                 	rts
   649                          @over:
   650  6221 a92500             	lda #'%'			; doesn't fit at all
   651  6224 8500               	sta d0
   652  6226 20930d             	jsr putc
   653  6229 20cb79             	jsr numtext
   654  622c 4c7c0e             	jmp puts
   655                          
   656                          ; ---------------------------------------------------------------- RENUM
   657                          
   658                          ; RENUM [new [, from [, step]]]: renumber the lines from line "from" on (default: all),
   659                          ; starting at new (default 10), step apart (default 10), and change the line numbers in
   660                          ; GOTO, GOSUB, THEN, ELSE, ON ... GOTO/GOSUB, RESTORE, RUN and RESUME to match
   661                          st_renum:
   662  622f a90000             	lda #0				; D_RNEW, D_RFROM, D_RSTEP
   663  6232 a04407             	ldy #D_RNEW
   664  6235 9738               -	sta [a6],y
   665  6237 c8                 	iny
   666  6238 c8                 	iny
   667  6239 c05007             	cpy #D_RNEW+12
   668  623c d0f7               	bne -
   669  623e a90a00             	lda #10
   670  6241 a04407             	ldy #D_RNEW
   671  6244 9738               	sta [a6],y
   672  6246 a04c07             	ldy #D_RSTEP
   673  6249 9738               	sta [a6],y
   674  624b a94407             	lda #D_RNEW
   675  624e 8508               	sta d2
   676  6250 209a63             	jsr us_optnum
   677  6253 d02d               	bne @go
   678  6255 e634d002e636       	+INC32 a5
   679  625b a94807             	lda #D_RFROM
   680  625e 8508               	sta d2
   681  6260 209a63             	jsr us_optnum
   682  6263 d01d               	bne @go
   683  6265 e634d002e636       	+INC32 a5
   684  626b 20b505             	jsr linenum
   685  626e a5000502           	+TST32 d0
   686  6272 d006               	bne +
   687  6274 a906004ce91d       	+ERROR E_FC
   688  627a a94c07             +	lda #D_RSTEP
   689  627d 8508               	sta d2
   690  627f 20b463             	jsr us_stnum
   691                          @go:
   692                          	; the line before "from" has to stay below the new numbers, and the last new number
   693                          	; has to fit
   694  6282 64106412           	+CLR32 d4			; lines being renumbered
   695  6286 a9ffff             	lda #$ffff			; the line before "from" (none)
   696  6289 8514               	sta d5
   697  628b 8516               	sta d5+2
   698  628d 20c163             	jsr us_first
   699                          @c:
   700  6290 f020               	beq @ce
   701  6292 20e063             	jsr us_cmpfrom
   702  6295 b010               	bcs @in
   703  6297 a00200             	ldy #LNUM
   704  629a b720               	lda [a0],y
   705  629c 8514               	sta d5
   706  629e a00400             	ldy #LNUM+2
   707  62a1 b720               	lda [a0],y
   708  62a3 8516               	sta d5+2
   709  62a5 8006               	bra @cn
   710                          @in:
   711  62a7 e610d002e612       	+INC32 d4
   712                          @cn:
   713  62ad 20d263             	jsr us_next
   714  62b0 80de               	bra @c
   715                          @ce:
   716  62b2 a5100512           	+TST32 d4
   717  62b6 d003               	bne +
   718  62b8 82cd00             	brl @done
   719  62bb a514               +	lda d5
   720  62bd 2516               	and d5+2
   721  62bf c9ffff             	cmp #$ffff
   722  62c2 f019               	beq @lo
   723  62c4 a04407b7388540c8...	+LDD32 D_RNEW, t0
   724  62d1 a516c542d004a514...	+CMP32 t0, d5
   725  62db b062               	bcs @fc
   726                          @lo:
   727  62dd a5108500a5128502   	+MOV32 d4, d0
   728  62e5 a500d002c602c600   	+DEC32 d0
   729  62ed a04c07b7388504c8...	+LDD32 D_RSTEP, d1
   730  62fa 20fc77             	jsr umul32
   731  62fd a5000502           	+TST32 d0
   732  6301 d03c               	bne @fc
   733  6303 a04407b7388540c8...	+LDD32 D_RNEW, t0
   734  6310 18a50465408504a5...	+ADD32 t0, d1
   735  631d b020               	bcs @fc
   736  631f a504               	lda d1
   737  6321 2506               	and d1+2
   738  6323 c9ffff             	cmp #$ffff			; DIRECT
   739  6326 f017               	beq @fc
   740                          	; pass 1: the references (the line numbers aren't changed yet)
   741  6328 20c163             	jsr us_first
   742                          @p1:
   743  632b f018               	beq @p2
   744  632d d422d420           	+PUSH32 a0
   745  6331 209464             	jsr rnline
   746  6334 688520688522       	+POP32 a0
   747  633a 20d263             	jsr us_next
   748  633d 80ec               	bra @p1
   749                          @fc:
   750  633f a906004ce91d       	+ERROR E_FC
   751                          @p2:
   752                          	; pass 2: the line numbers
   753  6345 a04407b7388504c8...	+LDD32 D_RNEW, d1
   754  6352 20c163             	jsr us_first
   755                          @q:
   756  6355 f031               	beq @done
   757  6357 20e063             	jsr us_cmpfrom
   758  635a 9027               	bcc @qn
   759  635c a00200             	ldy #LNUM
   760  635f a504               	lda d1
   761  6361 9720               	sta [a0],y
   762  6363 c8                 	iny
   763  6364 c8                 	iny
   764  6365 a506               	lda d1+2
   765  6367 9720               	sta [a0],y
   766  6369 a04c07b7388540c8...	+LDD32 D_RSTEP, t0
   767  6376 18a50465408504a5...	+ADD32 t0, d1
   768                          @qn:
   769  6383 20d263             	jsr us_next
   770  6386 80cd               	bra @q
   771                          @done:
   772  6388 200c0d             	jsr clear_all
   773  638b a04000a900009738...	+CLRD32 D_CONTPTR
   774  6397 4c9104             	jmp ready
   775                          
   776                          ; an optional line number at A5 to the long at D2(A6), then Z set if a comma follows
   777                          us_optnum:
   778  639a 20615d             	jsr us_peek
   779  639d 203010             	jsr isdigit
   780  63a0 b009               	bcs +
   781  63a2 20b505             	jsr linenum
   782  63a5 20b463             	jsr us_stnum
   783  63a8 20ea0f             	jsr peek
   784  63ab a500               +	lda d0
   785  63ad 29ff00             	and #$00ff
   786  63b0 c92c00             	cmp #','
   787  63b3 60                 	rts
   788                          
   789                          ; the long at D2(A6) = D0
   790                          us_stnum:
   791  63b4 a408               	ldy d2
   792  63b6 a500               	lda d0
   793  63b8 9738               	sta [a6],y
   794  63ba c8                 	iny
   795  63bb c8                 	iny
   796  63bc a502               	lda d0+2
   797  63be 9738               	sta [a6],y
   798  63c0 60                 	rts
   799                          
   800                          ; A0 = the first program line, then as us_next
   801                          us_first:
   802  63c1 18a5386900408520...	+LEAD D_SIZE, a0
   803  63d0 800b               	bra +
   804                          ; A0 = the next line; A = its length word, Z set at the end of the program
   805                          us_next:
   806  63d2 18                 	clc
   807  63d3 a720               	lda [a0]
   808  63d5 6520               	adc a0
   809  63d7 8520               	sta a0
   810  63d9 9002               	bcc +
   811  63db e622               	inc a0+2
   812  63dd a720               +	lda [a0]
   813  63df 60                 	rts
   814                          
   815                          ; compare line A0's number with D_RFROM: carry set if LNUM(A0) >= D_RFROM. keeps X
   816                          us_cmpfrom:
   817  63e0 a00400             	ldy #LNUM+2
   818  63e3 b720               	lda [a0],y
   819  63e5 a04a07             	ldy #D_RFROM+2
   820  63e8 d738               	cmp [a6],y
   821  63ea d00a               	bne +
   822  63ec a00200             	ldy #LNUM
   823  63ef b720               	lda [a0],y
   824  63f1 a04807             	ldy #D_RFROM
   825  63f4 d738               	cmp [a6],y
   826  63f6 60                 +	rts
   827                          
   828                          ; the new number for old line D0 -> D1, carry set if there's no such line
   829                          rnmap:
   830  63f7 d40ad408           	+PUSH32 d2
   831  63fb d422d420           	+PUSH32 a0
   832  63ff 6408640a           	+CLR32 d2			; index among the renumbered lines
   833  6403 20c163             	jsr us_first
   834                          @l:
   835  6406 f064               	beq @no
   836  6408 a00200             	ldy #LNUM
   837  640b b720               	lda [a0],y
   838  640d c500               	cmp d0
   839  640f d04b               	bne @n
   840  6411 a00400             	ldy #LNUM+2
   841  6414 b720               	lda [a0],y
   842  6416 c502               	cmp d0+2
   843  6418 d042               	bne @n
   844  641a a5008504a5028506   	+MOV32 d0, d1			; found; it keeps its number if it's before "from"
   845  6422 20e063             	jsr us_cmpfrom
   846  6425 9032               	bcc @yes
   847  6427 a5088500a50a8502   	+MOV32 d2, d0
   848  642f a04c07b7388504c8...	+LDD32 D_RSTEP, d1
   849  643c 20f077             	jsr mul32lo
   850  643f a04407b7388504c8...	+LDD32 D_RNEW, d1
   851  644c 18a50465008504a5...	+ADD32 d0, d1
   852                          @yes:
   853  6459 18                 	clc
   854  645a 8011               	bra +
   855                          @n:
   856  645c 20e063             	jsr us_cmpfrom
   857  645f 9006               	bcc @nx
   858  6461 e608d002e60a       	+INC32 d2
   859                          @nx:
   860  6467 20d263             	jsr us_next
   861  646a 809a               	bra @l
   862                          @no:
   863  646c 38                 	sec
   864  646d 688520688522       +	+POP32 a0			; (POP32 keeps the carry)
   865  6473 68850868850a       	+POP32 d2
   866  6479 60                 	rts
   867                          
   868                          ; (A2)+ -> (A3)+ and A, Z set if it's 0
   869                          us_mv:
   870  647a a728               	lda [a2]
   871  647c 29ff00             	and #$00ff
   872  647f e628d002e62a       	+INC32 a2
   873                          ; A (low byte) -> (A3)+. keeps A and gives Z for it
   874                          us_st3:
   875  6485 aa                 	tax
   876  6486 e220               	+A8
   877  6488 872c               	sta [a3]
   878  648a c220               	+A16
   879  648c e62cd002e62e       	+INC32 a3
   880  6492 8a                 	txa
   881  6493 60                 	rts
   882                          
   883                          ; rewrite the references in line A0 (into D_CRUNCH, then back into the line)
   884                          rnline:
   885  6494 a5208530a5228532   	+MOV32 a0, a4			; the line
   886  649c 18                 	clc				; from
   887  649d a520               	lda a0
   888  649f 690600             	adc #LH
   889  64a2 8528               	sta a2
   890  64a4 a522               	lda a0+2
   891  64a6 690000             	adc #0
   892  64a9 852a               	sta a2+2
   893  64ab 18a538690003852c...	+LEAD D_CRUNCH, a3		; to
   894                          @l:
   895  64ba 207a64             	jsr us_mv
   896  64bd d003               	bne +
   897  64bf 82f701             	brl @end
   898  64c2 c92200             +	cmp #34
   899  64c5 f05a               	beq @str
   900  64c7 c98e00             	cmp #TK_REM
   901  64ca f064               	beq @raw
   902  64cc c9ac00             	cmp #TK_APOS
   903  64cf f05f               	beq @raw
   904  64d1 c98300             	cmp #TK_DATA
   905  64d4 f065               	beq @data
   906  64d6 c98800             	cmp #TK_GOTO
   907  64d9 f023               	beq @list
   908  64db c98c00             	cmp #TK_GOSUB
   909  64de f01e               	beq @list
   910  64e0 c9c100             	cmp #TK_THEN
   911  64e3 f014               	beq @one
   912  64e5 c9a200             	cmp #TK_ELSE
   913  64e8 f00f               	beq @one
   914  64ea c98b00             	cmp #TK_RESTORE
   915  64ed f00a               	beq @one
   916  64ef c98900             	cmp #TK_RUN
   917  64f2 f005               	beq @one
   918  64f4 c9bb00             	cmp #TK_RESUME
   919  64f7 d0c1               	bne @l
   920                          @one:
   921  64f9 206065             	jsr @num
   922  64fc 80bc               	bra @l
   923                          @list:
   924  64fe 206065             	jsr @num
   925  6501 b0b7               	bcs @l
   926                          @ll:
   927  6503 a728               	lda [a2]			; , another number (ON ... GOTO)
   928  6505 29ff00             	and #$00ff
   929  6508 c92000             	cmp #' '
   930  650b d005               	bne @lc
   931  650d 207a64             	jsr us_mv
   932  6510 80f1               	bra @ll
   933                          @lc:
   934  6512 c92c00             	cmp #','
   935  6515 d0a3               	bne @l
   936  6517 207a64             	jsr us_mv
   937  651a 206065             	jsr @num
   938  651d 90e4               	bcc @ll
   939  651f 8099               	bra @l
   940                          @str:
   941  6521 207a64             	jsr us_mv
   942  6524 d003               	bne +
   943  6526 829001             	brl @end
   944  6529 c92200             +	cmp #34
   945  652c d0f3               	bne @str
   946  652e 808a               	bra @l
   947                          @raw:
   948  6530 207a64             	jsr us_mv
   949  6533 d0fb               	bne @raw
   950  6535 828101             	brl @end
   951                          @tol:
   952  6538 827fff             	brl @l
   953                          @data:
   954  653b 6404               	stz d1
   955                          @dl:
   956  653d a728               	lda [a2]
   957  653f 29ff00             	and #$00ff
   958  6542 f0f4               	beq @tol
   959  6544 c92200             	cmp #34
   960  6547 d009               	bne @dq
   961  6549 aa                 	tax
   962  654a a504               	lda d1
   963  654c 490100             	eor #1
   964  654f 8504               	sta d1
   965  6551 8a                 	txa
   966                          @dq:
   967  6552 a604               	ldx d1
   968  6554 d005               	bne @dc
   969  6556 c93a00             	cmp #':'
   970  6559 f0dd               	beq @tol
   971                          @dc:
   972  655b 207a64             	jsr us_mv
   973  655e 80dd               	bra @dl
   974                          ; spaces, then a line number to change. carry set if there was no number
   975                          @num:
   976  6560 a728               	lda [a2]
   977  6562 29ff00             	and #$00ff
   978  6565 c92000             	cmp #' '
   979  6568 d005               	bne @nd
   980  656a 207a64             	jsr us_mv
   981  656d 80f1               	bra @num
   982                          @nd:
   983  656f 8500               	sta d0
   984  6571 203010             	jsr isdigit
   985  6574 9001               	bcc +
   986  6576 60                 	rts				; carry set: no number
   987                          +	; read it (an overflowing number is left alone)
   988  6577 a5288524a52a8526   	+MOV32 a2, a1
   989  657f 64006402           	+CLR32 d0
   990                          @nr:
   991  6583 a728               	lda [a2]
   992  6585 29ff00             	and #$00ff
   993  6588 38                 	sec
   994  6589 e93000             	sbc #'0'
   995  658c 9055               	bcc @ne
   996  658e c90a00             	cmp #10
   997  6591 b050               	bcs @ne
   998  6593 8504               	sta d1
   999  6595 e628d002e62a       	+INC32 a2
  1000  659b a502c99919d005a5...	+CMPI32 429496730, d0
  1001  65a7 b031               	bcs @nbig
  1002  65a9 a5008540a5028542   	+MOV32 d0, t0			; D0 = D0 * 10 + the digit
  1003  65b1 06002602           	+LSL32 d0
  1004  65b5 06002602           	+LSL32 d0
  1005  65b9 18a50065408500a5...	+ADD32 t0, d0
  1006  65c6 06002602           	+LSL32 d0
  1007  65ca 18                 	clc
  1008  65cb a500               	lda d0
  1009  65cd 6504               	adc d1
  1010  65cf 8500               	sta d0
  1011  65d1 a502               	lda d0+2
  1012  65d3 690000             	adc #0
  1013  65d6 8502               	sta d0+2
  1014  65d8 90a9               	bcc @nr
  1015                          @nbig:
  1016  65da a9ffff             	lda #$ffff
  1017  65dd 8500               	sta d0
  1018  65df 8502               	sta d0+2
  1019  65e1 80a0               	bra @nr
  1020                          @ne:
  1021  65e3 a5008514a5028516   	+MOV32 d0, d5
  1022  65eb 20f763             	jsr rnmap
  1023  65ee b039               	bcs @nf
  1024                          	; write the new number
  1025  65f0 64006402           	+CLR32 d0
  1026  65f4 d42ad428           	+PUSH32 a2
  1027  65f8 d42ed42c           	+PUSH32 a3
  1028  65fc d432d430           	+PUSH32 a4
  1029  6600 204f79             	jsr itoa
  1030  6603 688530688532       	+POP32 a4
  1031  6609 68852c68852e       	+POP32 a3
  1032  660f 68852868852a       	+POP32 a2
  1033                          @nw:
  1034  6615 a72029ff00         	+GETC a0
  1035  661a f00b               	beq @nok
  1036  661c 208564             	jsr us_st3
  1037  661f e620d002e622       	+INC32 a0
  1038  6625 80ee               	bra @nw
  1039                          @nok:
  1040  6627 18                 	clc
  1041  6628 60                 	rts
  1042                          @nf:
  1043                          	; no such line: leave it, and say so
  1044  6629 d426d424           	+PUSH32 a1
  1045  662d d42ad428           	+PUSH32 a2
  1046  6631 d42ed42c           	+PUSH32 a3
  1047  6635 d432d430           	+PUSH32 a4
  1048  6639 204d0e             	jsr pstr
  1049  663c 556e646566696e65...	!tx "Undefined line ",0
  1050  664c 64006402           	+CLR32 d0
  1051  6650 a5148504a5168506   	+MOV32 d5, d1
  1052  6658 20260f             	jsr pint
  1053  665b 204d0e             	jsr pstr
  1054  665e 20696e2000         	!tx " in ",0
  1055  6663 a301               	lda 1,s				; A4 again (pint can change it)
  1056  6665 8530               	sta a4
  1057  6667 a303               	lda 3,s
  1058  6669 8532               	sta a4+2
  1059  666b 64006402           	+CLR32 d0
  1060  666f a00200             	ldy #LNUM
  1061  6672 b730               	lda [a4],y
  1062  6674 8504               	sta d1
  1063  6676 a00400             	ldy #LNUM+2
  1064  6679 b730               	lda [a4],y
  1065  667b 8506               	sta d1+2
  1066  667d 20260f             	jsr pint
  1067  6680 20300e             	jsr crlf
  1068  6683 688530688532       	+POP32 a4
  1069  6689 68852c68852e       	+POP32 a3
  1070  668f 68852868852a       	+POP32 a2
  1071  6695 688524688526       	+POP32 a1
  1072                          @nc:
  1073  669b a526c52ad004a524...	+CMP32 a2, a1
  1074  66a5 b010               	bcs @nok2
  1075  66a7 a72429ff00         	+GETC a1
  1076  66ac 208564             	jsr us_st3
  1077  66af e624d002e626       	+INC32 a1
  1078  66b5 80e4               	bra @nc
  1079                          @nok2:
  1080  66b7 18                 	clc
  1081  66b8 60                 	rts
  1082                          @end:
  1083                          	; put it back in the line, which may be longer or shorter now
  1084  66b9 a52c               	lda a3
  1085  66bb 38                 	sec
  1086  66bc e538               	sbc a6
  1087  66be 38                 	sec
  1088  66bf e90003             	sbc #D_CRUNCH
  1089  66c2 8518               	sta d6				; the text with its zero
  1090  66c4 641a               	stz d6+2
  1091  66c6 c9f501             	cmp #MAXLINE+1
  1092  66c9 9006               	bcc +
  1093  66cb a914004ce91d       	+ERROR E_LL
  1094  66d1 18                 +	clc
  1095  66d2 690700             	adc #LH+1
  1096  66d5 29feff             	and #$fffe
  1097  66d8 8514               	sta d5				; the new size
  1098  66da 6416               	stz d5+2
  1099  66dc a730               	lda [a4]
  1100  66de 8510               	sta d4				; the old size
  1101  66e0 6412               	stz d4+2
  1102  66e2 a514               	lda d5
  1103  66e4 38                 	sec
  1104  66e5 e510               	sbc d4
  1105  66e7 8504               	sta d1				; how much longer
  1106  66e9 a90000             	lda #0
  1107  66ec e90000             	sbc #0
  1108  66ef 8506               	sta d1+2
  1109  66f1 a504               	lda d1
  1110  66f3 d003               	bne +
  1111  66f5 824701             	brl @copy
  1112  66f8 d406d404           +	+PUSH32 d1
  1113  66fc d416d414           	+PUSH32 d5
  1114  6700 d41ad418           	+PUSH32 d6
  1115  6704 d432d430           	+PUSH32 a4
  1116  6708 a506               	lda d1+2
  1117  670a 1003               	bpl +
  1118  670c 829b00             	brl @shrink
  1119  670f a01000b7388524c8...+	+LDD32 D_PRGEND, a1
  1120  671c 18a52465048524a5...	+ADD32 d1, a1
  1121  6729 18a5246902048524...	+ADDI32 2+1024, a1
  1122  6738 a00c00b7388540c8...	+LDD32 D_MEMTOP, t0
  1123  6745 a526c542d004a524...	+CMP32 t0, a1
  1124  674f 9006               	bcc +
  1125  6751 a901004ce91d       	+ERROR E_OM
  1126  6757 a5308520a5328522   +	+MOV32 a4, a0			; the rest of the program moves up
  1127  675f 18a52065108520a5...	+ADD32 d4, a0
  1128  676c a01000b7388524c8...	+LDD32 D_PRGEND, a1
  1129  6779 18a5246902008524...	+ADDI32 2, a1
  1130  6788 a5048514a5068516   	+MOV32 d1, d5
  1131  6790 a5248504a5268506   	+MOV32 a1, d1
  1132  6798 38a504e5208504a5...	+SUB32 a0, d1
  1133  67a5 20b40c             	jsr moveup
  1134  67a8 8056               	bra @moved
  1135                          @shrink:
  1136  67aa a5308524a5328526   	+MOV32 a4, a1			; the rest of the program moves down
  1137  67b2 18a52465108524a5...	+ADD32 d4, a1
  1138  67bf a5308528a532852a   	+MOV32 a4, a2
  1139  67c7 18a52865148528a5...	+ADD32 d5, a2
  1140  67d4 a01000b7388504c8...	+LDD32 D_PRGEND, d1
  1141  67e1 18a5046902008504...	+ADDI32 2, d1
  1142  67f0 38a504e5248504a5...	+SUB32 a1, d1
  1143  67fd 208c0c             	jsr movedown
  1144                          @moved:
  1145  6800 688530688532       	+POP32 a4
  1146  6806 68851868851a       	+POP32 d6
  1147  680c 688514688516       	+POP32 d5
  1148  6812 688504688506       	+POP32 d1
  1149  6818 a01000b7388540c8...	+LDD32 D_PRGEND, t0
  1150  6825 18a54065048540a5...	+ADD32 d1, t0
  1151  6832 a01000a5409738c8...	+STD32 t0, D_PRGEND
  1152                          @copy:
  1153  683f a514               	lda d5
  1154  6841 8730               	sta [a4]
  1155  6843 18a53869fa028540...	+LEAD D_CRUNCH-LH, t0		; D_CRUNCH to LH(A4), D6 bytes
  1156  6852 a518               	lda d6
  1157  6854 18                 	clc
  1158  6855 690600             	adc #LH
  1159  6858 8544               	sta t1
  1160  685a a00600             	ldy #LH
  1161  685d e220               	+A8
  1162  685f b740               -	lda [t0],y
  1163  6861 9730               	sta [a4],y
  1164  6863 c8                 	iny
  1165  6864 c444               	cpy t1
  1166  6866 d0f7               	bne -
  1167  6868 a518               	lda d6				; LH + an odd length: there's a padding byte
  1168  686a 4a                 	lsr
  1169  686b 9004               	bcc +
  1170  686d a900               	lda #0
  1171  686f 9730               	sta [a4],y
  1172  6871 c220               +	+A16
  1173  6873 60                 	rts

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
    12  6874 208668             	jsr pk_inblk
    13  6877 a542c91700d005a5...	+CMPI32 BASTOP+1,t0		; ends above BASTOP (the file buffers)?
    14  6883 b04a               	bcs pk_fc
    15  6885 60                 	rts
    16                          
    17                          ; [A1, A1+D4) at or above DEF_LOMEM and not in the block (else Illegal function call).
    18                          ; t0 = A1+D4 afterwards. keeps everything else
    19                          pk_inblk:
    20  6886 a526c90100d005a5...	+CMPI32 DEF_LOMEM,a1
    21  6892 903b               	bcc pk_fc
    22  6894 18                 	clc
    23  6895 a524               	lda a1
    24  6897 6510               	adc d4
    25  6899 8540               	sta t0
    26  689b a526               	lda a1+2
    27  689d 6512               	adc d4+2
    28  689f 8542               	sta t0+2
    29  68a1 a00800b7388544c8...	+LDD32 D_HIMEM,t1
    30  68ae e644d002e646       	+INC32 t1			; the block is [LOMEM, HIMEM+1)
    31  68b4 a526c546d004a524...	+CMP32 t1,a1
    32  68be b00e               	bcs @ok				; starts above it
    33  68c0 a542c53ad004a540...	+CMP32 a6,t0
    34  68ca f002               	beq @ok
    35  68cc b001               	bcs pk_fc			; ends inside or above its start
    36                          @ok:
    37  68ce 60                 	rts
    38                          pk_fc:
    39  68cf a906004ce91d       	+ERROR E_FC
    40                          
    41                          ; A0 = A0 + the word at (A0): the next line
    42                          pk_nxt:
    43  68d5 a720               	lda [a0]
    44  68d7 18                 	clc
    45  68d8 6520               	adc a0
    46  68da 8520               	sta a0
    47  68dc 9002               	bcc @r
    48  68de e622               	inc a0+2
    49                          @r:
    50  68e0 60                 	rts
    51                          
    52                          ; MLIST address: the program listing (as LIST shows it, each line ending with a line
    53                          ; feed) at address, then a zero byte. Says how long that is, the zero included
    54                          st_mlist:
    55  68e1 20fe81             	jsr evaladdr
    56  68e4 a5048524a5068526   	+MOV32 d1,a1
    57  68ec 201769             	jsr mltlen
    58  68ef 207468             	jsr memrange
    59  68f2 d412d410           	+PUSH32 d4
    60  68f6 d426d424           	+PUSH32 a1
    61  68fa 203b69             	jsr mlistto
    62  68fd 204d0e             	jsr pstr
    63  6900 4c69737465642000   	!tx "Listed ",0
    64  6908 688514688516       	+POP32 d5
    65  690e 688510688512       	+POP32 d4
    66  6914 4c8369             	jmp pk_tail
    67                          
    68                          ; the length of the program's listing as MLIST makes it (every line with its line feed,
    69                          ; then a zero) -> D4. Keeps A1
    70                          mltlen:
    71  6917 a90100             	lda #1
    72  691a 8510               	sta d4
    73  691c 6412               	stz d4+2
    74  691e 20be69             	jsr pk_first
    75                          @n:
    76  6921 a720               	lda [a0]
    77  6923 f015               	beq @ne
    78  6925 203519             	jsr linelen
    79  6928 38                 	sec				; + 1
    80  6929 a510               	lda d4
    81  692b 6500               	adc d0
    82  692d 8510               	sta d4
    83  692f a512               	lda d4+2
    84  6931 6502               	adc d0+2
    85  6933 8512               	sta d4+2
    86  6935 20d568             	jsr pk_nxt
    87  6938 80e7               	bra @n
    88                          @ne:
    89  693a 60                 	rts
    90                          
    91                          ; list the program at A1, as LIST shows it, each line ending with a line feed, then a
    92                          ; zero (the room was checked: mltlen). Keeps D4
    93                          mlistto:
    94  693b d412d410           	+PUSH32 d4
    95  693f a0d007a5249738c8...	+STD32 a1,D_OUTPTR		; putc writes there now
    96  694c 20be69             	jsr pk_first
    97                          @l:
    98  694f a720               	lda [a0]
    99  6951 f008               	beq @e
   100  6953 20061a             	jsr listline
   101  6956 20d568             	jsr pk_nxt
   102  6959 80f4               	bra @l
   103                          @e:
   104  695b a0d007b7388520c8...	+LDD32 D_OUTPTR,a0
   105  6968 e220               	+A8
   106  696a a900               	lda #0
   107  696c 8720               	sta [a0]
   108  696e c220               	+A16
   109  6970 a0d007a900009738...	+CLRD32 D_OUTPTR		; back on the screen
   110  697c 688510688512       	+POP32 d4
   111  6982 60                 	rts
   112                          
   113                          ; print D4 as pdechex does, then " bytes at $" and D5 in 6 hex digits, a new line
   114                          pk_tail:
   115  6983 d416d414           	+PUSH32 d5
   116  6987 a5108504a5128506   	+MOV32 d4,d1
   117  698f 20be6c             	jsr pdechex
   118  6992 204d0e             	jsr pstr
   119  6995 2062797465732061...	!tx " bytes at $",0
   120  69a1 688504688506       	+POP32 d1
   121  69a7 a90600             	lda #6
   122  69aa 20b069             	jsr pk_hex
   123  69ad 4c300e             	jmp crlf
   124                          
   125                          ; print D1 in hex, at least A digits
   126                          pk_hex:
   127  69b0 8508               	sta d2
   128  69b2 640a               	stz d2+2
   129  69b4 64006402           	+CLR32 d0
   130  69b8 20f68c             	jsr hextext
   131  69bb 4c7c0e             	jmp puts
   132                          
   133                          ; A0 = the first line (D_SIZE(A6))
   134                          pk_first:
   135  69be a90040             	lda #D_SIZE
   136  69c1 a22000             	ldx #a0
   137                          	; fall into pk_lea
   138                          
   139                          ; the pseudo register at X = A6 + A
   140                          pk_lea:
   141  69c4 18                 	clc
   142  69c5 6538               	adc a6
   143  69c7 9500               	sta 0,x
   144  69c9 a53a               	lda a6+2
   145  69cb 690000             	adc #0
   146  69ce 9502               	sta 2,x
   147  69d0 60                 	rts
   148                          
   149                          ; INGEST address: the text at address, up to a zero byte, is merged into the program a
   150                          ; line at a time, as if it had been typed: a numbered line goes in (replacing one with
   151                          ; that number), a number on its own deletes that line. Blank lines are skipped; lines
   152                          ; end with a line feed, a carriage return, or both. The variables are cleared afterwards
   153                          st_ingest:
   154  69d1 20fe81             	jsr evaladdr
   155  69d4 a5048528a506852a   	+MOV32 d1,a2
   156  69dc a5048520a5068522   	+MOV32 d1,a0			; find the end
   157                          @z:
   158  69e4 a522c92000d005a5...	+CMPI32 X1CEND,a0
   159  69f0 9003               	bcc @z1
   160  69f2 4ccf68             	jmp pk_fc			; no zero before the end of memory
   161                          @z1:
   162  69f5 a720               	lda [a0]
   163  69f7 e620d002e622       	+INC32 a0
   164  69fd 29ff00             	and #$00ff
   165  6a00 d0e2               	bne @z
   166  6a02 a5208510a5228512   	+MOV32 a0,d4
   167  6a0a 38a510e5288510a5...	+SUB32 a2,d4			; its length (with the zero)
   168  6a17 a5288524a52a8526   	+MOV32 a2,a1
   169  6a1f 208668             	jsr pk_inblk			; it mustn't be where the program goes (or in low memory)
   170  6a22 a0d407a5289738c8...	+STD32 a2,D_INGP
   171  6a2f a0d807a900009738...	+CLRD32 D_INGN
   172  6a3b a0dc07a900009738...	+CLRD32 D_INGL
   173                          @line:
   174  6a47 a0dc07             	ldy #D_INGL
   175  6a4a 20256c             	jsr pk_incd
   176  6a4d a0d407b7388528c8...	+LDD32 D_INGP,a2
   177  6a5a 20af6a             	jsr ingline			; -> A2 at the line's end
   178                          @eol:
   179  6a5d a728               	lda [a2]			; past the line end: CR, LF or CR LF
   180  6a5f 29ff00             	and #$00ff
   181  6a62 f02b               	beq @done
   182  6a64 e628d002e62a       	+INC32 a2
   183  6a6a c90d00             	cmp #13
   184  6a6d d010               	bne @nx
   185  6a6f a728               	lda [a2]
   186  6a71 29ff00             	and #$00ff
   187  6a74 c90a00             	cmp #10
   188  6a77 d006               	bne @nx
   189  6a79 e628d002e62a       	+INC32 a2
   190                          @nx:
   191  6a7f a0d407a5289738c8...	+STD32 a2,D_INGP
   192  6a8c 4c476a             	jmp @line
   193                          @done:
   194  6a8f 20346c             	jsr pk_clr
   195  6a92 204d0e             	jsr pstr
   196  6a95 496e676573746564...	!tx "Ingested ",0
   197  6a9f a0d807b7388504c8...	+LDD32 D_INGN,d1
   198  6aac 4c446c             	jmp pk_lines
   199                          
   200                          ; one line of text at A2 (ending with a zero, a CR or a LF) into the program, as if it
   201                          ; had been typed: a numbered line goes in (replacing one with that number), a number on
   202                          ; its own deletes that line, a blank line is skipped (INGEST, LOADTEXT). -> A2 at the
   203                          ; line's end. The variables are cleared (clear_all). A line without a number: a message
   204                          ; ("Line D_INGL of the text ...") and Syntax error; one too long: Line too long. Changes
   205                          ; A5 and every pseudo register but A6
   206                          ingline:
   207                          @sp:
   208  6aaf a728               	lda [a2]			; leading spaces and tabs
   209  6ab1 29ff00             	and #$00ff
   210  6ab4 c92000             	cmp #' '
   211  6ab7 f005               	beq @sk
   212  6ab9 c90900             	cmp #9
   213  6abc d008               	bne @se
   214                          @sk:
   215  6abe e628d002e62a       	+INC32 a2
   216  6ac4 80e9               	bra @sp
   217                          @se:
   218  6ac6 c90000             	cmp #0
   219  6ac9 d001               	bne @s1
   220  6acb 60                 	rts
   221                          @s1:
   222  6acc c90d00             	cmp #13
   223  6acf f005               	beq @e1				; a blank line
   224  6ad1 c90a00             	cmp #10
   225  6ad4 d001               	bne @s2
   226                          @e1:
   227  6ad6 60                 	rts
   228                          @s2:
   229                          	; the line, up to its end, into a temporary copy (tabs made spaces)
   230  6ad7 a00000             	ldy #0
   231                          @ll:
   232  6ada b728               	lda [a2],y
   233  6adc 29ff00             	and #$00ff
   234  6adf f013               	beq @le
   235  6ae1 c90d00             	cmp #13
   236  6ae4 f00e               	beq @le
   237  6ae6 c90a00             	cmp #10
   238  6ae9 f009               	beq @le
   239  6aeb c8                 	iny
   240  6aec d0ec               	bne @ll				; (65536 or more: too long)
   241                          @ls:
   242  6aee a914004ce91d       	+ERROR E_LL
   243                          @le:
   244  6af4 c0ffff             	cpy #$ffff
   245  6af7 f0f5               	beq @ls				; (with the zero, more than 65535)
   246  6af9 840c               	sty d3
   247  6afb 640e               	stz d3+2
   248  6afd c8                 	iny
   249  6afe 8400               	sty d0
   250  6b00 6402               	stz d0+2
   251  6b02 d42ad428           	+PUSH32 a2
   252  6b06 d40ed40c           	+PUSH32 d3
   253  6b0a 20357d             	jsr talloc			; -> A0
   254  6b0d 68850c68850e       	+POP32 d3
   255  6b13 68852868852a       	+POP32 a2
   256  6b19 a5208534a5228536   	+MOV32 a0,a5
   257  6b21 a00000             	ldy #0
   258  6b24 e220               	+A8
   259                          @cl:
   260  6b26 c40c               	cpy d3
   261  6b28 f00d               	beq @ce
   262  6b2a b728               	lda [a2],y
   263  6b2c c909               	cmp #9
   264  6b2e d002               	bne @cs
   265  6b30 a920               	lda #' '
   266                          @cs:
   267  6b32 9720               	sta [a0],y
   268  6b34 c8                 	iny
   269  6b35 80ef               	bra @cl
   270                          @ce:
   271  6b37 a900               	lda #0
   272  6b39 9720               	sta [a0],y
   273  6b3b c220               	+A16
   274  6b3d 18a528650c8528a5...	+ADD32 d3,a2
   275  6b4a a0d407a5289738c8...	+STD32 a2,D_INGP		; (at the end of this line)
   276  6b57 a73429ff00         	+GETC a5
   277  6b5c 8500               	sta d0
   278  6b5e 6402               	stz d0+2
   279  6b60 203010             	jsr isdigit
   280  6b63 9003               	bcc @dg
   281  6b65 4ccc6b             	jmp @nonum
   282                          @dg:
   283                          	; the same as a line typed in
   284  6b68 20b505             	jsr linenum
   285  6b6b a500851ca502851e   	+MOV32 d0,d7
   286  6b73 20d70f             	jsr skipsp
   287  6b76 a90003             	lda #D_CRUNCH
   288  6b79 a22400             	ldx #a1
   289  6b7c 20c469             	jsr pk_lea
   290  6b7f 205111             	jsr crunch
   291  6b82 a5248518a526851a   	+MOV32 a1,d6
   292  6b8a a90003             	lda #D_CRUNCH
   293  6b8d a22000             	ldx #a0
   294  6b90 20c469             	jsr pk_lea
   295  6b93 38a518e5208518a5...	+SUB32 a0,d6
   296  6ba0 a51ac90000d005a5...	+CMPI32 1,d6
   297  6bac d004               	bne @ins
   298  6bae 6418641a           	+CLR32 d6			; just a number: delete that line
   299                          @ins:
   300  6bb2 20710b             	jsr edit_line
   301  6bb5 200c0d             	jsr clear_all
   302  6bb8 a0d807             	ldy #D_INGN
   303  6bbb 20256c             	jsr pk_incd
   304  6bbe a0d407b7388528c8...	+LDD32 D_INGP,a2
   305  6bcb 60                 	rts
   306                          @nonum:
   307  6bcc 20346c             	jsr pk_clr
   308  6bcf 204d0e             	jsr pstr
   309  6bd2 4c696e652000       	!tx "Line ",0
   310  6bd8 64006402           	+CLR32 d0
   311  6bdc a0dc07b7388504c8...	+LDD32 D_INGL,d1
   312  6be9 20260f             	jsr pint
   313  6bec 204d0e             	jsr pstr
   314  6bef 206f662074686520...	!tx " of the text has no line number: ",0
   315  6c11 a5348520a5368522   	+MOV32 a5,a0
   316  6c19 207c0e             	jsr puts
   317  6c1c 20300e             	jsr crlf
   318  6c1f a900004ce91d       	+ERROR E_SN
   319                          
   320                          ; the long at D_x(A6) (Y = x) plus one
   321                          pk_incd:
   322  6c25 b738               	lda [a6],y
   323  6c27 1a                 	inc
   324  6c28 9738               	sta [a6],y
   325  6c2a d007               	bne @r
   326  6c2c c8                 	iny
   327  6c2d c8                 	iny
   328  6c2e b738               	lda [a6],y
   329  6c30 1a                 	inc
   330  6c31 9738               	sta [a6],y
   331                          @r:
   332  6c33 60                 	rts
   333                          
   334                          ; the program has changed: clear the variables, can't CONTinue
   335                          pk_clr:
   336  6c34 200c0d             	jsr clear_all
   337  6c37 a04000a900009738...	+CLRD32 D_CONTPTR
   338  6c43 60                 	rts
   339                          
   340                          ; print D1 (unsigned), then " lines", a new line, and back to Ready
   341                          pk_lines:
   342  6c44 64006402           	+CLR32 d0
   343  6c48 20260f             	jsr pint
   344  6c4b 204d0e             	jsr pstr
   345  6c4e 206c696e65730d00   	!tx " lines",13,0
   346  6c56 4c9104             	jmp ready			; (the program has changed: anything running stops)
   347                          
   348                          ; ---------------------------------------------------------------- PACK, UNPACK
   349                          
   350                          ; a big endian long at A0 (any address) -> D0, A0 after it
   351                          getlong:
   352  6c59 a00200             	ldy #2
   353  6c5c b720               	lda [a0],y
   354  6c5e eb                 	xba
   355  6c5f 8500               	sta d0
   356  6c61 a720               	lda [a0]
   357  6c63 eb                 	xba
   358  6c64 8502               	sta d0+2
   359  6c66 18a5206904008520...	+ADDI32 4,a0
   360  6c75 60                 	rts
   361                          ; D0 as a big endian long at A1 (any address), A1 after it. keeps D0
   362                          putlong:
   363  6c76 a502               	lda d0+2
   364  6c78 eb                 	xba
   365  6c79 8724               	sta [a1]
   366  6c7b a00200             	ldy #2
   367  6c7e a500               	lda d0
   368  6c80 eb                 	xba
   369  6c81 9724               	sta [a1],y
   370  6c83 18a5246904008524...	+ADDI32 4,a1
   371  6c92 60                 	rts
   372                          
   373                          ; the sum of D1 bytes at A0 -> D0 (a byte sum: the same whichever way round the words
   374                          ; and longs are). changes A0, D1
   375                          cksum:
   376  6c93 64006402           	+CLR32 d0
   377  6c97 a00000             	ldy #0
   378                          @l:
   379  6c9a a5040506           	+TST32 d1
   380  6c9e f01d               	beq @r
   381  6ca0 b720               	lda [a0],y
   382  6ca2 29ff00             	and #$00ff
   383  6ca5 18                 	clc
   384  6ca6 6500               	adc d0
   385  6ca8 8500               	sta d0
   386  6caa 9002               	bcc @n
   387  6cac e602               	inc d0+2
   388                          @n:
   389  6cae c8                 	iny
   390  6caf d002               	bne @d
   391  6cb1 e622               	inc a0+2			; on to the next 64K
   392                          @d:
   393  6cb3 a504d002c606c604   	+DEC32 d1
   394  6cbb 80dd               	bra @l
   395                          @r:
   396  6cbd 60                 	rts
   397                          
   398                          ; print D1 as decimal, then " ($hex)"
   399                          pdechex:
   400  6cbe d406d404           	+PUSH32 d1
   401  6cc2 64006402           	+CLR32 d0
   402  6cc6 20260f             	jsr pint
   403  6cc9 204d0e             	jsr pstr
   404  6ccc 20282400           	!tx " ($",0
   405  6cd0 688504688506       	+POP32 d1
   406  6cd6 a90100             	lda #1
   407  6cd9 20b069             	jsr pk_hex
   408  6cdc a92900             	lda #')'
   409  6cdf 8500               	sta d0
   410  6ce1 4c930d             	jmp putc
   411                          
   412                          ; one line header from A0 to A1 with its words and long the other way round (A0 = A1
   413                          ; is fine): little endian <-> big endian. -> X = the length word as it was at A0, A =
   414                          ; that word swapped
   415                          pk_swl:
   416  6ce4 a00400             	ldy #4
   417  6ce7 b720               	lda [a0],y
   418  6ce9 eb                 	xba
   419  6cea 48                 	pha
   420  6ceb a00200             	ldy #2
   421  6cee b720               	lda [a0],y
   422  6cf0 eb                 	xba
   423  6cf1 a00400             	ldy #4
   424  6cf4 9724               	sta [a1],y			; (the high and low words change places too)
   425  6cf6 68                 	pla
   426  6cf7 a00200             	ldy #2
   427  6cfa 9724               	sta [a1],y
   428  6cfc a720               	lda [a0]
   429  6cfe aa                 	tax
   430  6cff eb                 	xba
   431  6d00 8724               	sta [a1]
   432  6d02 60                 	rts
   433                          
   434                          ; the line headers from A0 to A1 (the text is already there), up to the zero word.
   435                          ; Carry set: A0 is little endian (PACK); clear: A0 is big endian (UNPACK). A0 ends at
   436                          ; the zero word
   437                          pk_conv:
   438  6d03 08                 	php
   439                          @l:
   440  6d04 a720               	lda [a0]
   441  6d06 f01e               	beq @d
   442  6d08 20e46c             	jsr pk_swl
   443  6d0b 28                 	plp
   444  6d0c 08                 	php
   445  6d0d 9001               	bcc @a
   446  6d0f 8a                 	txa
   447                          @a:
   448  6d10 48                 	pha
   449  6d11 18                 	clc
   450  6d12 6520               	adc a0
   451  6d14 8520               	sta a0
   452  6d16 9002               	bcc @b
   453  6d18 e622               	inc a0+2
   454                          @b:
   455  6d1a 68                 	pla
   456  6d1b 18                 	clc
   457  6d1c 6524               	adc a1
   458  6d1e 8524               	sta a1
   459  6d20 90e2               	bcc @l
   460  6d22 e626               	inc a1+2
   461  6d24 80de               	bra @l
   462                          @d:
   463  6d26 28                 	plp
   464  6d27 60                 	rts
   465                          
   466                          ; PACK address: the program, packed (see PACKVER) at address
   467                          st_pack:
   468  6d28 20fe81             	jsr evaladdr
   469  6d2b a5048524a5068526   	+MOV32 d1,a1			; where
   470  6d33 205c6d             	jsr pklen
   471                          	; it has to be in RAM, not in the stack's low memory, not in BASIC's own block
   472  6d36 207468             	jsr memrange
   473  6d39 d426d424           	+PUSH32 a1
   474  6d3d 209d6d             	jsr packto
   475  6d40 688514688516       	+POP32 d5
   476  6d46 204d0e             	jsr pstr
   477  6d49 5061636b65642000   	!tx "Packed ",0
   478  6d51 4c8369             	jmp pk_tail
   479                          pk_sig:
   480  6d54 494d4c4250524f47   	!tx "IMLBPROG"
   481                          
   482                          ; D3.L = the program's lines' length (with the zero word), D4.L = the length of a pack of
   483                          ; them. Keeps the rest
   484                          pklen:
   485  6d5c a01000b738850cc8...	+LDD32 D_PRGEND,d3
   486  6d69 18a50c6902c0850c...	+ADDI32 2-D_SIZE,d3
   487  6d78 38a50ce538850ca5...	+SUB32 a6,d3
   488  6d85 a50c8510a50e8512   	+MOV32 d3,d4
   489  6d8d 18a5106914008510...	+ADDI32 PK_HDR,d4
   490  6d9c 60                 	rts
   491                          
   492                          ; pack the program (D3 from pklen) at A1: the header, then the lines, their headers big
   493                          ; endian as the 68000 has them. Keeps D3-D7/A2-A6
   494                          packto:
   495  6d9d d426d424           	+PUSH32 a1
   496  6da1 a00600             	ldy #6
   497                          @s:
   498  6da4 b9546d             	lda pk_sig,y
   499  6da7 9724               	sta [a1],y
   500  6da9 88                 	dey
   501  6daa 88                 	dey
   502  6dab 10f7               	bpl @s
   503  6dad 18a5246908008524...	+ADDI32 8,a1
   504  6dbc a902008500a90000...	+LDI32 PACKVER,d0
   505  6dc6 20766c             	jsr putlong
   506  6dc9 a50c8500a50e8502   	+MOV32 d3,d0
   507  6dd1 20766c             	jsr putlong
   508  6dd4 20be69             	jsr pk_first
   509  6dd7 a50c8504a50e8506   	+MOV32 d3,d1
   510  6ddf 20936c             	jsr cksum
   511  6de2 20766c             	jsr putlong
   512  6de5 20be69             	jsr pk_first			; the lines
   513  6de8 a50c8500a50e8502   	+MOV32 d3,d0
   514  6df0 20757d             	jsr copyb
   515                          	; their headers big endian, as the 68000 has them
   516  6df3 a301               	lda 1,s
   517  6df5 8524               	sta a1
   518  6df7 a303               	lda 3,s
   519  6df9 8526               	sta a1+2
   520  6dfb 18a5246914008524...	+ADDI32 PK_HDR,a1
   521  6e0a 20be69             	jsr pk_first
   522  6e0d 38                 	sec
   523  6e0e 20036d             	jsr pk_conv
   524  6e11 68                 	pla
   525  6e12 68                 	pla
   526  6e13 60                 	rts
   527                          
   528                          ; UNPACK address: replace the program with the one packed at address (the variables
   529                          ; are cleared). Everything is checked before the program is touched
   530                          st_unpack:
   531  6e14 20fe81             	jsr evaladdr
   532  6e17 a5048528a506852a   	+MOV32 d1,a2			; the pack
   533  6e1f a90000851ca92000...	+LDI32 X1CEND,d7		; (it can be anywhere in memory)
   534  6e29 20446e             	jsr unpackfrom
   535  6e2c 204d0e             	jsr pstr
   536  6e2f 556e7061636b6564...	!tx "Unpacked ",0
   537  6e39 a5148504a5168506   	+MOV32 d5,d1
   538  6e41 4c446c             	jmp pk_lines
   539                          
   540                          ; replace the program with the pack at A2, which can't go past D7 (the variables are
   541                          ; cleared, the files closed) -> D5.L = the lines. Everything is checked before the program
   542                          ; is touched: Not a packed program, Packed by another BASIC version, Out of memory
   543                          unpackfrom:
   544  6e44 a5288500a52a8502   	+MOV32 a2,d0
   545  6e4c 18a5006914008500...	+ADDI32 PK_HDR,d0
   546  6e5b a502c51ed004a500...	+CMP32 d7,d0
   547  6e65 f002               	beq +
   548  6e67 b044               	bcs @np
   549                          +
   550  6e69 a00600             	ldy #6
   551                          @s:
   552  6e6c b728               	lda [a2],y
   553  6e6e d9546d             	cmp pk_sig,y
   554  6e71 d03a               	bne @np
   555  6e73 88                 	dey
   556  6e74 88                 	dey
   557  6e75 10f5               	bpl @s
   558  6e77 a5288520a52a8522   	+MOV32 a2,a0
   559  6e7f 18a5206908008520...	+ADDI32 8,a0
   560  6e8e 20596c             	jsr getlong
   561  6e91 a500d002c602c600   	+DEC32 d0			; (1 or 2)
   562  6e99 a502c90000d005a5...	+CMPI32 PACKVER,d0
   563  6ea5 9012               	bcc @v
   564  6ea7 a91f004ce91d       	+ERROR E_PV
   565                          @np:
   566  6ead a91e004ce91d       	+ERROR E_NP
   567                          @om:
   568  6eb3 a901004ce91d       	+ERROR E_OM
   569                          @v:
   570  6eb9 20596c             	jsr getlong
   571  6ebc a500850ca502850e   	+MOV32 d0,d3			; the lines' length
   572  6ec4 20596c             	jsr getlong
   573  6ec7 a5008510a5028512   	+MOV32 d0,d4			; their checksum
   574                          	; a sensible length that fits (with room to spare) in this block
   575  6ecf a50ec90000d005a5...	+CMPI32 2,d3			; (2: an empty program, just the zero word)
   576  6edb 90d0               	bcc @np
   577  6edd a50c               	lda d3
   578  6edf 4a                 	lsr
   579  6ee0 b0cb               	bcs @np
   580  6ee2 a5288500a52a8502   	+MOV32 a2,d0
   581  6eea 18a5006914008500...	+ADDI32 PK_HDR,d0
   582  6ef9 18a500650c8500a5...	+ADD32 d3,d0
   583  6f06 a502c51ed004a500...	+CMP32 d7,d0
   584  6f10 f002               	beq +
   585  6f12 b099               	bcs @np
   586                          +
   587  6f14 a90044             	lda #D_SIZE+1024
   588  6f17 a22000             	ldx #a0
   589  6f1a 20c469             	jsr pk_lea
   590  6f1d 18a520650c8520a5...	+ADD32 d3,a0
   591  6f2a a00c00b7388540c8...	+LDD32 D_MEMTOP,t0
   592  6f37 a522c542d004a520...	+CMP32 t0,a0
   593  6f41 9003               	bcc @o1
   594  6f43 4cb36e             	jmp @om
   595                          @o1:
   596  6f46 207670             	jsr pk_pkl			; A0 = the pack's lines
   597  6f49 a50c8504a50e8506   	+MOV32 d3,d1
   598  6f51 20936c             	jsr cksum
   599  6f54 a502c512d004a500...	+CMP32 d4,d0
   600  6f5e f003               	beq @c1
   601  6f60 4cad6e             	jmp @np
   602                          @c1:
   603                          	; the lines: each one's length is even and big enough, the numbers go up, the
   604                          	; text ends with a zero, and the zero word comes right at the end
   605  6f63 207670             	jsr pk_pkl			; this line
   606  6f66 a520852ca522852e   	+MOV32 a0,a3
   607  6f6e 18a52c650c852ca5...	+ADD32 d3,a3
   608  6f7b 38a52ce90200852c...	+SUBI32 2,a3			; where the zero word has to be
   609  6f8a 64146416           	+CLR32 d5			; lines
   610  6f8e 6418641a           	+CLR32 d6			; the next number has to be at least this
   611                          @ln:
   612  6f92 a720               	lda [a0]			; the length (big endian)
   613  6f94 eb                 	xba
   614  6f95 8500               	sta d0
   615  6f97 6402               	stz d0+2
   616  6f99 a500               	lda d0				; (xba sets Z from 8 bits only)
   617  6f9b d003               	bne @nz
   618  6f9d 4c2970             	jmp @end
   619                          @nz:
   620  6fa0 4a                 	lsr
   621  6fa1 b072               	bcs @np2
   622  6fa3 a500               	lda d0
   623  6fa5 c90700             	cmp #LH+1
   624  6fa8 906b               	bcc @np2
   625  6faa a5208524a5228526   	+MOV32 a0,a1
   626  6fb2 18a52465008524a5...	+ADD32 d0,a1			; the next line
   627  6fbf a526c52ed004a524...	+CMP32 a3,a1
   628  6fc9 f002               	beq @in
   629  6fcb b048               	bcs @np2
   630                          @in:
   631  6fcd a00200             	ldy #2				; the number (big endian)
   632  6fd0 b720               	lda [a0],y
   633  6fd2 eb                 	xba
   634  6fd3 8506               	sta d1+2
   635  6fd5 a00400             	ldy #4
   636  6fd8 b720               	lda [a0],y
   637  6fda eb                 	xba
   638  6fdb 8504               	sta d1
   639  6fdd a506c9ffffd005a5...	+CMPI32 DIRECT,d1
   640  6fe9 b02a               	bcs @np2
   641  6feb a506c51ad004a504...	+CMP32 d6,d1
   642  6ff5 901e               	bcc @np2
   643  6ff7 a5048518a506851a   	+MOV32 d1,d6
   644  6fff e618d002e61a       	+INC32 d6
   645  7005 a400               	ldy d0				; the text's zero (or the padding after it)
   646  7007 88                 	dey
   647  7008 88                 	dey
   648  7009 b720               	lda [a0],y
   649  700b 8900ff             	bit #$ff00
   650  700e f008               	beq @zok
   651  7010 89ff00             	bit #$00ff
   652  7013 f003               	beq @zok
   653                          @np2:
   654  7015 4cad6e             	jmp @np
   655                          @zok:
   656  7018 e614d002e616       	+INC32 d5
   657  701e a5248520a5268522   	+MOV32 a1,a0
   658  7026 4c926f             	jmp @ln
   659                          @end:
   660  7029 a522c52ed004a520...	+CMP32 a3,a0
   661  7033 d0e0               	bne @np2
   662                          	; all good: in it goes
   663  7035 d416d414           	+PUSH32 d5
   664  7039 207670             	jsr pk_pkl
   665  703c a90040             	lda #D_SIZE
   666  703f a22400             	ldx #a1
   667  7042 20c469             	jsr pk_lea
   668  7045 a50c8500a50e8502   	+MOV32 d3,d0
   669  704d 20895a             	jsr movebytes
   670  7050 20be69             	jsr pk_first			; the headers little endian
   671  7053 a5208524a5228526   	+MOV32 a0,a1
   672  705b 18                 	clc
   673  705c 20036d             	jsr pk_conv
   674  705f a01000a5209738c8...	+STD32 a0,D_PRGEND		; (the zero word)
   675  706c 20346c             	jsr pk_clr
   676  706f 688514688516       	+POP32 d5
   677  7075 60                 	rts
   678                          
   679                          ; A0 = the pack's lines (A2 + PK_HDR)
   680                          pk_pkl:
   681  7076 a5288520a52a8522   	+MOV32 a2,a0
   682  707e 18a5206914008520...	+ADDI32 PK_HDR,a0
   683  708d 60                 	rts
   684                          
   685                          ; ---------------------------------------------------------------- big ellipses
   686                          
   687                          ; FACC (or FARG) = ((the long at X) op (the long at Y)) / 2, op: carry clear +, set -;
   688                          ; then stored at D_xxx(A6), A = xxx
   689                          pk_eh:
   690  708e 48                 	pha
   691  708f 08                 	php
   692  7090 5a                 	phy
   693  7091 20b570             	jsr pk_ldx
   694  7094 20a073             	jsr bf_ldi
   695  7097 fa                 	plx
   696  7098 20b570             	jsr pk_ldx
   697  709b 20a573             	jsr bf_argi
   698  709e a20400             	ldx #FP_ADD-FP_INIT
   699  70a1 28                 	plp
   700  70a2 9001               	bcc @a
   701  70a4 e8                 	inx				; FP_SUB
   702                          @a:
   703  70a5 20f573             	jsr pk_fx
   704  70a8 20e973             	jsr bf_half
   705  70ab 68                 	pla
   706  70ac a22c00             	ldx #a3
   707  70af 20c469             	jsr pk_lea
   708  70b2 4cd173             	jmp bf_st
   709                          
   710                          ; D1 = the pseudo register at X
   711                          pk_ldx:
   712  70b5 b500               	lda 0,x
   713  70b7 8504               	sta d1
   714  70b9 b502               	lda 2,x
   715  70bb 8506               	sta d1+2
   716  70bd 60                 	rts
   717                          
   718                          ; A1-A4 = the four D_E.. addresses from pk_etab+Y (Y = 0 rows, 8 columns)
   719                          pk_ld4:
   720  70be a22400             	ldx #a1
   721                          @l:
   722  70c1 b9d370             	lda pk_etab,y
   723  70c4 20c469             	jsr pk_lea
   724  70c7 c8                 	iny
   725  70c8 c8                 	iny
   726  70c9 e8                 	inx
   727  70ca e8                 	inx
   728  70cb e8                 	inx
   729  70cc e8                 	inx
   730  70cd e03400             	cpx #a1+16
   731  70d0 d0ef               	bne @l
   732  70d2 60                 	rts
   733                          pk_etab:
   734  70d3 a007b8079407ac07   	!word D_ECY, D_EB, D_ECX, D_EA	; rows
   735  70db 9407ac07a007b807   	!word D_ECX, D_EA, D_ECY, D_EB	; columns
   736                          
   737                          ; is the loop over: the pseudo register at X (not negative) >= A (the screen size), or
   738                          ; greater than D0 (signed)? carry set if so
   739                          pk_lim:
   740  70e3 8540               	sta t0
   741  70e5 b502               	lda 2,x
   742  70e7 d016               	bne @y
   743  70e9 b500               	lda 0,x
   744  70eb c540               	cmp t0
   745  70ed b010               	bcs @y
   746  70ef 38                 	sec
   747  70f0 a500               	lda d0
   748  70f2 f500               	sbc 0,x
   749  70f4 a502               	lda d0+2
   750  70f6 f502               	sbc 2,x
   751  70f8 5003               	bvc @v
   752  70fa 490080             	eor #$8000
   753                          @v:
   754  70fd 0a                 	asl				; carry = the sign of D0 - it
   755  70fe 60                 	rts
   756                          @y:
   757  70ff 38                 	sec
   758  7100 60                 	rts
   759                          
   760                          ; an ellipse in the rectangle D2-D5 (in order) more than 512 pixels across: worked out a
   761                          ; row (and, for the outline, a column) at a time on the screen, with floats. D6 = fill
   762                          ; (stack, after the pushes: D2 at 1,s, D3 5, D4 9, D5 13, D6 17, D7 21)
   763                          bigellipse:
   764  7101 a50ac512d004a508...	+CMP32 d4,d2
   765  710b d003               	bne @w
   766  710d 4c2547             	jmp dline			; no width: a line (D4 = D2 already)
   767                          @w:
   768  7110 a50ec516d004a50c...	+CMP32 d5,d3
   769  711a d003               	bne @h
   770  711c 4c7946             	jmp hline			; no height
   771                          @h:
   772  711f d41ed41c           	+PUSH32 d7
   773  7123 d41ad418           	+PUSH32 d6
   774  7127 d416d414           	+PUSH32 d5
   775  712b d412d410           	+PUSH32 d4
   776  712f d40ed40c           	+PUSH32 d3
   777  7133 d40ad408           	+PUSH32 d2
   778                          	; the middle and the half sizes
   779  7137 a20800             	ldx #d2
   780  713a a01000             	ldy #d4
   781  713d a99407             	lda #D_ECX
   782  7140 18                 	clc
   783  7141 208e70             	jsr pk_eh
   784  7144 a21000             	ldx #d4
   785  7147 a00800             	ldy #d2
   786  714a a9ac07             	lda #D_EA
   787  714d 38                 	sec
   788  714e 208e70             	jsr pk_eh
   789  7151 a20c00             	ldx #d3
   790  7154 a01400             	ldy #d5
   791  7157 a9a007             	lda #D_ECY
   792  715a 18                 	clc
   793  715b 208e70             	jsr pk_eh
   794  715e a21400             	ldx #d5
   795  7161 a00c00             	ldy #d3
   796  7164 a9b807             	lda #D_EB
   797  7167 38                 	sec
   798  7168 208e70             	jsr pk_eh
   799                          	; the rows on the screen: x = middle +- a * sqrt(1 - ((y - middle) / b)^2)
   800  716b a305               	lda 5,s
   801  716d 850c               	sta d3
   802  716f a307               	lda 7,s
   803  7171 850e               	sta d3+2
   804  7173 1004               	bpl @rl
   805  7175 640c640e           	+CLR32 d3
   806                          @rl:
   807  7179 a30d               	lda 13,s
   808  717b 8500               	sta d0
   809  717d a30f               	lda 15,s
   810  717f 8502               	sta d0+2
   811  7181 a0e601b738         	+LDD D_GH
   812  7186 a20c00             	ldx #d3
   813  7189 20e370             	jsr pk_lim
   814  718c b044               	bcs @rd
   815  718e a50c8504a50e8506   	+MOV32 d3,d1
   816  7196 a00000             	ldy #0
   817  7199 20be70             	jsr pk_ld4
   818  719c 206b72             	jsr bf_span			; -> D2, D4 (or N set: no span)
   819  719f 3029               	bmi @rn
   820  71a1 a315               	lda 21,s			; the color
   821  71a3 851c               	sta d7
   822  71a5 a317               	lda 23,s
   823  71a7 851e               	sta d7+2
   824  71a9 a311               	lda 17,s			; fill?
   825  71ab 0313               	ora 19,s
   826  71ad d018               	bne @rf
   827  71af 20e445             	jsr pset
   828  71b2 a508               	lda d2				; exg d2,d4
   829  71b4 a610               	ldx d4
   830  71b6 8510               	sta d4
   831  71b8 8608               	stx d2
   832  71ba a50a               	lda d2+2
   833  71bc a612               	ldx d4+2
   834  71be 8512               	sta d4+2
   835  71c0 860a               	stx d2+2
   836  71c2 20e445             	jsr pset
   837  71c5 8003               	bra @rn
   838                          @rf:
   839  71c7 207946             	jsr hline
   840                          @rn:
   841  71ca e60cd002e60e       	+INC32 d3
   842  71d0 80a7               	bra @rl
   843                          @rd:
   844  71d2 a311               	lda 17,s
   845  71d4 0313               	ora 19,s
   846  71d6 d06e               	bne @done
   847                          	; the outline needs the columns too (where it's steep, rows leave gaps)
   848  71d8 a301               	lda 1,s
   849  71da 8508               	sta d2
   850  71dc a303               	lda 3,s
   851  71de 850a               	sta d2+2
   852  71e0 1004               	bpl @cl
   853  71e2 6408640a           	+CLR32 d2
   854                          @cl:
   855  71e6 a309               	lda 9,s
   856  71e8 8500               	sta d0
   857  71ea a30b               	lda 11,s
   858  71ec 8502               	sta d0+2
   859  71ee a0e401b738         	+LDD D_GW
   860  71f3 a20800             	ldx #d2
   861  71f6 20e370             	jsr pk_lim
   862  71f9 b04b               	bcs @done
   863  71fb a5088504a50a8506   	+MOV32 d2,d1
   864  7203 d40ad408           	+PUSH32 d2
   865  7207 a00800             	ldy #8
   866  720a 20be70             	jsr pk_ld4
   867  720d 206b72             	jsr bf_span			; -> D2, D4: the top and bottom
   868  7210 3026               	bmi @cn
   869  7212 a508850ca50a850e   	+MOV32 d2,d3
   870  721a a301               	lda 1,s
   871  721c 8508               	sta d2
   872  721e a303               	lda 3,s
   873  7220 850a               	sta d2+2
   874  7222 a319               	lda 25,s
   875  7224 851c               	sta d7
   876  7226 a31b               	lda 27,s
   877  7228 851e               	sta d7+2
   878  722a 20e445             	jsr pset
   879  722d a510850ca512850e   	+MOV32 d4,d3
   880  7235 20e445             	jsr pset
   881                          @cn:
   882  7238 68850868850a       	+POP32 d2
   883  723e e608d002e60a       	+INC32 d2
   884  7244 80a0               	bra @cl
   885                          @done:
   886  7246 68850868850a       	+POP32 d2
   887  724c 68850c68850e       	+POP32 d3
   888  7252 688510688512       	+POP32 d4
   889  7258 688514688516       	+POP32 d5
   890  725e 68851868851a       	+POP32 d6
   891  7264 68851c68851e       	+POP32 d7
   892  726a 60                 	rts
   893                          
   894                          ; for row (or column) D1 of an ellipse with middle (A1) and half size (A2) that way,
   895                          ; and middle (A3) and half size (A4) the other way: the two ends of the span across it
   896                          ; -> D2, D4 (clamped to -1..32767). N set (D0 = -1) if it doesn't reach that row. keeps
   897                          ; D3, D5-D7, A1-A4
   898                          bf_span:
   899  726b d42ed42c           	+PUSH32 a3			; the other middle
   900  726f 20a073             	jsr bf_ldi			; ((D1 - middle) / half) ^ 2
   901  7272 a5248520a5268522   	+MOV32 a1,a0
   902  727a 20b973             	jsr bf_arg
   903  727d a20500             	ldx #FP_SUB-FP_INIT
   904  7280 20f573             	jsr pk_fx
   905  7283 a5288520a52a8522   	+MOV32 a2,a0
   906  728b 20b973             	jsr bf_arg
   907  728e a20300             	ldx #FP_DIV-FP_INIT
   908  7291 20f573             	jsr pk_fx
   909  7294 a9e0fc8520a91b00...	+LDI32 FPACC,a0
   910  729e 20b973             	jsr bf_arg
   911  72a1 a20200             	ldx #FP_MUL-FP_INIT
   912  72a4 20f573             	jsr pk_fx
   913  72a7 208173             	jsr pk_stet
   914  72aa a92100             	lda #X+1			; 1 - that
   915  72ad a20000             	ldx #0
   916  72b0 20f873             	jsr pk_fv
   917  72b3 208c73             	jsr pk_aret
   918  72b6 a20500             	ldx #FP_SUB-FP_INIT
   919  72b9 20f573             	jsr pk_fx
   920  72bc a21300             	ldx #FP_CLASS-FP_INIT
   921  72bf 20f573             	jsr pk_fx
   922  72c2 e220               	+A8
   923  72c4 afbffc1b           	lda FPCOND
   924  72c8 c220               	+A16
   925  72ca 290200             	and #2
   926  72cd d047               	bne @none			; negative: the ellipse doesn't reach this far
   927  72cf a92100             	lda #X+1			; sqrt * the other half: how far either side
   928  72d2 a21200             	ldx #FP_FUNC-FP_INIT
   929  72d5 20f873             	jsr pk_fv
   930  72d8 a5308520a5328522   	+MOV32 a4,a0
   931  72e0 20b973             	jsr bf_arg
   932  72e3 a20200             	ldx #FP_MUL-FP_INIT
   933  72e6 20f573             	jsr pk_fx
   934  72e9 208173             	jsr pk_stet
   935  72ec a20500             	ldx #FP_SUB-FP_INIT		; other middle - that
   936  72ef 202a73             	jsr pk_end
   937  72f2 a5048508a506850a   	+MOV32 d1,d2
   938  72fa a20400             	ldx #FP_ADD-FP_INIT		; other middle + that
   939  72fd 202a73             	jsr pk_end
   940  7300 a5048510a5068512   	+MOV32 d1,d4
   941  7308 68852c68852e       	+POP32 a3
   942  730e 64006402           	+CLR32 d0
   943  7312 a90000             	lda #0
   944  7315 60                 	rts
   945                          @none:
   946  7316 68852c68852e       	+POP32 a3
   947  731c a9ffff8500a9ffff...	+LDI32 -1,d0
   948  7326 a9ffff             	lda #$ffff
   949  7329 60                 	rts
   950                          
   951                          ; (bf_span) FACC = the other middle (pushed by bf_span) op D_ET (X = op) -> D1
   952                          pk_end:
   953  732a da                 	phx
   954  732b a305               	lda 5,s
   955  732d 8520               	sta a0
   956  732f a307               	lda 7,s
   957  7331 8522               	sta a0+2
   958  7333 a9e0fc852ca91b00...	+LDI32 FPACC,a3
   959  733d 20e375             	jsr fcopy
   960  7340 208c73             	jsr pk_aret
   961  7343 fa                 	plx
   962  7344 20f573             	jsr pk_fx
   963                          	; fall into bf_int
   964                          
   965                          ; FACC rounded -> D1, clamped to -1..32767 (off the screen either way)
   966                          bf_int:
   967  7347 a92700             	lda #X+7
   968  734a a21200             	ldx #FP_FUNC-FP_INIT
   969  734d 20f873             	jsr pk_fv
   970  7350 a21400             	ldx #FP_ISAVEC-FP_INIT
   971  7353 20f573             	jsr pk_fx
   972  7356 207c76             	jsr rdfpint
   973  7359 a502               	lda d0+2
   974  735b 300e               	bmi @neg
   975  735d 0500               	ora d0
   976  735f 0506               	ora d1+2
   977  7361 d013               	bne @big
   978  7363 a504               	lda d1
   979  7365 c90080             	cmp #32768
   980  7368 b00c               	bcs @big
   981  736a 60                 	rts
   982                          @neg:
   983  736b a9ffff8504a9ffff...	+LDI32 -1,d1
   984  7375 60                 	rts
   985                          @big:
   986  7376 a9ff7f8504a90000...	+LDI32 32767,d1
   987  7380 60                 	rts
   988                          
   989                          ; D_ET(A6) = FACC; FARG = D_ET(A6)
   990                          pk_stet:
   991  7381 a9c407             	lda #D_ET
   992  7384 a22c00             	ldx #a3
   993  7387 20c469             	jsr pk_lea
   994  738a 8045               	bra bf_st
   995                          pk_aret:
   996  738c a9c407             	lda #D_ET
   997  738f a22000             	ldx #a0
   998  7392 20c469             	jsr pk_lea
   999  7395 8022               	bra bf_arg
  1000                          
  1001                          ; A = the sign of D1 as a word ($0000 or $ffff)
  1002                          pk_sgn:
  1003  7397 a90000             	lda #0
  1004  739a a606               	ldx d1+2
  1005  739c 1001               	bpl @r
  1006  739e 3a                 	dec
  1007                          @r:
  1008  739f 60                 	rts
  1009                          
  1010                          ; D1 (32 bits, signed) -> FACC / FARG (D0 = its sign; keeps D1)
  1011                          bf_ldi:
  1012  73a0 a92000             	lda #X
  1013  73a3 8003               	bra pk_ild
  1014                          bf_argi:
  1015  73a5 a96000             	lda #XA
  1016                          pk_ild:
  1017  73a8 48                 	pha
  1018  73a9 209773             	jsr pk_sgn
  1019  73ac 8500               	sta d0
  1020  73ae 8502               	sta d0+2
  1021  73b0 206376             	jsr wrfpint
  1022  73b3 68                 	pla
  1023  73b4 a20700             	ldx #FP_ILOAD-FP_INIT
  1024  73b7 803f               	bra pk_fv
  1025                          ; FARG = the float at A0
  1026                          bf_arg:
  1027  73b9 d42ed42c           	+PUSH32 a3
  1028  73bd a9f0fc852ca91b00...	+LDI32 FPARG,a3
  1029  73c7 20e375             	jsr fcopy
  1030  73ca 68852c68852e       	+POP32 a3
  1031  73d0 60                 	rts
  1032                          ; the float at A3 = FACC
  1033                          bf_st:
  1034  73d1 d422d420           	+PUSH32 a0
  1035  73d5 a9e0fc8520a91b00...	+LDI32 FPACC,a0
  1036  73df 20e375             	jsr fcopy
  1037  73e2 688520688522       	+POP32 a0
  1038  73e8 60                 	rts
  1039                          ; FACC = FACC / 2
  1040                          bf_half:
  1041  73e9 a96200             	lda #XA+2
  1042  73ec a20000             	ldx #0
  1043  73ef 20f873             	jsr pk_fv
  1044  73f2 a20300             	ldx #FP_DIV-FP_INIT
  1045                          	; fall into pk_fx
  1046                          
  1047                          ; an FP command: A (8 bits) to FP_INIT+X; pk_fx sends X (FACC, 80 bit)
  1048                          pk_fx:
  1049  73f5 a92000             	lda #X
  1050                          pk_fv:
  1051  73f8 e220               	+A8
  1052  73fa 9f40fc1b           	sta FP_INIT,x
  1053  73fe c220               	+A16
  1054  7400 60                 	rts
  1055                          
  1056                          
  1057                          ; ---------------------------------------------------------------- DRAWTEXT, TEXTWIDTH
  1058                          
  1059                          ; A1 = the glyph in "font" of character A (not in the font: the box)
  1060                          pk_glyph:
  1061  7401 38                 	sec
  1062  7402 e92000             	sbc #32
  1063  7405 9005               	bcc @box
  1064  7407 c95f00             	cmp #95
  1065  740a 9003               	bcc @g
  1066                          @box:
  1067  740c a95f00             	lda #95
  1068                          @g:
  1069  740f 8524               	sta a1				; * 10
  1070  7411 0a                 	asl
  1071  7412 0a                 	asl
  1072  7413 6524               	adc a1
  1073  7415 0a                 	asl
  1074  7416 18                 	clc
  1075  7417 6900e3             	adc #font & $ffff
  1076  741a 8524               	sta a1
  1077  741c a91c00             	lda #(font >> 16) & $ffff
  1078  741f 690000             	adc #0
  1079  7422 8526               	sta a1+2
  1080  7424 60                 	rts
  1081                          
  1082                          ; a whole number (32 bits) to the long at D_xxx(A6), A = xxx
  1083                          pk_crd:
  1084  7425 48                 	pha
  1085  7426 20e981             	jsr evalint
  1086  7429 209773             	jsr pk_sgn
  1087  742c c500               	cmp d0
  1088  742e d010               	bne @fc
  1089  7430 c502               	cmp d0+2
  1090  7432 d00c               	bne @fc
  1091  7434 7a                 	ply
  1092  7435 a504               	lda d1
  1093  7437 9738               	sta [a6],y
  1094  7439 c8                 	iny
  1095  743a c8                 	iny
  1096  743b a506               	lda d1+2
  1097  743d 9738               	sta [a6],y
  1098  743f 60                 	rts
  1099                          @fc:
  1100  7440 4c0383             	jmp fcerr
  1101                          
  1102                          ; D0 = the next character (peek): A = it, 8 bits
  1103                          pk_peek:
  1104  7443 20ea0f             	jsr peek
  1105  7446 a500               	lda d0
  1106  7448 29ff00             	and #$00ff
  1107  744b 60                 	rts
  1108                          
  1109                          ; DRAWTEXT(x, y, text$ [, color]): text in BASIC's font (see "font" at the end), the top
  1110                          ; left corner of the first letter at (x, y), in GRCOLOR or the color given. Only the
  1111                          ; letters' pixels are drawn; anything off the screen is left out
  1112                          st_drawtext:
  1113  744c f40000             	pea 0				; parentheses?
  1114  744f 204374             	jsr pk_peek
  1115  7452 c92800             	cmp #'('
  1116  7455 d00b               	bne @a
  1117  7457 e634d002e636       	+INC32 a5
  1118  745d a90100             	lda #1
  1119  7460 8301               	sta 1,s
  1120                          @a:
  1121  7462 a9c001             	lda #D_GARG
  1122  7465 202574             	jsr pk_crd
  1123  7468 a92c00850020fb0f   	+EXPECT ','
  1124  7470 a9c401             	lda #D_GARG+4
  1125  7473 202574             	jsr pk_crd
  1126  7476 a92c00850020fb0f   	+EXPECT ','
  1127  747e 20d881             	jsr evalstr
  1128  7481 a08600             	ldy #D_VA+6			; the text: pointer, then length (on top)
  1129  7484 b738               	lda [a6],y
  1130  7486 48                 	pha
  1131  7487 a08400             	ldy #D_VA+4
  1132  748a b738               	lda [a6],y
  1133  748c 48                 	pha
  1134  748d a08a00             	ldy #D_VA+10
  1135  7490 b738               	lda [a6],y
  1136  7492 48                 	pha
  1137  7493 a08800             	ldy #D_VA+8
  1138  7496 b738               	lda [a6],y
  1139  7498 48                 	pha
  1140  7499 a90200             	lda #2
  1141  749c a0e0019738         	+STD D_GCNT
  1142  74a1 204374             	jsr pk_peek
  1143  74a4 c92c00             	cmp #','
  1144  74a7 d014               	bne @nc
  1145  74a9 e634d002e636       	+INC32 a5
  1146  74af a9c801             	lda #D_GARG+8
  1147  74b2 202574             	jsr pk_crd
  1148  74b5 a90300             	lda #3
  1149  74b8 a0e0019738         	+STD D_GCNT
  1150                          @nc:
  1151  74bd a309               	lda 9,s
  1152  74bf f008               	beq @np
  1153  74c1 a92900850020fb0f   	+EXPECT ')'
  1154                          @np:
  1155  74c9 20ac44             	jsr gsetup			; (not a graphics mode: Illegal function call)
  1156  74cc a90200             	lda #2
  1157  74cf 8500               	sta d0
  1158  74d1 6402               	stz d0+2
  1159  74d3 206f45             	jsr gcolor			; -> D7
  1160  74d6 688510688512       	+POP32 d4			; characters
  1161  74dc 68852868852a       	+POP32 a2
  1162  74e2 68                 	pla
  1163  74e3 a0c001b7388514c8...	+LDD32 D_GARG,d5		; x
  1164  74f0 a0c401b7388518c8...	+LDD32 D_GARG+4,d6		; y
  1165                          @ch:
  1166  74fd a5100512           	+TST32 d4
  1167  7501 f07f               	beq @r
  1168  7503 a510d002c612c610   	+DEC32 d4
  1169  750b a728               	lda [a2]
  1170  750d 29ff00             	and #$00ff
  1171  7510 e628d002e62a       	+INC32 a2
  1172  7516 200174             	jsr pk_glyph
  1173  7519 a724               	lda [a1]			; its width
  1174  751b 29ff00             	and #$00ff
  1175  751e 48                 	pha
  1176  751f e624d002e626       	+INC32 a1
  1177  7525 a518850ca51a850e   	+MOV32 d6,d3			; row by row
  1178  752d a90800             	lda #8
  1179  7530 8530               	sta a4
  1180                          @row:
  1181  7532 a724               	lda [a1]
  1182  7534 29ff00             	and #$00ff
  1183  7537 852c               	sta a3
  1184  7539 e624d002e626       	+INC32 a1
  1185  753f a52c               	lda a3
  1186  7541 f025               	beq @rn				; nothing on this row
  1187  7543 a5148508a516850a   	+MOV32 d5,d2
  1188                          @col:
  1189  754b a508               	lda d2
  1190  754d 38                 	sec
  1191  754e e514               	sbc d5
  1192  7550 c301               	cmp 1,s
  1193  7552 b014               	bcs @rn
  1194  7554 062c               	asl a3				; bit 7 is the left pixel
  1195  7556 a52c               	lda a3
  1196  7558 890001             	bit #$0100
  1197  755b f003               	beq @cn
  1198  755d 20e445             	jsr pset
  1199                          @cn:
  1200  7560 e608d002e60a       	+INC32 d2
  1201  7566 80e3               	bra @col
  1202                          @rn:
  1203  7568 e60cd002e60e       	+INC32 d3
  1204  756e c630               	dec a4
  1205  7570 10c0               	bpl @row
  1206  7572 68                 	pla
  1207  7573 38                 	sec				; on to the next letter, a pixel further
  1208  7574 6514               	adc d5
  1209  7576 8514               	sta d5
  1210  7578 a516               	lda d5+2
  1211  757a 690000             	adc #0
  1212  757d 8516               	sta d5+2
  1213  757f 4cfd74             	jmp @ch
  1214                          @r:
  1215  7582 60                 	rts
  1216                          
  1217                          ; TEXTWIDTH(text$): how many pixels wide DRAWTEXT draws it (the letters and the 1 pixel
  1218                          ; gaps between them; 0 for "")
  1219                          fn_textwidth:
  1220  7583 206c82             	jsr pstrarg
  1221  7586 a08400b7388528c8...	+LDD32 D_VA+4,a2
  1222  7593 a08800b7388510c8...	+LDD32 D_VA+8,d4
  1223  75a0 64046406           	+CLR32 d1			; the width
  1224  75a4 a5100512           	+TST32 d4
  1225  75a8 f032               	beq @r
  1226                          @l:
  1227  75aa a728               	lda [a2]
  1228  75ac 29ff00             	and #$00ff
  1229  75af e628d002e62a       	+INC32 a2
  1230  75b5 200174             	jsr pk_glyph
  1231  75b8 a724               	lda [a1]
  1232  75ba 29ff00             	and #$00ff
  1233  75bd 38                 	sec				; and the gap after it
  1234  75be 6504               	adc d1
  1235  75c0 8504               	sta d1
  1236  75c2 9002               	bcc @n
  1237  75c4 e606               	inc d1+2
  1238                          @n:
  1239  75c6 a510d002c612c610   	+DEC32 d4
  1240  75ce a5100512           	+TST32 d4
  1241  75d2 d0d6               	bne @l
  1242  75d4 a504d002c606c604   	+DEC32 d1			; (no gap after the last one)
  1243                          @r:
  1244  75dc 64006402           	+CLR32 d0
  1245  75e0 4c8082             	jmp setint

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
    29  75e3 a00800             	ldy #8
    30  75e6 b720               -	lda [a0],y
    31  75e8 972c               	sta [a3],y
    32  75ea 88                 	dey
    33  75eb 88                 	dey
    34  75ec 10f8               	bpl -
    35  75ee 60                 	rts
    36                          
    37                          ; FPACC = the 10 bytes at D_VA+4 / at A0+4; and back. They keep the pseudo registers
    38                          nm_vain:
    39  75ef 202376             	jsr nm_pva
    40                          nm_fin:
    41  75f2 a00000             	ldy #0
    42  75f5 bb                 -	tyx
    43  75f6 b780               	lda [nm_p],y
    44  75f8 9fe0fc1b           	sta FPACC,x
    45  75fc c8                 	iny
    46  75fd c8                 	iny
    47  75fe c00a00             	cpy #10
    48  7601 d0f2               	bne -
    49  7603 60                 	rts
    50                          nm_a0in:
    51  7604 203376             	jsr nm_pa0
    52  7607 80e9               	bra nm_fin
    53                          nm_vaout:
    54  7609 202376             	jsr nm_pva
    55  760c 8003               	bra nm_fout
    56                          nm_a0out:
    57  760e 203376             	jsr nm_pa0
    58                          nm_fout:
    59  7611 a00000             	ldy #0
    60  7614 bb                 -	tyx
    61  7615 bfe0fc1b           	lda FPACC,x
    62  7619 9780               	sta [nm_p],y
    63  761b c8                 	iny
    64  761c c8                 	iny
    65  761d c00a00             	cpy #10
    66  7620 d0f2               	bne -
    67  7622 60                 	rts
    68                          nm_pva:
    69  7623 18a5386984008580...	+LEAD D_VA+4,nm_p
    70  7632 60                 	rts
    71                          nm_pa0:
    72  7633 18                 	clc
    73  7634 a520               	lda a0
    74  7636 690400             	adc #4
    75  7639 8580               	sta nm_p
    76  763b a522               	lda a0+2
    77  763d 690000             	adc #0
    78  7640 8582               	sta nm_p+2
    79  7642 60                 	rts
    80                          
    81                          ; FP_CLASS on FACC -> A = FPCOND
    82                          nm_class:
    83  7643 e220               	+A8
    84  7645 a920               	lda #X
    85  7647 8f53fc1b           	sta FP_CLASS
    86  764b afbffc1b           	lda FPCOND
    87  764f c220               	+A16
    88  7651 29ff00             	and #$00ff
    89  7654 60                 	rts
    90                          
    91                          ; FACC after an operation: infinite -> Overflow, not a number -> Illegal function call
    92                          fcheck:
    93  7655 204376             	jsr nm_class
    94  7658 892000             	bit #$20
    95  765b d038               	bne nm_ov
    96  765d 891000             	bit #$10
    97  7660 d039               	bne nm_fc
    98  7662 60                 	rts
    99                          
   100                          ; D0:D1 to FPINT (little endian). keeps all registers
   101                          wrfpint:
   102  7663 a504               	lda d1
   103  7665 8fd8fc1b           	sta FPINT
   104  7669 a506               	lda d1+2
   105  766b 8fdafc1b           	sta FPINT+2
   106  766f a500               	lda d0
   107  7671 8fdcfc1b           	sta FPINT+4
   108  7675 a502               	lda d0+2
   109  7677 8fdefc1b           	sta FPINT+6
   110  767b 60                 	rts
   111                          
   112                          ; FPINT -> D0:D1
   113                          rdfpint:
   114  767c afd8fc1b           	lda FPINT
   115  7680 8504               	sta d1
   116  7682 afdafc1b           	lda FPINT+2
   117  7686 8506               	sta d1+2
   118  7688 afdcfc1b           	lda FPINT+4
   119  768c 8500               	sta d0
   120  768e afdefc1b           	lda FPINT+6
   121  7692 8502               	sta d0+2
   122  7694 60                 	rts
   123                          
   124                          nm_ov:
   125  7695 a904004ce91d       	+ERROR E_OV
   126                          nm_fc:
   127  769b a906004ce91d       	+ERROR E_FC
   128                          nm_tm:
   129  76a1 a903004ce91d       	+ERROR E_TM
   130                          nm_om:
   131  76a7 a901004ce91d       	+ERROR E_OM
   132                          nm_ls:
   133  76ad a90c004ce91d       	+ERROR E_LS
   134                          
   135                          ; the value at A0 to an integer (floats are rounded), in place -> D0:D1. keeps A0-A2
   136                          toint:
   137  76b3 a720               	lda [a0]
   138  76b5 c90100             	cmp #T_INT
   139  76b8 d014               	bne @f
   140  76ba a00400             	ldy #4				; D0:D1 = the 8 bytes at A0+4 (high long first)
   141  76bd a20000             	ldx #0
   142  76c0 b720               -	lda [a0],y
   143  76c2 9500               	sta d0,x
   144  76c4 c8                 	iny
   145  76c5 c8                 	iny
   146  76c6 e8                 	inx
   147  76c7 e8                 	inx
   148  76c8 e00800             	cpx #8
   149  76cb d0f3               	bne -
   150  76cd 60                 	rts
   151                          @f:
   152  76ce c90200             	cmp #T_FLT
   153  76d1 d0ce               	bne nm_tm
   154  76d3 200476             	jsr nm_a0in
   155  76d6 e220               	+A8
   156  76d8 a927               	lda #X+7			; round
   157  76da 8f52fc1b           	sta FP_FUNC
   158  76de a920               	lda #X
   159  76e0 8f54fc1b           	sta FP_ISAVEC
   160  76e4 afbffc1b           	lda FPCOND
   161  76e8 c220               	+A16
   162  76ea 292000             	and #$20
   163  76ed d0a6               	bne nm_ov
   164  76ef 207c76             	jsr rdfpint
   165  76f2 a90100             	lda #T_INT
   166  76f5 8720               	sta [a0]
   167  76f7 a00400             	ldy #4
   168  76fa a20000             	ldx #0
   169  76fd b500               -	lda d0,x
   170  76ff 9720               	sta [a0],y
   171  7701 c8                 	iny
   172  7702 c8                 	iny
   173  7703 e8                 	inx
   174  7704 e8                 	inx
   175  7705 e00800             	cpx #8
   176  7708 d0f3               	bne -
   177  770a 60                 	rts
   178                          
   179                          ; the value at A0 to a float, in place. keeps A0-A2 (and all the others)
   180                          toflt:
   181  770b a720               	lda [a0]
   182  770d c90200             	cmp #T_FLT
   183  7710 f03b               	beq @r
   184  7712 c90100             	cmp #T_INT
   185  7715 d08a               	bne nm_tm
   186  7717 a00800             	ldy #8				; FPINT = the low long, then the high long
   187  771a b720               	lda [a0],y
   188  771c 8fd8fc1b           	sta FPINT
   189  7720 a00a00             	ldy #10
   190  7723 b720               	lda [a0],y
   191  7725 8fdafc1b           	sta FPINT+2
   192  7729 a00400             	ldy #4
   193  772c b720               	lda [a0],y
   194  772e 8fdcfc1b           	sta FPINT+4
   195  7732 a00600             	ldy #6
   196  7735 b720               	lda [a0],y
   197  7737 8fdefc1b           	sta FPINT+6
   198  773b e220               	+A8
   199  773d a920               	lda #X
   200  773f 8f47fc1b           	sta FP_ILOAD
   201  7743 c220               	+A16
   202  7745 a90200             	lda #T_FLT
   203  7748 8720               	sta [a0]
   204  774a 200e76             	jsr nm_a0out
   205                          @r:
   206  774d 60                 	rts
   207                          
   208                          ; compare D0:D1 with D2:D3 (signed) -> D4 = 1 equal, 2 less, 4 greater
   209                          cmp64:
   210  774e a50a               	lda d2+2
   211  7750 490080             	eor #$8000
   212  7753 8598               	sta nm_s
   213  7755 a502               	lda d0+2
   214  7757 490080             	eor #$8000
   215  775a c598               	cmp nm_s
   216  775c d012               	bne @ne
   217  775e a500               	lda d0
   218  7760 c508               	cmp d2
   219  7762 d00c               	bne @ne
   220  7764 a506               	lda d1+2
   221  7766 c50e               	cmp d3+2
   222  7768 d006               	bne @ne
   223  776a a504               	lda d1
   224  776c c50c               	cmp d3
   225  776e f00c               	beq nm_eq
   226                          @ne:
   227  7770 9005               	bcc nm_lt
   228                          nm_gt:
   229  7772 a90400             	lda #4
   230  7775 8008               	bra nm_d4
   231                          nm_lt:
   232  7777 a90200             	lda #2
   233  777a 8003               	bra nm_d4
   234                          nm_eq:
   235  777c a90100             	lda #1
   236                          nm_d4:
   237  777f 8510               	sta d4
   238  7781 6412               	stz d4+2
   239  7783 60                 	rts
   240                          
   241                          ; compare the strings VB and VA -> D4 = 1 equal, 2 less, 4 greater
   242                          strcmp:
   243  7784 a09400b7388520c8...	+LDD32 D_VB+4,a0
   244  7791 a09800b7388500c8...	+LDD32 D_VB+8,d0
   245  779e a08400b7388524c8...	+LDD32 D_VA+4,a1
   246  77ab a08800b7388504c8...	+LDD32 D_VA+8,d1
   247  77b8 a502c506d004a500...	+CMP32 d1,d0			; the shorter length (strings are at most 65535 long)
   248  77c2 a600               	ldx d0
   249  77c4 9002               	bcc @m
   250  77c6 a604               	ldx d1
   251                          @m:
   252  77c8 a00000             	ldy #0
   253  77cb e00000             	cpx #0
   254  77ce f010               	beq @len
   255                          @l:
   256  77d0 e220               	+A8
   257  77d2 b720               	lda [a0],y
   258  77d4 d724               	cmp [a1],y
   259  77d6 c220               	+A16
   260  77d8 909d               	bcc nm_lt
   261  77da d096               	bne nm_gt
   262  77dc c8                 	iny
   263  77dd ca                 	dex
   264  77de d0f0               	bne @l
   265                          @len:
   266  77e0 a502c506d004a500...	+CMP32 d1,d0
   267  77ea 908b               	bcc nm_lt
   268  77ec d084               	bne nm_gt
   269  77ee 808c               	bra nm_eq
   270                          
   271                          ; D0 = D0 * D1, the low 32 bits. keeps D1-D7
   272                          mul32lo:
   273  77f0 201078             	jsr nm_mu
   274  77f3 a5688500a56a8502   	+MOV32 rt_r,d0
   275  77fb 60                 	rts
   276                          
   277                          ; D0:D1 = D0 * D1 (unsigned 32 x 32 -> 64). keeps D2-D7
   278                          umul32:
   279  77fc 201078             	jsr nm_mu
   280  77ff a5688504a56a8506   	+MOV32 rt_r,d1
   281  7807 a56c8500a56e8502   	+MOV32 rt_r+4,d0
   282  780f 60                 	rts
   283                          
   284                          nm_mu:
   285  7810 a5008560a5028562   	+MOV32 d0,rt_x
   286  7818 a5048564a5068566   	+MOV32 d1,rt_y
   287  7820 4cf600             	jmp rt_mulu32
   288                          
   289                          ; D0:D1 = D0:D1 * D2:D3 (the low 64 bits). keeps D2-D7
   290                          mul64:
   291  7823 a5048560a5068562   	+MOV32 d1,rt_x			; alo*blo, 64 bits
   292  782b a50c8564a50e8566   	+MOV32 d3,rt_y
   293  7833 20f600             	jsr rt_mulu32
   294  7836 a20600             	ldx #6
   295  7839 b568               -	lda rt_r,x
   296  783b 9588               	sta nm_w,x
   297  783d ca                 	dex
   298  783e ca                 	dex
   299  783f 10f8               	bpl -
   300  7841 a5008560a5028562   	+MOV32 d0,rt_x			; + ahi*blo << 32
   301  7849 a50c8564a50e8566   	+MOV32 d3,rt_y
   302  7851 207878             	jsr nm_mad
   303  7854 a5048560a5068562   	+MOV32 d1,rt_x			; + alo*bhi << 32
   304  785c a5088564a50a8566   	+MOV32 d2,rt_y
   305  7864 207878             	jsr nm_mad
   306  7867 a5888504a58a8506   	+MOV32 nm_w,d1
   307  786f a58c8500a58e8502   	+MOV32 nm_w+4,d0
   308  7877 60                 	rts
   309                          
   310                          nm_mad:
   311  7878 20f600             	jsr rt_mulu32
   312  787b 18                 	clc
   313  787c a58c               	lda nm_w+4
   314  787e 6568               	adc rt_r
   315  7880 858c               	sta nm_w+4
   316  7882 a58e               	lda nm_w+6
   317  7884 656a               	adc rt_r+2
   318  7886 858e               	sta nm_w+6
   319  7888 60                 	rts
   320                          
   321                          ; the 64 bit number at direct page X (high long), X+4 (low long) = -itself
   322                          nm_neg64:
   323  7889 38                 	sec
   324  788a a90000             	lda #0
   325  788d f504               	sbc 4,x
   326  788f 9504               	sta 4,x
   327  7891 a90000             	lda #0
   328  7894 f506               	sbc 6,x
   329  7896 9506               	sta 6,x
   330  7898 a90000             	lda #0
   331  789b f500               	sbc 0,x
   332  789d 9500               	sta 0,x
   333  789f a90000             	lda #0
   334  78a2 f502               	sbc 2,x
   335  78a4 9502               	sta 2,x
   336  78a6 60                 	rts
   337                          
   338                          ; D0:D1 / D2:D3 (signed, rounding toward zero) -> D0:D1 quotient, D2:D3 remainder (with
   339                          ; the sign of the dividend). keeps D4-D7
   340                          divs64:
   341  78a7 a508               	lda d2
   342  78a9 050a               	ora d2+2
   343  78ab 050c               	ora d3
   344  78ad 050e               	ora d3+2
   345  78af d006               	bne @go
   346  78b1 a905004ce91d       	+ERROR E_DZ
   347                          @go:
   348  78b7 6498               	stz nm_s
   349  78b9 a502               	lda d0+2
   350  78bb 100b               	bpl @p1
   351  78bd a20000             	ldx #d0
   352  78c0 208978             	jsr nm_neg64
   353  78c3 a90300             	lda #3
   354  78c6 8598               	sta nm_s
   355                          @p1:
   356  78c8 a50a               	lda d2+2
   357  78ca 100d               	bpl @p2
   358  78cc a20800             	ldx #d2
   359  78cf 208978             	jsr nm_neg64
   360  78d2 a598               	lda nm_s
   361  78d4 490100             	eor #1
   362  78d7 8598               	sta nm_s
   363                          @p2:
   364  78d9 6488               	stz nm_w			; the remainder (little endian)
   365  78db 648a               	stz nm_w+2
   366  78dd 648c               	stz nm_w+4
   367  78df 648e               	stz nm_w+6
   368  78e1 a24000             	ldx #64
   369                          @l:
   370  78e4 0604               	asl d1
   371  78e6 2606               	rol d1+2
   372  78e8 2600               	rol d0
   373  78ea 2602               	rol d0+2
   374  78ec 2688               	rol nm_w
   375  78ee 268a               	rol nm_w+2
   376  78f0 268c               	rol nm_w+4
   377  78f2 268e               	rol nm_w+6
   378  78f4 a58e               	lda nm_w+6
   379  78f6 c50a               	cmp d2+2
   380  78f8 d010               	bne @c
   381  78fa a58c               	lda nm_w+4
   382  78fc c508               	cmp d2
   383  78fe d00a               	bne @c
   384  7900 a58a               	lda nm_w+2
   385  7902 c50e               	cmp d3+2
   386  7904 d004               	bne @c
   387  7906 a588               	lda nm_w
   388  7908 c50c               	cmp d3
   389                          @c:
   390  790a 901b               	bcc @nx
   391  790c 38                 	sec
   392  790d a588               	lda nm_w
   393  790f e50c               	sbc d3
   394  7911 8588               	sta nm_w
   395  7913 a58a               	lda nm_w+2
   396  7915 e50e               	sbc d3+2
   397  7917 858a               	sta nm_w+2
   398  7919 a58c               	lda nm_w+4
   399  791b e508               	sbc d2
   400  791d 858c               	sta nm_w+4
   401  791f a58e               	lda nm_w+6
   402  7921 e50a               	sbc d2+2
   403  7923 858e               	sta nm_w+6
   404  7925 e604               	inc d1				; a quotient bit (bit 0 is clear after the shift)
   405                          @nx:
   406  7927 ca                 	dex
   407  7928 d0ba               	bne @l
   408  792a a588850ca58a850e   	+MOV32 nm_w,d3
   409  7932 a58c8508a58e850a   	+MOV32 nm_w+4,d2
   410  793a 4698               	lsr nm_s
   411  793c 9006               	bcc @q
   412  793e a20000             	ldx #d0
   413  7941 208978             	jsr nm_neg64
   414                          @q:
   415  7944 4698               	lsr nm_s
   416  7946 9006               	bcc @r
   417  7948 a20800             	ldx #d2
   418  794b 208978             	jsr nm_neg64
   419                          @r:
   420  794e 60                 	rts
   421                          
   422                          ; D0:D1 as signed decimal text -> A0 (zero terminated, in D_NUMBUF). keeps D0-D7/A1-A6
   423                          itoa:
   424  794f a5008588a502858a   	+MOV32 d0,nm_w			; nm_w = |D0:D1| (high long first)
   425  7957 a504858ca506858e   	+MOV32 d1,nm_w+4
   426  795f 6498               	stz nm_s
   427  7961 a502               	lda d0+2
   428  7963 1008               	bpl @p
   429  7965 e698               	inc nm_s
   430  7967 a28800             	ldx #nm_w
   431  796a 208978             	jsr nm_neg64
   432                          @p:
   433  796d a02801             	ldy #D_NUMBUF+40
   434  7970 a90000             	lda #0
   435                          @l:
   436  7973 e220               	+A8
   437  7975 9738               	sta [a6],y
   438  7977 c220               	+A16
   439  7979 a90000             	lda #0				; nm_w = nm_w / 10, A = the remainder
   440  797c a24000             	ldx #64
   441                          @d:
   442  797f 068c               	asl nm_w+4
   443  7981 268e               	rol nm_w+6
   444  7983 2688               	rol nm_w
   445  7985 268a               	rol nm_w+2
   446  7987 2a                 	rol
   447  7988 c90a00             	cmp #10
   448  798b 9005               	bcc @n
   449  798d e90a00             	sbc #10
   450  7990 e68c               	inc nm_w+4
   451                          @n:
   452  7992 ca                 	dex
   453  7993 d0ea               	bne @d
   454  7995 093000             	ora #'0'
   455  7998 88                 	dey
   456  7999 a688               	ldx nm_w
   457  799b d0d6               	bne @l
   458  799d a68a               	ldx nm_w+2
   459  799f d0d2               	bne @l
   460  79a1 a68c               	ldx nm_w+4
   461  79a3 d0ce               	bne @l
   462  79a5 a68e               	ldx nm_w+6
   463  79a7 d0ca               	bne @l
   464  79a9 e220               	+A8
   465  79ab 9738               	sta [a6],y
   466  79ad c220               	+A16
   467  79af a598               	lda nm_s
   468  79b1 f00a               	beq nm_a0y
   469  79b3 88                 	dey
   470  79b4 a92d00             	lda #'-'
   471  79b7 e220               	+A8
   472  79b9 9738               	sta [a6],y
   473  79bb c220               	+A16
   474                          ; A0 = A6 + Y
   475                          nm_a0y:
   476  79bd 98                 	tya
   477  79be 18                 	clc
   478  79bf 6538               	adc a6
   479  79c1 8520               	sta a0
   480  79c3 a53a               	lda a6+2
   481  79c5 690000             	adc #0
   482  79c8 8522               	sta a0+2
   483  79ca 60                 	rts
   484                          
   485                          ; VA (a number) as text -> A0 (zero terminated), no spaces added
   486                          numtext:
   487  79cb a08000b738         	+LDD D_VA
   488  79d0 c90100             	cmp #T_INT
   489  79d3 d01d               	bne @f
   490  79d5 a08400b7388500c8...	+LDD32 D_VA+4,d0
   491  79e2 a08800b7388504c8...	+LDD32 D_VA+8,d1
   492  79ef 4c4f79             	jmp itoa
   493                          @f:
   494  79f2 20ef75             	jsr nm_vain
   495  79f5 e220               	+A8
   496  79f7 a932               	lda #X+18			; 18 significant digits
   497  79f9 8f51fc1b           	sta FP_TOA
   498  79fd a20000             	ldx #0
   499  7a00 a00001             	ldy #D_NUMBUF
   500  7a03 bfc0fc1b           -	lda FPASCII,x
   501  7a07 9738               	sta [a6],y
   502  7a09 f00b               	beq @z
   503  7a0b e8                 	inx
   504  7a0c c8                 	iny
   505  7a0d e02000             	cpx #32
   506  7a10 d0f1               	bne -
   507  7a12 a900               	lda #0
   508  7a14 9738               	sta [a6],y
   509                          @z:
   510  7a16 c220               	+A16
   511  7a18 a00001             	ldy #D_NUMBUF
   512  7a1b 20bd79             	jsr nm_a0y
   513  7a1e a720               	lda [a0]			; -0 is 0
   514  7a20 c92d30             	cmp #'-'+'0'*256
   515  7a23 d010               	bne @r
   516  7a25 a00200             	ldy #2
   517  7a28 b720               	lda [a0],y
   518  7a2a 29ff00             	and #$00ff
   519  7a2d d006               	bne @r
   520  7a2f e620d002e622       	+INC32 a0
   521                          @r:
   522  7a35 60                 	rts
   523                          
   524                          ; is the character in A (low byte) a hex digit? -> carry clear and A = its value if so
   525                          nm_hexa:
   526  7a36 29ff00             	and #$00ff
   527  7a39 c96100             	cmp #'a'
   528  7a3c 9003               	bcc @u
   529  7a3e e92000             	sbc #$20
   530                          @u:
   531  7a41 38                 	sec
   532  7a42 e93000             	sbc #'0'
   533  7a45 9014               	bcc @no
   534  7a47 c90a00             	cmp #10
   535  7a4a 900d               	bcc @ok
   536  7a4c e90700             	sbc #7
   537  7a4f c90a00             	cmp #10
   538  7a52 9007               	bcc @no
   539  7a54 c91000             	cmp #16
   540  7a57 b001               	bcs @r
   541                          @ok:
   542  7a59 18                 	clc
   543                          @r:
   544  7a5a 60                 	rts
   545                          @no:
   546  7a5b 38                 	sec
   547  7a5c 60                 	rts
   548                          
   549                          ; is the character in A a digit? carry clear if so. keeps A
   550                          nm_dig:
   551  7a5d c93000             	cmp #'0'
   552  7a60 9004               	bcc @no
   553  7a62 c93a00             	cmp #'9'+1
   554  7a65 60                 	rts
   555                          @no:
   556  7a66 38                 	sec
   557  7a67 60                 	rts
   558                          
   559                          ; is D0.B a hex digit? -> D0 = its value, carry clear if so
   560                          hexval:
   561  7a68 a500               	lda d0
   562  7a6a 20367a             	jsr nm_hexa
   563  7a6d b002               	bcs @r
   564  7a6f 8500               	sta d0
   565                          @r:
   566  7a71 60                 	rts
   567                          
   568                          ; D0:D1 = D0:D1 << 1
   569                          nm_x2:
   570  7a72 0604               	asl d1
   571  7a74 2606               	rol d1+2
   572  7a76 2600               	rol d0
   573  7a78 2602               	rol d0+2
   574  7a7a 60                 	rts
   575                          
   576                          ; hex digits at A0 -> D0:D1, D2 = how many. Overflow if more than 16
   577                          hexnum:
   578  7a7b 64006402           	+CLR32 d0
   579  7a7f 64046406           	+CLR32 d1
   580  7a83 6408640a           	+CLR32 d2
   581                          @l:
   582  7a87 a720               	lda [a0]
   583  7a89 20367a             	jsr nm_hexa
   584  7a8c b024               	bcs @e
   585  7a8e 850c               	sta d3
   586  7a90 640e               	stz d3+2
   587  7a92 e620d002e622       	+INC32 a0
   588  7a98 e608               	inc d2
   589  7a9a a508               	lda d2
   590  7a9c c91100             	cmp #17
   591  7a9f b012               	bcs @ov
   592  7aa1 a20400             	ldx #4
   593  7aa4 20727a             -	jsr nm_x2
   594  7aa7 ca                 	dex
   595  7aa8 d0fa               	bne -
   596  7aaa a504               	lda d1
   597  7aac 050c               	ora d3
   598  7aae 8504               	sta d1
   599  7ab0 80d5               	bra @l
   600                          @e:
   601  7ab2 60                 	rts
   602                          @ov:
   603  7ab3 4c9576             	jmp nm_ov
   604                          
   605                          ; a number at A0 -> VA, A0 after it. N set (D0 = -1) if there isn't one. Forms: 123 (an
   606                          ; integer), 1.5 or 1E10 (a float), &HFF or 0FFh (hex, 64 bits)
   607                          parsenum:
   608  7ab6 a720               	lda [a0]
   609  7ab8 29ff00             	and #$00ff
   610  7abb c92600             	cmp #'&'
   611  7abe d02b               	bne @h
   612  7ac0 a00100             	ldy #1
   613  7ac3 b720               	lda [a0],y
   614  7ac5 29ff00             	and #$00ff
   615  7ac8 c94800             	cmp #'H'
   616  7acb f005               	beq @amp
   617  7acd c96800             	cmp #'h'
   618  7ad0 d016               	bne @fl
   619                          @amp:
   620  7ad2 18a5206902008520...	+ADDI32 2,a0
   621  7ae1 207b7a             	jsr hexnum
   622  7ae4 a508               	lda d2
   623  7ae6 d02d               	bne @int
   624                          @fl:
   625  7ae8 828001             	brl @fail
   626                          @h:
   627  7aeb a00000             	ldy #0				; hex with an h at the end? (it has to start with a digit)
   628                          @hl:
   629  7aee b720               	lda [a0],y
   630  7af0 20367a             	jsr nm_hexa
   631  7af3 b003               	bcs @he
   632  7af5 c8                 	iny
   633  7af6 80f6               	bra @hl
   634                          @he:
   635  7af8 c00000             	cpy #0
   636  7afb f023               	beq @dec
   637  7afd b720               	lda [a0],y
   638  7aff 29ff00             	and #$00ff
   639  7b02 c94800             	cmp #'H'
   640  7b05 f005               	beq @hx
   641  7b07 c96800             	cmp #'h'
   642  7b0a d014               	bne @dec
   643                          @hx:
   644  7b0c 207b7a             	jsr hexnum
   645  7b0f e620d002e622       	+INC32 a0			; the h
   646                          @int:
   647  7b15 208082             	jsr setint
   648  7b18 a90000             	lda #0
   649  7b1b 8500               	sta d0
   650  7b1d 8502               	sta d0+2
   651  7b1f 60                 	rts
   652                          @dec:
   653  7b20 a00000             	ldy #0				; Y: length so far
   654  7b23 a20000             	ldx #0				; digits
   655  7b26 649a               	stz nm_f			; float?
   656                          @d1:
   657  7b28 b720               	lda [a0],y
   658  7b2a 29ff00             	and #$00ff
   659  7b2d 205d7a             	jsr nm_dig
   660  7b30 b004               	bcs @pt
   661  7b32 c8                 	iny
   662  7b33 e8                 	inx
   663  7b34 80f2               	bra @d1
   664                          @pt:
   665  7b36 c92e00             	cmp #'.'
   666  7b39 d011               	bne @ex
   667  7b3b e69a               	inc nm_f
   668  7b3d c8                 	iny
   669                          @d2:
   670  7b3e b720               	lda [a0],y
   671  7b40 29ff00             	and #$00ff
   672  7b43 205d7a             	jsr nm_dig
   673  7b46 b004               	bcs @ex
   674  7b48 c8                 	iny
   675  7b49 e8                 	inx
   676  7b4a 80f2               	bra @d2
   677                          @ex:
   678  7b4c 869c               	stx nm_n
   679  7b4e 8a                 	txa
   680  7b4f f03b               	beq @chk			; no digits: fails below
   681  7b51 b720               	lda [a0],y
   682  7b53 29ff00             	and #$00ff
   683  7b56 c94500             	cmp #'E'
   684  7b59 f005               	beq @e1
   685  7b5b c96500             	cmp #'e'
   686  7b5e d02c               	bne @chk
   687                          @e1:
   688  7b60 bb                 	tyx				; in case it isn't an exponent
   689  7b61 c8                 	iny
   690  7b62 b720               	lda [a0],y
   691  7b64 29ff00             	and #$00ff
   692  7b67 c92b00             	cmp #'+'
   693  7b6a f005               	beq @e2
   694  7b6c c92d00             	cmp #'-'
   695  7b6f d001               	bne @e3
   696                          @e2:
   697  7b71 c8                 	iny
   698                          @e3:
   699  7b72 b720               	lda [a0],y
   700  7b74 29ff00             	and #$00ff
   701  7b77 205d7a             	jsr nm_dig
   702  7b7a 9003               	bcc @e4
   703  7b7c 9b                 	txy				; not an exponent after all
   704  7b7d 800d               	bra @chk
   705                          @e4:
   706  7b7f e69a               	inc nm_f
   707                          @e5:
   708  7b81 c8                 	iny
   709  7b82 b720               	lda [a0],y
   710  7b84 29ff00             	and #$00ff
   711  7b87 205d7a             	jsr nm_dig
   712  7b8a 90f5               	bcc @e5
   713                          @chk:
   714  7b8c 849e               	sty nm_len			; nm_st = the start, A0 after the number
   715  7b8e a52085a0a52285a2   	+MOV32 a0,nm_st
   716  7b96 98                 	tya
   717  7b97 18                 	clc
   718  7b98 6520               	adc a0
   719  7b9a 8520               	sta a0
   720  7b9c a522               	lda a0+2
   721  7b9e 690000             	adc #0
   722  7ba1 8522               	sta a0+2
   723  7ba3 a59c               	lda nm_n
   724  7ba5 d003               	bne @nz
   725  7ba7 4c6b7c             	jmp @fail
   726                          @nz:
   727  7baa a59a               	lda nm_f
   728  7bac d075               	bne @flt
   729  7bae a59c               	lda nm_n
   730  7bb0 c91400             	cmp #20
   731  7bb3 b06e               	bcs @flt
   732                          	; an integer of up to 19 digits (too big for 64 bits signed: a float)
   733  7bb5 64006402           	+CLR32 d0
   734  7bb9 64046406           	+CLR32 d1
   735  7bbd a00000             	ldy #0
   736                          @il:
   737  7bc0 c49e               	cpy nm_len
   738  7bc2 f058               	beq @ichk
   739  7bc4 20727a             	jsr nm_x2			; *2
   740  7bc7 a5008590a5028592   	+MOV32 d0,nm_t
   741  7bcf a5048594a5068596   	+MOV32 d1,nm_t+4
   742  7bd7 20727a             	jsr nm_x2			; *8
   743  7bda 20727a             	jsr nm_x2
   744  7bdd b7a0               	lda [nm_st],y			; + the digit
   745  7bdf 29ff00             	and #$00ff
   746  7be2 38                 	sec
   747  7be3 e93000             	sbc #'0'
   748  7be6 18                 	clc
   749  7be7 6504               	adc d1
   750  7be9 8504               	sta d1
   751  7beb a506               	lda d1+2
   752  7bed 690000             	adc #0
   753  7bf0 8506               	sta d1+2
   754  7bf2 a500               	lda d0
   755  7bf4 690000             	adc #0
   756  7bf7 8500               	sta d0
   757  7bf9 a502               	lda d0+2
   758  7bfb 690000             	adc #0
   759  7bfe 8502               	sta d0+2
   760  7c00 18                 	clc				; + *2
   761  7c01 a504               	lda d1
   762  7c03 6594               	adc nm_t+4
   763  7c05 8504               	sta d1
   764  7c07 a506               	lda d1+2
   765  7c09 6596               	adc nm_t+6
   766  7c0b 8506               	sta d1+2
   767  7c0d a500               	lda d0
   768  7c0f 6590               	adc nm_t
   769  7c11 8500               	sta d0
   770  7c13 a502               	lda d0+2
   771  7c15 6592               	adc nm_t+2
   772  7c17 8502               	sta d0+2
   773  7c19 c8                 	iny
   774  7c1a 80a4               	bra @il
   775                          @ichk:
   776  7c1c a502               	lda d0+2
   777  7c1e 3003               	bmi @flt
   778  7c20 4c157b             	jmp @int
   779                          @flt:
   780                          	; the driver reads it
   781  7c23 a59e               	lda nm_len
   782  7c25 c92000             	cmp #32
   783  7c28 b041               	bcs @fail
   784  7c2a a00000             	ldy #0
   785  7c2d e220               	+A8
   786  7c2f c49e               -	cpy nm_len
   787  7c31 f00a               	beq +
   788  7c33 b7a0               	lda [nm_st],y
   789  7c35 bb                 	tyx
   790  7c36 9fc0fc1b           	sta FPASCII,x
   791  7c3a c8                 	iny
   792  7c3b 80f2               	bra -
   793  7c3d bb                 +	tyx
   794  7c3e a900               	lda #0
   795  7c40 9fc0fc1b           	sta FPASCII,x
   796  7c44 a920               	lda #X
   797  7c46 8f50fc1b           	sta FP_FROMA
   798  7c4a afbffc1b           	lda FPCOND
   799  7c4e c220               	+A16
   800  7c50 294000             	and #$40
   801  7c53 d016               	bne @fail
   802  7c55 205576             	jsr fcheck
   803  7c58 200976             	jsr nm_vaout
   804  7c5b a90200             	lda #T_FLT
   805  7c5e a080009738         	+STD D_VA
   806  7c63 a90000             	lda #0
   807  7c66 8500               	sta d0
   808  7c68 8502               	sta d0+2
   809  7c6a 60                 	rts
   810                          @fail:
   811  7c6b a9ffff             	lda #$ffff
   812  7c6e 8500               	sta d0
   813  7c70 8502               	sta d0+2
   814  7c72 60                 	rts
   815                          
   816                          ; text at A0, length D0, to a number in VA. D0 = 0 if it was all a number (spaces around
   817                          ; it are fine), 1 if a number had other text after it, -1 if there was no number (VA = 0)
   818                          strnum:
   819  7c73 a502               	lda d0+2
   820  7c75 d007               	bne @63
   821  7c77 a500               	lda d0
   822  7c79 c94000             	cmp #64
   823  7c7c 9003               	bcc @c
   824                          @63:
   825  7c7e a93f00             	lda #63
   826                          @c:
   827  7c81 aa                 	tax
   828  7c82 18a5386940018524...	+LEAD D_SCRATCH,a1
   829  7c91 a00000             	ldy #0
   830  7c94 e220               	+A8
   831  7c96 e00000             	cpx #0
   832  7c99 f008               	beq @z
   833  7c9b b720               -	lda [a0],y
   834  7c9d 9724               	sta [a1],y
   835  7c9f c8                 	iny
   836  7ca0 ca                 	dex
   837  7ca1 d0f8               	bne -
   838                          @z:
   839  7ca3 a900               	lda #0
   840  7ca5 9724               	sta [a1],y
   841  7ca7 c220               	+A16
   842  7ca9 a5248520a5268522   	+MOV32 a1,a0
   843  7cb1 20ea10             	jsr peeka0
   844  7cb4 641c641e           	+CLR32 d7			; negative
   845  7cb8 a500               	lda d0
   846  7cba 29ff00             	and #$00ff
   847  7cbd c92d00             	cmp #'-'
   848  7cc0 d004               	bne @pl
   849  7cc2 e61c               	inc d7
   850  7cc4 8005               	bra @sg
   851                          @pl:
   852  7cc6 c92b00             	cmp #'+'
   853  7cc9 d006               	bne @n
   854                          @sg:
   855  7ccb e620d002e622       	+INC32 a0
   856                          @n:
   857  7cd1 a720               	lda [a0]
   858  7cd3 29ff00             	and #$00ff
   859  7cd6 c92e00             	cmp #'.'
   860  7cd9 f00a               	beq @p
   861  7cdb c92600             	cmp #'&'
   862  7cde f005               	beq @p
   863  7ce0 205d7a             	jsr nm_dig
   864  7ce3 b02a               	bcs @none
   865                          @p:
   866  7ce5 20b67a             	jsr parsenum			; (keeps D7)
   867  7ce8 a502               	lda d0+2
   868  7cea 3023               	bmi @none
   869  7cec a51c               	lda d7
   870  7cee f00d               	beq @e
   871  7cf0 d422d420           	+PUSH32 a0
   872  7cf4 20543f             	jsr negva
   873  7cf7 688520688522       	+POP32 a0
   874                          @e:
   875  7cfd 20ea10             	jsr peeka0
   876  7d00 a500               	lda d0
   877  7d02 29ff00             	and #$00ff
   878  7d05 f003               	beq @s
   879  7d07 a90100             	lda #1
   880                          @s:
   881  7d0a 6402               	stz d0+2
   882  7d0c 8500               	sta d0
   883  7d0e 60                 	rts
   884                          @none:
   885  7d0f 64006402           	+CLR32 d0
   886  7d13 64046406           	+CLR32 d1
   887  7d17 208082             	jsr setint
   888  7d1a a9ffff             	lda #$ffff
   889  7d1d 8500               	sta d0
   890  7d1f 8502               	sta d0+2
   891  7d21 60                 	rts
   892                          
   893                          ; ---------------------------------------------------------------- strings
   894                          
   895                          ; D1 = (D0 + 1) and -2
   896                          nm_even:
   897  7d22 18                 	clc
   898  7d23 a500               	lda d0
   899  7d25 690100             	adc #1
   900  7d28 29feff             	and #$fffe
   901  7d2b 8504               	sta d1
   902  7d2d a502               	lda d0+2
   903  7d2f 690000             	adc #0
   904  7d32 8506               	sta d1+2
   905  7d34 60                 	rts
   906                          
   907                          ; room for D0 bytes of temporary string -> A0. keeps D0
   908                          talloc:
   909  7d35 20227d             	jsr nm_even
   910  7d38 a02000b7388520c8...	+LDD32 D_TMPPTR,a0
   911  7d45 38a520e5048520a5...	+SUB32 d1,a0
   912  7d52 a01e00             	ldy #D_STRTOP+2
   913  7d55 a522               	lda a0+2
   914  7d57 d738               	cmp [a6],y
   915  7d59 d007               	bne @c
   916  7d5b a01c00             	ldy #D_STRTOP
   917  7d5e a520               	lda a0
   918  7d60 d738               	cmp [a6],y
   919                          @c:
   920  7d62 b003               	bcs @ok
   921  7d64 4ca776             	jmp nm_om
   922                          @ok:
   923  7d67 a02000a5209738c8...	+STD32 a0,D_TMPPTR
   924  7d74 60                 	rts
   925                          
   926                          ; copy D0 bytes from A0 to A1 (A0 and A1 end after them, D0 = 0)
   927                          copyb:
   928  7d75 a500               	lda d0
   929  7d77 0502               	ora d0+2
   930  7d79 f03f               	beq @r
   931  7d7b a00000             	ldy #0
   932  7d7e a600               	ldx d0				; X: the count mod 65536, D0+2: the 64K rounds left
   933  7d80 d002               	bne @l
   934  7d82 c602               	dec d0+2
   935                          @l:
   936  7d84 e220               	+A8
   937  7d86 b720               	lda [a0],y
   938  7d88 9724               	sta [a1],y
   939  7d8a c220               	+A16
   940  7d8c c8                 	iny
   941  7d8d d004               	bne @n
   942  7d8f e622               	inc a0+2
   943  7d91 e626               	inc a1+2
   944                          @n:
   945  7d93 ca                 	dex
   946  7d94 d0ee               	bne @l
   947  7d96 a502               	lda d0+2
   948  7d98 f004               	beq @d
   949  7d9a c602               	dec d0+2
   950  7d9c 80e6               	bra @l
   951                          @d:
   952  7d9e 6400               	stz d0
   953  7da0 98                 	tya
   954  7da1 18                 	clc
   955  7da2 6520               	adc a0
   956  7da4 8520               	sta a0
   957  7da6 a522               	lda a0+2
   958  7da8 690000             	adc #0
   959  7dab 8522               	sta a0+2
   960  7dad 98                 	tya
   961  7dae 18                 	clc
   962  7daf 6524               	adc a1
   963  7db1 8524               	sta a1
   964  7db3 a526               	lda a1+2
   965  7db5 690000             	adc #0
   966  7db8 8526               	sta a1+2
   967                          @r:
   968  7dba 60                 	rts
   969                          
   970                          ; VA = a new temporary string of D0 bytes -> A0 = where to put them. keeps D0
   971                          mkstr:
   972  7dbb a502               	lda d0+2
   973  7dbd d026               	bne nm_lsj
   974  7dbf 20357d             	jsr talloc
   975                          nm_setstr:
   976  7dc2 a90300             	lda #T_STR
   977  7dc5 a080009738         	+STD D_VA
   978  7dca a08400a5209738c8...	+STD32 a0,D_VA+4
   979  7dd7 a08800a5009738c8...	+STD32 d0,D_VA+8
   980  7de4 60                 	rts
   981                          nm_lsj:
   982  7de5 4cad76             	jmp nm_ls
   983                          
   984                          ; VA = VB + VA (strings)
   985                          concat:
   986  7de8 a09800b7388500c8...	+LDD32 D_VB+8,d0
   987  7df5 a08800             	ldy #D_VA+8
   988  7df8 18                 	clc
   989  7df9 a500               	lda d0
   990  7dfb 7738               	adc [a6],y
   991  7dfd 8500               	sta d0
   992  7dff c8                 	iny
   993  7e00 c8                 	iny
   994  7e01 a502               	lda d0+2
   995  7e03 7738               	adc [a6],y
   996  7e05 8502               	sta d0+2
   997  7e07 d0dc               	bne nm_lsj
   998  7e09 20357d             	jsr talloc
   999  7e0c a5208524a5228526   	+MOV32 a0,a1
  1000  7e14 d422d420           	+PUSH32 a0
  1001  7e18 d402d400           	+PUSH32 d0
  1002  7e1c a09400b7388520c8...	+LDD32 D_VB+4,a0
  1003  7e29 a09800b7388500c8...	+LDD32 D_VB+8,d0
  1004  7e36 20757d             	jsr copyb
  1005  7e39 a08400b7388520c8...	+LDD32 D_VA+4,a0
  1006  7e46 a08800b7388500c8...	+LDD32 D_VA+8,d0
  1007  7e53 20757d             	jsr copyb
  1008  7e56 688500688502       	+POP32 d0
  1009  7e5c 688520688522       	+POP32 a0
  1010  7e62 825dff             	brl nm_setstr
  1011                          
  1012                          ; nm_sz = the size of a heap block holding as many characters as the long at direct
  1013                          ; page X (BLKSIZE: ((n + 1) and -2) + 8)
  1014                          nm_bsz:
  1015  7e65 18                 	clc
  1016  7e66 b500               	lda 0,x
  1017  7e68 690900             	adc #9
  1018  7e6b 29feff             	and #$fffe
  1019  7e6e 85ac               	sta nm_sz
  1020  7e70 b502               	lda 2,x
  1021  7e72 690000             	adc #0
  1022  7e75 85ae               	sta nm_sz+2
  1023  7e77 60                 	rts
  1024                          
  1025                          ; D1 = BLKSIZE(D0)
  1026                          nm_blksz:
  1027  7e78 a20000             	ldx #d0
  1028  7e7b 20657e             	jsr nm_bsz
  1029  7e7e a5ac8504a5ae8506   	+MOV32 nm_sz,d1
  1030  7e86 60                 	rts
  1031                          
  1032                          ; A0 = STRTOP, A2 = A0 + D1: carry set if A2 <= TMPPTR (it fits)
  1033                          nm_fit:
  1034  7e87 a01c00b7388520c8...	+LDD32 D_STRTOP,a0
  1035  7e94 18                 	clc
  1036  7e95 a520               	lda a0
  1037  7e97 6504               	adc d1
  1038  7e99 8528               	sta a2
  1039  7e9b a522               	lda a0+2
  1040  7e9d 6506               	adc d1+2
  1041  7e9f 852a               	sta a2+2
  1042  7ea1 a02200             	ldy #D_TMPPTR+2
  1043  7ea4 b738               	lda [a6],y
  1044  7ea6 c52a               	cmp a2+2
  1045  7ea8 d007               	bne @r
  1046  7eaa a02000             	ldy #D_TMPPTR
  1047  7ead b738               	lda [a6],y
  1048  7eaf c528               	cmp a2
  1049                          @r:
  1050  7eb1 60                 	rts
  1051                          
  1052                          ; store the string VA in the descriptor at A1 (a string variable)
  1053                          strassign:
  1054  7eb2 a08800b7388500c8...	+LDD32 D_VA+8,d0
  1055  7ebf a500               	lda d0
  1056  7ec1 0502               	ora d0+2
  1057  7ec3 d018               	bne @ne
  1058  7ec5 20ba7f             	jsr freestr			; empty
  1059  7ec8 a90000             	lda #0
  1060  7ecb 8724               	sta [a1]
  1061  7ecd a00200             	ldy #2
  1062  7ed0 9724               	sta [a1],y
  1063  7ed2 a00400             	ldy #4
  1064  7ed5 9724               	sta [a1],y
  1065  7ed7 a00600             	ldy #6
  1066  7eda 9724               	sta [a1],y
  1067  7edc 60                 	rts
  1068                          @ne:
  1069  7edd 20787e             	jsr nm_blksz
  1070  7ee0 20877e             	jsr nm_fit
  1071  7ee3 b045               	bcs @ok
  1072  7ee5 d402d400           	+PUSH32 d0
  1073  7ee9 d406d404           	+PUSH32 d1
  1074  7eed d426d424           	+PUSH32 a1
  1075  7ef1 18a5386984008540...	+LEAD D_VA+4,t0			; the source can move too
  1076  7f00 a04400a5409738c8...	+STD32 t0,D_GCROOT
  1077  7f0d 205480             	jsr gc
  1078  7f10 688524688526       	+POP32 a1
  1079  7f16 688504688506       	+POP32 d1
  1080  7f1c 688500688502       	+POP32 d0
  1081  7f22 20877e             	jsr nm_fit
  1082  7f25 b003               	bcs @ok
  1083  7f27 4ca776             	jmp nm_om
  1084                          @ok:
  1085  7f2a a01c00a5289738c8...	+STD32 a2,D_STRTOP
  1086  7f37 a524               	lda a1				; owner
  1087  7f39 8720               	sta [a0]
  1088  7f3b a00200             	ldy #2
  1089  7f3e a526               	lda a1+2
  1090  7f40 9720               	sta [a0],y
  1091  7f42 a00400             	ldy #4				; length
  1092  7f45 a500               	lda d0
  1093  7f47 9720               	sta [a0],y
  1094  7f49 a00600             	ldy #6
  1095  7f4c a502               	lda d0+2
  1096  7f4e 9720               	sta [a0],y
  1097  7f50 18a5206908008520...	+ADDI32 8,a0
  1098  7f5f a520852ca522852e   	+MOV32 a0,a3			; the characters
  1099  7f67 d402d400           	+PUSH32 d0
  1100  7f6b d426d424           	+PUSH32 a1
  1101  7f6f d42ed42c           	+PUSH32 a3
  1102  7f73 a5208524a5228526   	+MOV32 a0,a1
  1103  7f7b a08400b7388520c8...	+LDD32 D_VA+4,a0
  1104  7f88 20757d             	jsr copyb
  1105  7f8b 68852c68852e       	+POP32 a3
  1106  7f91 688524688526       	+POP32 a1
  1107  7f97 688500688502       	+POP32 d0
  1108  7f9d 20ba7f             	jsr freestr
  1109  7fa0 a52c               	lda a3
  1110  7fa2 8724               	sta [a1]
  1111  7fa4 a00200             	ldy #2
  1112  7fa7 a52e               	lda a3+2
  1113  7fa9 9724               	sta [a1],y
  1114  7fab a00400             	ldy #4
  1115  7fae a500               	lda d0
  1116  7fb0 9724               	sta [a1],y
  1117  7fb2 a00600             	ldy #6
  1118  7fb5 a502               	lda d0+2
  1119  7fb7 9724               	sta [a1],y
  1120                          nm_rts:
  1121  7fb9 60                 	rts
  1122                          
  1123                          ; the descriptor at A1 lets go of its heap block. keeps D0/A1/A3
  1124                          freestr:
  1125  7fba a724               	lda [a1]
  1126  7fbc 8508               	sta d2
  1127  7fbe a00200             	ldy #2
  1128  7fc1 b724               	lda [a1],y
  1129  7fc3 850a               	sta d2+2
  1130  7fc5 0508               	ora d2
  1131  7fc7 f0f0               	beq nm_rts
  1132  7fc9 a508               	lda d2				; only a heap block can be let go of (a parameter can
  1133  7fcb 4a                 	lsr				; point at program text or a temporary string)
  1134  7fcc b0eb               	bcs nm_rts
  1135  7fce a01800b7388540c8...	+LDD32 D_STRBOT,t0
  1136  7fdb a50ac542d004a508...	+CMP32 t0,d2
  1137  7fe5 906c               	bcc @r
  1138  7fe7 a01c00b7388540c8...	+LDD32 D_STRTOP,t0
  1139  7ff4 a50ac542d004a508...	+CMP32 t0,d2
  1140  7ffe b053               	bcs @r
  1141  8000 38                 	sec
  1142  8001 a508               	lda d2
  1143  8003 e90800             	sbc #8
  1144  8006 8528               	sta a2
  1145  8008 a50a               	lda d2+2
  1146  800a e90000             	sbc #0
  1147  800d 852a               	sta a2+2
  1148  800f a728               	lda [a2]			; the block's owner must be A1
  1149  8011 c524               	cmp a1
  1150  8013 d03e               	bne @r
  1151  8015 a00200             	ldy #2
  1152  8018 b728               	lda [a2],y
  1153  801a c526               	cmp a1+2
  1154  801c d035               	bne @r
  1155  801e a90000             	lda #0
  1156  8021 8728               	sta [a2]
  1157  8023 9728               	sta [a2],y
  1158  8025 a00400             	ldy #4				; its length
  1159  8028 b728               	lda [a2],y
  1160  802a 8540               	sta t0
  1161  802c a00600             	ldy #6
  1162  802f b728               	lda [a2],y
  1163  8031 8542               	sta t0+2
  1164  8033 a24000             	ldx #t0
  1165  8036 20657e             	jsr nm_bsz
  1166  8039 a5ac8504a5ae8506   	+MOV32 nm_sz,d1
  1167  8041 a02400             	ldy #D_GARBAGE
  1168  8044 18                 	clc
  1169  8045 b738               	lda [a6],y
  1170  8047 6504               	adc d1
  1171  8049 9738               	sta [a6],y
  1172  804b c8                 	iny
  1173  804c c8                 	iny
  1174  804d b738               	lda [a6],y
  1175  804f 6506               	adc d1+2
  1176  8051 9738               	sta [a6],y
  1177                          @r:
  1178  8053 60                 	rts
  1179                          
  1180                          ; garbage collection: slide the live strings in the heap down over the dead ones. A live
  1181                          ; block's owner still points at it. D_GCROOT, if set, is one more string pointer to update.
  1182                          ; keeps all the pseudo registers
  1183                          gc:
  1184  8054 a05c07b7388580c8...	+LDD32 D_GCFLOOR,nm_p		; in an FN/PROC call: only what the call made
  1185  8061 a5800582           	+TST32 nm_p
  1186  8065 d00d               	bne @fl
  1187  8067 a01800b7388580c8...	+LDD32 D_STRBOT,nm_p
  1188                          @fl:
  1189  8074 a5808584a5828586   	+MOV32 nm_p,nm_q		; nm_p: from, nm_q: to
  1190  807c a01c00b73885a4c8...	+LDD32 D_STRTOP,nm_top
  1191  8089 a04400b73885b4c8...	+LDD32 D_GCROOT,nm_root
  1192                          @l:
  1193  8096 a582c5a6d004a580...	+CMP32 nm_top,nm_p
  1194  80a0 9042               	bcc @go
  1195  80a2 a01c00a5849738c8...	+STD32 nm_q,D_STRTOP
  1196  80af a02400a900009738...	+CLRD32 D_GARBAGE
  1197  80bb a04400a900009738...	+CLRD32 D_GCROOT
  1198  80c7 60                 	rts
  1199                          @same:
  1200  80c8 18a58465ac8584a5...	+ADD32 nm_sz,nm_q
  1201                          @dead:
  1202  80d5 18a58065ac8580a5...	+ADD32 nm_sz,nm_p
  1203  80e2 80b2               	bra @l
  1204                          @go:
  1205  80e4 a00400             	ldy #4				; the length
  1206  80e7 b780               	lda [nm_p],y
  1207  80e9 85a8               	sta nm_bl
  1208  80eb c8                 	iny
  1209  80ec c8                 	iny
  1210  80ed b780               	lda [nm_p],y
  1211  80ef 85aa               	sta nm_bl+2
  1212  80f1 a2a800             	ldx #nm_bl
  1213  80f4 20657e             	jsr nm_bsz
  1214  80f7 a780               	lda [nm_p]			; owner
  1215  80f9 85b0               	sta nm_own
  1216  80fb a00200             	ldy #2
  1217  80fe b780               	lda [nm_p],y
  1218  8100 85b2               	sta nm_own+2
  1219  8102 05b0               	ora nm_own
  1220  8104 f0cf               	beq @dead
  1221  8106 18                 	clc				; nm_e = from + 8
  1222  8107 a580               	lda nm_p
  1223  8109 690800             	adc #8
  1224  810c 85bc               	sta nm_e
  1225  810e a582               	lda nm_p+2
  1226  8110 690000             	adc #0
  1227  8113 85be               	sta nm_e+2
  1228  8115 a7b0               	lda [nm_own]
  1229  8117 c5bc               	cmp nm_e
  1230  8119 d0ba               	bne @dead
  1231  811b b7b0               	lda [nm_own],y
  1232  811d c5be               	cmp nm_e+2
  1233  811f d0b4               	bne @dead
  1234  8121 18                 	clc				; the owner points at the new place
  1235  8122 a584               	lda nm_q
  1236  8124 690800             	adc #8
  1237  8127 87b0               	sta [nm_own]
  1238  8129 a586               	lda nm_q+2
  1239  812b 690000             	adc #0
  1240  812e 97b0               	sta [nm_own],y
  1241  8130 a5b4               	lda nm_root
  1242  8132 05b6               	ora nm_root+2
  1243  8134 f04c               	beq @mv
  1244  8136 a7b4               	lda [nm_root]			; root pointer
  1245  8138 85b8               	sta nm_r
  1246  813a b7b4               	lda [nm_root],y
  1247  813c 85ba               	sta nm_r+2
  1248  813e a5bac5bed004a5b8...	+CMP32 nm_e,nm_r
  1249  8148 9038               	bcc @mv
  1250  814a 18a5bc65a885bca5...	+ADD32 nm_bl,nm_e
  1251  8157 a5bac5bed004a5b8...	+CMP32 nm_e,nm_r
  1252  8161 f002               	beq @rt
  1253  8163 b01d               	bcs @mv
  1254                          @rt:
  1255  8165 18                 	clc
  1256  8166 a5b8               	lda nm_r
  1257  8168 6584               	adc nm_q
  1258  816a 85b8               	sta nm_r
  1259  816c a5ba               	lda nm_r+2
  1260  816e 6586               	adc nm_q+2
  1261  8170 85ba               	sta nm_r+2
  1262  8172 38                 	sec
  1263  8173 a5b8               	lda nm_r
  1264  8175 e580               	sbc nm_p
  1265  8177 87b4               	sta [nm_root]
  1266  8179 a00200             	ldy #2
  1267  817c a5ba               	lda nm_r+2
  1268  817e e582               	sbc nm_p+2
  1269  8180 97b4               	sta [nm_root],y
  1270                          @mv:
  1271  8182 a586c582d004a584...	+CMP32 nm_p,nm_q
  1272  818c d003               	bne @cp
  1273  818e 4cc880             	jmp @same
  1274                          @cp:
  1275  8191 a5ae               	lda nm_sz+2			; X = words to move
  1276  8193 4a                 	lsr
  1277  8194 a5ac               	lda nm_sz
  1278  8196 6a                 	ror
  1279  8197 aa                 	tax
  1280  8198 a00000             	ldy #0
  1281                          @c:
  1282  819b b780               	lda [nm_p],y
  1283  819d 9784               	sta [nm_q],y
  1284  819f c8                 	iny
  1285  81a0 c8                 	iny
  1286  81a1 d004               	bne @cn
  1287  81a3 e682               	inc nm_p+2
  1288  81a5 e686               	inc nm_q+2
  1289                          @cn:
  1290  81a7 ca                 	dex
  1291  81a8 d0f1               	bne @c
  1292  81aa 98                 	tya
  1293  81ab 18                 	clc
  1294  81ac 6580               	adc nm_p
  1295  81ae 8580               	sta nm_p
  1296  81b0 a582               	lda nm_p+2
  1297  81b2 690000             	adc #0
  1298  81b5 8582               	sta nm_p+2
  1299  81b7 98                 	tya
  1300  81b8 18                 	clc
  1301  81b9 6584               	adc nm_q
  1302  81bb 8584               	sta nm_q
  1303  81bd a586               	lda nm_q+2
  1304  81bf 690000             	adc #0
  1305  81c2 8586               	sta nm_q+2
  1306  81c4 82cffe             	brl @l
  1307                          
  1308                          ; ---------------------------------------------------------------- evaluation helpers
  1309                          
  1310                          evalnum:
  1311  81c7 20923d             	jsr eval
  1312  81ca a08000b738         	+LDD D_VA
  1313  81cf c90300             	cmp #T_STR
  1314  81d2 f001               	beq @tm
  1315  81d4 60                 	rts
  1316                          @tm:
  1317  81d5 4ca176             	jmp nm_tm
  1318                          
  1319                          evalstr:
  1320  81d8 20923d             	jsr eval
  1321  81db a08000b738         	+LDD D_VA
  1322  81e0 c90300             	cmp #T_STR
  1323  81e3 d001               	bne @tm
  1324  81e5 60                 	rts
  1325                          @tm:
  1326  81e6 4ca176             	jmp nm_tm
  1327                          
  1328                          ; -> D0:D1
  1329                          evalint:
  1330  81e9 20c781             	jsr evalnum
  1331  81ec 18a5386980008520...	+LEAD D_VA,a0
  1332  81fb 4cb376             	jmp toint
  1333                          
  1334                          ; a 24 bit address -> D1
  1335                          evaladdr:
  1336  81fe 20e981             	jsr evalint
  1337  8201 a506               	lda d1+2
  1338  8203 c90001             	cmp #$0100
  1339  8206 800c               	bra nm_chk
  1340                          
  1341                          ; 0-255 -> D1
  1342                          evalbyte:
  1343  8208 20e981             	jsr evalint
  1344  820b a506               	lda d1+2
  1345  820d d00e               	bne nm_fcj
  1346  820f a504               	lda d1
  1347  8211 c90001             	cmp #256
  1348                          nm_chk:					; carry clear and D0 = 0, or Illegal function call
  1349  8214 b007               	bcs nm_fcj
  1350  8216 a500               	lda d0
  1351  8218 0502               	ora d0+2
  1352  821a d001               	bne nm_fcj
  1353  821c 60                 	rts
  1354                          nm_fcj:
  1355  821d 4c9b76             	jmp nm_fc
  1356                          
  1357                          ; a condition -> D0 = 0 if false (Z set if so)
  1358                          evaltruth:
  1359  8220 20c781             	jsr evalnum
  1360  8223 a08000b738         	+LDD D_VA
  1361  8228 c90100             	cmp #T_INT
  1362  822b d021               	bne @f
  1363  822d a08400b7388500c8...	+LDD32 D_VA+4,d0
  1364  823a a08800             	ldy #D_VA+8
  1365  823d b738               	lda [a6],y
  1366  823f 0500               	ora d0
  1367  8241 8500               	sta d0
  1368  8243 c8                 	iny
  1369  8244 c8                 	iny
  1370  8245 b738               	lda [a6],y
  1371  8247 0502               	ora d0+2
  1372  8249 8502               	sta d0+2
  1373  824b 0500               	ora d0
  1374  824d 60                 	rts
  1375                          @f:
  1376  824e 20ef75             	jsr nm_vain
  1377  8251 204376             	jsr nm_class
  1378  8254 290100             	and #1
  1379  8257 490100             	eor #1
  1380  825a 6402               	stz d0+2
  1381  825c 8500               	sta d0
  1382  825e 60                 	rts
  1383                          
  1384                          ; ( number ) -> VA
  1385                          pnum:
  1386  825f a92800850020fb0f   	+EXPECT '('
  1387  8267 20c781             	jsr evalnum
  1388  826a 800b               	bra nm_close
  1389                          
  1390                          ; ( string ) -> VA
  1391                          pstrarg:
  1392  826c a92800850020fb0f   	+EXPECT '('
  1393  8274 20d881             	jsr evalstr
  1394                          nm_close:
  1395  8277 a92900850020fb0f   	+EXPECT ')'
  1396  827f 60                 	rts
  1397                          
  1398                          ; VA = the integer D0:D1
  1399                          setint:
  1400  8280 a90100             	lda #T_INT
  1401  8283 a080009738         	+STD D_VA
  1402  8288 a08400             	ldy #D_VA+4
  1403  828b a20000             	ldx #0
  1404  828e b500               -	lda d0,x
  1405  8290 9738               	sta [a6],y
  1406  8292 c8                 	iny
  1407  8293 c8                 	iny
  1408  8294 e8                 	inx
  1409  8295 e8                 	inx
  1410  8296 e00800             	cpx #8
  1411  8299 d0f3               	bne -
  1412  829b 60                 	rts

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
    16  829c 205f82             	jsr pnum
    17  829f 200983             	jsr fu_vaflt
    18  82a2 a08400             	ldy #D_VA+4
    19                          ; the float at D_Y(A6) -> FACC (fu_yarg: -> FARG). changes A, X, Y, t0
    20                          fu_yacc:
    21  82a5 a20000             	ldx #0
    22                          fu_yfp:
    23  82a8 a90500             	lda #5
    24  82ab 8540               	sta t0
    25  82ad b738               -	lda [a6],y
    26  82af 9fe0fc1b           	sta FPACC,x
    27  82b3 c8                 	iny
    28  82b4 c8                 	iny
    29  82b5 e8                 	inx
    30  82b6 e8                 	inx
    31  82b7 c640               	dec t0
    32  82b9 d0f2               	bne -
    33  82bb 60                 	rts
    34                          fu_yarg:
    35  82bc a21000             	ldx #FPARG-FPACC
    36  82bf 80e7               	bra fu_yfp
    37                          
    38                          ; FACC -> the float at D_Y(A6). changes A, X, Y
    39                          fu_accy:
    40  82c1 a20000             	ldx #0
    41  82c4 bfe0fc1b           -	lda FPACC,x
    42  82c8 9738               	sta [a6],y
    43  82ca c8                 	iny
    44  82cb c8                 	iny
    45  82cc e8                 	inx
    46  82cd e8                 	inx
    47  82ce e00a00             	cpx #10
    48  82d1 d0f1               	bne -
    49  82d3 60                 	rts
    50                          
    51                          ; FP command: write A (8 bits) to the switch at IO+X -> A = FPCOND (16 bits, Z if 0)
    52                          fu_class:
    53  82d4 a92000             	lda #X
    54  82d7 a25300             	ldx #FP_CLASS-IO
    55                          fu_fp:
    56  82da e220               	+A8
    57  82dc 9f00fc1b           	sta IO,x
    58  82e0 c220               	+A16
    59  82e2 afbffc1b           	lda FPCOND
    60  82e6 29ff00             	and #$00ff
    61  82e9 60                 	rts
    62                          
    63                          fu_positive:
    64  82ea 20d482             	jsr fu_class
    65  82ed 290300             	and #3
    66  82f0 d011               	bne fcerr
    67  82f2 60                 	rts
    68                          
    69                          ; A = the byte limit check: D0:D1 must be 0-255 (fu_u8) or 0-65535 (fu_u16)
    70                          fu_u8:
    71  82f3 a504               	lda d1
    72  82f5 c90001             	cmp #256
    73  82f8 b009               	bcs fcerr
    74                          fu_u16:
    75  82fa a500               	lda d0
    76  82fc 0502               	ora d0+2
    77  82fe 0506               	ora d1+2
    78  8300 d001               	bne fcerr
    79  8302 60                 	rts
    80                          
    81                          fcerr:
    82  8303 a906004ce91d       	+ERROR E_FC
    83                          
    84                          ; VA to a float / an integer (-> D0:D1), in place
    85                          fu_vaflt:
    86  8309 18a5386980008520...	+LEAD D_VA,a0
    87  8318 4c0b77             	jmp toflt
    88                          fu_vaint:
    89  831b 18a5386980008520...	+LEAD D_VA,a0
    90  832a 4cb376             	jmp toint
    91                          
    92                          ; VA (a string) -> A0 = its text, D0 = its length
    93                          fu_vastr:
    94  832d a08400b7388520c8...	+LDD32 D_VA+4,a0
    95  833a a08800b7388500c8...	+LDD32 D_VA+8,d0
    96  8347 60                 	rts
    97                          
    98                          ; Z set if the next character at A5 (after spaces) is A. fu_take also takes it
    99                          fu_isnext:
   100  8348 48                 	pha
   101  8349 20ea0f             	jsr peek
   102  834c 68                 	pla
   103  834d 4500               	eor d0
   104  834f 29ff00             	and #$00ff
   105  8352 60                 	rts
   106                          fu_take:
   107  8353 204883             	jsr fu_isnext
   108  8356 d009               	bne +
   109  8358 e634d002e636       	+INC32 a5
   110  835e a90000             	lda #0
   111  8361 60                 +	rts
   112                          
   113                          ; VA = an integer: fu_setsx: A (signed 16 bits); fu_set32s: D1 (signed 32 bits);
   114                          ; fu_setb: A.b; fu_setw: A.w; fu_setd1: D1 (unsigned); fu_zero: 0
   115                          fu_setsx:
   116  8362 8504               	sta d1
   117  8364 0a                 	asl
   118  8365 a90000             	lda #0
   119  8368 9001               	bcc +
   120  836a 3a                 	dec
   121  836b 8506               +	sta d1+2
   122  836d 801a               	bra fu_setd0a
   123                          fu_set32s:
   124  836f a506               	lda d1+2
   125  8371 0a                 	asl
   126  8372 a90000             	lda #0
   127  8375 9012               	bcc fu_setd0a
   128  8377 3a                 	dec
   129  8378 800f               	bra fu_setd0a
   130                          fu_zero:
   131  837a a90000             	lda #0
   132  837d 8003               	bra fu_setw
   133                          fu_setb:
   134  837f 29ff00             	and #$00ff
   135                          fu_setw:
   136  8382 8504               	sta d1
   137  8384 6406               	stz d1+2
   138                          fu_setd1:
   139  8386 a90000             	lda #0
   140                          fu_setd0a:
   141  8389 8500               	sta d0
   142  838b 8502               	sta d0+2
   143  838d 4c8082             	jmp setint
   144                          
   145                          fn_sgn:
   146  8390 205f82             	jsr pnum
   147  8393 a08000b738         	+LDD D_VA
   148  8398 c90100             	cmp #T_INT
   149  839b d01a               	bne @f
   150  839d a08600             	ldy #D_VA+6
   151  83a0 b738               	lda [a6],y			; the top word
   152  83a2 302c               	bmi @neg
   153  83a4 a08400             	ldy #D_VA+4
   154  83a7 1738               	ora [a6],y
   155  83a9 a08800             	ldy #D_VA+8
   156  83ac 1738               	ora [a6],y
   157  83ae a08a00             	ldy #D_VA+10
   158  83b1 1738               	ora [a6],y
   159  83b3 f0ad               	beq fu_setsx
   160  83b5 800f               	bra @one
   161                          @f:
   162  83b7 a08400             	ldy #D_VA+4
   163  83ba 20a582             	jsr fu_yacc
   164  83bd 20d482             	jsr fu_class
   165  83c0 4a                 	lsr
   166  83c1 b008               	bcs @zero
   167  83c3 4a                 	lsr
   168  83c4 b00a               	bcs @neg
   169                          @one:
   170  83c6 a90100             	lda #1
   171  83c9 8097               	bra fu_setsx
   172                          @zero:
   173  83cb a90000             	lda #0
   174  83ce 8092               	bra fu_setsx
   175                          @neg:
   176  83d0 a9ffff             	lda #$ffff
   177  83d3 808d               	bra fu_setsx
   178                          
   179                          ; INT(number or string): the largest integer not above it. A string that isn't a number is 0
   180                          ; (fn_round: A = the FP_FUNC command instead of D6)
   181                          fn_int:
   182  83d5 a92400             	lda #X+4			; floor
   183                          fn_round:
   184  83d8 48                 	pha
   185  83d9 20728a             	jsr pnum0
   186  83dc a08000b738         	+LDD D_VA
   187  83e1 c90300             	cmp #T_STR
   188  83e4 d00f               	bne @n
   189  83e6 202d83             	jsr fu_vastr
   190  83e9 20737c             	jsr strnum
   191  83ec a5000502           	+TST32 d0
   192  83f0 f003               	beq @n
   193  83f2 68                 	pla
   194  83f3 8085               	bra fu_zero
   195                          @n:
   196  83f5 a08000b738         	+LDD D_VA
   197  83fa c90100             	cmp #T_INT
   198  83fd f021               	beq @r
   199  83ff a08400             	ldy #D_VA+4
   200  8402 20a582             	jsr fu_yacc
   201  8405 68                 	pla
   202  8406 a25200             	ldx #FP_FUNC-IO
   203  8409 20da82             	jsr fu_fp
   204  840c a92000             	lda #X
   205  840f a25400             	ldx #FP_ISAVEC-IO
   206  8412 20da82             	jsr fu_fp
   207  8415 292000             	and #$20
   208  8418 d008               	bne @ov
   209  841a 207c76             	jsr rdfpint
   210  841d 4c8082             	jmp setint
   211                          @r:
   212  8420 68                 	pla
   213  8421 60                 	rts
   214                          @ov:
   215  8422 a904004ce91d       	+ERROR E_OV
   216                          
   217                          fn_fix:
   218  8428 a92600             	lda #X+6			; toward zero
   219  842b 80ab               	bra fn_round
   220                          fn_cint:
   221  842d a92700             	lda #X+7			; nearest
   222  8430 80a6               	bra fn_round
   223                          
   224                          fn_abs:
   225  8432 205f82             	jsr pnum
   226  8435 a08000b738         	+LDD D_VA
   227  843a c90100             	cmp #T_INT
   228  843d d00a               	bne @f
   229  843f a08600             	ldy #D_VA+6
   230  8442 b738               	lda [a6],y
   231  8444 100d               	bpl @r
   232  8446 4c543f             	jmp negva
   233                          @f:
   234  8449 a08c00             	ldy #D_VA+12			; the sign and exponent word
   235  844c b738               	lda [a6],y
   236  844e 29ff7f             	and #$7fff
   237  8451 9738               	sta [a6],y
   238                          @r:
   239  8453 60                 	rts
   240                          
   241                          fn_sqr:
   242  8454 209c82             	jsr pflt
   243  8457 20d482             	jsr fu_class
   244  845a 290200             	and #2
   245  845d f003               	beq +
   246  845f 4c0383             	jmp fcerr
   247  8462 a92100             +	lda #X+1
   248  8465 805f               	bra fu_fpfunc
   249                          
   250                          fn_log:
   251  8467 209c82             	jsr pflt
   252  846a 20ea82             	+POSITIVE
   253  846d a92000             	lda #X
   254  8470 a24600             	ldx #FP_LN-IO
   255  8473 8054               	bra fu_fpres
   256                          
   257                          fn_log10:
   258  8475 209c82             	jsr pflt
   259  8478 20ea82             	+POSITIVE
   260  847b a92000             	lda #X+0
   261  847e 8046               	bra fu_fpfunc
   262                          
   263                          fn_exp:
   264  8480 a92000             	lda #X
   265  8483 a24900             	ldx #FP_EXP-IO
   266  8486 8035               	bra fu_pfx
   267                          fn_sin:
   268  8488 a92000             	lda #X
   269  848b a24a00             	ldx #FP_SIN-IO
   270  848e 802d               	bra fu_pfx
   271                          fn_cos:
   272  8490 a92000             	lda #X
   273  8493 a24b00             	ldx #FP_COS-IO
   274  8496 8025               	bra fu_pfx
   275                          fn_tan:
   276  8498 a92000             	lda #X
   277  849b a24c00             	ldx #FP_TAN-IO
   278  849e 801d               	bra fu_pfx
   279                          fn_atn:
   280  84a0 a92000             	lda #X
   281  84a3 a24d00             	ldx #FP_ATN-IO
   282  84a6 8015               	bra fu_pfx
   283                          fn_asn:
   284  84a8 a92800             	lda #X+8
   285  84ab 800d               	bra fu_pffunc
   286                          fn_acs:
   287  84ad a92900             	lda #X+9
   288  84b0 8008               	bra fu_pffunc
   289                          
   290                          fn_pi:
   291  84b2 a93000             	lda #X+16
   292  84b5 a24000             	ldx #FP_INIT-IO
   293  84b8 800f               	bra fu_fpres
   294                          
   295                          ; ( number ) to FACC, then the FP command A at IO+X, then fresult (fu_pffunc: an FP_FUNC)
   296                          fu_pffunc:
   297  84ba a25200             	ldx #FP_FUNC-IO
   298                          fu_pfx:
   299  84bd 48                 	pha
   300  84be da                 	phx
   301  84bf 209c82             	jsr pflt
   302  84c2 fa                 	plx
   303  84c3 68                 	pla
   304  84c4 8003               	bra fu_fpres
   305                          fu_fpfunc:
   306  84c6 a25200             	ldx #FP_FUNC-IO
   307                          fu_fpres:
   308  84c9 20da82             	jsr fu_fp
   309                          ; FACC -> VA, after checking it
   310                          fresult:
   311  84cc 205576             	jsr fcheck
   312  84cf a08400             	ldy #D_VA+4
   313  84d2 20c182             	jsr fu_accy
   314  84d5 a90200             	lda #T_FLT
   315  84d8 a080009738         	+STD D_VA
   316  84dd 60                 	rts
   317                          
   318                          ; D0:D1 = 8 random bytes
   319                          fu_rnd8:
   320  84de a20700             	ldx #7
   321  84e1 e220               	+A8
   322  84e3 8f21fc1b           -	sta IO_RANDBYTE			; makes a new random byte
   323  84e7 af21fc1b           	lda IO_RANDBYTE
   324  84eb 9500               	sta d0,x
   325  84ed ca                 	dex
   326  84ee 10f3               	bpl -
   327  84f0 c220               	+A16
   328  84f2 60                 	rts
   329                          
   330                          ; RND or RND(x): a random number from 0 up to (not including) 1
   331                          fn_rnd:
   332  84f3 a92800             	lda #'('
   333  84f6 204883             	jsr fu_isnext
   334  84f9 d003               	bne @g
   335  84fb 205f82             	jsr pnum
   336                          @g:
   337  84fe 20de84             	jsr fu_rnd8
   338  8501 a502               	lda d0+2
   339  8503 29ff3f             	and #$3fff			; 62 bits
   340  8506 8502               	sta d0+2
   341  8508 206376             	jsr wrfpint
   342  850b a92000             	lda #X
   343  850e a24700             	ldx #FP_ILOAD-IO
   344  8511 20da82             	jsr fu_fp
   345  8514 a900008500a90040...	+LDI32 $40000000,d0		; 2^62
   346  851e 64046406           	+CLR32 d1
   347  8522 206376             	jsr wrfpint
   348  8525 a96000             	lda #XA
   349  8528 a24700             	ldx #FP_ILOAD-IO
   350  852b 20da82             	jsr fu_fp
   351  852e a92000             	lda #X
   352  8531 a24300             	ldx #FP_DIV-IO
   353  8534 8093               	bra fu_fpres
   354                          
   355                          ; ---------------------------------------------------------------- time
   356                          
   357                          ; TIMEGET: read the clock. TIME$ and the TIME... variables all describe that moment
   358                          st_timeget:
   359  8536 e220               	+A8
   360  8538 8fb2fc1b           	sta IO_CLOCK_UPDATE
   361  853c c220               	+A16
   362  853e 60                 	rts
   363                          
   364                          ; ---------------------------------------------------------------- SLEEP, BEEP
   365                          
   366                          ; SLEEP ms: wait ms milliseconds (0 to 2^32 - 1), by the clock; Ctrl-Z stops it. It waits
   367                          ; up to 30000 ms at a time (beepnow counts within a minute). t4 = the ms left (32 bits),
   368                          ; t5 = this time's, t2 = when it began
   369                          st_sleep:
   370  853f 20e981             	jsr evalint
   371  8542 a5000502           	+TST32 d0
   372  8546 d04c               	bne @fc
   373  8548 a504               	lda d1
   374  854a 8550               	sta t4
   375  854c a506               	lda d1+2
   376  854e 8552               	sta t4+2
   377                          @chunk:
   378  8550 a550               	lda t4
   379  8552 0552               	ora t4+2
   380  8554 d001               	bne +
   381  8556 60                 	rts
   382  8557 a552               +	lda t4+2			; this time's: up to 30000
   383  8559 d007               	bne @big
   384  855b a550               	lda t4
   385  855d c93175             	cmp #30001
   386  8560 9003               	bcc @small
   387                          @big:
   388  8562 a93075             	lda #30000
   389                          @small:
   390  8565 8554               	sta t5
   391  8567 a550               	lda t4
   392  8569 38                 	sec
   393  856a e554               	sbc t5
   394  856c 8550               	sta t4
   395  856e a552               	lda t4+2
   396  8570 e90000             	sbc #0
   397  8573 8552               	sta t4+2
   398  8575 204087             	jsr beepnow
   399  8578 8548               	sta t2
   400                          @w:
   401  857a 208a1a             	jsr brkkey			; Ctrl-Z?
   402  857d f003               	beq @nb
   403  857f 4cc122             	jmp do_break
   404                          @nb:
   405  8582 204087             	jsr beepnow
   406  8585 38                 	sec
   407  8586 e548               	sbc t2
   408  8588 b004               	bcs +
   409  858a 18                 	clc
   410  858b 6960ea             	adc #60000			; (past a minute)
   411  858e c554               +	cmp t5
   412  8590 90e8               	bcc @w
   413  8592 80bc               	bra @chunk
   414                          @fc:
   415  8594 4c9b76             	jmp nm_fc
   416                          
   417                          
   418                          ; BEEP frequency, ms [, volume [, pan]]: a sine wave of 1-7000 Hz for 0-30000 ms, at a
   419                          ; volume of 0-65535 (default $B000) and a pan of -32768 (left) to 32767 (right; default
   420                          ; 0, the middle), on voice 31 (docs/audio.md), then silence. It waits (Ctrl-Z stops it). One cycle of the sine plays over and over:
   421                          ; the longest of the tables (64 samples ... 4) that the rate (frequency x samples, up to
   422                          ; 28000 a second) allows. t4 = the frequency, t5 = the time, t4+2 = the volume, t5+2 =
   423                          ; the pan, t6 = the table, t7 = its samples, t3 = the rate, t2 = when it started
   424                          st_beep:
   425  8597 20e981             	jsr evalint
   426  859a a5000502           	+TST32 d0
   427  859e d02f               	bne @fc1
   428  85a0 a506               	lda d1+2
   429  85a2 d02b               	bne @fc1
   430  85a4 a504               	lda d1
   431  85a6 f027               	beq @fc1
   432  85a8 c9591b             	cmp #7001
   433  85ab b022               	bcs @fc1
   434  85ad 8550               	sta t4
   435  85af a92c00850020fb0f   	+EXPECT ','
   436  85b7 20e981             	jsr evalint
   437  85ba a5000502           	+TST32 d0
   438  85be d00f               	bne @fc1
   439  85c0 a506               	lda d1+2
   440  85c2 d00b               	bne @fc1
   441  85c4 a504               	lda d1
   442  85c6 c93175             	cmp #30001
   443  85c9 b004               	bcs @fc1
   444  85cb 8554               	sta t5
   445  85cd 8003               	bra +
   446                          @fc1:
   447  85cf 4c9b76             	jmp nm_fc
   448  85d2 a900b0             +	lda #$b000			; (the volume and the pan, if they aren't given)
   449  85d5 8552               	sta t4+2
   450  85d7 6456               	stz t5+2
   451  85d9 20ea0f             	jsr peek
   452  85dc c92c00             	cmp #','
   453  85df d050               	bne @args
   454  85e1 e634d002e636       	+INC32 a5
   455  85e7 20e981             	jsr evalint			; the volume: 0-65535
   456  85ea a5000502           	+TST32 d0
   457  85ee d0df               	bne @fc1
   458  85f0 a506               	lda d1+2
   459  85f2 d0db               	bne @fc1
   460  85f4 a504               	lda d1
   461  85f6 8552               	sta t4+2
   462  85f8 20ea0f             	jsr peek
   463  85fb c92c00             	cmp #','
   464  85fe d031               	bne @args
   465  8600 e634d002e636       	+INC32 a5
   466  8606 20e981             	jsr evalint			; the pan: -32768 to 32767
   467  8609 a500               	lda d0
   468  860b 2502               	and d0+2
   469  860d c9ffff             	cmp #$ffff
   470  8610 f010               	beq @neg
   471  8612 a5000502           	+TST32 d0
   472  8616 d0b7               	bne @fc1
   473  8618 a506               	lda d1+2
   474  861a d0b3               	bne @fc1
   475  861c a504               	lda d1
   476  861e 3039               	bmi @fc				; (32768 and up)
   477  8620 800b               	bra @pan
   478                          @neg:
   479  8622 a506               	lda d1+2			; (negative: D0 is -1, D1 at least -32768)
   480  8624 c9ffff             	cmp #$ffff
   481  8627 d0a6               	bne @fc1
   482  8629 a504               	lda d1
   483  862b 10a2               	bpl @fc1
   484                          @pan:
   485  862d a504               	lda d1
   486  862f 8556               	sta t5+2
   487                          @args:
   488  8631 a554               	lda t5
   489  8633 d001               	bne +
   490  8635 60                 	rts
   491  8636 a96b87             +	lda #beepsine			; the table: 64 samples while they fit
   492  8639 8558               	sta t6
   493  863b a94000             	lda #64
   494  863e 855c               	sta t7
   495  8640 a20000             	ldx #0
   496                          @t:
   497  8643 a550               	lda t4
   498  8645 dd6187             	cmp beeplim,x
   499  8648 9012               	bcc @ok
   500  864a f010               	beq @ok
   501  864c a558               	lda t6				; (the next table follows)
   502  864e 18                 	clc
   503  864f 655c               	adc t7
   504  8651 8558               	sta t6
   505  8653 465c               	lsr t7
   506  8655 e8                 	inx
   507  8656 e8                 	inx
   508  8657 80ea               	bra @t
   509                          @fc:
   510  8659 4c9b76             	jmp nm_fc
   511                          @ok:
   512  865c a550               	lda t4				; the rate: the frequency x the samples
   513  865e a65c               	ldx t7
   514                          @m:
   515  8660 e00100             	cpx #1
   516  8663 f008               	beq @g
   517  8665 0a                 	asl
   518  8666 48                 	pha
   519  8667 8a                 	txa
   520  8668 4a                 	lsr
   521  8669 aa                 	tax
   522  866a 68                 	pla
   523  866b 80f3               	bra @m
   524                          @g:
   525  866d 854c               	sta t3
   526  866f af11fd1b           	lda IO_SND_ON			; the sound on, if it isn't (and then the mix / 1:
   527  8673 298000             	and #$0080			; BEEP alone at its full level)
   528  8676 d010               	bne +
   529  8678 e220               	+A8
   530  867a a980               	lda #$80
   531  867c 8f11fd1b           	sta IO_SND_ON
   532  8680 a900               	lda #0
   533  8682 8f28fd1b           	sta IO_SND_MIX
   534  8686 c220               	+A16
   535  8688 a91d00             +	lda #(CB >> 16)			; start, end, loop start, loop end: the cycle
   536  868b 8506               	sta d1+2
   537  868d a558               	lda t6
   538  868f 8504               	sta d1
   539  8691 a20000             	ldx #0
   540  8694 202187             	jsr beepreg
   541  8697 a558               	lda t6
   542  8699 18                 	clc
   543  869a 655c               	adc t7
   544  869c 3a                 	dec
   545  869d 8504               	sta d1
   546  869f a20100             	ldx #1
   547  86a2 202187             	jsr beepreg
   548  86a5 a558               	lda t6
   549  86a7 8504               	sta d1
   550  86a9 a20200             	ldx #2
   551  86ac 202187             	jsr beepreg
   552  86af a558               	lda t6
   553  86b1 18                 	clc
   554  86b2 655c               	adc t7
   555  86b4 3a                 	dec
   556  86b5 8504               	sta d1
   557  86b7 a20300             	ldx #3
   558  86ba 202187             	jsr beepreg
   559  86bd 6406               	stz d1+2			; the rate
   560  86bf a54c               	lda t3
   561  86c1 8504               	sta d1
   562  86c3 a20400             	ldx #4
   563  86c6 202187             	jsr beepreg
   564  86c9 a552               	lda t4+2			; the volume, the pan, no filter
   565  86cb 8504               	sta d1
   566  86cd a20500             	ldx #5
   567  86d0 202187             	jsr beepreg
   568  86d3 a556               	lda t5+2
   569  86d5 8504               	sta d1
   570  86d7 a20600             	ldx #6
   571  86da 202187             	jsr beepreg
   572  86dd 6404               	stz d1
   573  86df a20700             	ldx #7
   574  86e2 202187             	jsr beepreg
   575  86e5 e220               	+A8
   576  86e7 a91f               	lda #BEEPVOICE
   577  86e9 8f07fd1b           	sta IO_SND_TRIGGER
   578  86ed c220               	+A16
   579  86ef 204087             	jsr beepnow			; wait: t5 ms by the clock
   580  86f2 8548               	sta t2
   581                          @w:
   582  86f4 208a1a             	jsr brkkey			; Ctrl-Z?
   583  86f7 f00d               	beq @nb
   584  86f9 e220               	+A8
   585  86fb a91f               	lda #BEEPVOICE
   586  86fd 8f09fd1b           	sta IO_SND_OFF
   587  8701 c220               	+A16
   588  8703 4cc122             	jmp do_break
   589                          @nb:
   590  8706 204087             	jsr beepnow
   591  8709 38                 	sec
   592  870a e548               	sbc t2
   593  870c b004               	bcs +
   594  870e 18                 	clc
   595  870f 6960ea             	adc #60000			; (past a minute)
   596  8712 c554               +	cmp t5
   597  8714 90de               	bcc @w
   598  8716 e220               	+A8
   599  8718 a91f               	lda #BEEPVOICE
   600  871a 8f09fd1b           	sta IO_SND_OFF
   601  871e c220               	+A16
   602  8720 60                 	rts
   603                          
   604                          ; register X of BEEP's voice = d1 (24 bits)
   605                          beepreg:
   606  8721 a504               	lda d1
   607  8723 8f02fd1b           	sta IO_SND_REG
   608  8727 a506               	lda d1+2
   609  8729 29ff00             	and #$00ff
   610  872c 8f04fd1b           	sta IO_SND_REG+2
   611  8730 e220               	+A8
   612  8732 8a                 	txa
   613  8733 8f06fd1b           	sta IO_SND_REG_SELECT
   614  8737 a91f               	lda #BEEPVOICE
   615  8739 8f01fd1b           	sta IO_SND_REG_WRITE
   616  873d c220               	+A16
   617  873f 60                 	rts
   618                          
   619                          ; A = the time within the minute, in ms
   620                          beepnow:
   621  8740 e220               	+A8
   622  8742 8fb2fc1b           	sta IO_CLOCK_UPDATE
   623  8746 c220               	+A16
   624  8748 afacfc1b           	lda IO_CLOCK_SECOND
   625  874c 29ff00             	and #$00ff
   626  874f aa                 	tax
   627  8750 afa8fc1b           	lda IO_CLOCK_MS
   628  8754 e00000             -	cpx #0
   629  8757 f007               	beq +
   630  8759 18                 	clc
   631  875a 69e803             	adc #1000
   632  875d ca                 	dex
   633  875e 80f4               	bra -
   634  8760 60                 +	rts
   635                          
   636                          ; the highest frequency each table can play (28000 / its samples)
   637                          beeplim:
   638  8761 b5016b03d606ac0d...	!word 437,875,1750,3500,7000
   639                          ; one cycle of a sine wave (8 bit signed), as 64 samples, then 32, 16, 8 and 4
   640                          beepsine:
   641                          	; 64 samples
   642  876b 000c1925313c4751...	!byte $00,$0c,$19,$25,$31,$3c,$47,$51,$5a,$62,$6a,$70,$75,$7a,$7d,$7e
   643  877b 7f7e7d7a75706a62...	!byte $7f,$7e,$7d,$7a,$75,$70,$6a,$62,$5a,$51,$47,$3c,$31,$25,$19,$0c
   644  878b 00f4e7dbcfc4b9af...	!byte $00,$f4,$e7,$db,$cf,$c4,$b9,$af,$a6,$9e,$96,$90,$8b,$86,$83,$82
   645  879b 818283868b90969e...	!byte $81,$82,$83,$86,$8b,$90,$96,$9e,$a6,$af,$b9,$c4,$cf,$db,$e7,$f4
   646                          	; 32 samples
   647  87ab 001931475a6a757d...	!byte $00,$19,$31,$47,$5a,$6a,$75,$7d,$7f,$7d,$75,$6a,$5a,$47,$31,$19
   648  87bb 00e7cfb9a6968b83...	!byte $00,$e7,$cf,$b9,$a6,$96,$8b,$83,$81,$83,$8b,$96,$a6,$b9,$cf,$e7
   649                          	; 16 samples
   650  87cb 00315a757f755a31...	!byte $00,$31,$5a,$75,$7f,$75,$5a,$31,$00,$cf,$a6,$8b,$81,$8b,$a6,$cf
   651                          	; 8 samples
   652  87db 005a7f5a00a681a6   	!byte $00,$5a,$7f,$5a,$00,$a6,$81,$a6
   653                          	; 4 samples
   654  87e3 007f0081           	!byte $00,$7f,$00,$81
   655                          
   656                          ; a clock byte at A0 -> VA
   657                          tbyte:
   658  87e7 a720               	lda [a0]
   659  87e9 4c7f83             	jmp fu_setb
   660                          ; a 16 bit little endian clock value at A0 -> D1
   661                          tword:
   662  87ec a720               	lda [a0]
   663  87ee 8504               	sta d1
   664  87f0 6406               	stz d1+2
   665  87f2 60                 	rts
   666                          
   667                          fn_tyear:
   668  87f3 afaffc1b           	lda IO_CLOCK_YEAR
   669  87f7 4c8283             	jmp fu_setw
   670                          fn_tms:
   671  87fa afa8fc1b           	lda IO_CLOCK_MS
   672  87fe 4c8283             	jmp fu_setw
   673                          fn_tmonth:
   674  8801 afadfc1b           	lda IO_CLOCK_MONTH
   675  8805 4c7f83             	jmp fu_setb
   676                          fn_tdom:
   677  8808 afaefc1b           	lda IO_CLOCK_DOM
   678  880c 4c7f83             	jmp fu_setb
   679                          fn_tdow:
   680  880f afb1fc1b           	lda IO_CLOCK_DOW
   681  8813 4c7f83             	jmp fu_setb
   682                          fn_thour:
   683  8816 afaafc1b           	lda IO_CLOCK_HOUR
   684  881a 4c7f83             	jmp fu_setb
   685                          fn_tminute:
   686  881d afabfc1b           	lda IO_CLOCK_MINUTE
   687  8821 4c7f83             	jmp fu_setb
   688                          fn_tsecond:
   689  8824 afacfc1b           	lda IO_CLOCK_SECOND
   690  8828 4c7f83             	jmp fu_setb
   691                          fn_tepoch:
   692  882b a20200             	ldx #2				; 8 bytes, little endian: low long -> D1, high -> D0
   693  882e bfa0fc1b           -	lda IO_CLOCK_EPOCH,x
   694  8832 9504               	sta d1,x
   695  8834 bfa4fc1b           	lda IO_CLOCK_EPOCH+4,x
   696  8838 9500               	sta d0,x
   697  883a ca                 	dex
   698  883b ca                 	dex
   699  883c 10f0               	bpl -
   700  883e 4c8082             	jmp setint
   701                          
   702                          ; D1.W as D2.W decimal digits (with leading zeros, more digits if it needs them) at A1
   703                          ; (A1 advances). keeps D0-D3/A0
   704                          tdec:
   705  8841 a504               	lda d1
   706  8843 8560               	sta rt_x
   707  8845 a20000             	ldx #0				; digits (pushed on the stack, last first)
   708                          @l:
   709  8848 6462               	stz rt_x+2
   710  884a a90a00             	lda #10
   711  884d 8564               	sta rt_y
   712  884f da                 	phx
   713  8850 206300             	jsr rt_divu16
   714  8853 fa                 	plx
   715  8854 a56a               	lda rt_r+2
   716  8856 093000             	ora #'0'
   717  8859 48                 	pha
   718  885a e8                 	inx
   719  885b a568               	lda rt_r
   720  885d 8560               	sta rt_x
   721  885f d0e7               	bne @l
   722                          @z:
   723  8861 e408               	cpx d2
   724  8863 b007               	bcs @c
   725  8865 a93000             	lda #'0'
   726  8868 48                 	pha
   727  8869 e8                 	inx
   728  886a 80f5               	bra @z
   729                          @c:
   730  886c 68                 	pla
   731  886d 207488             	jsr fu_put1
   732  8870 ca                 	dex
   733  8871 d0f9               	bne @c
   734  8873 60                 	rts
   735                          
   736                          ; the byte A at A1, A1 + 1
   737                          fu_put1:
   738  8874 e220               	+A8
   739  8876 8724               	sta [a1]
   740  8878 c220               	+A16
   741  887a e624d002e626       	+INC32 a1
   742  8880 60                 	rts
   743                          
   744                          ; TIME$: the time in ISO 8601 form, YYYY-MM-DDTHH:MM:SS.mmm (local time)
   745                          fn_time:
   746  8881 18a5386900018524...	+LEAD D_NUMBUF,a1
   747  8890 a20000             	ldx #0
   748                          @l:
   749  8893 da                 	phx
   750  8894 bdf188             	lda fu_ttab+3,x			; added to it
   751  8897 29ff00             	and #$00ff
   752  889a 8504               	sta d1
   753  889c bdef88             	lda fu_ttab+1,x			; digits
   754  889f 29ff00             	and #$00ff
   755  88a2 8508               	sta d2
   756  88a4 bdee88             	lda fu_ttab,x			; the clock field
   757  88a7 29ff00             	and #$00ff
   758  88aa aa                 	tax
   759  88ab bf00fc1b           	lda IO,x
   760  88af a408               	ldy d2
   761  88b1 c00200             	cpy #2
   762  88b4 d003               	bne @w
   763  88b6 29ff00             	and #$00ff			; 2 digits: a byte
   764                          @w:
   765  88b9 18                 	clc
   766  88ba 6504               	adc d1
   767  88bc 8504               	sta d1
   768  88be 204188             	jsr tdec
   769  88c1 fa                 	plx
   770  88c2 bdf088             	lda fu_ttab+2,x			; what follows it
   771  88c5 29ff00             	and #$00ff
   772  88c8 f009               	beq @e
   773  88ca 207488             	jsr fu_put1
   774  88cd e8                 	inx
   775  88ce e8                 	inx
   776  88cf e8                 	inx
   777  88d0 e8                 	inx
   778  88d1 80c0               	bra @l
   779                          @e:
   780  88d3 18a5386900018520...	+LEAD D_NUMBUF,a0
   781  88e2 38                 	sec
   782  88e3 a524               	lda a1
   783  88e5 e520               	sbc a0
   784  88e7 8500               	sta d0
   785  88e9 6402               	stz d0+2
   786  88eb 4c588d             	jmp copystr
   787                          
   788                          fu_ttab:				; clock field, digits, what follows, added to it
   789  88ee af042d00           	!byte IO_CLOCK_YEAR-IO, 4, '-', 0
   790  88f2 ad022d01           	!byte IO_CLOCK_MONTH-IO, 2, '-', 1
   791  88f6 ae025400           	!byte IO_CLOCK_DOM-IO, 2, 'T', 0
   792  88fa aa023a00           	!byte IO_CLOCK_HOUR-IO, 2, ':', 0
   793  88fe ab023a00           	!byte IO_CLOCK_MINUTE-IO, 2, ':', 0
   794  8902 ac022e00           	!byte IO_CLOCK_SECOND-IO, 2, '.', 0
   795  8906 a8030000           	!byte IO_CLOCK_MS-IO, 3, 0, 0
   796                          
   797                          ; RNDBYTE or RNDBYTE(): a random byte, 0-255
   798                          fn_rndbyte:
   799  890a a92800             	lda #'('
   800  890d 205383             	jsr fu_take
   801  8910 d008               	bne @g
   802  8912 a92900850020fb0f   	+EXPECT ')'
   803                          @g:
   804  891a e220               	+A8
   805  891c 8f21fc1b           	sta IO_RANDBYTE
   806  8920 af21fc1b           	lda IO_RANDBYTE
   807  8924 c220               	+A16
   808  8926 4c7f83             	jmp fu_setb
   809                          
   810                          ; IRND(limit): a random integer from 0 to limit-1 (limit 1 or more, up to 64 bits)
   811                          fn_irnd:
   812  8929 205f82             	jsr pnum
   813  892c 201b83             	jsr fu_vaint
   814  892f a502               	lda d0+2
   815  8931 3038               	bmi @fc
   816  8933 0500               	ora d0
   817  8935 0504               	ora d1
   818  8937 0506               	ora d1+2
   819  8939 f030               	beq @fc
   820  893b a5008508a502850a   	+MOV32 d0,d2			; the limit
   821  8943 a504850ca506850e   	+MOV32 d1,d3
   822  894b 20de84             	jsr fu_rnd8			; 64 random bits, top bit cleared (so it's positive)
   823  894e a502               	lda d0+2
   824  8950 29ff7f             	and #$7fff
   825  8953 8502               	sta d0+2
   826  8955 20a778             	jsr divs64			; the remainder
   827  8958 a5088500a50a8502   	+MOV32 d2,d0
   828  8960 a50c8504a50e8506   	+MOV32 d3,d1
   829  8968 4c8082             	jmp setint
   830                          @fc:
   831  896b 4c0383             	jmp fcerr
   832                          
   833                          ; ROOT(x, n): the nth root of x (an odd root of a negative number is negative)
   834                          fn_root:
   835  896e a92800850020fb0f   	+EXPECT '('
   836  8976 20c781             	jsr evalnum
   837  8979 200983             	jsr fu_vaflt
   838  897c a08e00b738488888...	+PUSHVA
   839  8989 a92c00850020fb0f   	+EXPECT ','
   840  8991 20c781             	jsr evalnum
   841  8994 a92900850020fb0f   	+EXPECT ')'
   842  899c a09000689738c8c8...	+POPVB				; VB = x, VA = n
   843  89a9 200983             	jsr fu_vaflt
   844                          	; VC = 1/n
   845  89ac a08400             	ldy #D_VA+4
   846  89af 20bc82             	jsr fu_yarg
   847  89b2 a96000             	lda #XA
   848  89b5 a25300             	ldx #FP_CLASS-IO
   849  89b8 20da82             	jsr fu_fp
   850  89bb 4a                 	lsr
   851  89bc 9003               	bcc +
   852  89be 4c0383             	jmp fcerr
   853                          +
   854  89c1 a92100             	lda #X+1
   855  89c4 a24000             	ldx #FP_INIT-IO
   856  89c7 20da82             	jsr fu_fp
   857  89ca a92000             	lda #X
   858  89cd a24300             	ldx #FP_DIV-IO
   859  89d0 20da82             	jsr fu_fp
   860  89d3 a0a400             	ldy #D_VC+4
   861  89d6 20c182             	jsr fu_accy
   862  89d9 641c               	stz d7				; negate the result?
   863  89db a09400             	ldy #D_VB+4
   864  89de 20a582             	jsr fu_yacc
   865  89e1 20d482             	jsr fu_class
   866  89e4 290200             	and #2
   867  89e7 f049               	beq @pos
   868                          	; x < 0: n has to be an odd integer. FACC = n, FARG = n rounded
   869  89e9 a08400             	ldy #D_VA+4
   870  89ec 20a582             	jsr fu_yacc
   871  89ef a92700             	lda #X+7
   872  89f2 a25200             	ldx #FP_FUNC-IO
   873  89f5 20da82             	jsr fu_fp
   874  89f8 a20800             	ldx #8
   875  89fb bfe0fc1b           -	lda FPACC,x
   876  89ff 9ff0fc1b           	sta FPARG,x
   877  8a03 ca                 	dex
   878  8a04 ca                 	dex
   879  8a05 10f4               	bpl -
   880  8a07 a08400             	ldy #D_VA+4
   881  8a0a 20a582             	jsr fu_yacc
   882  8a0d a92000             	lda #X
   883  8a10 a24f00             	ldx #FP_CMP-IO
   884  8a13 20da82             	jsr fu_fp
   885  8a16 4a                 	lsr
   886  8a17 9035               	bcc @fc				; not an integer
   887  8a19 201b83             	jsr fu_vaint
   888  8a1c a504               	lda d1
   889  8a1e 4a                 	lsr
   890  8a1f 902d               	bcc @fc				; even
   891  8a21 a09400             	ldy #D_VB+4
   892  8a24 20a582             	jsr fu_yacc
   893  8a27 a92200             	lda #X+2			; |x|
   894  8a2a a25200             	ldx #FP_FUNC-IO
   895  8a2d 20da82             	jsr fu_fp
   896  8a30 e61c               	inc d7
   897                          @pos:
   898  8a32 a0a400             	ldy #D_VC+4
   899  8a35 20bc82             	jsr fu_yarg
   900  8a38 a92000             	lda #X
   901  8a3b a24e00             	ldx #FP_POW-IO
   902  8a3e 20da82             	jsr fu_fp
   903  8a41 a51c               	lda d7
   904  8a43 d003               	bne +
   905  8a45 4ccc84             	jmp fresult
   906  8a48 a92300             +	lda #X+3			; negate
   907  8a4b 4cc684             	jmp fu_fpfunc
   908                          @fc:
   909  8a4e 4c0383             	jmp fcerr
   910                          
   911                          fn_peek:
   912  8a51 a92800850020fb0f   	+EXPECT '('
   913  8a59 20fe81             	jsr evaladdr
   914  8a5c a92900850020fb0f   	+EXPECT ')'
   915  8a64 a704               	lda [d1]
   916  8a66 4c7f83             	jmp fu_setb
   917                          
   918                          fn_fre:
   919  8a69 20728a             	jsr pnum0
   920  8a6c 205b04             	jsr fre
   921  8a6f 4c8082             	jmp setint
   922                          
   923                          ; ( anything ), ignored
   924                          pnum0:
   925  8a72 a92800850020fb0f   	+EXPECT '('
   926  8a7a 20923d             	jsr eval
   927  8a7d a92900850020fb0f   	+EXPECT ')'
   928  8a85 60                 	rts
   929                          
   930                          fn_pos:
   931  8a86 20728a             	jsr pnum0
   932  8a89 af14fc1b           	lda IO_CON_CURSORH		; 0 = the first column, like LOCATE
   933  8a8d 4c7f83             	jmp fu_setb
   934                          
   935                          fn_lomem:
   936  8a90 a5388504a53a8506   	+MOV32 a6,d1
   937  8a98 4c8683             	jmp fu_setd1
   938                          fn_himem:
   939  8a9b a00800b7388504c8...	+LDD32 D_HIMEM,d1
   940  8aa8 4c8683             	jmp fu_setd1
   941                          
   942                          ; ---------------------------------------------------------------- CALL
   943                          
   944                          ; CALL address [, A [, X [, Y]]]    (a statement)
   945                          ; CALL(address [, A ...])           (a function: X:A when it returns, X the high word)
   946                          ; JSL to the address in native mode, A/X/Y 16 bits, D = 0, DB = its bank. It returns with RTL
   947                          docall:
   948  8aab a90000             	lda #0
   949  8aae 800b               	bra callcore
   950                          fn_call:
   951  8ab0 a92800850020fb0f   	+EXPECT '('
   952  8ab8 a90100             	lda #1
   953                          callcore:
   954  8abb 48                 	pha				; the form
   955  8abc 20fe81             	jsr evaladdr
   956  8abf d406d404           	+PUSH32 d1			; the address
   957  8ac3 f40000             	pea 0				; the count (in bytes)
   958  8ac6 f40000             	pea 0				; Y
   959  8ac9 f40000             	pea 0				; X
   960  8acc f40000             	pea 0				; A: the frame is S+1: A, X, Y, count, address, form
   961                          @l:
   962  8acf a92c00             	lda #','
   963  8ad2 205383             	jsr fu_take
   964  8ad5 d020               	bne @e
   965  8ad7 20e981             	jsr evalint
   966  8ada a307               	lda 7,s
   967  8adc c90600             	cmp #6
   968  8adf 9003               	bcc +
   969  8ae1 4c0383             	jmp fcerr			; more than three
   970  8ae4 3b                 +	tsc
   971  8ae5 18                 	clc
   972  8ae6 6307               	adc 7,s
   973  8ae8 aa                 	tax
   974  8ae9 a504               	lda d1
   975  8aeb 9f010000           	sta+3 1,x			; bank 0: the frame
   976  8aef a307               	lda 7,s
   977  8af1 1a                 	inc
   978  8af2 1a                 	inc
   979  8af3 8307               	sta 7,s
   980  8af5 80d8               	bra @l
   981                          @e:
   982  8af7 a30d               	lda 13,s
   983  8af9 f008               	beq @go
   984  8afb a92900850020fb0f   	+EXPECT ')'
   985                          @go:
   986  8b03 d436d434           	+PUSH32 a5			; (the frame is now at S+9)
   987  8b07 d43ad438           	+PUSH32 a6
   988  8b0b 4b                 	phk				; the return address (S+12)
   989  8b0c f42e8b             	pea @ret-1
   990  8b0f e220               	+A8
   991  8b11 a316               	lda 22,s			; the bank of the routine, for the RTL (S+13)
   992  8b13 48                 	pha
   993  8b14 c220               	+A16
   994  8b16 a315               	lda 21,s			; the address - 1 (S+15)
   995  8b18 3a                 	dec
   996  8b19 48                 	pha
   997  8b1a e220               	+A8
   998  8b1c a319               	lda 25,s			; DB = the routine's bank
   999  8b1e 48                 	pha
  1000  8b1f ab                 	plb
  1001  8b20 c220               	+A16
  1002  8b22 a90000             	lda #0
  1003  8b25 5b                 	tcd
  1004  8b26 a313               	lda 19,s			; Y
  1005  8b28 a8                 	tay
  1006  8b29 a311               	lda 17,s			; X
  1007  8b2b aa                 	tax
  1008  8b2c a30f               	lda 15,s			; A
  1009  8b2e 6b                 	rtl				; "JSL" to the routine
  1010                          @ret:
  1011  8b2f c238               	rep #$38			; back: 16 bits, binary
  1012  8b31 4b                 	phk
  1013  8b32 ab                 	plb
  1014  8b33 48                 	pha
  1015  8b34 a90002             	lda #BDP
  1016  8b37 5b                 	tcd
  1017  8b38 68                 	pla
  1018  8b39 8504               	sta d1
  1019  8b3b 8606               	stx d1+2
  1020  8b3d 68853868853a       	+POP32 a6
  1021  8b43 688534688536       	+POP32 a5
  1022  8b49 3b                 	tsc
  1023  8b4a 18                 	clc
  1024  8b4b 690e00             	adc #14
  1025  8b4e 1b                 	tcs
  1026  8b4f 4c6f83             	jmp fu_set32s
  1027                          
  1028                          ; ---------------------------------------------------------------- string functions
  1029                          
  1030                          fn_len:
  1031  8b52 206c82             	jsr pstrarg
  1032  8b55 a08800b7388504c8...	+LDD32 D_VA+8,d1
  1033  8b62 4c8683             	jmp fu_setd1
  1034                          
  1035                          fn_asc:
  1036  8b65 206c82             	jsr pstrarg
  1037  8b68 a08800b738c8c817...	+TSTD32 D_VA+8
  1038  8b71 d003               	bne +
  1039  8b73 4c0383             	jmp fcerr
  1040  8b76 202d83             +	jsr fu_vastr
  1041  8b79 a720               	lda [a0]
  1042  8b7b 4c7f83             	jmp fu_setb
  1043                          
  1044                          ; VAL(string): the number at the start of it (0 if none)
  1045                          fn_val:
  1046  8b7e 206c82             	jsr pstrarg
  1047  8b81 202d83             	jsr fu_vastr
  1048  8b84 4c737c             	jmp strnum
  1049                          
  1050                          fn_chr:
  1051  8b87 205f82             	jsr pnum
  1052  8b8a 201b83             	jsr fu_vaint
  1053  8b8d 20f382             	jsr fu_u8
  1054  8b90 a504               	lda d1
  1055  8b92 8508               	sta d2
  1056  8b94 a90100             	lda #1
  1057  8b97 4cb28f             	jmp fu_fill
  1058                          
  1059                          fn_str:
  1060  8b9a 205f82             	jsr pnum
  1061  8b9d 20cb79             	jsr numtext
  1062  8ba0 6408               	stz d2				; add a space?
  1063  8ba2 a720               	lda [a0]
  1064  8ba4 29ff00             	and #$00ff
  1065  8ba7 c92d00             	cmp #'-'
  1066  8baa f002               	beq +
  1067  8bac e608               	inc d2
  1068  8bae a00000             +	ldy #0
  1069  8bb1 b720               -	lda [a0],y
  1070  8bb3 29ff00             	and #$00ff
  1071  8bb6 f003               	beq +
  1072  8bb8 c8                 	iny
  1073  8bb9 80f6               	bra -
  1074  8bbb 98                 +	tya				; (the digits are copied without the 68000's extra zero)
  1075  8bbc 18                 	clc
  1076  8bbd 6508               	adc d2
  1077  8bbf 8500               	sta d0
  1078  8bc1 6402               	stz d0+2
  1079  8bc3 a5208528a522852a   	+MOV32 a0,a2
  1080  8bcb 20bb7d             	jsr mkstr
  1081  8bce a5208524a5228526   	+MOV32 a0,a1
  1082  8bd6 a508               	lda d2
  1083  8bd8 f00e               	beq +
  1084  8bda a92000             	lda #' '
  1085  8bdd 207488             	jsr fu_put1
  1086  8be0 a500d002c602c600   	+DEC32 d0
  1087  8be8 a5288520a52a8522   +	+MOV32 a2,a0
  1088  8bf0 4c757d             	jmp copyb
  1089                          
  1090                          ; ( string , n ) -> VA = the string, D1 = n (0-65535)
  1091                          strn:
  1092  8bf3 a92800850020fb0f   	+EXPECT '('
  1093  8bfb 20d881             	jsr evalstr
  1094  8bfe a08e00b738488888...	+PUSHVA
  1095  8c0b a92c00850020fb0f   	+EXPECT ','
  1096  8c13 20e981             	jsr evalint
  1097  8c16 20fa82             	jsr fu_u16
  1098  8c19 d404               	pei (d1)
  1099  8c1b a92900850020fb0f   	+EXPECT ')'
  1100  8c23 fa                 	plx
  1101  8c24 a08000             	ldy #D_VA			; the string back into VA (the 68000 also leaves it in VB)
  1102  8c27 68                 -	pla
  1103  8c28 9738               	sta [a6],y
  1104  8c2a c8                 	iny
  1105  8c2b c8                 	iny
  1106  8c2c c09000             	cpy #D_VA+16
  1107  8c2f d0f6               	bne -
  1108  8c31 8604               	stx d1
  1109  8c33 6406               	stz d1+2
  1110  8c35 60                 	rts
  1111                          
  1112                          fn_left:
  1113  8c36 20f38b             	jsr strn
  1114  8c39 a08800             	ldy #D_VA+8
  1115  8c3c a504               	lda d1
  1116  8c3e d738               	cmp [a6],y
  1117  8c40 b002               	bcs +
  1118  8c42 9738               	sta [a6],y
  1119  8c44 60                 +	rts
  1120                          
  1121                          fn_right:
  1122  8c45 20f38b             	jsr strn
  1123  8c48 a08800             	ldy #D_VA+8
  1124  8c4b a504               	lda d1
  1125  8c4d d738               	cmp [a6],y
  1126  8c4f b00d               	bcs +
  1127  8c51 b738               	lda [a6],y
  1128  8c53 38                 	sec
  1129  8c54 e504               	sbc d1
  1130  8c56 48                 	pha
  1131  8c57 a504               	lda d1
  1132  8c59 9738               	sta [a6],y
  1133  8c5b 68                 	pla
  1134  8c5c 8001               	bra fu_vaadd
  1135  8c5e 60                 +	rts
  1136                          
  1137                          ; D_VA+4 (the string pointer) + A
  1138                          fu_vaadd:
  1139  8c5f 18                 	clc
  1140  8c60 a08400             	ldy #D_VA+4
  1141  8c63 7738               	adc [a6],y
  1142  8c65 9738               	sta [a6],y
  1143  8c67 c8                 	iny
  1144  8c68 c8                 	iny
  1145  8c69 b738               	lda [a6],y
  1146  8c6b 690000             	adc #0
  1147  8c6e 9738               	sta [a6],y
  1148  8c70 60                 	rts
  1149                          
  1150                          ; MID$(string, start [, length])
  1151                          fn_mid:
  1152  8c71 a92800850020fb0f   	+EXPECT '('
  1153  8c79 20d881             	jsr evalstr
  1154  8c7c a08e00b738488888...	+PUSHVA
  1155  8c89 a92c00850020fb0f   	+EXPECT ','
  1156  8c91 20e981             	jsr evalint
  1157  8c94 20fa82             	jsr fu_u16
  1158  8c97 a504               	lda d1
  1159  8c99 d003               	bne +
  1160  8c9b 4c0383             	jmp fcerr
  1161  8c9e d404               +	pei (d1)			; start
  1162  8ca0 a9ffff             	lda #65535			; the length if none is given
  1163  8ca3 8504               	sta d1
  1164  8ca5 a92c00             	lda #','
  1165  8ca8 205383             	jsr fu_take
  1166  8cab d006               	bne @nl
  1167  8cad 20e981             	jsr evalint
  1168  8cb0 20fa82             	jsr fu_u16
  1169                          @nl:
  1170  8cb3 d404               	pei (d1)
  1171  8cb5 a92900850020fb0f   	+EXPECT ')'
  1172  8cbd 68                 	pla
  1173  8cbe 8514               	sta d5				; length
  1174  8cc0 68                 	pla
  1175  8cc1 8518               	sta d6				; start
  1176  8cc3 a08000             	ldy #D_VA
  1177  8cc6 68                 -	pla
  1178  8cc7 9738               	sta [a6],y
  1179  8cc9 c8                 	iny
  1180  8cca c8                 	iny
  1181  8ccb c09000             	cpy #D_VA+16
  1182  8cce d0f6               	bne -
  1183  8cd0 a08800             	ldy #D_VA+8
  1184  8cd3 a518               	lda d6
  1185  8cd5 3a                 	dec
  1186  8cd6 d738               	cmp [a6],y
  1187  8cd8 9006               	bcc @in
  1188  8cda a90000             	lda #0				; past the end
  1189  8cdd 9738               	sta [a6],y
  1190  8cdf 60                 	rts
  1191                          @in:
  1192  8ce0 8504               	sta d1
  1193  8ce2 205f8c             	jsr fu_vaadd
  1194  8ce5 a08800             	ldy #D_VA+8
  1195  8ce8 b738               	lda [a6],y
  1196  8cea 38                 	sec
  1197  8ceb e504               	sbc d1				; what's left
  1198  8ced c514               	cmp d5
  1199  8cef 9002               	bcc +
  1200  8cf1 a514               	lda d5
  1201  8cf3 9738               +	sta [a6],y
  1202  8cf5 60                 	rts
  1203                          
  1204                          ; D0:D1 as hex digits (at least D2.W of them) -> A0 text, D0 length
  1205                          hextext:
  1206  8cf6 a02801             	ldy #D_NUMBUF+40
  1207  8cf9 a90000             	lda #0
  1208  8cfc e220               	+A8
  1209  8cfe 9738               	sta [a6],y
  1210  8d00 c220               	+A16
  1211  8d02 640c               	stz d3				; digits
  1212                          @l:
  1213  8d04 88                 	dey
  1214  8d05 a504               	lda d1
  1215  8d07 290f00             	and #15
  1216  8d0a aa                 	tax
  1217  8d0b bd488d             	lda fu_hexdig,x
  1218  8d0e e220               	+A8
  1219  8d10 9738               	sta [a6],y
  1220  8d12 c220               	+A16
  1221  8d14 e60c               	inc d3
  1222  8d16 a20400             	ldx #4
  1223  8d19 4602               -	lsr d0+2
  1224  8d1b 6600               	ror d0
  1225  8d1d 6606               	ror d1+2
  1226  8d1f 6604               	ror d1
  1227  8d21 ca                 	dex
  1228  8d22 d0f5               	bne -
  1229  8d24 a50c               	lda d3
  1230  8d26 c508               	cmp d2
  1231  8d28 90da               	bcc @l
  1232  8d2a a500               	lda d0
  1233  8d2c 0502               	ora d0+2
  1234  8d2e 0504               	ora d1
  1235  8d30 0506               	ora d1+2
  1236  8d32 d0d0               	bne @l
  1237  8d34 98                 	tya
  1238  8d35 18                 	clc
  1239  8d36 6538               	adc a6
  1240  8d38 8520               	sta a0
  1241  8d3a a53a               	lda a6+2
  1242  8d3c 690000             	adc #0
  1243  8d3f 8522               	sta a0+2
  1244  8d41 a50c               	lda d3
  1245  8d43 8500               	sta d0
  1246  8d45 6402               	stz d0+2
  1247  8d47 60                 	rts
  1248                          fu_hexdig:
  1249  8d48 3031323334353637...	!tx "0123456789ABCDEF"
  1250                          
  1251                          ; VA = a temporary copy of D0 bytes at A0
  1252                          copystr:
  1253  8d58 a5208528a522852a   	+MOV32 a0,a2
  1254  8d60 20bb7d             	jsr mkstr
  1255  8d63 a5208524a5228526   	+MOV32 a0,a1
  1256  8d6b a5288520a52a8522   	+MOV32 a2,a0
  1257  8d73 4c757d             	jmp copyb
  1258                          
  1259                          ; HEX$(n): hex digits without leading zeros. A negative number is shown as its 64 bit
  1260                          ; two's complement (HEX$(-1) = "FFFFFFFFFFFFFFFF")
  1261                          fn_hex:
  1262  8d76 205f82             	jsr pnum
  1263  8d79 201b83             	jsr fu_vaint
  1264  8d7c a90100             	lda #1
  1265  8d7f 8508               	sta d2
  1266  8d81 20f68c             	jsr hextext
  1267  8d84 80d2               	bra copystr
  1268                          
  1269                          ; DEC(hex string): its value. A $, 0x or &H in front or an h after are allowed. Anything
  1270                          ; else that isn't hex gives 0
  1271                          fn_dec:
  1272  8d86 206c82             	jsr pstrarg
  1273  8d89 202d83             	jsr fu_vastr
  1274  8d8c a500               	lda d0				; (a string is 65535 bytes at most)
  1275  8d8e c93f00             	cmp #63
  1276  8d91 9003               	bcc +
  1277  8d93 a93f00             	lda #63
  1278  8d96 8540               +	sta t0
  1279  8d98 18a5386940018524...	+LEAD D_SCRATCH,a1
  1280  8da7 a00000             	ldy #0
  1281  8daa e220               	+A8
  1282  8dac c440               -	cpy t0
  1283  8dae f007               	beq +
  1284  8db0 b720               	lda [a0],y
  1285  8db2 9724               	sta [a1],y
  1286  8db4 c8                 	iny
  1287  8db5 80f5               	bra -
  1288  8db7 a900               +	lda #0
  1289  8db9 9724               	sta [a1],y
  1290  8dbb c220               	+A16
  1291  8dbd a5248520a5268522   	+MOV32 a1,a0
  1292  8dc5 20ea10             	jsr peeka0
  1293  8dc8 a500               	lda d0
  1294  8dca 29ff00             	and #$00ff
  1295  8dcd c92400             	cmp #'$'
  1296  8dd0 f02c               	beq @p1
  1297  8dd2 c92600             	cmp #'&'
  1298  8dd5 f014               	beq @amp
  1299  8dd7 c93000             	cmp #'0'
  1300  8dda d028               	bne @num
  1301  8ddc 20448e             	jsr fu_dec1
  1302  8ddf c97800             	cmp #'x'
  1303  8de2 f014               	beq @p2
  1304  8de4 c95800             	cmp #'X'
  1305  8de7 f00f               	beq @p2
  1306  8de9 8019               	bra @num
  1307                          @amp:
  1308  8deb 20448e             	jsr fu_dec1
  1309  8dee c94800             	cmp #'H'
  1310  8df1 f005               	beq @p2
  1311  8df3 c96800             	cmp #'h'
  1312  8df6 d049               	bne @zero
  1313                          @p2:
  1314  8df8 e620d002e622       	+INC32 a0
  1315                          @p1:
  1316  8dfe e620d002e622       	+INC32 a0
  1317                          @num:
  1318  8e04 207b7a             	jsr hexnum
  1319  8e07 a508               	lda d2
  1320  8e09 f036               	beq @zero
  1321  8e0b a720               	lda [a0]
  1322  8e0d 29ff00             	and #$00ff
  1323  8e10 c96800             	cmp #'h'
  1324  8e13 f005               	beq @h
  1325  8e15 c94800             	cmp #'H'
  1326  8e18 d006               	bne @e
  1327                          @h:
  1328  8e1a e620d002e622       	+INC32 a0
  1329                          @e:
  1330  8e20 d402d400           	+PUSH32 d0
  1331  8e24 d406d404           	+PUSH32 d1
  1332  8e28 20ea10             	jsr peeka0
  1333  8e2b 688504688506       	+POP32 d1
  1334  8e31 688500688502       	+POP32 d0
  1335  8e37 a720               	lda [a0]
  1336  8e39 29ff00             	and #$00ff
  1337  8e3c d003               	bne @zero
  1338  8e3e 4c8082             	jmp setint
  1339                          @zero:
  1340  8e41 4c7a83             	jmp fu_zero
  1341                          ; A = the byte at 1(A0)
  1342                          fu_dec1:
  1343  8e44 a00100             	ldy #1
  1344  8e47 b720               	lda [a0],y
  1345  8e49 29ff00             	and #$00ff
  1346  8e4c 60                 	rts
  1347                          
  1348                          ; INSTR([start,] string, find): where find is in string (1 = the first character), or 0
  1349                          fn_instr:
  1350  8e4d a92800850020fb0f   	+EXPECT '('
  1351  8e55 f40000             	pea 0
  1352  8e58 f40100             	pea 1				; start
  1353  8e5b 20923d             	jsr eval
  1354  8e5e a08000b738         	+LDD D_VA
  1355  8e63 c90300             	cmp #T_STR
  1356  8e66 f026               	beq @s
  1357  8e68 201b83             	jsr fu_vaint
  1358  8e6b a500               	lda d0
  1359  8e6d 0502               	ora d0+2
  1360  8e6f f003               	beq +
  1361  8e71 4c0383             	jmp fcerr
  1362                          +
  1363  8e74 a504               	lda d1
  1364  8e76 0506               	ora d1+2
  1365  8e78 d003               	bne +
  1366  8e7a 4c0383             	jmp fcerr
  1367                          +
  1368  8e7d 68                 	pla
  1369  8e7e 68                 	pla
  1370  8e7f d406d404           	+PUSH32 d1
  1371  8e83 a92c00850020fb0f   	+EXPECT ','
  1372  8e8b 20d881             	jsr evalstr
  1373                          @s:
  1374  8e8e a08e00b738488888...	+PUSHVA
  1375  8e9b a92c00850020fb0f   	+EXPECT ','
  1376  8ea3 20d881             	jsr evalstr
  1377  8ea6 a92900850020fb0f   	+EXPECT ')'
  1378  8eae a09000689738c8c8...	+POPVB
  1379  8ebb 688514688516       	+POP32 d5			; start
  1380  8ec1 a09400b7388520c8...	+LDD32 D_VB+4,a0		; string
  1381  8ece a09800b7388500c8...	+LDD32 D_VB+8,d0
  1382  8edb a08400b7388524c8...	+LDD32 D_VA+4,a1		; find
  1383  8ee8 a08800b7388504c8...	+LDD32 D_VA+8,d1
  1384  8ef5 38                 	sec				; last place it could start (0 based)
  1385  8ef6 a500               	lda d0
  1386  8ef8 e504               	sbc d1
  1387  8efa 8508               	sta d2
  1388  8efc a502               	lda d0+2
  1389  8efe e506               	sbc d1+2
  1390  8f00 850a               	sta d2+2
  1391  8f02 9056               	bcc @no
  1392  8f04 a514850ca516850e   	+MOV32 d5,d3
  1393  8f0c a50cd002c60ec60c   	+DEC32 d3			; place (0 based)
  1394                          @l:
  1395  8f14 a50ac50ed004a508...	+CMP32 d3,d2
  1396  8f1e 903a               	bcc @no
  1397  8f20 18                 	clc
  1398  8f21 a520               	lda a0
  1399  8f23 650c               	adc d3
  1400  8f25 8528               	sta a2
  1401  8f27 a522               	lda a0+2
  1402  8f29 650e               	adc d3+2
  1403  8f2b 852a               	sta a2+2
  1404  8f2d a00000             	ldy #0
  1405                          @c:
  1406  8f30 c404               	cpy d1
  1407  8f32 f00d               	beq @yes
  1408  8f34 e220               	+A8
  1409  8f36 b728               	lda [a2],y
  1410  8f38 d724               	cmp [a1],y
  1411  8f3a c220               	+A16
  1412  8f3c d014               	bne @n
  1413  8f3e c8                 	iny
  1414  8f3f 80ef               	bra @c
  1415                          @yes:
  1416  8f41 a50c8504a50e8506   	+MOV32 d3,d1
  1417  8f49 e604d002e606       	+INC32 d1
  1418  8f4f 4c8683             	jmp fu_setd1
  1419                          @n:
  1420  8f52 e60cd002e60e       	+INC32 d3
  1421  8f58 80ba               	bra @l
  1422                          @no:
  1423  8f5a 4c7a83             	jmp fu_zero
  1424                          @fc:
  1425  8f5d 4c0383             	jmp fcerr
  1426                          
  1427                          ; STRING$(n, character code or string)
  1428                          fn_string:
  1429  8f60 a92800850020fb0f   	+EXPECT '('
  1430  8f68 20e981             	jsr evalint
  1431  8f6b 20fa82             	jsr fu_u16
  1432  8f6e d404               	pei (d1)
  1433  8f70 a92c00850020fb0f   	+EXPECT ','
  1434  8f78 20923d             	jsr eval
  1435  8f7b a92900850020fb0f   	+EXPECT ')'
  1436  8f83 a08000b738         	+LDD D_VA
  1437  8f88 c90300             	cmp #T_STR
  1438  8f8b d01a               	bne @n
  1439  8f8d a08800b738c8c817...	+TSTD32 D_VA+8
  1440  8f96 d003               	bne +
  1441  8f98 4c0383             	jmp fcerr
  1442  8f9b 202d83             +	jsr fu_vastr
  1443  8f9e a720               	lda [a0]
  1444  8fa0 29ff00             	and #$00ff
  1445  8fa3 8508               	sta d2
  1446  8fa5 800a               	bra @m
  1447                          @n:
  1448  8fa7 201b83             	jsr fu_vaint
  1449  8faa 20f382             	jsr fu_u8
  1450  8fad a504               	lda d1
  1451  8faf 8508               	sta d2
  1452                          @m:
  1453  8fb1 68                 	pla
  1454                          ; VA = A copies of the byte D2
  1455                          fu_fill:
  1456  8fb2 8500               	sta d0
  1457  8fb4 6402               	stz d0+2
  1458                          ; VA = D0 copies of the byte D2
  1459                          fillstr:
  1460  8fb6 20bb7d             	jsr mkstr
  1461  8fb9 a5000502           	+TST32 d0
  1462  8fbd f010               	beq @r
  1463  8fbf a00000             	ldy #0
  1464  8fc2 a508               	lda d2
  1465  8fc4 e220               	+A8
  1466  8fc6 9720               -	sta [a0],y
  1467  8fc8 c8                 	iny
  1468  8fc9 c400               	cpy d0
  1469  8fcb d0f9               	bne -
  1470  8fcd c220               	+A16
  1471                          @r:
  1472  8fcf 60                 	rts
  1473                          
  1474                          fn_space:
  1475  8fd0 205f82             	jsr pnum
  1476  8fd3 201b83             	jsr fu_vaint
  1477  8fd6 20fa82             	jsr fu_u16
  1478  8fd9 a92000             	lda #' '
  1479  8fdc 8508               	sta d2
  1480  8fde a504               	lda d1
  1481  8fe0 80d0               	bra fu_fill
  1482                          
  1483                          ; (casestr: D5 = 'a' to make capitals, 'A' for small letters)
  1484                          fn_ucase:
  1485  8fe2 a96100             	lda #'a'
  1486  8fe5 8003               	bra casestr
  1487                          fn_lcase:
  1488  8fe7 a94100             	lda #'A'
  1489                          casestr:
  1490  8fea 48                 	pha
  1491  8feb 206c82             	jsr pstrarg
  1492  8fee 68                 	pla
  1493  8fef 8514               	sta d5
  1494  8ff1 202d83             	jsr fu_vastr
  1495  8ff4 a5208528a522852a   	+MOV32 a0,a2
  1496  8ffc 20bb7d             	jsr mkstr
  1497  8fff a5000502           	+TST32 d0
  1498  9003 f020               	beq @r
  1499  9005 a00000             	ldy #0
  1500                          @l:
  1501  9008 b728               	lda [a2],y
  1502  900a 29ff00             	and #$00ff
  1503  900d aa                 	tax
  1504  900e 38                 	sec
  1505  900f e514               	sbc d5
  1506  9011 c91a00             	cmp #26
  1507  9014 8a                 	txa
  1508  9015 b003               	bcs +
  1509  9017 492000             	eor #$20
  1510  901a e220               +	+A8
  1511  901c 9720               	sta [a0],y
  1512  901e c220               	+A16
  1513  9020 c8                 	iny
  1514  9021 c400               	cpy d0
  1515  9023 d0e3               	bne @l
  1516                          @r:
  1517  9025 60                 	rts
  1518                          
  1519                          ; INKEY$: the key waiting, or "" if there's none
  1520                          fn_inkey:
  1521  9026 64006402           	+CLR32 d0
  1522  902a e220               	+A8
  1523  902c af00fc1b           	lda IO_KEYQ_SIZE
  1524  9030 c220               	+A16
  1525  9032 29ff00             	and #$00ff
  1526  9035 d003               	bne +
  1527  9037 4cbb7d             	jmp mkstr
  1528  903a af01fc1b           +	lda IO_KEYQ_WAITING
  1529  903e 29ff00             	and #$00ff
  1530  9041 8508               	sta d2
  1531  9043 e220               	+A8
  1532  9045 8f02fc1b           	sta IO_KEYQ_DEQUEUE
  1533  9049 c220               	+A16
  1534  904b a90100             	lda #1
  1535  904e 4cb28f             	jmp fu_fill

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
    24  9051 ee9511975397eb99...	!word st_open,st_close,st_write,st_kill,st_name,st_prefix,st_catalog,st_filer
    25  9061 9d9abe9a           	!word st_mkdir,st_rmdir
    26                          
    27                          ; call the MLI: A = the call number, the table at FT -> D0 = the ProDOS error, Z set if
    28                          ; none (A = it too). Keeps the other pseudo registers
    29                          mli:
    30  9065 e220               	+A8
    31  9067 8ff40f00           	sta+3 FTRAMP+4
    32  906b c220               	+A16
    33  906d a92210             	lda #$1022			; JSL $001010
    34  9070 8ff00f00           	sta+3 FTRAMP
    35  9074 a91000             	lda #(MLI_ENTRY >> 8) & $ffff
    36  9077 8ff20f00           	sta+3 FTRAMP+2
    37  907b a9000f             	lda #FT & $ffff
    38  907e 8ff50f00           	sta+3 FTRAMP+5
    39  9082 a9006b             	lda #$6b00 | (FT >> 16)		; the bank, RTL
    40  9085 8ff70f00           	sta+3 FTRAMP+7
    41  9089 22f00f00           	jsl FTRAMP
    42  908d 29ff00             	and #$00ff
    43  9090 8500               	sta d0
    44  9092 6402               	stz d0+2
    45  9094 60                 	rts
    46                          
    47                          ; CLOSE with ref_num 0: every file the MLI has open (a cold start: files left open before
    48                          ; a reset). Keeps all but D0
    49                          mliclose0:
    50  9095 a90100             	lda #1				; +0 1, +1 ref_num 0
    51  9098 8f000f00           	sta+3 FT
    52  909c a9cc00             	lda #$cc
    53  909f 80c4               	bra mli
    54                          
    55                          ; store A1 as a 3 byte little endian pointer at FT+X (a parameter table field). Keeps all
    56                          ; but A
    57                          put24:
    58  90a1 a524               	lda a1
    59  90a3 9f000f00           	sta+3 FT,x
    60  90a7 a525               	lda a1+1
    61  90a9 9f010f00           	sta+3 FT+1,x
    62  90ad 60                 	rts
    63                          
    64                          ; the ProDOS error D0.B as a BASIC error (doesn't return; ON ERROR can trap it)
    65                          ferr:
    66  90ae a20000             	ldx #0
    67                          @l:
    68  90b1 bdd090             	lda fi_etab,x
    69  90b4 29ff00             	and #$00ff
    70  90b7 f011               	beq @io
    71  90b9 c500               	cmp d0
    72  90bb f004               	beq @f
    73  90bd e8                 	inx
    74  90be e8                 	inx
    75  90bf 80f0               	bra @l
    76                          @f:
    77  90c1 bdd190             	lda fi_etab+1,x
    78  90c4 29ff00             	and #$00ff
    79  90c7 4ce91d             	jmp error
    80                          @io:
    81  90ca a924004ce91d       	+ERROR E_IO			; $27, $52 and anything else
    82                          fi_etab:
    83  90d0 4320462150234725...	!byte $43,E_BN,$46,E_FNF,$50,E_AO,$47,E_FE,$48,E_DK,$4c,E_IE,$40,E_NM,$4b,E_NM
    84  90e0 42294929282a452a...	!byte $42,E_TF,$49,E_TF,$28,E_DU,$45,E_DU,$2b,E_PD,$4e,E_PD,$44,E_PN,$4d,E_FC
    85  90f0 00                 	!byte 0
    86                          
    87                          ; Y = A + D3 (the file's byte in one of the D_F... arrays), A = that byte (Z set if 0)
    88                          fi_at:
    89  90f1 18                 	clc
    90  90f2 650c               	adc d3
    91  90f4 a8                 	tay
    92  90f5 b738               	lda [a6],y
    93  90f7 29ff00             	and #$00ff
    94  90fa 60                 	rts
    95                          
    96                          ; the byte at D_x+D3 (fi_at's Y) = A
    97                          fi_st:
    98  90fb e220               	+A8
    99  90fd 9738               	sta [a6],y
   100  90ff c220               	+A16
   101  9101 60                 	rts
   102                          
   103                          ; A = the ref_num of file index D3 in the high byte, A in the low (+0 pcount, +1 ref_num)
   104                          fi_pref:
   105  9102 48                 	pha
   106  9103 a9e007             	lda #D_FREF
   107  9106 20f190             	jsr fi_at
   108  9109 eb                 	xba
   109  910a 0301               	ora 1,s
   110  910c 7a                 	ply
   111  910d 60                 	rts
   112                          
   113                          ; a file number D0:D1 (from evalint) -> D3.L = its index (0-7); Bad file number if it isn't
   114                          ; 1-8. Keeps all but D3
   115                          fnum:
   116  910e a500               	lda d0
   117  9110 0502               	ora d0+2
   118  9112 0506               	ora d1+2
   119  9114 d00d               	bne fi_bn
   120  9116 a504               	lda d1
   121  9118 3a                 	dec
   122  9119 c90800             	cmp #8
   123  911c b005               	bcs fi_bn
   124  911e 850c               	sta d3
   125  9120 640e               	stz d3+2
   126  9122 60                 	rts
   127                          fi_bn:
   128  9123 a920004ce91d       	+ERROR E_BN
   129                          
   130                          ; [#]n at A5 -> D3 = the index of file n (not checked for being open)
   131                          fi_hashn:
   132  9129 20ea0f             	jsr peek
   133  912c c92300             	cmp #'#'
   134  912f d006               	bne @n
   135  9131 e634d002e636       	+INC32 a5
   136                          @n:
   137  9137 20e981             	jsr evalint
   138  913a 80d2               	bra fnum
   139                          
   140                          ; [#]n at A5 -> D3 = the index of file n, which must be open (else Bad file number), and
   141                          ; D2.L = its mode (1 INPUT, 2 OUTPUT)
   142                          fileno:
   143  913c 202991             	jsr fi_hashn
   144                          	; fall into fmode
   145                          
   146                          ; file index D3 -> D2.L = its mode (1 INPUT, 2 OUTPUT); Bad file number if it isn't open.
   147                          ; Keeps all but D2
   148                          fmode:
   149  913f a9e007             	lda #D_FREF
   150  9142 20f190             	jsr fi_at
   151  9145 f0dc               	beq fi_bn
   152  9147 a9e807             	lda #D_FMODE
   153  914a 20f190             	jsr fi_at
   154  914d 290300             	and #3
   155  9150 8508               	sta d2
   156  9152 640a               	stz d2+2
   157  9154 60                 	rts
   158                          
   159                          ; the "#n," of PRINT # and WRITE # at A5: D_FOUT = n (a file open for output, else Bad file
   160                          ; number / Bad file mode). No # there: D_FOUT = 0 (the screen)
   161                          pfile:
   162  9155 a0f807e220a90097...	+CLRDB D_FOUT
   163  9160 20ea0f             	jsr peek
   164  9163 c92300             	cmp #'#'
   165  9166 d023               	bne @r
   166  9168 203c91             	jsr fileno
   167  916b a508               	lda d2
   168  916d c90200             	cmp #2
   169  9170 d01a               	bne fi_bm
   170  9172 a50c               	lda d3
   171  9174 1a                 	inc
   172  9175 a0f807e2209738c2...	+STDB D_FOUT
   173  917e 205d92             	jsr stmtend			; a comma, or nothing (PRINT #1: a new line)
   174  9181 f008               	beq @r
   175  9183 a92c00850020fb0f   	+EXPECT ','
   176                          @r:
   177  918b 60                 	rts
   178                          fi_bm:
   179  918c a922004ce91d       	+ERROR E_BM
   180                          
   181                          ; the column the output is at (D_FOUT's file, or the screen's cursor) -> D0.L. Keeps the rest
   182                          outcol:
   183  9192 a0f807b73829ff00   	+LDDB D_FOUT
   184  919a f009               	beq @s
   185  919c 18                 	clc
   186  919d 69ef07             	adc #D_FCOL-1
   187  91a0 a8                 	tay
   188  91a1 b738               	lda [a6],y
   189  91a3 8004               	bra @r
   190                          @s:
   191  91a5 af14fc1b           	lda IO_CON_CURSORH
   192                          @r:
   193  91a9 29ff00             	and #$00ff
   194  91ac 8500               	sta d0
   195  91ae 6402               	stz d0+2
   196  91b0 60                 	rts
   197                          
   198                          ; is the word at X (code bank, upper case, zero terminated) next at A5 (after spaces), as a
   199                          ; whole word? If so A5 goes past it and Z is set, else Z is clear. For AS, OUTPUT and
   200                          ; APPEND, which aren't keywords. Keeps D1-D7/A0-A4
   201                          isword:
   202  91b1 da                 	phx
   203  91b2 20ea0f             	jsr peek
   204  91b5 fa                 	plx
   205  91b6 a00000             	ldy #0
   206                          @l:
   207  91b9 bd0000             	lda+2 0,x
   208  91bc 29ff00             	and #$00ff
   209  91bf f00f               	beq @e
   210  91c1 8540               	sta t0
   211  91c3 b734               	lda [a5],y
   212  91c5 29ff00             	and #$00ff
   213  91c8 c540               	cmp t0
   214  91ca d02b               	bne @no
   215  91cc e8                 	inx
   216  91cd c8                 	iny
   217  91ce 80e9               	bra @l
   218                          @e:
   219  91d0 b734               	lda [a5],y			; it mustn't go on as a longer name
   220  91d2 29ff00             	and #$00ff
   221  91d5 204f10             	jsr cr_islab
   222  91d8 901d               	bcc @no
   223  91da c92400             	cmp #'$'
   224  91dd f018               	beq @no
   225  91df c92500             	cmp #'%'
   226  91e2 f013               	beq @no
   227  91e4 c92600             	cmp #'&'
   228  91e7 f00e               	beq @no
   229  91e9 98                 	tya
   230  91ea 18                 	clc
   231  91eb 6534               	adc a5
   232  91ed 8534               	sta a5
   233  91ef 9002               	bcc +
   234  91f1 e636               	inc a5+2
   235  91f3 a90000             +	lda #0
   236  91f6 60                 	rts
   237                          @no:
   238  91f7 a90100             	lda #1
   239  91fa 60                 	rts
   240                          
   241                          w_as:
   242  91fb 415300             	!tx "AS",0
   243                          w_output:
   244  91fe 4f555450555400     	!tx "OUTPUT",0
   245                          w_append:
   246  9205 415050454e4400     	!tx "APPEND",0
   247                          
   248                          ; a string expression at A5 -> a counted path (up to 64 characters, else Bad file name) at
   249                          ; A1 (65 bytes). Keeps A1
   250                          getpath:
   251  920c d426d424           	+PUSH32 a1
   252  9210 20d881             	jsr evalstr
   253  9213 688524688526       	+POP32 a1
   254  9219 a08800b7388500c8...	+LDD32 D_VA+8, d0
   255  9226 a502               	lda d0+2
   256  9228 d02d               	bne @nm
   257  922a a500               	lda d0
   258  922c c94100             	cmp #65
   259  922f b026               	bcs @nm
   260  9231 a08400b7388520c8...	+LDD32 D_VA+4, a0
   261  923e a600               	ldx d0
   262  9240 a00000             	ldy #0
   263  9243 e220               	+A8
   264  9245 a500               	lda d0
   265  9247 8724               	sta [a1]
   266  9249 8a                 	txa
   267  924a f008               	beq @r
   268                          @l:
   269  924c b720               	lda [a0],y
   270  924e c8                 	iny
   271  924f 9724               	sta [a1],y
   272  9251 ca                 	dex
   273  9252 d0f8               	bne @l
   274                          @r:
   275  9254 c220               	+A16
   276  9256 60                 	rts
   277                          @nm:
   278  9257 a928004ce91d       	+ERROR E_NM
   279                          
   280                          ; at the end of a statement (nothing, : or ELSE)? Z set if so. D0 = A = the next character
   281                          stmtend:
   282  925d 20ea0f             	jsr peek
   283  9260 f008               	beq @r
   284  9262 c93a00             	cmp #':'
   285  9265 f003               	beq @r
   286  9267 c9a200             	cmp #TK_ELSE
   287                          @r:
   288  926a 60                 	rts
   289                          
   290                          ; MLI call A with a 2 parameter table: +1 the ref_num of file index D3, +2 a 3 byte value
   291                          ; D1 -> D1.L = that value after the call (GET_MARK, SET_MARK, GET_EOF, SET_EOF), D0.B = the
   292                          ; ProDOS error, Z set if none. Keeps all but D0-D1
   293                          fcall2:
   294  926b 48                 	pha
   295  926c a90200             	lda #2
   296  926f 200291             	jsr fi_pref
   297  9272 8f000f00           	sta+3 FT
   298  9276 a504               	lda d1
   299  9278 8f020f00           	sta+3 FT+2
   300  927c a505               	lda d1+1
   301  927e 8f030f00           	sta+3 FT+3
   302  9282 68                 	pla
   303  9283 206590             	jsr mli
   304  9286 af020f00           	lda+3 FT+2
   305  928a 8504               	sta d1
   306  928c af040f00           	lda+3 FT+4
   307  9290 29ff00             	and #$00ff
   308  9293 8506               	sta d1+2
   309  9295 a500               	lda d0
   310  9297 60                 	rts
   311                          
   312                          ; CREATE the path at A1 (counted) with file type D1.B and storage type D2.B ($01 a file, $0D
   313                          ; a directory), access $C3, dated now -> D0.B = the ProDOS error, Z set if none. Keeps all
   314                          ; but D0
   315                          create:
   316  9298 a90700             	lda #7
   317  929b 8f000f00           	sta+3 FT
   318  929f a20100             	ldx #1
   319  92a2 20a190             	jsr put24
   320  92a5 a504               	lda d1
   321  92a7 eb                 	xba
   322  92a8 2900ff             	and #$ff00
   323  92ab 09c300             	ora #$c3
   324  92ae 8f040f00           	sta+3 FT+4			; +4 access, +5 file_type
   325  92b2 a90000             	lda #0
   326  92b5 8f060f00           	sta+3 FT+6			; aux_type
   327  92b9 8f0a0f00           	sta+3 FT+10
   328  92bd 8f0b0f00           	sta+3 FT+11			; the dates
   329  92c1 a508               	lda d2
   330  92c3 29ff00             	and #$00ff
   331  92c6 8f080f00           	sta+3 FT+8			; storage_type, +9 0
   332  92ca a9c000             	lda #$c0
   333  92cd 4c6590             	jmp mli
   334                          
   335                          ; close file index D3 (if it's open) -> D0.B = the ProDOS error, Z set if none. The number
   336                          ; is free afterwards even if the CLOSE failed. Keeps all but D0
   337                          closef:
   338  92d0 6400               	stz d0
   339  92d2 6402               	stz d0+2
   340  92d4 a9e807             	lda #D_FMODE
   341  92d7 20f190             	jsr fi_at
   342  92da a90000             	lda #0
   343  92dd 20fb90             	jsr fi_st
   344  92e0 a9e007             	lda #D_FREF
   345  92e3 20f190             	jsr fi_at
   346  92e6 f016               	beq @r
   347  92e8 48                 	pha
   348  92e9 a90000             	lda #0
   349  92ec 20fb90             	jsr fi_st
   350  92ef 68                 	pla
   351  92f0 eb                 	xba
   352  92f1 090100             	ora #1
   353  92f4 8f000f00           	sta+3 FT
   354  92f8 a9cc00             	lda #$cc
   355  92fb 206590             	jsr mli
   356                          @r:
   357  92fe a500               	lda d0
   358  9300 60                 	rts
   359                          
   360                          ; close every file (RUN, NEW, CLEAR, END, LOMEM, editing the program); errors are ignored.
   361                          ; Keeps all registers
   362                          closeall:
   363  9301 d402d400           	+PUSH32 d0
   364  9305 d40ed40c           	+PUSH32 d3
   365  9309 a0f807e220a90097...	+CLRDB D_FOUT
   366  9314 a90700             	lda #7
   367  9317 850c               	sta d3
   368  9319 640e               	stz d3+2
   369                          @l:
   370  931b 20d092             	jsr closef
   371  931e c60c               	dec d3
   372  9320 10f9               	bpl @l
   373  9322 68850c68850e       	+POP32 d3
   374  9328 688500688502       	+POP32 d0
   375  932e 60                 	rts
   376                          
   377                          ; write D2.L bytes at A0 to file index D3 (open for output), counting its column (a CR
   378                          ; makes it 0; it stops at 255). ProDOS errors are BASIC errors. Keeps all but D0
   379                          fwrite:
   380  932f d40ad408           	+PUSH32 d2
   381  9333 d412d410           	+PUSH32 d4
   382  9337 d422d420           	+PUSH32 a0
   383                          @l:
   384  933b a508               	lda d2
   385  933d 050a               	ora d2+2
   386  933f f07c               	beq @x
   387  9341 a50a               	lda d2+2			; at most 32K at a time
   388  9343 d007               	bne @big
   389  9345 a508               	lda d2
   390  9347 c90180             	cmp #$8001
   391  934a 9003               	bcc @c
   392                          @big:
   393  934c a90080             	lda #$8000
   394                          @c:
   395  934f 8510               	sta d4
   396  9351 8f050f00           	sta+3 FT+5
   397  9355 a90400             	lda #4
   398  9358 200291             	jsr fi_pref
   399  935b 8f000f00           	sta+3 FT
   400  935f a520               	lda a0
   401  9361 8f020f00           	sta+3 FT+2
   402  9365 a521               	lda a0+1
   403  9367 8f030f00           	sta+3 FT+3
   404  936b a9cb00             	lda #$cb
   405  936e 206590             	jsr mli
   406  9371 f003               	beq @ok
   407  9373 4cae90             	jmp ferr
   408                          @ok:
   409  9376 a9f007             	lda #D_FCOL			; the column
   410  9379 20f190             	jsr fi_at
   411  937c 5a                 	phy
   412  937d 8540               	sta t0
   413  937f a00000             	ldy #0
   414                          @cl:
   415  9382 b720               	lda [a0],y
   416  9384 29ff00             	and #$00ff
   417  9387 c90d00             	cmp #13
   418  938a d004               	bne @cn
   419  938c 6440               	stz t0
   420  938e 8009               	bra @ce
   421                          @cn:
   422  9390 a540               	lda t0
   423  9392 c9ff00             	cmp #$ff
   424  9395 f002               	beq @ce
   425  9397 e640               	inc t0
   426                          @ce:
   427  9399 c8                 	iny
   428  939a c410               	cpy d4
   429  939c d0e4               	bne @cl
   430  939e 7a                 	ply
   431  939f a540               	lda t0
   432  93a1 20fb90             	jsr fi_st
   433  93a4 18                 	clc
   434  93a5 a520               	lda a0
   435  93a7 6510               	adc d4
   436  93a9 8520               	sta a0
   437  93ab 9002               	bcc +
   438  93ad e622               	inc a0+2
   439  93af 38                 +	sec
   440  93b0 a508               	lda d2
   441  93b2 e510               	sbc d4
   442  93b4 8508               	sta d2
   443  93b6 b083               	bcs @l
   444  93b8 c60a               	dec d2+2
   445  93ba 827eff             	brl @l
   446                          @x:
   447  93bd 688520688522       	+POP32 a0
   448  93c3 688510688512       	+POP32 d4
   449  93c9 68850868850a       	+POP32 d2
   450  93cf 60                 	rts
   451                          
   452                          ; go back D0.L bytes in file index D3 (INPUT # read further than it used), and forget the
   453                          ; CR at the end of the last line (D_FMODE bit 7) -> D0.B = the ProDOS error, Z set if none.
   454                          ; Keeps all but D0-D1
   455                          fback:
   456  93d0 d402d400           	+PUSH32 d0
   457  93d4 a9cf00             	lda #$cf			; GET_MARK
   458  93d7 206b92             	jsr fcall2
   459  93da d018               	bne @r
   460  93dc 38                 	sec
   461  93dd a504               	lda d1
   462  93df e301               	sbc 1,s
   463  93e1 8504               	sta d1
   464  93e3 a506               	lda d1+2
   465  93e5 e303               	sbc 3,s
   466  93e7 8506               	sta d1+2
   467  93e9 a9ce00             	lda #$ce			; SET_MARK
   468  93ec 206b92             	jsr fcall2
   469  93ef d003               	bne @r
   470  93f1 20f993             	jsr fi_nocr
   471                          @r:
   472  93f4 68                 	pla
   473  93f5 68                 	pla
   474  93f6 a500               	lda d0
   475  93f8 60                 	rts
   476                          
   477                          ; clear D_FMODE bit 7 of file index D3
   478                          fi_nocr:
   479  93f9 a9e807             	lda #D_FMODE
   480  93fc 20f190             	jsr fi_at
   481  93ff 297f00             	and #$7f
   482  9402 4cfb90             	jmp fi_st
   483                          
   484                          ; read the next line of file index D3 (open for INPUT: NEWLINE stops a READ at a CR) into a
   485                          ; temporary string -> A0 = the text (a zero after it), D1.L = its length, D2.L = how many
   486                          ; bytes ended it (1: a CR or a LF; 0: the end of the file). Carry set (D1 = 0) if the file
   487                          ; was already at its end. A LF right after a CR is skipped (D_FMODE bit 7 says the last line
   488                          ; ended with a CR); if a READ went past a LF, the mark goes back to just after it. Lines
   489                          ; can be up to 65535 characters (else String too long). Keeps D3-D7/A1-A4
   490                          ;   D4 the bytes in the buffer, D5 its size, D6 the bytes read, D7 the request, A4 the buffer
   491                          frdline:
   492  9405 d412d410           	+PUSH32 d4
   493  9409 d416d414           	+PUSH32 d5
   494  940d d41ad418           	+PUSH32 d6
   495  9411 d41ed41c           	+PUSH32 d7
   496  9415 d426d424           	+PUSH32 a1
   497  9419 d432d430           	+PUSH32 a4
   498  941d a90001             	lda #256
   499  9420 8514               	sta d5
   500  9422 6416               	stz d5+2
   501  9424 1a                 	inc
   502  9425 8500               	sta d0
   503  9427 6402               	stz d0+2
   504  9429 20357d             	jsr talloc
   505  942c a5208530a5228532   	+MOV32 a0, a4
   506  9434 6410               	stz d4
   507  9436 6412               	stz d4+2
   508  9438 641a               	stz d6+2
   509  943a 641e               	stz d7+2
   510                          @rd:
   511  943c a90400             	lda #4
   512  943f 200291             	jsr fi_pref
   513  9442 8f000f00           	sta+3 FT
   514  9446 18                 	clc
   515  9447 a530               	lda a4
   516  9449 6510               	adc d4
   517  944b 8f020f00           	sta+3 FT+2
   518  944f a532               	lda a4+2
   519  9451 690000             	adc #0
   520  9454 e220               	+A8
   521  9456 8f040f00           	sta+3 FT+4
   522  945a c220               	+A16
   523  945c 38                 	sec
   524  945d a514               	lda d5
   525  945f e510               	sbc d4
   526  9461 851c               	sta d7				; the request
   527  9463 8f050f00           	sta+3 FT+5
   528  9467 a9ca00             	lda #$ca
   529  946a 206590             	jsr mli
   530  946d f01c               	beq @got
   531  946f c94c00             	cmp #$4c
   532  9472 f003               	beq @eof
   533  9474 4cae90             	jmp ferr
   534                          @eof:
   535  9477 6408               	stz d2				; the end of the file
   536  9479 640a               	stz d2+2
   537  947b a510               	lda d4
   538  947d f003               	beq +
   539  947f 820c01             	brl @fin
   540  9482 6404               +	stz d1				; nothing at all
   541  9484 6406               	stz d1+2
   542  9486 20b295             	jsr fi_pop
   543  9489 38                 	sec
   544  948a 60                 	rts
   545                          @got:
   546  948b af070f00           	lda+3 FT+7
   547  948f 8518               	sta d6				; the bytes read
   548  9491 a9e807             	lda #D_FMODE
   549  9494 20f190             	jsr fi_at
   550  9497 898000             	bit #$80
   551  949a f037               	beq @nsk
   552  949c 20f993             	jsr fi_nocr
   553  949f a730               	lda [a4]
   554  94a1 29ff00             	and #$00ff
   555  94a4 c90a00             	cmp #10				; the LF of a CR LF: drop it
   556  94a7 d02a               	bne @nsk
   557  94a9 c618               	dec d6
   558  94ab c61c               	dec d7
   559  94ad a5308524a5328526   	+MOV32 a4, a1
   560  94b5 a5308520a5328522   	+MOV32 a4, a0
   561  94bd e620d002e622       	+INC32 a0
   562  94c3 a518               	lda d6
   563  94c5 8500               	sta d0
   564  94c7 6402               	stz d0+2
   565  94c9 20757d             	jsr copyb
   566  94cc a518               	lda d6
   567  94ce d003               	bne @nsk
   568  94d0 8269ff             	brl @rd
   569                          @nsk:
   570  94d3 18                 	clc				; a LF in what was read?
   571  94d4 a530               	lda a4
   572  94d6 6510               	adc d4
   573  94d8 8520               	sta a0
   574  94da a532               	lda a4+2
   575  94dc 690000             	adc #0
   576  94df 8522               	sta a0+2
   577  94e1 a00000             	ldy #0
   578                          @lf:
   579  94e4 c418               	cpy d6
   580  94e6 b029               	bcs @nolf
   581  94e8 b720               	lda [a0],y
   582  94ea 29ff00             	and #$00ff
   583  94ed c90a00             	cmp #10
   584  94f0 f003               	beq @islf
   585  94f2 c8                 	iny
   586  94f3 80ef               	bra @lf
   587                          @islf:
   588  94f5 98                 	tya				; the line ends there
   589  94f6 18                 	clc
   590  94f7 6510               	adc d4
   591  94f9 8510               	sta d4
   592  94fb 8440               	sty t0
   593  94fd a518               	lda d6
   594  94ff 38                 	sec
   595  9500 e540               	sbc t0
   596  9502 3a                 	dec				; the bytes read after the LF: go back
   597  9503 f02f               	beq @one
   598  9505 8500               	sta d0
   599  9507 6402               	stz d0+2
   600  9509 20d093             	jsr fback
   601  950c f026               	beq @one
   602  950e 4cae90             	jmp ferr
   603                          @nolf:
   604  9511 a518               	lda d6
   605  9513 f075               	beq @short
   606  9515 a418               	ldy d6
   607  9517 88                 	dey
   608  9518 b720               	lda [a0],y
   609  951a 29ff00             	and #$00ff
   610  951d c90d00             	cmp #13
   611  9520 d01b               	bne @nocr
   612  9522 98                 	tya				; a CR (the NEWLINE stop)
   613  9523 18                 	clc
   614  9524 6510               	adc d4
   615  9526 8510               	sta d4
   616  9528 a9e807             	lda #D_FMODE
   617  952b 20f190             	jsr fi_at
   618  952e 098000             	ora #$80
   619  9531 20fb90             	jsr fi_st
   620                          @one:
   621  9534 a90100             	lda #1
   622  9537 8508               	sta d2
   623  9539 640a               	stz d2+2
   624  953b 8051               	bra @fin
   625                          @nocr:
   626  953d a510               	lda d4
   627  953f 18                 	clc
   628  9540 6518               	adc d6
   629  9542 8510               	sta d4
   630  9544 a518               	lda d6
   631  9546 c51c               	cmp d7
   632  9548 9040               	bcc @short			; less than asked for: the end of the file
   633  954a a514               	lda d5				; the buffer is full: twice the size
   634  954c c9ffff             	cmp #$ffff
   635  954f b05b               	bcs @ls
   636  9551 0a                 	asl
   637  9552 9003               	bcc +
   638  9554 a9ffff             	lda #$ffff
   639  9557 8514               +	sta d5
   640  9559 8500               	sta d0
   641  955b 6402               	stz d0+2
   642  955d e600d002e602       	+INC32 d0
   643  9563 20357d             	jsr talloc
   644  9566 a5208524a5228526   	+MOV32 a0, a1
   645  956e a5308520a5328522   	+MOV32 a4, a0
   646  9576 a5248530a5268532   	+MOV32 a1, a4
   647  957e a510               	lda d4
   648  9580 8500               	sta d0
   649  9582 6402               	stz d0+2
   650  9584 20757d             	jsr copyb
   651  9587 82b2fe             	brl @rd
   652                          @short:
   653  958a 6408               	stz d2
   654  958c 640a               	stz d2+2
   655                          @fin:
   656  958e a410               	ldy d4
   657  9590 a90000             	lda #0
   658  9593 e220               	+A8
   659  9595 9730               	sta [a4],y
   660  9597 c220               	+A16
   661  9599 a5308520a5328522   	+MOV32 a4, a0
   662  95a1 a510               	lda d4
   663  95a3 8504               	sta d1
   664  95a5 6406               	stz d1+2
   665  95a7 20b295             	jsr fi_pop
   666  95aa 18                 	clc
   667  95ab 60                 	rts
   668                          @ls:
   669  95ac a90c004ce91d       	+ERROR E_LS
   670                          
   671                          ; frdline's end: pull what it kept (the return address is under them)
   672                          fi_pop:
   673  95b2 fa                 	plx				; (this routine's return address)
   674  95b3 688530688532       	+POP32 a4
   675  95b9 688524688526       	+POP32 a1
   676  95bf 68851c68851e       	+POP32 d7
   677  95c5 68851868851a       	+POP32 d6
   678  95cb 688514688516       	+POP32 d5
   679  95d1 688510688512       	+POP32 d4
   680  95d7 da                 	phx
   681  95d8 60                 	rts
   682                          
   683                          ; S -> A1 (bank 0): the space a statement just took on the stack (tsc, sbc, tcs)
   684                          fi_sa1:
   685  95d9 3b                 	tsc
   686  95da 1a                 	inc
   687  95db 1a                 	inc
   688  95dc 1a                 	inc				; (above this call's return address)
   689  95dd 8524               	sta a1
   690  95df 6426               	stz a1+2
   691  95e1 60                 	rts
   692                          
   693                          fi_sn:
   694  95e2 a900004ce91d       	+ERROR E_SN
   695                          fi_ao:
   696  95e8 a923004ce91d       	+ERROR E_AO
   697                          
   698                          ; OPEN path$ FOR INPUT|OUTPUT|APPEND AS [#]n
   699                          ;   INPUT: the file must be there. OUTPUT: made if it isn't (TXT), emptied if it is.
   700                          ;   APPEND: made if it isn't, written at its end
   701                          st_open:
   702  95ee 3b                 	tsc				; 66 bytes: the path
   703  95ef 38                 	sec
   704  95f0 e94200             	sbc #66
   705  95f3 1b                 	tcs
   706  95f4 20d995             	jsr fi_sa1
   707  95f7 200c92             	jsr getpath
   708  95fa a98100850020fb0f   	+EXPECT TK_FOR
   709  9602 a90100             	lda #1				; the mode: 1 INPUT, 2 OUTPUT, 3 APPEND
   710  9605 8510               	sta d4
   711  9607 6412               	stz d4+2
   712  9609 20ea0f             	jsr peek
   713  960c c98400             	cmp #TK_INPUT
   714  960f d008               	bne @o
   715  9611 e634d002e636       	+INC32 a5
   716  9617 8014               	bra @as
   717                          @o:
   718  9619 e610               	inc d4
   719  961b a2fe91             	ldx #w_output
   720  961e 20b191             	jsr isword
   721  9621 f00a               	beq @as
   722  9623 e610               	inc d4
   723  9625 a20592             	ldx #w_append
   724  9628 20b191             	jsr isword
   725  962b d0b5               	bne fi_sn
   726                          @as:
   727  962d a2fb91             	ldx #w_as
   728  9630 20b191             	jsr isword
   729  9633 d0ad               	bne fi_sn
   730  9635 d410               	pei (d4)
   731  9637 202991             	jsr fi_hashn
   732  963a 68                 	pla
   733  963b 8510               	sta d4
   734  963d a9e007             	lda #D_FREF
   735  9640 20f190             	jsr fi_at
   736  9643 d0a3               	bne fi_ao
   737  9645 20d995             	jsr fi_sa1
   738  9648 a510               	lda d4
   739  964a c90100             	cmp #1
   740  964d f017               	beq @open
   741  964f a90400             	lda #$04			; OUTPUT, APPEND: make it if it isn't there (TXT)
   742  9652 8504               	sta d1
   743  9654 a90100             	lda #$01
   744  9657 8508               	sta d2
   745  9659 209892             	jsr create
   746  965c f008               	beq @open
   747  965e c94700             	cmp #$47			; (it's there already)
   748  9661 f003               	beq @open
   749  9663 4cae90             	jmp ferr
   750                          @open:
   751  9666 a90300             	lda #3
   752  9669 8f000f00           	sta+3 FT
   753  966d a20100             	ldx #1
   754  9670 20a190             	jsr put24			; +1 the path
   755  9673 a90000             	lda #0
   756  9676 8f030f00           	sta+3 FT+3
   757  967a a50c               	lda d3				; +4 the I/O buffer
   758  967c 0a                 	asl
   759  967d 0a                 	asl
   760  967e 698017             	adc #(MLI_FBUFS >> 8) & $ffff
   761  9681 8f050f00           	sta+3 FT+5
   762  9685 a9c800             	lda #$c8
   763  9688 206590             	jsr mli
   764  968b f003               	beq +
   765  968d 4cae90             	jmp ferr
   766  9690 af070f00           +	lda+3 FT+7			; +7 the ref_num
   767  9694 29ff00             	and #$00ff
   768  9697 8514               	sta d5
   769  9699 a9e007             	lda #D_FREF
   770  969c 20f190             	jsr fi_at
   771  969f a514               	lda d5
   772  96a1 20fb90             	jsr fi_st
   773  96a4 a9f007             	lda #D_FCOL
   774  96a7 20f190             	jsr fi_at
   775  96aa a90000             	lda #0
   776  96ad 20fb90             	jsr fi_st
   777  96b0 a9e807             	lda #D_FMODE
   778  96b3 20f190             	jsr fi_at
   779  96b6 a510               	lda d4
   780  96b8 c90100             	cmp #1
   781  96bb f026               	beq @in
   782  96bd a90200             	lda #2
   783  96c0 20fb90             	jsr fi_st
   784  96c3 6404               	stz d1
   785  96c5 6406               	stz d1+2
   786  96c7 a9d000             	lda #$d0			; OUTPUT: SET_EOF 0
   787  96ca a610               	ldx d4
   788  96cc e00200             	cpx #2
   789  96cf f00b               	beq @set
   790  96d1 a9d100             	lda #$d1			; APPEND: GET_EOF, then SET_MARK there
   791  96d4 206b92             	jsr fcall2
   792  96d7 d02d               	bne @cerr
   793  96d9 a9ce00             	lda #$ce
   794                          @set:
   795  96dc 206b92             	jsr fcall2
   796  96df d025               	bne @cerr
   797  96e1 801c               	bra @done
   798                          @in:
   799  96e3 20fb90             	jsr fi_st			; INPUT: NEWLINE on, at a CR
   800  96e6 a90300             	lda #3
   801  96e9 200291             	jsr fi_pref
   802  96ec 8f000f00           	sta+3 FT
   803  96f0 a9ff0d             	lda #$0dff
   804  96f3 8f020f00           	sta+3 FT+2
   805  96f7 a9c900             	lda #$c9
   806  96fa 206590             	jsr mli
   807  96fd d007               	bne @cerr
   808                          @done:
   809  96ff 3b                 	tsc
   810  9700 18                 	clc
   811  9701 694200             	adc #66
   812  9704 1b                 	tcs
   813  9705 60                 	rts
   814                          @cerr:
   815  9706 d400               	pei (d0)			; close it again
   816  9708 20d092             	jsr closef
   817  970b 68                 	pla
   818  970c 8500               	sta d0
   819  970e 4cae90             	jmp ferr
   820                          
   821                          ; CLOSE [[#]n [, [#]n ...]]: no numbers, every file. Closing a number that isn't open is
   822                          ; nothing
   823                          st_close:
   824  9711 205d92             	jsr stmtend
   825  9714 f01b               	beq @all
   826                          @l:
   827  9716 202991             	jsr fi_hashn
   828  9719 20d092             	jsr closef
   829  971c f003               	beq +
   830  971e 4cae90             	jmp ferr
   831  9721 20ea0f             +	jsr peek
   832  9724 c92c00             	cmp #','
   833  9727 d029               	bne @r
   834  9729 e634d002e636       	+INC32 a5
   835  972f 80e5               	bra @l
   836                          @all:
   837  9731 6410               	stz d4				; the first error
   838  9733 a90700             	lda #7
   839  9736 850c               	sta d3
   840  9738 640e               	stz d3+2
   841                          @a:
   842  973a 20d092             	jsr closef
   843  973d f006               	beq @an
   844  973f a610               	ldx d4
   845  9741 d002               	bne @an
   846  9743 8510               	sta d4
   847                          @an:
   848  9745 c60c               	dec d3
   849  9747 10f1               	bpl @a
   850  9749 a510               	lda d4
   851  974b f005               	beq @r
   852  974d 8500               	sta d0
   853  974f 4cae90             	jmp ferr
   854                          @r:
   855  9752 60                 	rts
   856                          
   857                          ; WRITE [#n,] items: strings in quotes, numbers without spaces, commas between them, then
   858                          ; a CR (to file n, or the screen)
   859                          st_write:
   860  9753 205591             	jsr pfile
   861                          @l:
   862  9756 205d92             	jsr stmtend
   863  9759 f059               	beq @end
   864  975b 20d830             	jsr evalp
   865  975e a08000b738         	+LDD D_VA
   866  9763 c90300             	cmp #T_STR
   867  9766 d02b               	bne @num
   868  9768 a92200             	lda #'"'
   869  976b 20380e             	jsr cr_putca
   870  976e a08400b7388520c8...	+LDD32 D_VA+4, a0
   871  977b a08800b7388504c8...	+LDD32 D_VA+8, d1
   872  9788 20c70e             	jsr putn
   873  978b a92200             	lda #'"'
   874  978e 20380e             	jsr cr_putca
   875  9791 8006               	bra @sep
   876                          @num:
   877  9793 20cb79             	jsr numtext
   878  9796 207c0e             	jsr puts
   879                          @sep:
   880  9799 20ea0f             	jsr peek
   881  979c c92c00             	cmp #','
   882  979f f005               	beq @c
   883  97a1 c93b00             	cmp #';'
   884  97a4 d00e               	bne @end
   885                          @c:
   886  97a6 e634d002e636       	+INC32 a5
   887  97ac a92c00             	lda #','
   888  97af 20380e             	jsr cr_putca
   889  97b2 80a2               	bra @l
   890                          @end:
   891  97b4 20300e             	jsr crlf
   892  97b7 a0f807e220a90097...	+CLRDB D_FOUT
   893  97c2 60                 	rts
   894                          
   895                          ; [#]n of INPUT #/LINE INPUT # -> D3: a file open for INPUT (else Bad file mode), then the
   896                          ; comma
   897                          fi_infile:
   898  97c3 203c91             	jsr fileno
   899  97c6 a508               	lda d2
   900  97c8 c90100             	cmp #1
   901  97cb f003               	beq +
   902  97cd 4c8c91             	jmp fi_bm
   903  97d0 a92c00850020fb0f   +	+EXPECT ','
   904  97d8 60                 	rts
   905                          
   906                          fi_ie:
   907  97d9 a927004ce91d       	+ERROR E_IE
   908                          
   909                          ; INPUT #n, var [, var ...]: fields as INPUT reads them (a quoted string, or text up to a
   910                          ; comma), from as many lines as it takes: a field that ends a line without a comma after
   911                          ; it makes the next one start on a new line, and empty lines are skipped there. An empty
   912                          ; field is "" or 0; one that isn't a number for a numeric variable is a Type mismatch.
   913                          ; What's left of the last line is read by the next INPUT # (the file goes back to it)
   914                          ;   on the stack: 1,s where it is in the line (0: no line yet), 5,s the line's end,
   915                          ;   9,s the bytes that ended it, 13,s the index
   916                          st_finput:
   917  97df 20c397             	jsr fi_infile
   918  97e2 d40e               	pei (d3+2)
   919  97e4 d40c               	pei (d3)
   920  97e6 a20600             	ldx #6
   921  97e9 f40000             -	pea 0
   922  97ec ca                 	dex
   923  97ed d0fa               	bne -
   924                          @var:
   925  97ef 20fa3a             	jsr target			; -> A1, D7
   926  97f2 a301               	lda 1,s
   927  97f4 0303               	ora 3,s
   928  97f6 f01d               	beq @rl
   929  97f8 20c998             	jsr fi_posa0
   930  97fb 20ea10             	jsr peeka0
   931  97fe d04b               	bne @fld
   932  9800 20c998             	jsr fi_posa0			; the end of the line: after a comma, an empty field
   933  9803 a520d002c622c620   	+DEC32 a0
   934  980b a72029ff00         	+GETC a0
   935  9810 c92c00             	cmp #','
   936  9813 f036               	beq @fld
   937                          @rl:
   938  9815 a30d               	lda 13,s
   939  9817 850c               	sta d3
   940  9819 a30f               	lda 15,s
   941  981b 850e               	sta d3+2
   942  981d 200594             	jsr frdline			; (keeps A1, D7)
   943  9820 b0b7               	bcs fi_ie
   944  9822 a520               	lda a0
   945  9824 8301               	sta 1,s
   946  9826 a522               	lda a0+2
   947  9828 8303               	sta 3,s
   948  982a 18a52065048520a5...	+ADD32 d1, a0
   949  9837 a520               	lda a0
   950  9839 8305               	sta 5,s
   951  983b a522               	lda a0+2
   952  983d 8307               	sta 7,s
   953  983f a508               	lda d2
   954  9841 8309               	sta 9,s
   955  9843 20c998             	jsr fi_posa0
   956  9846 20ea10             	jsr peeka0
   957  9849 f0ca               	beq @rl				; an empty line
   958                          @fld:
   959  984b 20c998             	jsr fi_posa0
   960  984e 20ab32             	jsr field			; -> A0, D1, A3 after it
   961  9851 a52c               	lda a3
   962  9853 8301               	sta 1,s
   963  9855 a52e               	lda a3+2
   964  9857 8303               	sta 3,s
   965  9859 a51c               	lda d7
   966  985b c90400             	cmp #K_STR
   967  985e f00f               	beq @val
   968  9860 a504               	lda d1
   969  9862 0506               	ora d1+2
   970  9864 d009               	bne @val
   971  9866 6400               	stz d0				; an empty field: 0
   972  9868 6402               	stz d0+2
   973  986a 208082             	jsr setint
   974  986d 8005               	bra @set
   975                          @val:
   976  986f 205632             	jsr io_val
   977  9872 d04f               	bne @tm
   978                          @set:
   979  9874 20953c             	jsr assign
   980  9877 20ea0f             	jsr peek
   981  987a c92c00             	cmp #','
   982  987d d009               	bne @done
   983  987f e634d002e636       	+INC32 a5
   984  9885 8267ff             	brl @var
   985                          @done:
   986  9888 a301               	lda 1,s				; anything left on the line? the file goes back to it
   987  988a 0303               	ora 3,s
   988  988c f02e               	beq @x
   989  988e 20c998             	jsr fi_posa0
   990  9891 20ea10             	jsr peeka0
   991  9894 f026               	beq @x
   992  9896 38                 	sec
   993  9897 a305               	lda 5,s
   994  9899 e301               	sbc 1,s
   995  989b 8500               	sta d0
   996  989d a307               	lda 7,s
   997  989f e303               	sbc 3,s
   998  98a1 8502               	sta d0+2
   999  98a3 18                 	clc
  1000  98a4 a500               	lda d0
  1001  98a6 6309               	adc 9,s
  1002  98a8 8500               	sta d0
  1003  98aa 9002               	bcc +
  1004  98ac e602               	inc d0+2
  1005  98ae a30d               +	lda 13,s
  1006  98b0 850c               	sta d3
  1007  98b2 640e               	stz d3+2
  1008  98b4 20d093             	jsr fback
  1009  98b7 f003               	beq @x
  1010  98b9 4cae90             	jmp ferr
  1011                          @x:
  1012  98bc 3b                 	tsc
  1013  98bd 18                 	clc
  1014  98be 691000             	adc #16
  1015  98c1 1b                 	tcs
  1016  98c2 60                 	rts
  1017                          @tm:
  1018  98c3 a903004ce91d       	+ERROR E_TM
  1019                          
  1020                          ; A0 = st_finput's position in the line (3,s after this call's return address)
  1021                          fi_posa0:
  1022  98c9 a303               	lda 3,s
  1023  98cb 8520               	sta a0
  1024  98cd a305               	lda 5,s
  1025  98cf 8522               	sta a0+2
  1026  98d1 60                 	rts
  1027                          
  1028                          ; LINE INPUT #n, var$: the next line, as it is
  1029                          st_flinput:
  1030  98d2 20c397             	jsr fi_infile
  1031  98d5 d40c               	pei (d3)
  1032  98d7 20fa3a             	jsr target
  1033  98da 68                 	pla
  1034  98db 850c               	sta d3
  1035  98dd 640e               	stz d3+2
  1036  98df a51c               	lda d7
  1037  98e1 c90400             	cmp #K_STR
  1038  98e4 d00e               	bne @tm
  1039  98e6 200594             	jsr frdline			; (keeps A1, D7)
  1040  98e9 9003               	bcc +
  1041  98eb 4cd997             	jmp fi_ie
  1042                          +
  1043  98ee 208632             	jsr io_vstr
  1044  98f1 4c953c             	jmp assign
  1045                          @tm:
  1046  98f4 a903004ce91d       	+ERROR E_TM
  1047                          
  1048                          ; ( [#]n ) -> D3 = the index of open file n, D2 = its mode
  1049                          fparen:
  1050  98fa a92800850020fb0f   	+EXPECT '('
  1051  9902 203c91             	jsr fileno
  1052  9905 a92900850020fb0f   	+EXPECT ')'
  1053  990d 60                 	rts
  1054                          
  1055                          fi_ferr:
  1056  990e 4cae90             	jmp ferr
  1057                          
  1058                          ; EOF(n): -1 if file n is at its end (nothing more to read), else 0
  1059                          fn_eof:
  1060  9911 20fa98             	jsr fparen
  1061  9914 a9d100             	lda #$d1			; GET_EOF
  1062  9917 206b92             	jsr fcall2
  1063  991a d0f2               	bne fi_ferr
  1064  991c a5048510a5068512   	+MOV32 d1, d4
  1065  9924 a9cf00             	lda #$cf			; GET_MARK
  1066  9927 206b92             	jsr fcall2
  1067  992a d0e2               	bne fi_ferr
  1068  992c a506c512d004a504...	+CMP32 d4, d1
  1069  9936 b075               	bcs @yes
  1070  9938 a9e807             	lda #D_FMODE			; one byte left after a line that ended with a CR: the
  1071  993b 20f190             	jsr fi_at			; end, if it's the LF of a CR LF
  1072  993e 298000             	and #$80
  1073  9941 f065               	beq @no
  1074  9943 a5048514a5068516   	+MOV32 d1, d5
  1075  994b e604d002e606       	+INC32 d1
  1076  9951 a506c512d004a504...	+CMP32 d4, d1
  1077  995b d04b               	bne @no
  1078  995d a90400             	lda #4				; READ it (into FBYTE)
  1079  9960 200291             	jsr fi_pref
  1080  9963 8f000f00           	sta+3 FT
  1081  9967 a9e00f             	lda #FBYTE & $ffff
  1082  996a 8f020f00           	sta+3 FT+2
  1083  996e a90000             	lda #FBYTE >> 16
  1084  9971 8f040f00           	sta+3 FT+4
  1085  9975 a90100             	lda #1
  1086  9978 8f050f00           	sta+3 FT+5
  1087  997c a9ca00             	lda #$ca
  1088  997f 206590             	jsr mli
  1089  9982 d08a               	bne fi_ferr
  1090  9984 afe00f00           	lda+3 FBYTE
  1091  9988 29ff00             	and #$00ff
  1092  998b c90a00             	cmp #10
  1093  998e d005               	bne @back
  1094  9990 20f993             	jsr fi_nocr
  1095  9993 8018               	bra @yes
  1096                          @back:
  1097  9995 a5148504a5168506   	+MOV32 d5, d1			; not a LF: back to it
  1098  999d a9ce00             	lda #$ce
  1099  99a0 206b92             	jsr fcall2
  1100  99a3 f003               	beq +
  1101  99a5 4cae90             	jmp ferr
  1102                          +
  1103                          @no:
  1104  99a8 a90000             	lda #0
  1105  99ab 8003               	bra @set
  1106                          @yes:
  1107  99ad a9ffff             	lda #$ffff
  1108                          @set:
  1109  99b0 8500               	sta d0
  1110  99b2 8502               	sta d0+2
  1111  99b4 8504               	sta d1
  1112  99b6 8506               	sta d1+2
  1113  99b8 4c8082             	jmp setint
  1114                          
  1115                          ; LOF(n): the length of file n in bytes
  1116                          fn_lof:
  1117  99bb 20fa98             	jsr fparen
  1118  99be a9d100             	lda #$d1			; GET_EOF
  1119  99c1 206b92             	jsr fcall2
  1120  99c4 f003               	beq +
  1121  99c6 4cae90             	jmp ferr
  1122  99c9 6400               +	stz d0
  1123  99cb 6402               	stz d0+2
  1124  99cd 4c8082             	jmp setint
  1125                          
  1126                          ; MLI call D4 with a path from A5 and a 1 parameter table: +1 the path (KILL, PREFIX)
  1127                          pathop:
  1128  99d0 3b                 	tsc				; 66 bytes: the path
  1129  99d1 38                 	sec
  1130  99d2 e94200             	sbc #66
  1131  99d5 1b                 	tcs
  1132  99d6 20d995             	jsr fi_sa1
  1133  99d9 d410               	pei (d4)
  1134  99db 200c92             	jsr getpath
  1135  99de 68                 	pla
  1136  99df 8510               	sta d4
  1137  99e1 20389a             	jsr fi_call1x
  1138                          	; fall into fi_drop
  1139                          
  1140                          ; a statement's end: drop the 66 bytes it took on the stack (reached with a branch)
  1141                          fi_drop:
  1142  99e4 3b                 	tsc
  1143  99e5 18                 	clc
  1144  99e6 694200             	adc #66
  1145  99e9 1b                 	tcs
  1146  99ea 60                 	rts
  1147                          
  1148                          ; KILL path$: delete a file (or an empty directory)
  1149                          st_kill:
  1150  99eb a9c100             	lda #$c1			; DESTROY
  1151  99ee 8510               	sta d4
  1152  99f0 80de               	bra pathop
  1153                          
  1154                          ; PREFIX [path$]: set the prefix (a full path, or partial: from the prefix). Alone: print it
  1155                          st_prefix:
  1156  99f2 205d92             	jsr stmtend
  1157  99f5 f007               	beq @show
  1158  99f7 a9c600             	lda #$c6			; SET_PREFIX
  1159  99fa 8510               	sta d4
  1160  99fc 80d2               	bra pathop
  1161                          @show:
  1162  99fe 3b                 	tsc				; 66 bytes: the prefix
  1163  99ff 38                 	sec
  1164  9a00 e94200             	sbc #66
  1165  9a03 1b                 	tcs
  1166  9a04 20d995             	jsr fi_sa1
  1167  9a07 a90000             	lda #0
  1168  9a0a e220               	+A8
  1169  9a0c 8724               	sta [a1]
  1170  9a0e c220               	+A16
  1171  9a10 a9c700             	lda #$c7			; GET_PREFIX
  1172  9a13 8510               	sta d4
  1173  9a15 20389a             	jsr fi_call1x
  1174  9a18 a724               	lda [a1]
  1175  9a1a 29ff00             	and #$00ff
  1176  9a1d 8504               	sta d1
  1177  9a1f 6406               	stz d1+2
  1178  9a21 a5248520a5268522   	+MOV32 a1, a0
  1179  9a29 e620d002e622       	+INC32 a0
  1180  9a2f 20c70e             	jsr putn
  1181  9a32 20300e             	jsr crlf
  1182  9a35 4ce499             	jmp fi_drop
  1183                          
  1184                          ; the 1 parameter table with A1, MLI call D4 (errors: ferr)
  1185                          fi_call1x:
  1186  9a38 a90100             	lda #1
  1187  9a3b 8f000f00           	sta+3 FT
  1188  9a3f a20100             	ldx #1
  1189  9a42 20a190             	jsr put24
  1190  9a45 a510               	lda d4
  1191  9a47 206590             	jsr mli
  1192  9a4a f003               	beq +
  1193  9a4c 4cae90             	jmp ferr
  1194  9a4f 60                 +	rts
  1195                          
  1196                          ; NAME old$ AS new$: rename a file or directory (in the same directory)
  1197                          st_name:
  1198  9a50 3b                 	tsc				; 132 bytes: the old path, the new one (+66)
  1199  9a51 38                 	sec
  1200  9a52 e98400             	sbc #132
  1201  9a55 1b                 	tcs
  1202  9a56 20d995             	jsr fi_sa1
  1203  9a59 200c92             	jsr getpath
  1204  9a5c a2fb91             	ldx #w_as
  1205  9a5f 20b191             	jsr isword
  1206  9a62 f003               	beq +
  1207  9a64 4ce295             	jmp fi_sn
  1208                          +
  1209  9a67 20d995             	jsr fi_sa1
  1210  9a6a a524               	lda a1
  1211  9a6c 18                 	clc
  1212  9a6d 694200             	adc #66
  1213  9a70 8524               	sta a1
  1214  9a72 200c92             	jsr getpath
  1215  9a75 a90200             	lda #2
  1216  9a78 8f000f00           	sta+3 FT
  1217  9a7c a20400             	ldx #4
  1218  9a7f 20a190             	jsr put24			; +4 the new path
  1219  9a82 20d995             	jsr fi_sa1
  1220  9a85 a20100             	ldx #1
  1221  9a88 20a190             	jsr put24			; +1 the old one
  1222  9a8b a9c200             	lda #$c2			; RENAME
  1223  9a8e 206590             	jsr mli
  1224  9a91 f003               	beq +
  1225  9a93 4cae90             	jmp ferr
  1226  9a96 3b                 +	tsc
  1227  9a97 18                 	clc
  1228  9a98 698400             	adc #132
  1229  9a9b 1b                 	tcs
  1230  9a9c 60                 	rts
  1231                          
  1232                          ; MKDIR path$: make a directory
  1233                          st_mkdir:
  1234  9a9d 3b                 	tsc				; 66 bytes: the path
  1235  9a9e 38                 	sec
  1236  9a9f e94200             	sbc #66
  1237  9aa2 1b                 	tcs
  1238  9aa3 20d995             	jsr fi_sa1
  1239  9aa6 200c92             	jsr getpath
  1240  9aa9 a90f00             	lda #$0f			; DIR
  1241  9aac 8504               	sta d1
  1242  9aae a90d00             	lda #$0d
  1243  9ab1 8508               	sta d2
  1244  9ab3 209892             	jsr create
  1245  9ab6 d003               	bne +
  1246  9ab8 4ce499             	jmp fi_drop
  1247  9abb 4cae90             +	jmp ferr
  1248                          
  1249                          ; RMDIR path$: delete an empty directory (Path not found if it isn't a directory)
  1250                          st_rmdir:
  1251  9abe 3b                 	tsc				; 66 bytes: the path
  1252  9abf 38                 	sec
  1253  9ac0 e94200             	sbc #66
  1254  9ac3 1b                 	tcs
  1255  9ac4 20d995             	jsr fi_sa1
  1256  9ac7 200c92             	jsr getpath
  1257  9aca a90a00             	lda #$0a
  1258  9acd 8f000f00           	sta+3 FT
  1259  9ad1 a20100             	ldx #1
  1260  9ad4 20a190             	jsr put24
  1261  9ad7 a9c400             	lda #$c4			; GET_FILE_INFO
  1262  9ada 206590             	jsr mli
  1263  9add f003               	beq +
  1264  9adf 4cae90             	jmp ferr
  1265  9ae2 af080f00           +	lda+3 FT+8			; the storage type
  1266  9ae6 29ff00             	and #$00ff
  1267  9ae9 c90d00             	cmp #$0d
  1268  9aec d00b               	bne @pn
  1269  9aee a9c100             	lda #$c1			; DESTROY
  1270  9af1 8510               	sta d4
  1271  9af3 20389a             	jsr fi_call1x
  1272  9af6 4ce499             	jmp fi_drop
  1273                          @pn:
  1274  9af9 a92c004ce91d       	+ERROR E_PN
  1275                          
  1276                          ; CATALOG [path$]: as the filer's C command (the prefix's directory if no path)
  1277                          st_catalog:
  1278  9aff 3b                 	tsc				; 66 bytes: the path
  1279  9b00 38                 	sec
  1280  9b01 e94200             	sbc #66
  1281  9b04 1b                 	tcs
  1282  9b05 6424               	stz a1
  1283  9b07 6426               	stz a1+2
  1284  9b09 205d92             	jsr stmtend
  1285  9b0c f006               	beq @p
  1286  9b0e 20d995             	jsr fi_sa1
  1287  9b11 200c92             	jsr getpath
  1288                          @p:
  1289  9b14 20430e             	jsr col0
  1290  9b17 a524               	lda a1
  1291  9b19 a626               	ldx a1+2
  1292  9b1b 22201000           	jsl MLI_CATALOG
  1293  9b1f 29ff00             	and #$00ff
  1294  9b22 8500               	sta d0
  1295  9b24 6402               	stz d0+2
  1296  9b26 d003               	bne +
  1297  9b28 4ce499             	jmp fi_drop
  1298  9b2b 4cae90             +	jmp ferr
  1299                          
  1300                          ; FILER: the ROM filer's command line; back here when it quits
  1301                          st_filer:
  1302  9b2e 20430e             	jsr col0
  1303  9b31 22181000           	jsl MLI_FILER
  1304  9b35 60                 	rts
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
  1315  9b36 3b                 	tsc				; 132 bytes: SAVETEMP's path, then the path
  1316  9b37 38                 	sec
  1317  9b38 e98400             	sbc #132
  1318  9b3b 1b                 	tcs
  1319  9b3c 20d995             	jsr fi_sa1
  1320  9b3f 20f69c             	jsr sv_a1p
  1321  9b42 200c92             	jsr getpath
  1322  9b45 20d995             	jsr fi_sa1			; a final / is allowed
  1323  9b48 20f69c             	jsr sv_a1p
  1324  9b4b a724               	lda [a1]
  1325  9b4d 29ff00             	and #$00ff
  1326  9b50 c90200             	cmp #2
  1327  9b53 9014               	bcc +
  1328  9b55 a8                 	tay
  1329  9b56 b724               	lda [a1],y
  1330  9b58 29ff00             	and #$00ff
  1331  9b5b c92f00             	cmp #'/'
  1332  9b5e d009               	bne +
  1333  9b60 e220               	+A8
  1334  9b62 a724               	lda [a1]
  1335  9b64 3a                 	dec
  1336  9b65 8724               	sta [a1]
  1337  9b67 c220               	+A16
  1338  9b69 205c6d             +	jsr pklen			; D3 = the lines' length, D4 the pack's
  1339  9b6c 2028a3             	jsr lsroom
  1340  9b6f a01c00b7388524c8...	+LDD32 D_STRTOP,a1		; the pack goes in the free memory
  1341  9b7c 209d6d             	jsr packto
  1342  9b7f a9fc00851ca90000...	+LDI32 $fc,d7			; BAS
  1343                          	; fall into savecommon
  1344                          
  1345                          ; (SAVE, SAVETEXT, in their 132 byte frame: SAVETEMP's path, then the path) write the D4
  1346                          ; bytes at D_STRTOP as the file, type D7: through SAVETEMP in the same directory, which
  1347                          ; is then renamed to the name (a file there before is replaced; a directory: File
  1348                          ; already exists)
  1349                          savecommon:
  1350  9b89 a90a00             	lda #$0a			; GET_FILE_INFO: not a directory
  1351  9b8c 8f000f00           	sta+3 FT
  1352  9b90 20d995             	jsr fi_sa1
  1353  9b93 20f69c             	jsr sv_a1p
  1354  9b96 a20100             	ldx #1
  1355  9b99 20a190             	jsr put24
  1356  9b9c a9c400             	lda #$c4
  1357  9b9f 206590             	jsr mli
  1358  9ba2 f008               	beq @gi
  1359  9ba4 c94600             	cmp #$46			; (not there is fine)
  1360  9ba7 f01e               	beq @tp
  1361  9ba9 4cae90             	jmp ferr
  1362                          @gi:
  1363  9bac af080f00           	lda+3 FT+8
  1364  9bb0 29ff00             	and #$00ff
  1365  9bb3 c90d00             	cmp #$0d
  1366  9bb6 f005               	beq @fe
  1367  9bb8 c90f00             	cmp #$0f
  1368  9bbb d00a               	bne @tp
  1369                          @fe:
  1370  9bbd a94700             	lda #$47			; a directory: File already exists
  1371  9bc0 8500               	sta d0
  1372  9bc2 6402               	stz d0+2
  1373  9bc4 4cae90             	jmp ferr
  1374                          @tp:
  1375  9bc7 20d995             	jsr fi_sa1			; SAVETEMP's path: the path's directory (up to its
  1376  9bca a524               	lda a1				; last /), then the name
  1377  9bcc 18                 	clc
  1378  9bcd 694200             	adc #66
  1379  9bd0 8520               	sta a0
  1380  9bd2 6422               	stz a0+2
  1381  9bd4 a720               	lda [a0]
  1382  9bd6 29ff00             	and #$00ff
  1383  9bd9 a8                 	tay
  1384                          @ld:
  1385  9bda c00000             	cpy #0
  1386  9bdd f00d               	beq @ld2
  1387  9bdf b720               	lda [a0],y
  1388  9be1 29ff00             	and #$00ff
  1389  9be4 c92f00             	cmp #'/'
  1390  9be7 f003               	beq @ld2
  1391  9be9 88                 	dey
  1392  9bea 80ee               	bra @ld
  1393                          @ld2:
  1394  9bec 8404               	sty d1
  1395  9bee 98                 	tya
  1396  9bef 18                 	clc
  1397  9bf0 690800             	adc #8
  1398  9bf3 c94100             	cmp #65
  1399  9bf6 900a               	bcc +
  1400  9bf8 a94000             	lda #$40			; too long: Bad file name
  1401  9bfb 8500               	sta d0
  1402  9bfd 6402               	stz d0+2
  1403  9bff 4cae90             	jmp ferr
  1404  9c02 8508               +	sta d2
  1405  9c04 a00000             	ldy #0
  1406                          @c0:
  1407  9c07 c404               	cpy d1
  1408  9c09 f00b               	beq @c1
  1409  9c0b c8                 	iny
  1410  9c0c e220               	+A8
  1411  9c0e b720               	lda [a0],y
  1412  9c10 9724               	sta [a1],y
  1413  9c12 c220               	+A16
  1414  9c14 80f1               	bra @c0
  1415                          @c1:
  1416  9c16 a20000             	ldx #0
  1417                          @c2:
  1418  9c19 e00800             	cpx #8
  1419  9c1c f00d               	beq @c3
  1420  9c1e c8                 	iny
  1421  9c1f e220               	+A8
  1422  9c21 bdff9c             	lda savetemp,x
  1423  9c24 9724               	sta [a1],y
  1424  9c26 c220               	+A16
  1425  9c28 e8                 	inx
  1426  9c29 80ee               	bra @c2
  1427                          @c3:
  1428  9c2b e220               	+A8
  1429  9c2d a508               	lda d2
  1430  9c2f 8724               	sta [a1]
  1431  9c31 c220               	+A16
  1432  9c33 a90100             	lda #1				; DESTROY one left behind (not there is fine)
  1433  9c36 8f000f00           	sta+3 FT
  1434  9c3a a20100             	ldx #1
  1435  9c3d 20a190             	jsr put24
  1436  9c40 a9c100             	lda #$c1
  1437  9c43 206590             	jsr mli
  1438  9c46 f008               	beq +
  1439  9c48 c94600             	cmp #$46
  1440  9c4b f003               	beq +
  1441  9c4d 4cae90             	jmp ferr
  1442  9c50 20d995             +	jsr fi_sa1
  1443  9c53 a51c               	lda d7				; the file type
  1444  9c55 8504               	sta d1
  1445  9c57 6406               	stz d1+2
  1446  9c59 a901008508a90000...	+LDI32 1,d2
  1447  9c63 209892             	jsr create
  1448  9c66 f003               	beq +
  1449  9c68 4cae90             	jmp ferr
  1450  9c6b 20d995             +	jsr fi_sa1
  1451  9c6e 2062a3             	jsr lsopen
  1452  9c71 d060               	bne @fail
  1453  9c73 a01c00b7388528c8...	+LDD32 D_STRTOP,a2
  1454  9c80 a9cb01             	lda #$1cb			; WRITE (and CLOSE), errors back here
  1455  9c83 2096a3             	jsr lsxfer
  1456  9c86 d04b               	bne @fail
  1457  9c88 a90100             	lda #1				; DESTROY the old file (not there is fine)
  1458  9c8b 8f000f00           	sta+3 FT
  1459  9c8f 20d995             	jsr fi_sa1
  1460  9c92 20f69c             	jsr sv_a1p
  1461  9c95 a20100             	ldx #1
  1462  9c98 20a190             	jsr put24
  1463  9c9b a9c100             	lda #$c1
  1464  9c9e 206590             	jsr mli
  1465  9ca1 f005               	beq +
  1466  9ca3 c94600             	cmp #$46
  1467  9ca6 d02b               	bne @fail
  1468  9ca8 a90200             +	lda #2				; RENAME SAVETEMP to the name (if that fails, the
  1469  9cab 8f000f00           	sta+3 FT			; program is in SAVETEMP)
  1470  9caf 20d995             	jsr fi_sa1
  1471  9cb2 a20100             	ldx #1
  1472  9cb5 20a190             	jsr put24
  1473  9cb8 20f69c             	jsr sv_a1p
  1474  9cbb a20400             	ldx #4
  1475  9cbe 20a190             	jsr put24
  1476  9cc1 a9c200             	lda #$c2
  1477  9cc4 206590             	jsr mli
  1478  9cc7 f003               	beq +
  1479  9cc9 4cae90             	jmp ferr
  1480  9ccc 3b                 +	tsc
  1481  9ccd 18                 	clc
  1482  9cce 698400             	adc #132
  1483  9cd1 1b                 	tcs
  1484  9cd2 60                 	rts
  1485                          @fail:
  1486  9cd3 20d995             	jsr fi_sa1			; DESTROY SAVETEMP, then the error
  1487  9cd6 d402d400           	+PUSH32 d0
  1488  9cda a90100             	lda #1
  1489  9cdd 8f000f00           	sta+3 FT
  1490  9ce1 a20100             	ldx #1
  1491  9ce4 20a190             	jsr put24
  1492  9ce7 a9c100             	lda #$c1
  1493  9cea 206590             	jsr mli
  1494  9ced 688500688502       	+POP32 d0
  1495  9cf3 4cae90             	jmp ferr
  1496                          
  1497                          ; A1 += 66: from SAVETEMP's path to the path (st_save's stack frame)
  1498                          sv_a1p:
  1499  9cf6 a524               	lda a1
  1500  9cf8 18                 	clc
  1501  9cf9 694200             	adc #66
  1502  9cfc 8524               	sta a1
  1503  9cfe 60                 	rts
  1504                          savetemp:
  1505  9cff 5341564554454d50   	!tx "SAVETEMP"
  1506                          
  1507                          ; SAVETEXT path$: the program as a text file (TXT): as LIST shows it, each line ending
  1508                          ; with a return. Saved as SAVE does (through SAVETEMP)
  1509                          st_savetext:
  1510  9d07 3b                 	tsc				; (the same frame as SAVE's)
  1511  9d08 38                 	sec
  1512  9d09 e98400             	sbc #132
  1513  9d0c 1b                 	tcs
  1514  9d0d 20d995             	jsr fi_sa1
  1515  9d10 20f69c             	jsr sv_a1p
  1516  9d13 200c92             	jsr getpath
  1517  9d16 20d995             	jsr fi_sa1			; a final / is allowed
  1518  9d19 20f69c             	jsr sv_a1p
  1519  9d1c a724               	lda [a1]
  1520  9d1e 29ff00             	and #$00ff
  1521  9d21 c90200             	cmp #2
  1522  9d24 9014               	bcc +
  1523  9d26 a8                 	tay
  1524  9d27 b724               	lda [a1],y
  1525  9d29 29ff00             	and #$00ff
  1526  9d2c c92f00             	cmp #'/'
  1527  9d2f d009               	bne +
  1528  9d31 e220               	+A8
  1529  9d33 a724               	lda [a1]
  1530  9d35 3a                 	dec
  1531  9d36 8724               	sta [a1]
  1532  9d38 c220               	+A16
  1533  9d3a 201769             +	jsr mltlen			; D4 = the listing's length, with its zero
  1534  9d3d 2028a3             	jsr lsroom
  1535  9d40 a01c00b7388524c8...	+LDD32 D_STRTOP,a1		; the listing goes in the free memory
  1536  9d4d 203b69             	jsr mlistto
  1537  9d50 a510d002c612c610   	+DEC32 d4			; (not the zero)
  1538  9d58 a01c00b7388520c8...	+LDD32 D_STRTOP,a0		; line feeds become returns
  1539  9d65 a5108540a5128542   	+MOV32 d4,t0
  1540  9d6d a5400542           -	+TST32 t0
  1541  9d71 f022               	beq +
  1542  9d73 a720               	lda [a0]
  1543  9d75 29ff00             	and #$00ff
  1544  9d78 c90a00             	cmp #10
  1545  9d7b d008               	bne ++
  1546  9d7d e220               	+A8
  1547  9d7f a90d               	lda #13
  1548  9d81 8720               	sta [a0]
  1549  9d83 c220               	+A16
  1550  9d85 e620d002e622       ++	+INC32 a0
  1551  9d8b a540d002c642c640   	+DEC32 t0
  1552  9d93 80d8               	bra -
  1553  9d95 a90400851ca90000...+	+LDI32 $04,d7			; TXT
  1554  9d9f 4c899b             	jmp savecommon
  1555                          
  1556                          ; LOADTEXT path$: replace the program with a text file (TXT; SAVETEXT's, or any): it's
  1557                          ; taken in a line at a time as INGEST does (numbered lines go in, blank lines are skipped;
  1558                          ; lines end with a return, a line feed or both). The variables are cleared and the files
  1559                          ; closed; a running program stops. Lines can be up to LTMAX characters (else Line too
  1560                          ; long). A file that isn't TXT: Bad file mode
  1561                          st_loadtext:
  1562  9da2 3b                 	tsc				; 68 bytes: the path, then (67,s) the last line ended
  1563  9da3 38                 	sec				; with a return
  1564  9da4 e94400             	sbc #68
  1565  9da7 1b                 	tcs
  1566  9da8 20d995             	jsr fi_sa1
  1567  9dab 200c92             	jsr getpath
  1568  9dae a90a00             	lda #$0a			; GET_FILE_INFO: is it a text file?
  1569  9db1 8f000f00           	sta+3 FT
  1570  9db5 a20100             	ldx #1
  1571  9db8 20a190             	jsr put24
  1572  9dbb a9c400             	lda #$c4
  1573  9dbe 206590             	jsr mli
  1574  9dc1 f003               	beq +
  1575  9dc3 4cae90             	jmp ferr
  1576  9dc6 af050f00           +	lda+3 FT+5
  1577  9dca 29ff00             	and #$00ff
  1578  9dcd c90400             	cmp #$04
  1579  9dd0 d00c               	bne @bm
  1580  9dd2 af080f00           	lda+3 FT+8
  1581  9dd6 29ff00             	and #$00ff
  1582  9dd9 c90d00             	cmp #$0d
  1583  9ddc 9006               	bcc +
  1584                          @bm:
  1585  9dde a922004ce91d       	+ERROR E_BM
  1586  9de4 20d995             +	jsr fi_sa1
  1587  9de7 2062a3             	jsr lsopen
  1588  9dea f003               	beq +
  1589  9dec 4cae90             	jmp ferr
  1590  9def a514               +	lda d5
  1591  9df1 a0f907e2209738c2...	+STDB D_LSREF			; (an error now closes it: lsabort)
  1592  9dfa a90300             	lda #3				; NEWLINE: a READ stops at $08-$0F (CR, LF ... tab)
  1593  9dfd 8f000f00           	sta+3 FT
  1594  9e01 e220               	+A8
  1595  9e03 a514               	lda d5
  1596  9e05 8f010f00           	sta+3 FT+1
  1597  9e09 a9f8               	lda #$f8
  1598  9e0b 8f020f00           	sta+3 FT+2
  1599  9e0f a908               	lda #$08
  1600  9e11 8f030f00           	sta+3 FT+3
  1601  9e15 c220               	+A16
  1602  9e17 a9c900             	lda #$c9
  1603  9e1a 206590             	jsr mli
  1604  9e1d f003               	beq +
  1605  9e1f 4cae90             	jmp ferr
  1606  9e22 20ec0c             +	jsr do_new			; the old program goes
  1607  9e25 a0d807a900009738...	+CLRD32 D_INGN
  1608  9e31 a0dc07a900009738...	+CLRD32 D_INGL
  1609  9e3d a90000             	lda #0
  1610  9e40 8343               	sta 67,s
  1611                          @line:
  1612  9e42 640c               	stz d3				; a line into MLI_LTBUF: its length
  1613                          @rd:
  1614  9e44 a9ff07             	lda #LTMAX
  1615  9e47 38                 	sec
  1616  9e48 e50c               	sbc d3
  1617  9e4a d006               	bne +
  1618  9e4c a914004ce91d       	+ERROR E_LL			; full, and no end yet
  1619  9e52 8508               +	sta d2
  1620  9e54 a90400             	lda #4				; READ (ingline changes D5: the ref is in D_LSREF)
  1621  9e57 8f000f00           	sta+3 FT
  1622  9e5b a0f907b73829ff00   	+LDDB D_LSREF
  1623  9e63 e220               	+A8
  1624  9e65 8f010f00           	sta+3 FT+1
  1625  9e69 a917               	lda #MLI_LTBUF >> 16
  1626  9e6b 8f040f00           	sta+3 FT+4
  1627  9e6f c220               	+A16
  1628  9e71 a900a8             	lda #MLI_LTBUF & $ffff
  1629  9e74 18                 	clc
  1630  9e75 650c               	adc d3
  1631  9e77 8f020f00           	sta+3 FT+2
  1632  9e7b a508               	lda d2
  1633  9e7d 8f050f00           	sta+3 FT+5
  1634  9e81 a9ca00             	lda #$ca
  1635  9e84 206590             	jsr mli
  1636  9e87 f00e               	beq @got
  1637  9e89 c94c00             	cmp #$4c
  1638  9e8c f003               	beq +
  1639  9e8e 4cae90             	jmp ferr
  1640  9e91 a50c               +	lda d3
  1641  9e93 f05f               	beq @eof			; the end, after a whole line
  1642  9e95 8036               	bra @end			; the last line, without an end
  1643                          @got:
  1644  9e97 af070f00           	lda+3 FT+7
  1645  9e9b 18                 	clc
  1646  9e9c 650c               	adc d3
  1647  9e9e 850c               	sta d3
  1648  9ea0 aa                 	tax
  1649  9ea1 ca                 	dex
  1650  9ea2 bf00a817           	lda+3 MLI_LTBUF,x		; what it stopped at
  1651  9ea6 29ff00             	and #$00ff
  1652  9ea9 c90d00             	cmp #13
  1653  9eac f016               	beq @cr
  1654  9eae c90a00             	cmp #10
  1655  9eb1 d091               	bne @rd				; a tab or the like (or the end of the file): read on
  1656  9eb3 c60c               	dec d3				; a line feed: right after a return it ends nothing
  1657  9eb5 a343               	lda 67,s
  1658  9eb7 f014               	beq @end
  1659  9eb9 a90000             	lda #0
  1660  9ebc 8343               	sta 67,s
  1661  9ebe a50c               	lda d3
  1662  9ec0 f080               	beq @line
  1663  9ec2 8009               	bra @end
  1664                          @cr:
  1665  9ec4 c60c               	dec d3
  1666  9ec6 a90100             	lda #1
  1667  9ec9 8343               	sta 67,s
  1668  9ecb 8005               	bra @end1
  1669                          @end:
  1670  9ecd a90000             	lda #0
  1671  9ed0 8343               	sta 67,s
  1672                          @end1:
  1673  9ed2 a60c               	ldx d3
  1674  9ed4 e220               	+A8
  1675  9ed6 a900               	lda #0
  1676  9ed8 9f00a817           	sta+3 MLI_LTBUF,x
  1677  9edc c220               	+A16
  1678  9ede a0dc07             	ldy #D_INGL
  1679  9ee1 20256c             	jsr pk_incd
  1680  9ee4 a900a88528a91700...	+LDI32 MLI_LTBUF,a2
  1681  9eee 20af6a             	jsr ingline
  1682  9ef1 824eff             	brl @line
  1683                          @eof:
  1684  9ef4 a0f907b73829ff00   	+LDDB D_LSREF
  1685  9efc 8514               	sta d5
  1686  9efe 6416               	stz d5+2
  1687  9f00 a90000             	lda #0
  1688  9f03 a0f907e2209738c2...	+STDB D_LSREF
  1689  9f0c 203aa4             	jsr lsclose
  1690  9f0f f003               	beq +
  1691  9f11 4cae90             	jmp ferr
  1692  9f14 20346c             +	jsr pk_clr
  1693  9f17 3b                 	tsc
  1694  9f18 18                 	clc
  1695  9f19 694400             	adc #68
  1696  9f1c 1b                 	tcs
  1697  9f1d 4c9104             	jmp ready
  1698                          
  1699                          ; EDIT: the program in the screen editor (docs/editor.md), as LIST shows it; when the
  1700                          ; editor ends, the text becomes the program, a line at a time as INGEST takes it (a line
  1701                          ; that has an error: the error is shown, and the next line goes on). The variables are
  1702                          ; cleared and the files closed; a running program stops. The text is in the free memory
  1703                          ; while it's edited (the editor can use all of it), and at the top of memory while it's
  1704                          ; taken in (MEMTOP is lowered below it, so the new program can't reach it)
  1705                          st_edit:
  1706  9f20 af281000           	lda+3 EDVEC			; is there an editor? (JML to "IMLEDITR" at +8)
  1707  9f24 29ff00             	and #$00ff
  1708  9f27 c95c00             	cmp #$5c
  1709  9f2a d068               	bne @du
  1710  9f2c af291000           	lda+3 EDVEC+1
  1711  9f30 8520               	sta a0
  1712  9f32 af2b1000           	lda+3 EDVEC+3
  1713  9f36 29ff00             	and #$00ff
  1714  9f39 8522               	sta a0+2
  1715  9f3b a00800             	ldy #8
  1716  9f3e a20000             	ldx #0
  1717  9f41 e220               	+A8
  1718  9f43 b720               -	lda [a0],y
  1719  9f45 ddf9a0             	cmp edsig,x
  1720  9f48 d048               	bne @du8
  1721  9f4a c8                 	iny
  1722  9f4b e8                 	inx
  1723  9f4c e00800             	cpx #8
  1724  9f4f 90f2               	bcc -
  1725  9f51 c220               	+A16
  1726  9f53 200c0d             	jsr clear_all
  1727  9f56 201769             	jsr mltlen			; D4 = the listing's length, with its zero
  1728  9f59 a01c00b7388524c8...	+LDD32 D_STRTOP,a1		; the free memory: the editor's buffer
  1729  9f66 a00c00b7388514c8...	+LDD32 D_MEMTOP,d5
  1730  9f73 38a514e5248514a5...	+SUB32 a1,d5			; its size
  1731  9f80 a516c512d004a514...	+CMP32 d4,d5
  1732  9f8a b00e               	bcs +
  1733  9f8c a901004ce91d       	+ERROR E_OM
  1734                          @du8:
  1735  9f92 c220               	+A16
  1736                          @du:
  1737  9f94 a92a004ce91d       	+ERROR E_DU
  1738  9f9a d426d424           +	+PUSH32 a1
  1739  9f9e 203b69             	jsr mlistto
  1740  9fa1 688520688522       	+POP32 a0
  1741  9fa7 d422d420           	+PUSH32 a0
  1742  9fab a720               -	lda [a0]			; line feeds become returns
  1743  9fad 29ff00             	and #$00ff
  1744  9fb0 f015               	beq +
  1745  9fb2 c90a00             	cmp #10
  1746  9fb5 d008               	bne ++
  1747  9fb7 e220               	+A8
  1748  9fb9 a90d               	lda #13
  1749  9fbb 8720               	sta [a0]
  1750  9fbd c220               	+A16
  1751  9fbf e620d002e622       ++	+INC32 a0
  1752  9fc5 80e4               	bra -
  1753  9fc7 68852868852a       +	+POP32 a2			; the table (at FT): the buffer, its size, the length
  1754  9fcd a528               	lda a2
  1755  9fcf 8f000f00           	sta+3 FT
  1756  9fd3 e220               	+A8
  1757  9fd5 a52a               	lda a2+2
  1758  9fd7 8f020f00           	sta+3 FT+2
  1759  9fdb c220               	+A16
  1760  9fdd a514               	lda d5
  1761  9fdf 8f030f00           	sta+3 FT+3
  1762  9fe3 e220               	+A8
  1763  9fe5 a516               	lda d5+2
  1764  9fe7 8f050f00           	sta+3 FT+5
  1765  9feb c220               	+A16
  1766  9fed d42ad428           	+PUSH32 a2
  1767  9ff1 22281000           	jsl EDVEC
  1768  9ff5 000f00             	!24 FT
  1769  9ff8 af060f00           	lda+3 FT+6			; the length
  1770  9ffc 8510               	sta d4
  1771  9ffe af080f00           	lda+3 FT+8
  1772  a002 29ff00             	and #$00ff
  1773  a005 8512               	sta d4+2
  1774  a007 68852868852a       	+POP32 a2			; the text
  1775  a00d 20ec0c             	jsr do_new
  1776  a010 a00c00b738852cc8...	+LDD32 D_MEMTOP,a3		; the text (and its zero) to the top of memory
  1777  a01d 38a52ce510852ca5...	+SUB32 d4,a3
  1778  a02a a52cd002c62ec62c   	+DEC32 a3
  1779  a032 a52c               	lda a3
  1780  a034 29feff             	and #$fffe
  1781  a037 852c               	sta a3
  1782  a039 a52c8524a52e8526   	+MOV32 a3,a1
  1783  a041 a5108504a5128506   	+MOV32 d4,d1
  1784  a049 e604d002e606       	+INC32 d1
  1785  a04f a526c52ad004a524...	+CMP32 a2,a1
  1786  a059 f002               	beq @dn
  1787  a05b b024               	bcs @up
  1788                          @dn:
  1789  a05d e220               	+A8
  1790  a05f a728               	lda [a2]
  1791  a061 8724               	sta [a1]
  1792  a063 c220               	+A16
  1793  a065 e628d002e62a       	+INC32 a2
  1794  a06b e624d002e626       	+INC32 a1
  1795  a071 a504d002c606c604   	+DEC32 d1
  1796  a079 a5040506           	+TST32 d1
  1797  a07d d0de               	bne @dn
  1798  a07f 8040               	bra @moved
  1799                          @up:
  1800  a081 18a52865048528a5...	+ADD32 d1,a2
  1801  a08e 18a52465048524a5...	+ADD32 d1,a1
  1802  a09b a528d002c62ac628   -	+DEC32 a2
  1803  a0a3 a524d002c626c624   	+DEC32 a1
  1804  a0ab e220               	+A8
  1805  a0ad a728               	lda [a2]
  1806  a0af 8724               	sta [a1]
  1807  a0b1 c220               	+A16
  1808  a0b3 a504d002c606c604   	+DEC32 d1
  1809  a0bb a5040506           	+TST32 d1
  1810  a0bf d0da               	bne -
  1811                          @moved:
  1812  a0c1 a0fa07a52c9738c8...	+STD32 a3,D_EDP
  1813  a0ce a00c00a52c9738c8...	+STD32 a3,D_MEMTOP		; (the variables and temporaries stay under it)
  1814  a0db 200c0d             	jsr clear_all
  1815  a0de a0d807a900009738...	+CLRD32 D_INGN
  1816  a0ea a0dc07a900009738...	+CLRD32 D_INGL
  1817  a0f6 4c01a1             	jmp edline
  1818                          edsig:
  1819  a0f9 494d4c4544495452   	!tx "IMLEDITR"
  1820                          
  1821                          ; take in the edited text's lines from D_EDP (an error comes back here, at ederr)
  1822                          edline:
  1823  a101 a0fa07b7388528c8...	+LDD32 D_EDP,a2
  1824  a10e a728               	lda [a2]
  1825  a110 29ff00             	and #$00ff
  1826  a113 f00e               	beq @done
  1827  a115 a0dc07             	ldy #D_INGL
  1828  a118 20256c             	jsr pk_incd
  1829  a11b 20af6a             	jsr ingline			; -> A2 at the line's end
  1830  a11e 2060a1             	jsr edeol
  1831  a121 80de               	bra edline
  1832                          @done:
  1833  a123 a0fa07a900009738...	+CLRD32 D_EDP			; memory as it was
  1834  a12f 2038a1             	jsr edmemtop
  1835  a132 20346c             	jsr pk_clr
  1836  a135 4c9104             	jmp ready
  1837                          
  1838                          ; D_MEMTOP from HIMEM again (HIMEM+1, even)
  1839                          edmemtop:
  1840  a138 a00800b7388500c8...	+LDD32 D_HIMEM,d0
  1841  a145 e600d002e602       	+INC32 d0
  1842  a14b a500               	lda d0
  1843  a14d 29feff             	and #$fffe
  1844  a150 8500               	sta d0
  1845  a152 a00c00a5009738c8...	+STD32 d0,D_MEMTOP
  1846  a15f 60                 	rts
  1847                          
  1848                          ; past the line's end at A2 (a return, a line feed, or both) -> D_EDP
  1849                          edeol:
  1850  a160 a728               	lda [a2]
  1851  a162 29ff00             	and #$00ff
  1852  a165 f01b               	beq @s
  1853  a167 e628d002e62a       	+INC32 a2
  1854  a16d c90d00             	cmp #13
  1855  a170 d010               	bne @s
  1856  a172 a728               	lda [a2]
  1857  a174 29ff00             	and #$00ff
  1858  a177 c90a00             	cmp #10
  1859  a17a d006               	bne @s
  1860  a17c e628d002e62a       	+INC32 a2
  1861                          @s:
  1862  a182 a0fa07a5289738c8...	+STD32 a2,D_EDP
  1863  a18f 60                 	rts
  1864                          
  1865                          ; an error (A) in the line of the edited text at D_EDP: shown with the line's number in
  1866                          ; the text, and on to the next line
  1867                          ederr:
  1868  a190 851c               	sta d7
  1869  a192 207d05             	jsr toplevel
  1870  a195 20430e             	jsr col0
  1871  a198 a93f00             	lda #'?'
  1872  a19b 20851a             	jsr tk_putc
  1873  a19e a51c               	lda d7
  1874  a1a0 a2841f             	ldx #errmsgs
  1875  a1a3 20c113             	jsr tk_putn
  1876  a1a6 204d0e             	jsr pstr
  1877  a1a9 206572726f722069...	!tx " error in line ",0
  1878  a1b9 64006402           	+CLR32 d0
  1879  a1bd a0dc07b7388504c8...	+LDD32 D_INGL,d1
  1880  a1ca 20260f             	jsr pint
  1881  a1cd 204d0e             	jsr pstr
  1882  a1d0 206f662074686520...	!tx " of the text",0
  1883  a1dd 20300e             	jsr crlf
  1884  a1e0 a0fa07b7388528c8...	+LDD32 D_EDP,a2			; the rest of the line
  1885  a1ed a728               -	lda [a2]
  1886  a1ef 29ff00             	and #$00ff
  1887  a1f2 f012               	beq +
  1888  a1f4 c90d00             	cmp #13
  1889  a1f7 f00d               	beq +
  1890  a1f9 c90a00             	cmp #10
  1891  a1fc f008               	beq +
  1892  a1fe e628d002e62a       	+INC32 a2
  1893  a204 80e7               	bra -
  1894  a206 2060a1             +	jsr edeol
  1895  a209 4c01a1             	jmp edline
  1896                          
  1897                          ; an error stopped LOADTEXT while it had its file open: close it
  1898                          lsabort:
  1899  a20c a0f907b73829ff00   	+LDDB D_LSREF
  1900  a214 f013               	beq +
  1901  a216 8514               	sta d5
  1902  a218 6416               	stz d5+2
  1903  a21a a90000             	lda #0
  1904  a21d a0f907e2209738c2...	+STDB D_LSREF
  1905  a226 203aa4             	jsr lsclose
  1906  a229 60                 +	rts
  1907                          
  1908                          ; LOAD path$: replace the program with a BAS file SAVE made (as UNPACK: the variables are
  1909                          ; cleared and the files closed; a running program stops). A file of another type is a Bad
  1910                          ; file mode
  1911                          st_load:
  1912  a22a 3b                 	tsc				; 66 bytes: the path
  1913  a22b 38                 	sec
  1914  a22c e94200             	sbc #66
  1915  a22f 1b                 	tcs
  1916  a230 20d995             	jsr fi_sa1
  1917  a233 200c92             	jsr getpath
  1918  a236 a90a00             	lda #$0a			; GET_FILE_INFO: is it a BAS file?
  1919  a239 8f000f00           	sta+3 FT
  1920  a23d a20100             	ldx #1
  1921  a240 20a190             	jsr put24
  1922  a243 a9c400             	lda #$c4
  1923  a246 206590             	jsr mli
  1924  a249 f003               	beq +
  1925  a24b 4cae90             	jmp ferr
  1926  a24e af050f00           +	lda+3 FT+5
  1927  a252 29ff00             	and #$00ff
  1928  a255 c9fc00             	cmp #$fc
  1929  a258 f006               	beq +
  1930  a25a a922004ce91d       	+ERROR E_BM
  1931  a260 20d995             +	jsr fi_sa1
  1932  a263 2062a3             	jsr lsopen
  1933  a266 f003               	beq +
  1934  a268 4cae90             	jmp ferr
  1935  a26b a90200             +	lda #2				; GET_EOF: its length -> D4
  1936  a26e 8f000f00           	sta+3 FT
  1937  a272 a514               	lda d5
  1938  a274 e220               	+A8
  1939  a276 8f010f00           	sta+3 FT+1
  1940  a27a c220               	+A16
  1941  a27c a9d100             	lda #$d1
  1942  a27f 206590             	jsr mli
  1943  a282 f003               	beq +
  1944  a284 828800             	brl @ce
  1945  a287 af020f00           +	lda+3 FT+2
  1946  a28b 8510               	sta d4
  1947  a28d af040f00           	lda+3 FT+4
  1948  a291 29ff00             	and #$00ff
  1949  a294 8512               	sta d4+2
  1950  a296 a02000b7388540c8...	+LDD32 D_TMPPTR,t0		; room for it in the free memory?
  1951  a2a3 a01c00b7388544c8...	+LDD32 D_STRTOP,t1
  1952  a2b0 38a540e5448540a5...	+SUB32 t1,t0
  1953  a2bd a542c512d004a540...	+CMP32 d4,t0
  1954  a2c7 9056               	bcc @om
  1955  a2c9 a01c00b7388528c8...	+LDD32 D_STRTOP,a2
  1956  a2d6 a9ca00             	lda #$ca			; READ
  1957  a2d9 2096a3             	jsr lsxfer
  1958  a2dc f003               	beq +
  1959  a2de 4cae90             	jmp ferr
  1960  a2e1 a01c00b7388528c8...+	+LDD32 D_STRTOP,a2
  1961  a2ee a528851ca52a851e   	+MOV32 a2,d7
  1962  a2f6 18a51c6510851ca5...	+ADD32 d4,d7			; (the pack can't go past what was read)
  1963  a303 3b                 	tsc
  1964  a304 18                 	clc
  1965  a305 694200             	adc #66
  1966  a308 1b                 	tcs
  1967  a309 20446e             	jsr unpackfrom
  1968  a30c 4c9104             	jmp ready
  1969                          @ce:
  1970  a30f d402d400           	+PUSH32 d0			; an error with the file open: close it first
  1971  a313 203aa4             	jsr lsclose
  1972  a316 688500688502       	+POP32 d0
  1973  a31c 4cae90             	jmp ferr
  1974                          @om:
  1975  a31f 203aa4             	jsr lsclose
  1976  a322 a901004ce91d       	+ERROR E_OM
  1977                          
  1978                          ; is there room for D4.L bytes in the free memory (from D_STRTOP up to the temporary
  1979                          ; strings)? Out of memory if not
  1980                          lsroom:
  1981  a328 a02000b7388540c8...	+LDD32 D_TMPPTR,t0
  1982  a335 a01c00b7388544c8...	+LDD32 D_STRTOP,t1
  1983  a342 38a540e5448540a5...	+SUB32 t1,t0
  1984  a34f a542c512d004a540...	+CMP32 d4,t0
  1985  a359 b006               	bcs +
  1986  a35b a901004ce91d       	+ERROR E_OM
  1987  a361 60                 +	rts
  1988                          
  1989                          ; OPEN the counted path at A1 with the LOAD/SAVE I/O buffer -> D5 = the ref_num, D0 = the
  1990                          ; error (Z set if none)
  1991                          lsopen:
  1992  a362 a90300             	lda #3
  1993  a365 8f000f00           	sta+3 FT
  1994  a369 a20100             	ldx #1
  1995  a36c 20a190             	jsr put24
  1996  a36f a900a48524a91700...	+LDI32 MLI_LSBUF,a1
  1997  a379 a20400             	ldx #4
  1998  a37c 20a190             	jsr put24
  1999  a37f a9c800             	lda #$c8
  2000  a382 206590             	jsr mli
  2001  a385 d00e               	bne +
  2002  a387 af070f00           	lda+3 FT+7
  2003  a38b 29ff00             	and #$00ff
  2004  a38e 8514               	sta d5
  2005  a390 6416               	stz d5+2
  2006  a392 a90000             	lda #0
  2007  a395 60                 +	rts
  2008                          
  2009                          ; READ (A = $CA) or WRITE ($CB) D4.L bytes at A2 with ref_num D5, 32K at a time, then CLOSE
  2010                          ; -> D0 = the CLOSE's error, Z set if none. Another ProDOS error (or a READ that comes up
  2011                          ; short) closes the file and is a BASIC error, or with bit 8 of A set, comes back in D0 (Z
  2012                          ; clear). Keeps D4/D5/A2
  2013                          lsxfer:
  2014  a396 8518               	sta d6
  2015  a398 d412d410           	+PUSH32 d4
  2016  a39c a528852ca52a852e   	+MOV32 a2,a3
  2017                          @l:
  2018  a3a4 a5100512           	+TST32 d4
  2019  a3a8 d003               	bne +
  2020  a3aa 828700             	brl @c
  2021  a3ad a512               +	lda d4+2
  2022  a3af d007               	bne @big
  2023  a3b1 a510               	lda d4
  2024  a3b3 c90080             	cmp #$8000
  2025  a3b6 9003               	bcc @n
  2026                          @big:
  2027  a3b8 a90080             	lda #$8000
  2028                          @n:
  2029  a3bb 8508               	sta d2				; this piece
  2030  a3bd a90400             	lda #4
  2031  a3c0 8f000f00           	sta+3 FT
  2032  a3c4 a514               	lda d5
  2033  a3c6 e220               	+A8
  2034  a3c8 8f010f00           	sta+3 FT+1
  2035  a3cc c220               	+A16
  2036  a3ce a52c8524a52e8526   	+MOV32 a3,a1
  2037  a3d6 a20200             	ldx #2
  2038  a3d9 20a190             	jsr put24
  2039  a3dc a508               	lda d2
  2040  a3de 8f050f00           	sta+3 FT+5
  2041  a3e2 a518               	lda d6
  2042  a3e4 206590             	jsr mli
  2043  a3e7 d02b               	bne @e
  2044  a3e9 af070f00           	lda+3 FT+7
  2045  a3ed f01e               	beq @eof
  2046  a3ef 8508               	sta d2
  2047  a3f1 18                 	clc
  2048  a3f2 652c               	adc a3
  2049  a3f4 852c               	sta a3
  2050  a3f6 a52e               	lda a3+2
  2051  a3f8 690000             	adc #0
  2052  a3fb 852e               	sta a3+2
  2053  a3fd 38                 	sec
  2054  a3fe a510               	lda d4
  2055  a400 e508               	sbc d2
  2056  a402 8510               	sta d4
  2057  a404 a512               	lda d4+2
  2058  a406 e90000             	sbc #0
  2059  a409 8512               	sta d4+2
  2060  a40b 8097               	bra @l
  2061                          @eof:
  2062  a40d a94c00             	lda #$4c			; (shorter than it said)
  2063  a410 8500               	sta d0
  2064  a412 6402               	stz d0+2
  2065                          @e:
  2066  a414 d402d400           	+PUSH32 d0
  2067  a418 203aa4             	jsr lsclose
  2068  a41b 688500688502       	+POP32 d0
  2069  a421 a518               	lda d6
  2070  a423 290001             	and #$0100
  2071  a426 d003               	bne +
  2072  a428 4cae90             	jmp ferr
  2073  a42b 688510688512       +	+POP32 d4
  2074  a431 a500               	lda d0
  2075  a433 60                 	rts
  2076                          @c:
  2077  a434 688510688512       	+POP32 d4
  2078                          	; fall into lsclose
  2079                          
  2080                          ; CLOSE ref_num D5 -> D0 = the error, Z set if none
  2081                          lsclose:
  2082  a43a a90100             	lda #1
  2083  a43d 8f000f00           	sta+3 FT
  2084  a441 a514               	lda d5
  2085  a443 e220               	+A8
  2086  a445 8f010f00           	sta+3 FT+1
  2087  a449 c220               	+A16
  2088  a44b a9cc00             	lda #$cc
  2089  a44e 4c6590             	jmp mli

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
    11  a451 205e44             	jsr textback			; (in a graphics mode the text wouldn't show)
    12  a454 2018a7             	jsr pgstart
    13  a457 20ea0f             	jsr peek
    14  a45a f00f               	beq @manual
    15  a45c a500               	lda d0
    16  a45e 29ff00             	and #$00ff
    17  a461 c93a00             	cmp #':'
    18  a464 f005               	beq @manual
    19  a466 c9a200             	cmp #TK_ELSE
    20  a469 d00d               	bne @topic
    21                          @manual:
    22  a46b a9161c8520a91c00...	+LDI32 manual, a0
    23  a475 4c21a7             	jmp pager
    24                          @topic:
    25                          	; the topic: a keyword (a token) or a word
    26  a478 18a5386980018524...	+LEAD D_WORD, a1
    27  a487 a500               	lda d0
    28  a489 29ff00             	and #$00ff
    29  a48c c98000             	cmp #$80
    30  a48f 9032               	bcc @word
    31  a491 e634d002e636       	+INC32 a5
    32  a497 c9ff00             	cmp #TK_EXT
    33  a49a d012               	bne @tk
    34  a49c a73429ff00         	+GETC a5
    35  a4a1 8500               	sta d0
    36  a4a3 e634d002e636       	+INC32 a5
    37  a4a9 20f8a6             	jsr kwname2
    38  a4ac 8003               	bra @cp
    39                          @tk:
    40  a4ae 20eda6             	jsr kwname
    41                          @cp:
    42  a4b1 a00000             	ldy #0
    43  a4b4 e220               	+A8
    44                          @cpl:
    45  a4b6 b720               	lda [a0],y
    46  a4b8 9724               	sta [a1],y
    47  a4ba f003               	beq @cpe
    48  a4bc c8                 	iny
    49  a4bd 80f7               	bra @cpl
    50                          @cpe:
    51  a4bf c220               	+A16
    52  a4c1 8062               	bra @find
    53                          @word:
    54  a4c3 a73429ff00         	+GETC a5
    55  a4c8 8500               	sta d0
    56  a4ca c92400             	cmp #'$'
    57  a4cd f014               	beq @wc
    58  a4cf c92500             	cmp #'%'
    59  a4d2 f00f               	beq @wc
    60  a4d4 c92600             	cmp #'&'
    61  a4d7 f00a               	beq @wc
    62  a4d9 204a10             	jsr islabel
    63  a4dc b03f               	bcs @we
    64  a4de a500               	lda d0
    65  a4e0 29ff00             	and #$00ff
    66                          @wc:
    67  a4e3 c96100             	cmp #'a'
    68  a4e6 9008               	bcc @wu
    69  a4e8 c97b00             	cmp #'z'+1
    70  a4eb b003               	bcs @wu
    71  a4ed e91f00             	sbc #$20-1			; (carry clear)
    72                          @wu:
    73  a4f0 e220               	+A8
    74  a4f2 8724               	sta [a1]
    75  a4f4 c220               	+A16
    76  a4f6 e624d002e626       	+INC32 a1
    77  a4fc e634d002e636       	+INC32 a5
    78  a502 18a53869a8018520...	+LEAD D_WORD+40, a0
    79  a511 a526c522d004a524...	+CMP32 a0, a1
    80  a51b 90a6               	bcc @word
    81                          @we:
    82  a51d e220               	+A8
    83  a51f a900               	lda #0
    84  a521 8724               	sta [a1]
    85  a523 c220               	+A16
    86                          @find:
    87  a525 a5348520a5368522   	+MOV32 a5, a0			; whatever else is on the statement (HELP FNX: FN)
    88  a52d 205b10             	jsr skipstmt
    89  a530 a5208534a5228536   	+MOV32 a0, a5
    90  a538 18a5386980018520...	+LEAD D_WORD, a0
    91  a547 a72029ff00         	+GETC a0
    92  a54c f061               	beq @none
    93  a54e a9a8a68524a91d00...	+LEAC hp_kws, a1
    94  a558 20daa6             	jsr strsame
    95  a55b d003               	bne +
    96  a55d 82ac00             	brl @list
    97                          +
    98                          	; the help table: names, an empty name, the text
    99  a560 20c2a8             	jsr sx_htab			; A2 = the help table (in the sprite worker)
   100                          @l:
   101  a563 20bba6             	jsr hp_a2b
   102  a566 f047               	beq @none			; the end of the table
   103  a568 640c               	stz d3				; matched
   104                          @n:
   105  a56a 20bba6             	jsr hp_a2b
   106  a56d f026               	beq @ne
   107  a56f 18a5386980018520...	+LEAD D_WORD, a0
   108  a57e a5288524a52a8526   	+MOV32 a2, a1
   109  a586 20daa6             	jsr strsame
   110  a589 d005               	bne @ns
   111  a58b a90100             	lda #1
   112  a58e 850c               	sta d3
   113                          @ns:
   114  a590 20c1a6             	jsr hp_skip
   115  a593 80d5               	bra @n
   116                          @ne:
   117  a595 e628d002e62a       	+INC32 a2			; the text
   118  a59b a50c               	lda d3
   119  a59d d005               	bne @show
   120  a59f 20c1a6             	jsr hp_skip
   121  a5a2 80bf               	bra @l
   122                          @show:
   123  a5a4 a5288520a52a8522   	+MOV32 a2, a0
   124  a5ac 4c21a7             	jmp pager
   125                          @none:
   126  a5af 204d0e             	jsr pstr
   127  a5b2 4e6f2068656c7020...	!tx "No help for ",0
   128  a5bf 18a5386980018520...	+LEAD D_WORD, a0
   129  a5ce 207c0e             	jsr puts
   130  a5d1 204d0e             	jsr pstr
   131  a5d4 2e2048454c50204b...	!tx ". HELP KEYWORDS lists what there is, HELP the manual.",13,0
   132  a60b 60                 	rts
   133                          @list:
   134                          	; HELP KEYWORDS: every name in the help table, in columns
   135  a60c 204d0e             	jsr pstr
   136  a60f 48454c5020697320...	!tx "HELP is there for these (HELP name):",13,0
   137  a635 20b1a6             	jsr hp_row			; (a row, for the pager)
   138  a638 1001               	bpl +
   139  a63a 60                 	rts
   140  a63b 20c2a8             +	jsr sx_htab			; A2 = the help table (in the sprite worker)
   141  a63e 6410               	stz d4				; column
   142  a640 a24200             	ldx #66				; the last column a name can start in
   143  a643 20cfa6             	jsr hp_vm9
   144  a646 f003               	beq +
   145  a648 a21a00             	ldx #26
   146  a64b 861c               +	stx d7
   147                          @ll:
   148  a64d 20bba6             	jsr hp_a2b
   149  a650 f053               	beq @le
   150                          @ln:
   151  a652 20bba6             	jsr hp_a2b
   152  a655 f043               	beq @lt
   153  a657 a5288520a52a8522   	+MOV32 a2, a0
   154  a65f a51c               	lda d7				; a new row?
   155  a661 c510               	cmp d4
   156  a663 b00b               	bcs @lp
   157  a665 20300e             	jsr crlf
   158  a668 20b1a6             	jsr hp_row			; a pause when the screen is full
   159  a66b 1001               	bpl +
   160  a66d 60                 	rts				; (the reader stopped it)
   161  a66e 6410               +	stz d4
   162                          @lp:
   163  a670 207c0e             	jsr puts
   164                          @lsk:
   165  a673 e610               	inc d4
   166  a675 20bba6             	jsr hp_a2b
   167  a678 08                 	php
   168  a679 e628d002e62a       	+INC32 a2
   169  a67f 28                 	plp
   170  a680 d0f1               	bne @lsk
   171                          @lpad:
   172  a682 a510               	lda d4				; to the next 13 column stop
   173                          @lm:
   174  a684 c90d00             	cmp #13
   175  a687 9005               	bcc @lr
   176  a689 e90d00             	sbc #13
   177  a68c 80f6               	bra @lm
   178                          @lr:
   179  a68e c90000             	cmp #0
   180  a691 f0bf               	beq @ln
   181  a693 20350e             	jsr space
   182  a696 e610               	inc d4
   183  a698 80e8               	bra @lpad
   184                          @lt:
   185  a69a e628d002e62a       	+INC32 a2			; skip the text
   186  a6a0 20c1a6             	jsr hp_skip
   187  a6a3 80a8               	bra @ll
   188                          @le:
   189  a6a5 4c300e             	jmp crlf
   190                          
   191                          hp_kws:
   192  a6a8 4b4559574f524453...	!tx "KEYWORDS",0
   193                          
   194                          ; one more row printed (pgrows): N set if the reader wants to stop
   195                          hp_row:
   196  a6b1 a90100             	lda #1
   197  a6b4 8500               	sta d0
   198  a6b6 6402               	stz d0+2
   199  a6b8 4c0da8             	jmp pgrows
   200                          
   201                          ; A = the byte at A2 (Z set if it's 0)
   202                          hp_a2b:
   203  a6bb a728               	lda [a2]
   204  a6bd 29ff00             	and #$00ff
   205  a6c0 60                 	rts
   206                          
   207                          ; move A2 past the zero that ends the string at A2
   208                          hp_skip:
   209  a6c1 a728               	lda [a2]
   210  a6c3 e628d002e62a       	+INC32 a2
   211  a6c9 29ff00             	and #$00ff
   212  a6cc d0f3               	bne hp_skip
   213  a6ce 60                 	rts
   214                          
   215                          ; Z set if IO_VIDMODE is 9 (80 columns)
   216                          hp_vm9:
   217  a6cf e220               	+A8
   218  a6d1 af20fc1b           	lda IO_VIDMODE
   219  a6d5 c909               	cmp #9
   220  a6d7 c220               	+A16
   221  a6d9 60                 	rts
   222                          
   223                          ; are the zero terminated strings at A0 and A1 the same? Z set if so. keeps A2
   224                          ; (A0 and A1 are kept too)
   225                          strsame:
   226  a6da a00000             	ldy #0
   227  a6dd e220               	+A8
   228                          @l:
   229  a6df b720               	lda [a0],y
   230  a6e1 d724               	cmp [a1],y
   231  a6e3 d005               	bne @r
   232  a6e5 c8                 	iny
   233  a6e6 c900               	cmp #0
   234  a6e8 d0f5               	bne @l
   235                          @r:
   236  a6ea c220               	+A16
   237  a6ec 60                 	rts
   238                          
   239                          ; the name of token D0 -> A0
   240                          kwname:
   241  a6ed a500               	lda d0
   242  a6ef 297f00             	and #$7f
   243  a6f2 aa                 	tax
   244  a6f3 a09015             	ldy #kwtab
   245  a6f6 800a               	bra hp_kwn
   246                          ; the name of two byte token D0 (the TX_ number) -> A0
   247                          kwname2:
   248  a6f8 a500               	lda d0
   249  a6fa 29ff00             	and #$ff
   250  a6fd 3a                 	dec
   251  a6fe aa                 	tax
   252  a6ff a0d913             	ldy #kwtab2
   253                          ; A0 = the address of string X (from 0) of the table at Y (in the code bank)
   254                          hp_kwn:
   255  a702 ca                 	dex
   256  a703 300b               	bmi @d
   257                          @s:
   258  a705 b90000             	lda+2 0,y
   259  a708 c8                 	iny
   260  a709 29ff00             	and #$00ff
   261  a70c d0f7               	bne @s
   262  a70e 80f2               	bra hp_kwn
   263                          @d:
   264  a710 8420               	sty a0
   265  a712 a91d00             	lda #CB >> 16
   266  a715 8522               	sta a0+2
   267  a717 60                 	rts
   268                          
   269                          ; the pager: start counting rows (D_PGROW) for a new piece of text
   270                          pgstart:
   271  a718 a90000             	lda #0
   272  a71b a064079738         	+STD D_PGROW
   273  a720 60                 	rts
   274                          
   275                          ; print the text at A0 (lines end with 10, the text with 0), word wrapped to the screen
   276                          ; width (a long line's next lines keep its indent), stopping every screenful for a key:
   277                          ; space goes on, anything else stops
   278                          pager:
   279  a721 a5208528a522852a   	+MOV32 a0, a2
   280  a729 a24f00             	ldx #79				; the width we fill (one less than the screen's)
   281  a72c 20cfa6             	jsr hp_vm9
   282  a72f f003               	beq +
   283  a731 a22700             	ldx #39
   284  a734 8614               +	stx d5
   285                          @line:
   286  a736 20bba6             	jsr hp_a2b
   287  a739 d001               	bne +
   288  a73b 60                 	rts
   289                          +
   290                          	; the indent
   291  a73c 6410               	stz d4
   292                          @in:
   293  a73e 20bba6             	jsr hp_a2b
   294  a741 c92000             	cmp #' '
   295  a744 d00a               	bne @ie
   296  a746 e628d002e62a       	+INC32 a2
   297  a74c e610               	inc d4
   298  a74e 80ee               	bra @in
   299                          @ie:
   300  a750 a514               	lda d5
   301  a752 4a                 	lsr
   302  a753 c510               	cmp d4				; at most half the width
   303  a755 b002               	bcs @is
   304  a757 8510               	sta d4
   305                          @is:
   306  a759 a510               	lda d4
   307  a75b 850c               	sta d3				; column
   308  a75d 20f3a7             	jsr @indent
   309                          @w:
   310                          	; spaces before the next word
   311  a760 6404               	stz d1
   312                          @sp:
   313  a762 20bba6             	jsr hp_a2b
   314  a765 c92000             	cmp #' '
   315  a768 d00a               	bne @wl
   316  a76a e628d002e62a       	+INC32 a2
   317  a770 e604               	inc d1
   318  a772 80ee               	bra @sp
   319                          @wl:
   320                          	; the word's length
   321  a774 a00000             	ldy #0
   322                          @wlc:
   323  a777 b728               	lda [a2],y
   324  a779 29ff00             	and #$00ff
   325  a77c f00d               	beq @wle
   326  a77e c90a00             	cmp #10
   327  a781 f008               	beq @wle
   328  a783 c92000             	cmp #' '
   329  a786 f003               	beq @wle
   330  a788 c8                 	iny
   331  a789 80ec               	bra @wlc
   332                          @wle:
   333  a78b 8408               	sty d2
   334  a78d 98                 	tya
   335  a78e f04c               	beq @eol			; the end of the line
   336  a790 18                 	clc
   337  a791 650c               	adc d3
   338  a793 6504               	adc d1
   339  a795 c514               	cmp d5
   340  a797 f016               	beq @fit
   341  a799 9014               	bcc @fit
   342  a79b a50c               	lda d3				; doesn't fit: on the next line (unless it's the first word)
   343  a79d c510               	cmp d4
   344  a79f f00e               	beq @fit
   345  a7a1 2003a8             	jsr @nl
   346  a7a4 304c               	bmi @stop
   347  a7a6 a510               	lda d4
   348  a7a8 850c               	sta d3
   349  a7aa 20f3a7             	jsr @indent
   350  a7ad 6404               	stz d1
   351                          @fit:
   352  a7af a50c               	lda d3
   353  a7b1 18                 	clc
   354  a7b2 6504               	adc d1
   355  a7b4 850c               	sta d3
   356                          @fs:
   357  a7b6 a504               	lda d1
   358  a7b8 f007               	beq @fw
   359  a7ba c604               	dec d1
   360  a7bc 20350e             	jsr space
   361  a7bf 80f5               	bra @fs
   362                          @fw:
   363  a7c1 a50c               	lda d3
   364  a7c3 18                 	clc
   365  a7c4 6508               	adc d2
   366  a7c6 850c               	sta d3
   367                          @fc:
   368  a7c8 20bba6             	jsr hp_a2b
   369  a7cb 8500               	sta d0
   370  a7cd e628d002e62a       	+INC32 a2
   371  a7d3 20930d             	jsr putc
   372  a7d6 c608               	dec d2
   373  a7d8 d0ee               	bne @fc
   374  a7da 8084               	bra @w
   375                          @eol:
   376  a7dc 20bba6             	jsr hp_a2b
   377  a7df c90a00             	cmp #10
   378  a7e2 d006               	bne @el
   379  a7e4 e628d002e62a       	+INC32 a2
   380                          @el:
   381  a7ea 2003a8             	jsr @nl
   382  a7ed 3003               	bmi @stop
   383  a7ef 8244ff             	brl @line
   384                          @stop:
   385  a7f2 60                 	rts
   386                          ; the indent: D4 spaces
   387                          @indent:
   388  a7f3 a510               	lda d4
   389  a7f5 8500               	sta d0
   390                          @ii:
   391  a7f7 a500               	lda d0
   392  a7f9 f007               	beq @ir
   393  a7fb c600               	dec d0
   394  a7fd 20350e             	jsr space
   395  a800 80f5               	bra @ii
   396                          @ir:
   397  a802 60                 	rts
   398                          ; a new line, and a pause when the screen is full. N set if the reader wants to stop
   399                          @nl:
   400  a803 20300e             	jsr crlf
   401  a806 a90100             	lda #1
   402  a809 8500               	sta d0
   403  a80b 6402               	stz d0+2
   404                          	; (falls into pgrows)
   405                          
   406                          ; D0 more rows have been printed: pause if that fills the screen. N set (D0 = -1) if
   407                          ; the reader wants to stop. keeps D1-D7/A0-A6
   408                          pgrows:
   409  a80d a06407b738         	+LDD D_PGROW
   410  a812 18                 	clc
   411  a813 6500               	adc d0
   412  a815 9738               	sta [a6],y
   413  a817 a22100             	ldx #33				; rows before a pause
   414  a81a 20cfa6             	jsr hp_vm9
   415  a81d f003               	beq +
   416  a81f a21000             	ldx #16
   417  a822 a06407b738         +	+LDD D_PGROW			; (doesn't change X)
   418  a827 8600               	stx d0
   419  a829 c500               	cmp d0
   420  a82b 9047               	bcc pg_ok
   421  a82d a90000             	lda #0
   422  a830 9738               	sta [a6],y
   423                          ; "-- press space for more --": N set (D0 = -1) if a key other than space was pressed
   424                          pgpause:
   425  a832 d422d420           	+PUSH32 a0
   426  a836 a984a88520a91d00...	+LEAC pg_more, a0
   427  a840 207c0e             	jsr puts
   428  a843 202c0f             	jsr getkey
   429  a846 d400               	pei (d0)
   430  a848 a984a88520a91d00...	+LEAC pg_more, a0		; rub the prompt out
   431                          @rub:
   432  a852 a72029ff00         	+GETC a0
   433  a857 f00b               	beq @rd
   434  a859 204d0e             	jsr pstr
   435  a85c 08200800           	!tx 8," ",8,0
   436  a860 e620               	inc a0
   437  a862 80ee               	bra @rub
   438                          @rd:
   439  a864 fa                 	plx
   440  a865 688520688522       	+POP32 a0
   441  a86b 8a                 	txa
   442  a86c 29ff00             	and #$00ff
   443  a86f c92000             	cmp #' '
   444  a872 d008               	bne pg_no
   445                          pg_ok:
   446  a874 6400               	stz d0
   447  a876 6402               	stz d0+2
   448  a878 a90000             	lda #0
   449  a87b 60                 	rts
   450                          pg_no:
   451  a87c a9ffff             	lda #$ffff
   452  a87f 8500               	sta d0
   453  a881 8502               	sta d0+2
   454  a883 60                 	rts
   455                          pg_more:
   456  a884 2d2d207072657373...	!tx "-- press space for more --",0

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
    18                          
    19                          ; is the worker there ("IMLSPRWK" at +8)? Z set if so
    20                          sx_there:
    21  a89f af08401e           	lda+3 SW+8
    22  a8a3 c9494d             	cmp #$4d49
    23  a8a6 d019               	bne @r
    24  a8a8 af0a401e           	lda+3 SW+10
    25  a8ac c94c53             	cmp #$534c
    26  a8af d010               	bne @r
    27  a8b1 af0c401e           	lda+3 SW+12
    28  a8b5 c95052             	cmp #$5250
    29  a8b8 d007               	bne @r
    30  a8ba af0e401e           	lda+3 SW+14
    31  a8be c9574b             	cmp #$4b57
    32                          @r:
    33  a8c1 60                 	rts
    34                          
    35                          ; A2 = HELP's table, which is in the worker (+60); without the worker, an empty one
    36                          sx_htab:
    37  a8c2 209fa8             	jsr sx_there
    38  a8c5 d00d               	bne @e
    39  a8c7 af3c401e           	lda+3 SW+60
    40  a8cb 8528               	sta a2
    41  a8cd af3e401e           	lda+3 SW+62
    42  a8d1 852a               	sta a2+2
    43  a8d3 60                 	rts
    44                          @e:
    45  a8d4 a9dfa8             	lda #@z
    46  a8d7 8528               	sta a2
    47  a8d9 a91d00             	lda #$1d
    48  a8dc 852a               	sta a2+2
    49  a8de 60                 	rts
    50                          @z:
    51  a8df 00                 	!byte 0
    52                          
    53                          ; the worker must be there (else Illegal function call)
    54                          sx_need:
    55  a8e0 209fa8             	jsr sx_there
    56  a8e3 f006               	beq +
    57  a8e5 a906004ce91d       	+ERROR E_FC
    58  a8eb 60                 +	rts
    59                          
    60                          ; a sprite statement: A = d0 = its TX number
    61                          sx_stmt:
    62  a8ec 20e0a8             	jsr sx_need
    63  a8ef a500               	lda d0
    64  a8f1 29ff00             	and #$00ff
    65  a8f4 c92c00             	cmp #TX_LOADSHAPES
    66  a8f7 f04a               	beq sx_load
    67  a8f9 c92d00             	cmp #TX_SAVESHAPES
    68  a8fc d003               	bne +
    69  a8fe 4ce7a9             	jmp sx_save
    70  a901 2214401e           +	jsl SW_STMT
    71  a905 60                 	rts
    72                          
    73                          ; a sprite function: A = its TX number
    74                          sx_fn:
    75  a906 48                 	pha
    76  a907 20e0a8             	jsr sx_need
    77  a90a 68                 	pla
    78  a90b 2218401e           	jsl SW_FN
    79  a90f 60                 	rts
    80                          
    81                          ; RUN, NEW, CLEAR: the sprites hidden and off. Keeps the pseudo registers
    82                          sx_clear:
    83  a910 209fa8             	jsr sx_there
    84  a913 d005               	bne +
    85  a915 221c401e           	jsl SW_CLEAR
    86  a919 60                 	rts
    87  a91a e220               +	+A8
    88  a91c a900               	lda #0
    89  a91e 8f7efc1b           	sta IO_SPRON
    90  a922 c220               	+A16
    91  a924 60                 	rts
    92                          
    93                          ; a cold start: the sprite area empty
    94                          sx_cold:
    95  a925 209fa8             	jsr sx_there
    96  a928 d0e6               	bne sx_clear
    97  a92a 2220401e           	jsl SW_COLD
    98  a92e 60                 	rts
    99                          
   100                          ; HIMEM, LOMEM: may the block be D0..D1? (?Protected memory if not). Keeps the pseudo
   101                          ; registers
   102                          sx_block:
   103  a92f 209fa8             	jsr sx_there
   104  a932 d004               	bne +
   105  a934 2224401e           	jsl SW_BLOCK
   106  a938 60                 +	rts
   107                          
   108                          ; after ?Protected memory: what was in the way
   109                          sx_pmshow:
   110  a939 209fa8             	jsr sx_there
   111  a93c d004               	bne +
   112  a93e 2228401e           	jsl SW_PMSHOW
   113  a942 60                 +	rts
   114                          
   115                          ; LOADSHAPES path$ [, address [, first]] (as st_load: 66 bytes for the path)
   116                          sx_load:
   117  a943 3b                 	tsc
   118  a944 38                 	sec
   119  a945 e94200             	sbc #66
   120  a948 1b                 	tcs
   121  a949 20d995             	jsr fi_sa1
   122  a94c 200c92             	jsr getpath
   123  a94f 222c401e           	jsl SW_LOAD1			; the rest of the arguments
   124  a953 a90a00             	lda #$0a			; GET_FILE_INFO: is it a BIN file?
   125  a956 8f000f00           	sta+3 FT
   126  a95a 20d995             	jsr fi_sa1
   127  a95d a20100             	ldx #1
   128  a960 20a190             	jsr put24
   129  a963 a9c400             	lda #$c4
   130  a966 206590             	jsr mli
   131  a969 f003               	beq +
   132  a96b 4cae90             	jmp ferr
   133  a96e af050f00           +	lda+3 FT+5
   134  a972 29ff00             	and #$00ff
   135  a975 c90600             	cmp #$06
   136  a978 f006               	beq +
   137  a97a a922004ce91d       	+ERROR E_BM
   138  a980 20d995             +	jsr fi_sa1
   139  a983 2062a3             	jsr lsopen
   140  a986 f003               	beq +
   141  a988 4cae90             	jmp ferr
   142  a98b a514               +	lda d5
   143  a98d a0f907e2209738c2...	+STDB D_LSREF			; (an error now closes it)
   144  a996 a90200             	lda #2				; GET_EOF: its length -> D4
   145  a999 8f000f00           	sta+3 FT
   146  a99d a514               	lda d5
   147  a99f e220               	+A8
   148  a9a1 8f010f00           	sta+3 FT+1
   149  a9a5 c220               	+A16
   150  a9a7 a9d100             	lda #$d1
   151  a9aa 206590             	jsr mli
   152  a9ad f003               	beq +
   153  a9af 4cae90             	jmp ferr
   154  a9b2 af020f00           +	lda+3 FT+2
   155  a9b6 8510               	sta d4
   156  a9b8 af040f00           	lda+3 FT+4
   157  a9bc 29ff00             	and #$00ff
   158  a9bf 8512               	sta d4+2
   159  a9c1 2230401e           	jsl SW_LOAD2			; -> A2 = where it goes
   160  a9c5 a90000             	lda #0
   161  a9c8 a0f907e2209738c2...	+STDB D_LSREF			; (lsxfer closes it)
   162  a9d1 a9ca00             	lda #$ca			; READ
   163  a9d4 2096a3             	jsr lsxfer
   164  a9d7 f003               	beq +
   165  a9d9 4cae90             	jmp ferr
   166  a9dc 2234401e           +	jsl SW_LOAD3			; check it, make the shapes
   167  a9e0 3b                 	tsc
   168  a9e1 18                 	clc
   169  a9e2 694200             	adc #66
   170  a9e5 1b                 	tcs
   171  a9e6 60                 	rts
   172                          
   173                          ; SAVESHAPES path$ [, first [, count]] (as st_save: 132 bytes, SAVETEMP's path, the path)
   174                          sx_save:
   175  a9e7 3b                 	tsc
   176  a9e8 38                 	sec
   177  a9e9 e98400             	sbc #132
   178  a9ec 1b                 	tcs
   179  a9ed 20d995             	jsr fi_sa1
   180  a9f0 20f69c             	jsr sv_a1p
   181  a9f3 200c92             	jsr getpath
   182  a9f6 2238401e           	jsl SW_SAVE			; the table at D_STRTOP, D4 long
   183  a9fa a90600851ca90000...	+LDI32 $06,d7			; BIN
   184  aa04 4c899b             	jmp savecommon
   185                          
   186                          ; the worker's calls into this bank
   187                          fx_error = error
   188                          fx_break = do_break
   189                          fx_gargs:
   190  aa07 20a943             	jsr gargs
   191  aa0a 6b                 	rtl
   192                          fx_gsetup:
   193  aa0b 20ac44             	jsr gsetup
   194  aa0e 6b                 	rtl
   195                          fx_peek:
   196  aa0f 20ea0f             	jsr peek
   197  aa12 6b                 	rtl
   198                          fx_evalint:
   199  aa13 20e981             	jsr evalint
   200  aa16 6b                 	rtl
   201                          fx_evaladdr:
   202  aa17 20fe81             	jsr evaladdr
   203  aa1a 6b                 	rtl
   204                          fx_evalstr:
   205  aa1b 20d881             	jsr evalstr
   206  aa1e 6b                 	rtl
   207                          fx_expect:
   208  aa1f 20fb0f             	jsr expect
   209  aa22 6b                 	rtl
   210                          fx_setint:
   211  aa23 208082             	jsr setint
   212  aa26 6b                 	rtl
   213                          fx_stmtend:
   214  aa27 205d92             	jsr stmtend
   215  aa2a 6b                 	rtl
   216                          fx_puts:
   217  aa2b 207c0e             	jsr puts
   218  aa2e 6b                 	rtl
   219                          fx_putc:
   220  aa2f 20930d             	jsr putc
   221  aa32 6b                 	rtl
   222                          fx_lsroom:
   223  aa33 2028a3             	jsr lsroom
   224  aa36 6b                 	rtl

; ******** Source: b816.a
    36                          	; the sprites' glue (the sprites are in bank $1E: b816spr.a)
    37                          
    38                          codeend
    39                          !if codeend > $10000 {
    40                          	!error "the code doesn't fit in bank $1D"
    41                          }
