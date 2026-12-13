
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
    50                          IO_SND_REG_READ = IO+$100	; write a voice: its register (IO_SND_REG_SELECT) -> IO_SND_REG
    51                          IO_SND_RELEASE = IO+$108	; write a voice: it plays past its loop to its end
    52                          IO_SND_AVAIL = IO+$110	; $80: the console makes sound
    53                          IO_SND_ALLOFF = IO+$112	; write anything: every voice stops
    54                          IO_SND_MASTER = IO+$113	; 2 bytes, little endian: the master volume
    55                          IO_SND_PLAYING = IO+$115	; 4 bytes, little endian: a bit for each voice playing
    56                          IO_SND_STROBE = IO+$11a	; $80: a voice ended by itself (write 0: taken, the next shows)
    57                          IO_SND_SOURCE = IO+$11b	; which voice
    58                          IO_SND_IMASK = IO+$11c	; 4 bytes: the voices whose end shows in IO_SND_STROBE
    59                          IO_SND_MUTE = IO+$120	; 4 bytes: muted voices
    60                          IO_SND_SOLO = IO+$124	; 4 bytes: soloed voices
    61                          
    62                          MLI_ENTRY = $1010	; the ProDOS 8 MLI in ROM (docs/mli.md): D6.B call, A6 table
    63                          MLI_FILER = $1018	; the ROM filer's command line (returns when it quits)
    64                          MLI_CATALOG = $1020	; print a catalog: A0 = counted path (0 = the prefix)
    65                          EDVEC = $1028	; the screen editor (docs/editor.md): JMP abs.l, A6 = its table
    66                          MLI_FBUFS = $178000	; the I/O buffers of files #1-#8, 1024 bytes each
    67                          MLI_LSBUF = $17a400	; the I/O buffer of LOAD and SAVE
    68                          MLI_LTBUF = $17a800	; LOADTEXT: a line of the file (2048 bytes)
    69                          LTMAX = 2047	; (the longest line LOADTEXT takes)
    70                          BASTOP = MLI_FBUFS	; BASIC's memory (blocks, packs, listings) ends here: the
    71                          					; file, filer and LOAD/SAVE buffers are above it
    72                          
    73                          FP_INIT = IO+$40	; FP commands: bit 6 = 0 FACC / 1 FARG, $20 = 80 bit
    74                          FP_MUL = IO+$42
    75                          FP_DIV = IO+$43
    76                          FP_ADD = IO+$44
    77                          FP_SUB = IO+$45
    78                          FP_LN = IO+$46
    79                          FP_ILOAD = IO+$47
    80                          FP_EXP = IO+$49
    81                          FP_SIN = IO+$4a
    82                          FP_COS = IO+$4b
    83                          FP_TAN = IO+$4c
    84                          FP_ATN = IO+$4d
    85                          FP_POW = IO+$4e
    86                          FP_CMP = IO+$4f
    87                          FP_FROMA = IO+$50
    88                          FP_TOA = IO+$51
    89                          FP_FUNC = IO+$52	; low bits: 0 log10 1 sqrt 2 abs 3 neg 4 floor 5 ceil 6 trunc 7 round 8 asin 9 acos
    90                          FP_CLASS = IO+$53	; FPCOND: 1 zero, 2 negative, $10 NaN, $20 infinite
    91                          FP_ISAVEC = IO+$54	; to FPINT, FPCOND $20 if out of range
    92                          FP_TOAF = IO+$55	; fixed point text, low bits = decimals
    93                          FP_TOAE = IO+$56	; exponent text
    94                          FPCOND = $1bfcbf
    95                          FPASCII = $1bfcc0
    96                          FPINT = $1bfcd8
    97                          FPACC = $1bfce0
    98                          FPARG = $1bfcf0
    99                          X = $20	; extended (80 bit) operation on FACC
   100                          XA = $60	; extended operation on FARG
   101                          
   102                          BRKKEY = 26	; Ctrl-Z stops a program (Ctrl-C belongs to tconsole)
   103                          DEF_LOMEM = $10000
   104                          DEF_HIMEM = $16ffff
   105                          RAMTOP = $180000	; video memory starts here
   106                          X1CEND = $200000	; the end of memory (UNPACK can read the ROM too)
   107                          
   108                          ; ---------------------------------------------------------------- internal variables (at LOMEM, A6)
   109                          
   110                          D_MAGIC = 0
   111                          D_LOMEM = 4	; where this block was set up (checked by the warm start)
   112                          D_HIMEM = 8	; HIMEM as given (last usable byte)
   113                          D_MEMTOP = 12	; HIMEM+1, even: the variable table grows down from here
   114                          D_PRGEND = 16	; the zero word that ends the program
   115                          D_VARBOT = 20	; bottom of the variable table
   116                          D_STRBOT = 24	; string heap: start
   117                          D_STRTOP = 28	; string heap: next free byte
   118                          D_TMPPTR = 32	; temporary strings: grow down from VARBOT, reset every statement
   119                          D_GARBAGE = 36	; bytes of dead strings in the heap
   120                          D_CURLIN = 40	; line being run (D_DIRBUF for a direct command)
   121                          D_STMT = 44	; start of the statement being run
   122                          D_CSP = 48	; control stack pointer (grows down)
   123                          D_DATLIN = 52	; READ position: line,
   124                          D_DATPTR = 56	; and text pointer
   125                          D_CONTLIN = 60	; CONT: line,
   126                          D_CONTPTR = 64	; and text pointer (0 = can't continue)
   127                          D_GCROOT = 68	; garbage collection: one more string pointer to update
   128                          D_FORVAR = 72	; FOR: variable address
   129                          D_INSAVE = 76	; INPUT: start of the statement, to redo it
   130                          D_SWDEFP = 80	; SWITCH: DEFAULT text pointer (0 = none),
   131                          D_SWDEFL = 84	; and line
   132                          D_SLIF = 88	; .b running the THEN part of a one line IF
   133                          D_TRACE = 89	; .b TRON
   134                          D_DATIN = 90	; .b READ: 0 = find a DATA statement, 1 = at its first item, 2 = after an item
   135                          D_FORKIND = 92	; .w FOR: variable kind
   136                          D_NAMELEN = 94	; .w name just parsed
   137                          D_NAME = 96	; 32 bytes
   138                          D_VA = 128	; value accumulator (16 bytes)
   139                          D_VB = 144	; left operand
   140                          D_VC = 160	; scratch value
   141                          D_VZERO = 176	; 16 zero bytes: the value of a missing array element
   142                          D_SWVAL = 192	; SWITCH value
   143                          D_FORLIM = 208	; FOR limit
   144                          D_FORSTEP = 224	; FOR step
   145                          D_WORK = 240	; 8 bytes
   146                          D_NUMBUF = 256	; 64 bytes: number to text
   147                          D_SCRATCH = 320	; 64 bytes: text to number
   148                          D_WORD = 384	; 64 bytes: keyword being crunched
   149                          D_GARG = 448	; 8 longs: graphics statement arguments
   150                          D_GCNT = 480	; .w how many
   151                          D_GRCOLOR = 482	; .w GRCOLOR
   152                          D_GW = 484	; .w screen width in pixels
   153                          D_GH = 486	; .w height
   154                          D_GROW = 488	; .w bytes per row
   155                          D_GDEEP = 490	; .b 1 = 4096 colors (2 bytes per pixel)
   156                          D_SPRAREA = 492	; the sprite area: its start,
   157                          D_SPRLEN = 496	; and length
   158                          D_PMLO = 500	; ?Protected memory: what's in the way, from,
   159                          D_PMHI = 504	; to,
   160                          D_PMWHAT = 508	; and its name
   161                          D_INBUF = 512	; 256 bytes: input line
   162                          D_ONERR = 1800	; ON ERROR GOTO line
   163                          D_ERRLIN = 1804	; the line (pointer) of the last trapped error
   164                          D_ERRSTMT = 1808	; and its statement
   165                          D_FNFRAME = 1812	; the innermost FN call's parameters (0 = none)
   166                          D_UFMT = 1816	; PRINT USING: the format,
   167                          D_UFLEN = 1820	; its length,
   168                          D_UPOS = 1824	; where we are in it
   169                          D_ERRNUM = 1828	; ERR
   170                          D_ERRLINE = 1832	; ERL
   171                          D_ERRCODE = 1836	; .w the error (our number)
   172                          D_ONERRF = 1838	; .b ON ERROR is set
   173                          D_INERR = 1839	; .b running an error handler
   174                          D_UNL = 1840	; .b PRINT USING: no new line at the end
   175                          D_UTYPE = 1841	; .b field: 1 number, 2 !, 3 \ \, 4 &
   176                          D_UBEF = 1842	; .w positions before the point
   177                          D_UDIG = 1844	; .w # positions before the point
   178                          D_UDEC = 1846	; .w digits after the point
   179                          D_UPT = 1848	; .b there is a point
   180                          D_UCOMMA = 1849	; .b commas
   181                          D_UPLUS = 1850	; .b leading +
   182                          D_UTRAIL = 1851	; .b trailing sign: 1 -, 2 +
   183                          D_USTAR = 1852	; .b ** fill
   184                          D_UDOLLAR = 1853	; .b $
   185                          D_UEXP = 1854	; .b ^^^^
   186                          D_UWID = 1856	; .w \ \ width
   187                          D_RNEW = 1860	; RENUM: new first number,
   188                          D_RFROM = 1864	; from this old line,
   189                          D_RSTEP = 1868	; step
   190                          D_LBLCNT = 1872	; .w labels in the cache
   191                          D_LBLOK = 1874	; .b 0 = no cache, 1 = all labels in it, 2 = too many for it
   192                          D_STMTSP = 1876	; the stack pointer each statement starts with
   193                          D_TMPBASE = 1880	; temporary strings start here (0 = at VARBOT)
   194                          D_GCFLOOR = 1884	; garbage collection leaves the heap below this alone (0 = none)
   195                          D_CALLFR = 1888	; the innermost multi-line FN/PROC call's frame (0 = none)
   196                          D_PGROW = 1892	; .w HELP's pager: rows since the last pause
   197                          D_GRAD = 1894	; .b drawing a gradient: pset works out each pixel's color
   198                          D_GDX = 1896	; gradient: the change along x (fixed point, 4096 = 1)
   199                          D_GDY = 1898	; .w and along y
   200                          D_GMIN = 1924	; the value at the start color (64 bits)
   201                          D_GRANGE = 1932	; from there to the end color (64 bits)
   202                          D_ECX = 1940	; big ellipses: the middle x (a float, 10 bytes),
   203                          D_ECY = 1952	; the middle y,
   204                          D_EA = 1964	; half the width,
   205                          D_EB = 1976	; half the height,
   206                          D_ET = 1988	; and a scratch value
   207                          D_OUTPTR = 2000	; when not 0, putc writes here instead (MLIST)
   208                          D_INGP = 2004	; INGEST: where it is in the text,
   209                          D_INGN = 2008	; lines taken in,
   210                          D_INGL = 2012	; and the text line it's on
   211                          D_FREF = 2016	; 8 bytes: files #1-#8: the ProDOS ref_num (0 = not open)
   212                          D_FMODE = 2024	; 8 bytes: 0 closed, 1 INPUT, 2 OUTPUT or APPEND; bit 7 (INPUT):
   213                          					; the last line ended with a CR (a LF next is skipped)
   214                          D_FCOL = 2032	; 8 bytes: the column PRINT # is at in each file (stops at 255)
   215                          D_FOUT = 2040	; .b putc writes to this file (1-8; PRINT #, WRITE #), 0 = screen
   216                          D_LSREF = 2041	; .b LOADTEXT's file (its ref_num) while it reads it, else 0
   217                          D_EDP = 2042	; EDIT: where it is in the edited text (0 = not taking it in)
   218                          D_PMSND = 2046	; .w ?Protected memory by a sound: its number
   219                          D_SNDLINE = 1900	; ON SOUND GOSUB: the line,
   220                          D_SNDV = 1904	; .w the voice whose end called it (-1: none yet; VOICEEND),
   221                          D_SNDF = 1906	; .b ON SOUND is set,
   222                          D_SNDIN = 1907	; .b its handler is running (no other event until it RETURNs)
   223                          D_GSHIFT = 1908	; .w shift that brings the range under 65536
   224                          D_GRNG16 = 1910	; .w the range shifted
   225                          D_GC1 = 1912	; 3 bytes: the start color's red, green, blue
   226                          D_GDR = 1916	; .w end - start: red
   227                          D_GDG = 1918	; .w green
   228                          D_GDB = 1920	; .w blue
   229                          D_NODITHER = 1922	; .b DITHER 0 (zero, the start: gradients are dithered)
   230                          D_CRUNCH = 768	; 512 bytes: crunched program line
   231                          D_DIRBUF = 1280	; a direct command as a line: length, $ffff, text, then a zero word
   232                          D_CSTBOT = 2048	; control stack
   233                          D_CSTTOP = 10240
   234                          D_LBLTAB = 10240	; label cache: LBLMAX entries of LB_SIZE
   235                          D_SIZE = 16384	; the program starts here
   236                          
   237                          ; label cache entries (built when a label is first looked up, dropped when the program
   238                          ; or the variables are cleared)
   239                          LB_NAME = 0	; the name, in the program text (after the *)
   240                          LB_LINE = 4	; the line it starts
   241                          LB_HASH = 8	; .w
   242                          LB_LEN = 10	; .w
   243                          LB_SIZE = 12
   244                          LBLMAX = (D_SIZE-D_LBLTAB)/LB_SIZE
   245                          
   246                          MAXLINE = 500	; crunched line length limit
   247                          
   248                          ; an FN call's parameters, on the stack: entries are laid out like variables
   249                          FN_PREV = 0	; the call outside this one
   250                          FN_CNT = 4	; .w parameters
   251                          FN_KIND = 6	; .w the function's kind
   252                          FN_CALLER = 8	; the caller's text pointer
   253                          FN_EXPR = 12	; the definition's expression
   254                          FN_ENT = 16
   255                          FN_ESIZE = 56	; size.l, kind.b, namelen.b, name (32), data (16)
   256                          FN_MAX = 8
   257                          FN_SIZE = FN_ENT+FN_MAX*FN_ESIZE
   258                          
   259                          ; a program line: length.w (whole line, even), number.l, the crunched text, a zero
   260                          LNUM = 2	; offset of the line number
   261                          LH = 6	; offset of the text
   262                          DIRECT = $ffffffff	; the line number of a direct command
   263                          
   264                          ; values: a 16 byte block. +0 type.w, +4 data: int64 (hi.l, lo.l), 80 bit float (Intel
   265                          ; byte order, 10 bytes), or string (pointer.l, length.l)
   266                          T_INT = 1
   267                          T_FLT = 2
   268                          T_STR = 3
   269                          
   270                          ; variable kinds (the suffix): %, &, none, $. Bit 7 set = array
   271                          K_INT = 1	; 32 bit integer (4 bytes)
   272                          K_LONG = 2	; 64 bit integer (8 bytes)
   273                          K_FLT = 3	; 80 bit float (10 bytes)
   274                          K_STR = 4	; string descriptor: pointer.l, length.l (8 bytes)
   275                          
   276                          ; variable table entry: size.l, kind.b, namelen.b, name (padded to even), data
   277                          ; array data: ndims.w, count.l * ndims, elements
   278                          ; string heap block: owner.l (the descriptor), length.l, the characters (padded to even)
   279                          
   280                          ; control stack frames
   281                          FRAME = 52
   282                          F_FOR = 1
   283                          F_GOSUB = 2
   284                          F_WHILE = 3
   285                          F_REPEAT = 4
   286                          F_CALL = 5	; a multi-line FN/PROC is running (RETURN, NEXT, FOR stop here)
   287                          FR_TYPE = 0	; .w
   288                          FR_KIND = 2	; .w FOR: variable kind
   289                          FR_VAR = 4	; FOR: variable address
   290                          FR_LINE = 8
   291                          FR_TEXT = 12
   292                          FR_LIMIT = 16	; FOR: limit value (16)
   293                          FR_STEP = 32	; FOR: step value (16)
   294                          FR_SLIF = 48	; .b
   295                          
   296                          ; operators for binop
   297                          OP_ADD = 1
   298                          OP_SUB = 2
   299                          OP_MUL = 3
   300                          OP_DIV = 4
   301                          OP_IDIV = 5
   302                          OP_MOD = 6
   303                          OP_POW = 7
   304                          OP_AND = 8
   305                          OP_OR = 9
   306                          OP_XOR = 10
   307                          OP_REL = 16	; relational: OP_REL + mask of 1 = equal, 2 = less, 4 = greater
   308                          OP_EQ = OP_REL+1
   309                          OP_LT = OP_REL+2
   310                          OP_LE = OP_REL+3
   311                          OP_GT = OP_REL+4
   312                          OP_GE = OP_REL+5
   313                          OP_NE = OP_REL+6
   314                          
   315                          ; error numbers (index into errmsgs)
   316                          E_SN = 0	; syntax
   317                          E_OM = 1	; out of memory
   318                          E_US = 2	; undefined statement (line)
   319                          E_TM = 3	; type mismatch
   320                          E_OV = 4	; overflow
   321                          E_DZ = 5	; division by zero
   322                          E_FC = 6	; illegal function call
   323                          E_NF = 7	; NEXT without FOR
   324                          E_RG = 8	; RETURN without GOSUB
   325                          E_OD = 9	; out of data
   326                          E_BS = 10	; bad subscript
   327                          E_DD = 11	; redimensioned array
   328                          E_LS = 12	; string too long
   329                          E_CN = 13	; can't continue
   330                          E_ST = 14	; formula too complex
   331                          E_WW = 15	; WEND without WHILE
   332                          E_UR = 16	; UNTIL without REPEAT
   333                          E_WH = 17	; WHILE without WEND
   334                          E_IF = 18	; IF without ENDIF
   335                          E_SW = 19	; SWITCH without ENDSWITCH
   336                          E_LL = 20	; line too long
   337                          E_UF = 21	; undefined function
   338                          E_RW = 22	; RESUME without error
   339                          E_UP = 23	; unprintable error (ERROR n with a number BASIC doesn't use)
   340                          E_ID = 24	; illegal direct
   341                          E_UL = 25	; undefined label
   342                          E_AN = 26	; array not dimensioned
   343                          E_DF = 27	; DEF without END FN/END PROC
   344                          E_EF = 28	; END FN without RETURN
   345                          E_EP = 29	; END PROC without PROC
   346                          E_NP = 30	; not a packed program (or a damaged one)
   347                          E_PV = 31	; packed by a different version of BASIC
   348                          E_BN = 32	; bad file number (not 1-8, or not open)
   349                          E_FNF = 33	; file not found
   350                          E_BM = 34	; bad file mode (INPUT # from an output file, ...)
   351                          E_AO = 35	; file already open
   352                          E_IO = 36	; device I/O error (and any other ProDOS error)
   353                          E_FE = 37	; file already exists
   354                          E_DK = 38	; disk full
   355                          E_IE = 39	; input past end
   356                          E_NM = 40	; bad file name
   357                          E_TF = 41	; too many files
   358                          E_DU = 42	; device unavailable
   359                          E_PD = 43	; permission denied
   360                          E_PN = 44	; path not found
   361                          E_PM = 45	; protected memory (D_PMWHAT, D_PMLO, D_PMHI say what)
   362                          E_LAST = 45	; the last error number
   363                          
   364                          ; ---------------------------------------------------------------- tokens
   365                          
   366                          TK_END = $80	; statements, in the order of stmttab
   367                          TK_FOR = $81
   368                          TK_NEXT = $82
   369                          TK_DATA = $83
   370                          TK_INPUT = $84
   371                          TK_DIM = $85
   372                          TK_READ = $86
   373                          TK_LET = $87
   374                          TK_GOTO = $88
   375                          TK_RUN = $89
   376                          TK_IF = $8a
   377                          TK_RESTORE = $8b
   378                          TK_GOSUB = $8c
   379                          TK_RETURN = $8d
   380                          TK_REM = $8e
   381                          TK_STOP = $8f
   382                          TK_ON = $90
   383                          TK_POKE = $91
   384                          TK_PRINT = $92
   385                          TK_CONT = $93
   386                          TK_LIST = $94
   387                          TK_CLEAR = $95
   388                          TK_NEW = $96
   389                          TK_CLS = $97
   390                          TK_LOCATE = $98
   391                          TK_COLOR = $99
   392                          TK_WHILE = $9a
   393                          TK_WEND = $9b
   394                          TK_REPEAT = $9c
   395                          TK_UNTIL = $9d
   396                          TK_SWITCH = $9e
   397                          TK_CASE = $9f
   398                          TK_DEFAULT = $a0
   399                          TK_ENDSWITCH = $a1
   400                          TK_ELSE = $a2
   401                          TK_ENDIF = $a3
   402                          TK_CALL = $a4
   403                          TK_MONITOR = $a5
   404                          TK_BYE = $a6
   405                          TK_DELETE = $a7
   406                          TK_RANDOMIZE = $a8
   407                          TK_TRON = $a9
   408                          TK_TROFF = $aa
   409                          TK_LINE = $ab
   410                          TK_APOS = $ac	; ' (a REM)
   411                          TK_LOMEM = $ad
   412                          TK_HIMEM = $ae
   413                          TK_GR = $af
   414                          TK_TEXT = $b0
   415                          TK_GRCLS = $b1
   416                          TK_PLOT = $b2
   417                          TK_GRCOLOR = $b3
   418                          TK_RECTANGLE = $b4
   419                          TK_CIRCLE = $b5
   420                          TK_FILLRECT = $b6
   421                          TK_FILLCIRCLE = $b7
   422                          TK_DEF = $b8
   423                          TK_SWAP = $b9
   424                          TK_RENUM = $ba
   425                          TK_RESUME = $bb
   426                          TK_ERROR = $bc
   427                          TK_ELSEIF = $bd
   428                          TK_LABELS = $be
   429                          TK_ARRAYS = $bf
   430                          TK_PROC = $c0
   431                          TK_LASTST = $c0	; last statement token
   432                          TK_THEN = $c1	; other keywords
   433                          TK_TO = $c2
   434                          TK_STEP = $c3
   435                          TK_AND = $c4
   436                          TK_OR = $c5
   437                          TK_XOR = $c6
   438                          TK_NOT = $c7
   439                          TK_MOD = $c8
   440                          TK_TAB = $c9
   441                          TK_SPC = $ca
   442                          TK_USING = $cb
   443                          TK_FN = $cc
   444                          TK_FIRSTFN = $cd	; functions, in the order of fntab
   445                          TK_EXT = $ff	; a two byte token: $ff, then TX_... (1-32, so it never
   446                          					; looks like another token, a quote, a colon or an end of line)
   447                          TX_TIMEGET = 1	; the statement
   448                          TX_FIRSTFN = 2	; then functions, in the order of fntab2
   449                          TX_LASTFN = 11
   450                          TX_HELP = 12	; a statement
   451                          TX_PACK = 13	; a statement
   452                          TX_UNPACK = 14	; a statement
   453                          TX_GRADRECT = 15	; a statement
   454                          TX_GRADCIRCLE = 16	; a statement
   455                          TX_DITHER = 17	; a statement
   456                          TX_DRAWTEXT = 18	; a statement
   457                          TX_TEXTWIDTH = 19	; a function
   458                          TX_MLIST = 20	; a statement
   459                          TX_INGEST = 21	; a statement
   460                          TX_OPEN = 22	; statements: files (OPEN ... RMDIR, in the order of fsttab)
   461                          TX_CLOSE = 23
   462                          TX_WRITE = 24
   463                          TX_KILL = 25
   464                          TX_NAME = 26
   465                          TX_PREFIX = 27
   466                          TX_CATALOG = 28
   467                          TX_FILER = 29
   468                          TX_MKDIR = 30
   469                          TX_RMDIR = 31
   470                          TX_SLEEP = 32	; a statement (32: a space, never a quote, colon or token)
   471                          ; the sprites: 33, then 35-54 (34 is a quote: never used, a dummy in kwtab2). Up to 57:
   472                          ; never a quote, a colon, a zero or a token, so the scanners that step over a line byte by
   473                          ; byte (skipstmt and the rest) aren't fooled
   474                          TX_SPRITES = 33	; a statement
   475                          TX_SPRITE = 35	; statements, in the order of sprstab
   476                          TX_LOADSHAPES = 44
   477                          TX_SAVESHAPES = 45
   478                          TX_FRAME = 49
   479                          TX_SHAPESIZE = 50	; functions, in the order of sprftab
   480                          TX_TICKS = 54
   481                          ; the tiles: 55-57, then 59 up (58 is a colon: a dummy in kwtab2). Codes from 59 to 127
   482                          ; are as safe as 35-57: the byte by byte scanners only look for a zero, a quote, a colon
   483                          ; and tokens ($80 up), and look for * and digits only where a statement or a jump target
   484                          ; starts, never right after $FF
   485                          TX_TILES = 55	; statements, in sprstab too
   486                          TX_LOADTILES = 57
   487                          TX_LOADMAP = 62
   488                          TX_SAVEMAP = 63
   489                          TX_TILE = 64	; a statement, and a function: TILE(x, y)
   490                          TX_TILEKEY = 68	; a statement
   491                          TX_TILEAT = 69	; a function
   492                          ; the sound: statements 70-91 (SOUND only in ON SOUND GOSUB), functions 92-97. SOUNDRATE
   493                          ; and VOICEREG are functions too (sprftab at their codes)
   494                          TX_SOUNDS = 70
   495                          TX_LOADSOUND = 71
   496                          TX_SAVESOUND = 72
   497                          TX_SOUNDRATE = 75
   498                          TX_VOICEREG = 86
   499                          TX_SOUND = 91
   500                          TX_SNDLAST = 97	; the last two byte token
   501                          
   502                          ; PACK/UNPACK: a packed program starts with "IMLBPROG", then this (change it whenever
   503                          ; keywords are renumbered, so a pack from an older BASIC isn't misread), the length of
   504                          ; the lines and their checksum, then the lines as they are stored
   505                          PACKVER = 4	; (2: the sprite keywords, 3: the tiles, 4: the sound. Older packs unpack)
   506                          PK_HDR = 20	; header size
   507                          TK_MID = TK_FIRSTFN+27
   508                          TK_ERR = TK_FIRSTFN+38	; (ON ERR GOTO: ON ERROR GOTO, as Applesoft's ONERR)
   509                          TK_EOF = $f7
   510                          TK_LOF = $f8
   511                          TK_SAVE = $f9	; statements after the functions (newstmt checks for them)
   512                          TK_LOAD = $fa
   513                          TK_SAVETEXT = $fb
   514                          TK_LOADTEXT = $fc
   515                          TK_EDIT = $fd
   516                          TK_BEEP = $fe
   517                          TK_LASTFN = $f8
   518                          
   519                          ; the sprites (from the sprites section)
   520                          SPR_AREA = $170000	; the default sprite area
   521                          SPR_LEN = $8000
   522                          SPMAGIC = $53485055	; "SHPU" (SHPS before the tiles, SHPT before the sound: an
   523                          SH_START = 4
   524                          SH_LEN = 8
   525                          SH_FLOOR = 12
   526                          SH_FREE = 16
   527                          SH_RAISE = 20	; .l the floor raised by things at an address (0: not)
   528                          SH_OFREE = 24	; .l SHAPECLEAR: where the used part started before
   529                          SH_TAB = 32
   530                          SH_REC = 34
   531                          SH_DIR = 1168
   532                          SH_LAY = 3216	; the tile layer's parameter block (24 bytes, little endian)
   533                          SH_TCNT = 3240	; .l how many tiles the tile set has (0: no tile set)
   534                          SH_MSZ = 3244	; .l the tile size LOADMAP's file gave (for SAVEMAP), or 0
   535                          SH_SDIR = 3248	; .l the sound directory (0: none yet)
   536                          SH_SIZE = 3252
   537                          NSND = 256	; sounds 0-255: their directory entries (BASIC's byte order)
   538                          SD_ADDR = 0	; .l the first sample (0: no sound)
   539                          SD_LEN = 4	; .l how many samples
   540                          SD_LS = 8	; .l the loop's first sample
   541                          SD_LE = 12	; .l the sample after the loop (0: no loop)
   542                          SD_RATE = 16	; .w samples a second
   543                          SD_AREA = 18	; .b 1: its memory is in the area (it may be reused)
   544                          SD_SIZE = 20
   545                          NSPR = 63
   546                          SR_SIZE = 18
   547                          SPRMAXF = 2+64*(14+2048)	; the biggest sprite table file
   548                          SPRMINF = 2+14+128	; the smallest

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
     1                          font = $1c0000 + $1d00
     2                          fontend = $1c0000 + $20c0
     3                          dataend = $1c0000 + $20c0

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
    35  0192 20a792             	jsr mliclose0			; (files left open before a reset)
    36  0195 20ec0c             	jsr do_new
    37  0198 2008ac             	jsr sx_cold			; (the sprite area empty)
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
    59  01e2 204aa3             	jsr edmemtop
    60  01e5 200c0d             	jsr clear_all
    61  01e8 20dc02             +	jsr checkprog			; the program could have been changed from outside
    62  01eb f02a               	beq @same
    63  01ed 20500e             	jsr pstr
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
   281  042c 20500e             	jsr pstr
   282  042f 494d4c2042415349...	!tx "IML BASIC 65816 1.0",13,0
   283  0444 205b04             	jsr fre
   284  0447 20290f             	jsr pint
   285  044a 20500e             	jsr pstr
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
   327  0498 20460e             	jsr col0
   328  049b 20500e             	jsr pstr
   329  049e 52656164790d00     	!tx "Ready",13,0
   330                          main:
   331  04a5 a2ffdf             	ldx #STACKTOP
   332  04a8 9a                 	txs
   333  04a9 207d05             	jsr toplevel
   334  04ac a01400             	ldy #D_VARBOT
   335  04af 205b02             	jsr cr_geta0
   336  04b2 a02000             	ldy #D_TMPPTR
   337  04b5 205002             	jsr cr_puta0
   338  04b8 204c0f             	jsr inputline
   339  04bb 30e8               	bmi main			; Ctrl-Z
   340  04bd a5208534a5228536   	+MOV32 a0, a5
   341  04c5 20ed0f             	jsr peek
   342  04c8 f0db               	beq main
   343  04ca c93000             	cmp #'0'
   344  04cd 9005               	bcc @direct
   345  04cf c93a00             	cmp #'9'+1
   346  04d2 9065               	bcc @number
   347                          @direct:
   348  04d4 18a5386906058524...	+LEAD D_DIRBUF+LH, a1
   349  04e3 205411             	jsr crunch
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
   378  0536 4c851c             	jmp newstmt
   379                          
   380                          @number:
   381  0539 20b505             	jsr linenum
   382  053c a500851ca502851e   	+MOV32 d0, d7
   383  0544 20da0f             	jsr skipsp
   384  0547 18a5386900038524...	+LEAD D_CRUNCH, a1
   385  0556 205411             	jsr crunch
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
   424  05b5 20ed0f             	jsr peek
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
   454  0627 a900004c691f       	+ERROR E_SN
   455                          @e:
   456  062d 60                 	rts
   457                          
   458                          ; a line number or a *label at A5 -> D0 = the line number. keeps D2-D7 (and A0-A2)
   459                          jumpline:
   460  062e 20ed0f             	jsr peek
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
   472  065a 205210             	jsr cr_islab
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
   498  069b a919004c691f       	+ERROR E_UL
   499                          @sn:
   500  06a1 a900004c691f       	+ERROR E_SN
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
   644  07c1 205210             	jsr cr_islab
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
   801  092d 20ca0e             	jsr putn
   802  0930 206a0a             	jsr cr_kind
   803  0933 bd7c0a             	lda cr_sfx,x
   804  0936 29ff00             	and #$ff
   805  0939 f003               	beq +
   806  093b 203b0e             	jsr cr_putca
   807  093e a92800             +	lda #'('
   808  0941 203b0e             	jsr cr_putca
   809  0944 a51c8520a51e8522   	+MOV32 d7, a0
   810  094c 20773a             	jsr vardata			; A1 = ndims.w, counts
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
   832  0997 20290f             	jsr pint
   833  099a 688504688506       	+POP32 d1
   834  09a0 a5188500a51a8502   	+MOV32 d6, d0
   835  09a8 20cf79             	jsr mul32lo
   836  09ab a5008518a502851a   	+MOV32 d0, d6
   837  09b3 a50c               	lda d3
   838  09b5 f006               	beq +
   839  09b7 a92c00             	lda #','
   840  09ba 203b0e             	jsr cr_putca
   841  09bd c60c               +	dec d3
   842  09bf 10ac               	bpl @d
   843  09c1 a92900             	lda #')'
   844  09c4 203b0e             	jsr cr_putca
   845  09c7 20380e             -	jsr space
   846  09ca af14fc1b           	lda IO_CON_CURSORH
   847  09ce 29ff00             	and #$ff
   848  09d1 c91800             	cmp #24
   849  09d4 90f1               	bcc -
   850  09d6 64006402           	+CLR32 d0
   851  09da a5188504a51a8506   	+MOV32 d6, d1
   852  09e2 20290f             	jsr pint
   853  09e5 20500e             	jsr pstr
   854  09e8 20656c656d656e74...	!tx " elements, ",0
   855  09f4 206a0a             	jsr cr_kind			; bytes: elements * size + the header
   856  09f7 bd973a             	lda ksize,x
   857  09fa 29ff00             	and #$ff
   858  09fd 8504               	sta d1
   859  09ff 6406               	stz d1+2
   860  0a01 a5188500a51a8502   	+MOV32 d6, d0
   861  0a09 20cf79             	jsr mul32lo
   862  0a0c d402d400           	+PUSH32 d0			; (vardata changes D0)
   863  0a10 a51c8520a51e8522   	+MOV32 d7, a0
   864  0a18 20773a             	jsr vardata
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
   886  0a53 20290f             	jsr pint
   887  0a56 20500e             	jsr pstr
   888  0a59 2062797465730d00   	!tx " bytes",13,0
   889  0a61 20fa1b             	jsr brkkey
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
   922  0ab4 203b0e             	jsr cr_putca
   923  0ab7 a5188520a51a8522   	+MOV32 d6, a0
   924  0abf a5088504a50a8506   	+MOV32 d2, d1
   925  0ac7 20ca0e             	jsr putn
   926  0aca 20380e             -	jsr space			; the line number in column 20 (or after a space)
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
   940  0af2 20290f             	jsr pint
   941  0af5 a5188528a51a852a   	+MOV32 d6, a2
   942  0afd 20a706             	jsr lblfind			; the one a jump would go to
   943  0b00 a522c51ed004a520...	+CMP32 d7, a0
   944  0b0a f01b               	beq +
   945  0b0c 20500e             	jsr pstr
   946  0b0f 2020286475706c69...	!tx "  (duplicate: not used)",0
   947  0b27 20330e             +	jsr crlf
   948  0b2a 20fa1b             	jsr brkkey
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
  1091  0c71 a901004c691f       	+ERROR E_OM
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
  1167  0d0c 20e3ab             	jsr sx_clear			; (the sprites hidden and off)
  1168  0d0f 20bdae             	jsr sx_sndclear			; (the voices stopped, ON SOUND off)
  1169  0d12 201395             	jsr closeall
  1170  0d15 a00c00             	ldy #D_MEMTOP
  1171  0d18 205b02             	jsr cr_geta0
  1172  0d1b a01400             	ldy #D_VARBOT
  1173  0d1e 205002             	jsr cr_puta0
  1174  0d21 a02000             	ldy #D_TMPPTR
  1175  0d24 205002             	jsr cr_puta0
  1176  0d27 20770c             	jsr cr_pe2
  1177  0d2a a5248520a5268522   	+MOV32 a1, a0
  1178  0d32 a01800             	ldy #D_STRBOT
  1179  0d35 205002             	jsr cr_puta0
  1180  0d38 a01c00             	ldy #D_STRTOP
  1181  0d3b 205002             	jsr cr_puta0
  1182  0d3e a02400             	ldy #D_GARBAGE
  1183  0d41 206602             	jsr cr_sty0
  1184  0d44 a04400             	ldy #D_GCROOT
  1185  0d47 206602             	jsr cr_sty0
  1186  0d4a a02e07             	ldy #D_ONERRF			; and D_INERR
  1187  0d4d a90000             	lda #0
  1188  0d50 9738               	sta [a6],y
  1189  0d52 a05207e220a90097...	+CLRDB D_LBLOK
  1190  0d5d 203e02             	jsr cr_cspinit
  1191  0d60 18a5386900408520...	+LEAD D_SIZE, a0
  1192                          	; fall into restore_at
  1193                          
  1194                          ; RESTORE to the line at A0
  1195                          restore_at:
  1196  0d6f a03400             	ldy #D_DATLIN
  1197  0d72 205002             	jsr cr_puta0
  1198  0d75 18a5206906008520...	+ADDI32 LH, a0
  1199  0d84 a03800             	ldy #D_DATPTR
  1200  0d87 205002             	jsr cr_puta0
  1201  0d8a a05a00e220a90097...	+CLRDB D_DATIN
  1202  0d95 60                 	rts
  1203                          
  1204                          ; ---------------------------------------------------------------- console
  1205                          
  1206                          ; print D0.B. keeps all registers
  1207                          putc:
  1208  0d96 a0d007             	ldy #D_OUTPTR
  1209  0d99 b738               	lda [a6],y
  1210  0d9b c8                 	iny
  1211  0d9c c8                 	iny
  1212  0d9d 1738               	ora [a6],y
  1213  0d9f d067               	bne @mem
  1214  0da1 a0f807b73829ff00   	+LDDB D_FOUT
  1215  0da9 d00f               	bne @file
  1216  0dab e220               	+A8
  1217  0dad a500               	lda d0
  1218  0daf 8f12fc1b           	sta IO_CON_CHAROUT
  1219  0db3 8f13fc1b           	sta IO_CON_REGISTER
  1220  0db7 c220               	+A16
  1221  0db9 60                 	rts
  1222                          @file:
  1223  0dba da                 	phx
  1224  0dbb d402d400           	+PUSH32 d0
  1225  0dbf d40ad408           	+PUSH32 d2
  1226  0dc3 d40ed40c           	+PUSH32 d3
  1227  0dc7 d422d420           	+PUSH32 a0
  1228  0dcb 3a                 	dec
  1229  0dcc 850c               	sta d3
  1230  0dce 640e               	stz d3+2
  1231  0dd0 a500               	lda d0
  1232  0dd2 e220               	+A8
  1233  0dd4 8fe00f00           	sta+3 FBYTE
  1234  0dd8 c220               	+A16
  1235  0dda a9e00f8520a90000...	+LDI32 FBYTE, a0
  1236  0de4 a90100             	lda #1
  1237  0de7 8508               	sta d2
  1238  0de9 640a               	stz d2+2
  1239  0deb 204195             	jsr fwrite
  1240  0dee 688520688522       	+POP32 a0
  1241  0df4 68850c68850e       	+POP32 d3
  1242  0dfa 68850868850a       	+POP32 d2
  1243  0e00 688500688502       	+POP32 d0
  1244  0e06 fa                 	plx
  1245  0e07 60                 	rts
  1246                          @mem:
  1247  0e08 d422d420           	+PUSH32 a0
  1248  0e0c a0d007             	ldy #D_OUTPTR
  1249  0e0f 205b02             	jsr cr_geta0
  1250  0e12 e220               	+A8
  1251  0e14 a500               	lda d0
  1252  0e16 c90d               	cmp #13
  1253  0e18 d002               	bne +
  1254  0e1a a90a               	lda #10				; lines end with a line feed in memory
  1255  0e1c 8720               +	sta [a0]
  1256  0e1e c220               	+A16
  1257  0e20 e620d002e622       	+INC32 a0
  1258  0e26 a0d007             	ldy #D_OUTPTR
  1259  0e29 205002             	jsr cr_puta0
  1260  0e2c 688520688522       	+POP32 a0
  1261  0e32 60                 	rts
  1262                          
  1263                          crlf:
  1264  0e33 a90d00             	lda #13
  1265  0e36 8003               	bra cr_putca
  1266                          
  1267                          space:
  1268  0e38 a92000             	lda #' '
  1269                          	; fall into cr_putca
  1270                          
  1271                          ; print A.B. keeps all the pseudo registers (and X)
  1272                          cr_putca:
  1273  0e3b d400               	pei (d0)
  1274  0e3d 8500               	sta d0
  1275  0e3f 20960d             	jsr putc
  1276  0e42 68                 	pla
  1277  0e43 8500               	sta d0
  1278  0e45 60                 	rts
  1279                          
  1280                          ; start a new line unless the cursor is at the left edge
  1281                          col0:
  1282  0e46 af14fc1b           	lda IO_CON_CURSORH
  1283  0e4a 29ff00             	and #$ff
  1284  0e4d d0e4               	bne crlf
  1285  0e4f 60                 	rts
  1286                          
  1287                          ; print the zero terminated string after the call. keeps all registers
  1288                          pstr:
  1289  0e50 a301               	lda 1,s				; the JSR's last byte
  1290  0e52 aa                 	tax
  1291  0e53 e8                 -	inx
  1292  0e54 bd0000             	lda+2 0,x			; (DB = the code bank)
  1293  0e57 29ff00             	and #$ff
  1294  0e5a f005               	beq +
  1295  0e5c 203b0e             	jsr cr_putca
  1296  0e5f 80f2               	bra -
  1297  0e61 8a                 +	txa				; return after the zero
  1298  0e62 8301               	sta 1,s
  1299  0e64 60                 	rts
  1300                          
  1301                          ; is putc writing to a file (D_FOUT, and D_OUTPTR is 0)? carry set if so, A = the file
  1302                          ; index
  1303                          cr_tofile:
  1304  0e65 a0d007b738c8c817...	+TSTD32 D_OUTPTR
  1305  0e6e d00d               	bne @no
  1306  0e70 a0f807b73829ff00   	+LDDB D_FOUT
  1307  0e78 f003               	beq @no
  1308  0e7a 3a                 	dec
  1309  0e7b 38                 	sec
  1310  0e7c 60                 	rts
  1311                          @no:
  1312  0e7d 18                 	clc
  1313  0e7e 60                 	rts
  1314                          
  1315                          ; print the zero terminated string at A0. keeps all registers
  1316                          puts:
  1317  0e7f 20650e             	jsr cr_tofile			; to a file: in one WRITE
  1318  0e82 9033               	bcc @c
  1319  0e84 d402d400           	+PUSH32 d0
  1320  0e88 d406d404           	+PUSH32 d1
  1321  0e8c d422d420           	+PUSH32 a0
  1322  0e90 a00000             	ldy #0
  1323  0e93 b720               -	lda [a0],y
  1324  0e95 29ff00             	and #$ff
  1325  0e98 f003               	beq +
  1326  0e9a c8                 	iny
  1327  0e9b 80f6               	bra -
  1328  0e9d 8404               +	sty d1
  1329  0e9f 6406               	stz d1+2
  1330  0ea1 20ca0e             	jsr putn
  1331  0ea4 688520688522       	+POP32 a0
  1332  0eaa 688504688506       	+POP32 d1
  1333  0eb0 688500688502       	+POP32 d0
  1334  0eb6 60                 	rts
  1335                          @c:
  1336  0eb7 a00000             	ldy #0
  1337  0eba b720               -	lda [a0],y
  1338  0ebc 29ff00             	and #$ff
  1339  0ebf f008               	beq +
  1340  0ec1 5a                 	phy
  1341  0ec2 203b0e             	jsr cr_putca
  1342  0ec5 7a                 	ply
  1343  0ec6 c8                 	iny
  1344  0ec7 80f1               	bra -
  1345  0ec9 60                 +	rts
  1346                          
  1347                          ; print D1 bytes at A0 (-> A0 after them, D1 = 0)
  1348                          putn:
  1349  0eca a5040506           	+TST32 d1
  1350  0ece f058               	beq @r
  1351  0ed0 20650e             	jsr cr_tofile			; to a file: in one WRITE
  1352  0ed3 9035               	bcc @l
  1353  0ed5 d40ad408           	+PUSH32 d2
  1354  0ed9 d40ed40c           	+PUSH32 d3
  1355  0edd 850c               	sta d3
  1356  0edf 640e               	stz d3+2
  1357  0ee1 a5048508a506850a   	+MOV32 d1, d2
  1358  0ee9 204195             	jsr fwrite
  1359  0eec 18a52065048520a5...	+ADD32 d1, a0
  1360  0ef9 6404               	stz d1
  1361  0efb 6406               	stz d1+2
  1362  0efd 68850c68850e       	+POP32 d3
  1363  0f03 68850868850a       	+POP32 d2
  1364  0f09 60                 	rts
  1365                          @l:
  1366  0f0a a72029ff00         -	+GETC a0
  1367  0f0f 8500               	sta d0
  1368  0f11 20960d             	jsr putc
  1369  0f14 e620d002e622       	+INC32 a0
  1370  0f1a a504d002c606c604   	+DEC32 d1
  1371  0f22 a5040506           	+TST32 d1
  1372  0f26 d0e2               	bne -
  1373                          @r:
  1374  0f28 60                 	rts
  1375                          
  1376                          ; print D0:D1 as a signed decimal number
  1377                          pint:
  1378  0f29 202e7b             	jsr itoa
  1379  0f2c 4c7f0e             	jmp puts
  1380                          
  1381                          ; wait for a key -> D0 (Z set if it's 0)
  1382                          getkey:
  1383  0f2f af00fc1b           	lda IO_KEYQ_SIZE
  1384  0f33 29ff00             	and #$ff
  1385  0f36 f0f7               	beq getkey
  1386  0f38 e220               	+A8
  1387  0f3a af01fc1b           	lda IO_KEYQ_WAITING
  1388  0f3e 8f02fc1b           	sta IO_KEYQ_DEQUEUE
  1389  0f42 c220               	+A16
  1390  0f44 29ff00             	and #$ff
  1391  0f47 8500               	sta d0
  1392  0f49 6402               	stz d0+2
  1393  0f4b 60                 	rts
  1394                          
  1395                          ; read a line into D_INBUF -> A0. N set (D0 = -1) if Ctrl-Z was pressed
  1396                          inputline:
  1397  0f4c 18a5386900028520...	+LEAD D_INBUF, a0
  1398  0f5b 64046406           	+CLR32 d1
  1399                          @l:
  1400  0f5f 202f0f             	jsr getkey
  1401  0f62 c90d00             	cmp #13
  1402  0f65 f042               	beq @cr
  1403  0f67 c90800             	cmp #8
  1404  0f6a f026               	beq @bs
  1405  0f6c c91a00             	cmp #BRKKEY
  1406  0f6f f05a               	beq @brk
  1407  0f71 c92000             	cmp #' '
  1408  0f74 90e9               	bcc @l
  1409  0f76 a504               	lda d1
  1410  0f78 c9fa00             	cmp #250
  1411  0f7b b0e2               	bcs @l
  1412  0f7d e220               	+A8
  1413  0f7f a500               	lda d0
  1414  0f81 8720               	sta [a0]
  1415  0f83 c220               	+A16
  1416  0f85 e620d002e622       	+INC32 a0
  1417  0f8b e604               	inc d1
  1418  0f8d 20960d             	jsr putc
  1419  0f90 80cd               	bra @l
  1420                          @bs:
  1421  0f92 a504               	lda d1
  1422  0f94 f0c9               	beq @l
  1423  0f96 c604               	dec d1
  1424  0f98 a520d002c622c620   	+DEC32 a0
  1425  0fa0 20500e             	jsr pstr
  1426  0fa3 08200800           	!by 8,' ',8,0
  1427  0fa7 80b6               	bra @l
  1428                          @cr:
  1429  0fa9 e220               	+A8
  1430  0fab a900               	lda #0
  1431  0fad 8720               	sta [a0]
  1432  0faf c220               	+A16
  1433  0fb1 20330e             	jsr crlf
  1434  0fb4 18a5386900028520...	+LEAD D_INBUF, a0
  1435  0fc3 64006402           	+CLR32 d0
  1436  0fc7 a90000             	lda #0				; Z set, N clear
  1437  0fca 60                 	rts
  1438                          @brk:
  1439  0fcb 20500e             	jsr pstr
  1440  0fce 5e5a0d00           	!tx "^Z",13,0
  1441  0fd2 a9ffff             	lda #$ffff
  1442  0fd5 8500               	sta d0
  1443  0fd7 8502               	sta d0+2			; N set
  1444  0fd9 60                 	rts
  1445                          
  1446                          ; ---------------------------------------------------------------- text scanning
  1447                          
  1448                          ; skip spaces at A5 (A = the next character)
  1449                          skipsp:
  1450  0fda a73429ff00         	+GETC a5
  1451  0fdf c92000             	cmp #' '
  1452  0fe2 d008               	bne +
  1453  0fe4 e634d002e636       	+INC32 a5
  1454  0fea 80ee               	bra skipsp
  1455  0fec 60                 +	rts
  1456                          
  1457                          ; skip spaces at A5, then D0 = the next character (not taken). Z set at the end of the line
  1458                          peek:
  1459  0fed 20da0f             	jsr skipsp
  1460  0ff0 c9ac00             	cmp #TK_APOS			; a ' comment counts as the end of the line (D0 = 0),
  1461  0ff3 d003               	bne cr_setd0			; so it can follow any statement
  1462  0ff5 a90000             	lda #0
  1463                          cr_setd0:
  1464  0ff8 8500               	sta d0
  1465  0ffa 6402               	stz d0+2
  1466  0ffc aa                 	tax				; Z set if it's 0
  1467  0ffd 60                 	rts
  1468                          
  1469                          ; the next character must be D0, take it
  1470                          expect:
  1471  0ffe a500               	lda d0
  1472  1000 48                 	pha
  1473  1001 20ed0f             	jsr peek
  1474  1004 68                 	pla
  1475  1005 4500               	eor d0
  1476  1007 29ff00             	and #$ff
  1477  100a d007               	bne +
  1478  100c e634d002e636       	+INC32 a5
  1479  1012 60                 	rts
  1480  1013 a900004c691f       +	+ERROR E_SN
  1481                          
  1482                          ; is D0.B a letter? carry clear if so
  1483                          isalpha:
  1484  1019 a500               	lda d0
  1485  101b 29ff00             	and #$ff
  1486                          ; the same for A (keeps A, X, Y)
  1487                          cr_isal:
  1488  101e c94100             	cmp #'A'
  1489  1021 900e               	bcc cr_no
  1490  1023 c95b00             	cmp #'Z'+1
  1491  1026 9008               	bcc +
  1492  1028 c96100             	cmp #'a'
  1493  102b 9004               	bcc cr_no
  1494  102d c97b00             	cmp #'z'+1			; carry clear if below
  1495  1030 60                 +	rts
  1496                          cr_no:
  1497  1031 38                 	sec
  1498  1032 60                 	rts
  1499                          
  1500                          ; is D0.B a digit? carry clear if so
  1501                          isdigit:
  1502  1033 a500               	lda d0
  1503  1035 29ff00             	and #$ff
  1504                          ; the same for A (keeps A, X, Y)
  1505                          cr_isdg:
  1506  1038 c93000             	cmp #'0'
  1507  103b 90f4               	bcc cr_no
  1508  103d c93a00             	cmp #'9'+1			; carry clear if below
  1509  1040 60                 	rts
  1510                          
  1511                          ; is D0.B the start of a jump target (a digit or the * of a label)? carry clear if so
  1512                          isjump:
  1513  1041 a500               	lda d0
  1514  1043 29ff00             	and #$ff
  1515  1046 c92a00             	cmp #'*'
  1516  1049 d0ed               	bne cr_isdg
  1517  104b 18                 	clc
  1518  104c 60                 	rts
  1519                          
  1520                          ; can D0.B be in a label (letters, digits, _)? carry clear if so
  1521                          islabel:
  1522  104d a500               	lda d0
  1523  104f 29ff00             	and #$ff
  1524                          ; the same for A (keeps A, X, Y)
  1525                          cr_islab:
  1526  1052 c95f00             	cmp #'_'
  1527  1055 f005               	beq +
  1528  1057 201e10             	jsr cr_isal
  1529  105a b0dc               	bcs cr_isdg
  1530  105c 18                 +	clc
  1531  105d 60                 	rts
  1532                          
  1533                          ; A0 at a statement: move it to the ':' or the zero that ends it (keeps D1-D7/A1-A4)
  1534                          skipstmt:
  1535                          @l:
  1536  105e a72029ff00         	+GETC a0
  1537  1063 f036               	beq @e
  1538  1065 c93a00             	cmp #':'
  1539  1068 f031               	beq @e
  1540  106a c92200             	cmp #34
  1541  106d d01a               	bne @t
  1542  106f e620d002e622       	+INC32 a0
  1543                          @q:
  1544  1075 a72029ff00         	+GETC a0
  1545  107a f01f               	beq @e
  1546  107c e620d002e622       	+INC32 a0
  1547  1082 c92200             	cmp #34
  1548  1085 d0ee               	bne @q
  1549  1087 80d5               	bra @l
  1550                          @t:
  1551  1089 c98e00             	cmp #TK_REM
  1552  108c f012               	beq skipeol
  1553  108e c9ac00             	cmp #TK_APOS
  1554  1091 f00d               	beq skipeol
  1555  1093 e620d002e622       	+INC32 a0
  1556  1099 80c3               	bra @l
  1557                          @e:
  1558  109b 8500               	sta d0
  1559  109d 6402               	stz d0+2
  1560  109f 60                 	rts
  1561                          
  1562                          ; A0 to the zero at the end of the line
  1563                          skipeol:
  1564  10a0 a72029ff00         	+GETC a0
  1565  10a5 f008               	beq +
  1566  10a7 e620d002e622       	+INC32 a0
  1567  10ad 80f1               	bra skipeol
  1568  10af 60                 +	rts
  1569                          
  1570                          ; A0 at the ':' or zero after a statement in line A1: go to the start of the next statement
  1571                          ; (into the next line if need be). N set (D0 = -1) at the end of the program
  1572                          nextstmt:
  1573  10b0 a72029ff00         	+GETC a0
  1574  10b5 f008               	beq @nl
  1575  10b7 e620d002e622       	+INC32 a0
  1576  10bd 801e               	bra @ok
  1577                          @nl:
  1578  10bf a724               	lda [a1]
  1579  10c1 18                 	clc
  1580  10c2 6524               	adc a1
  1581  10c4 8524               	sta a1
  1582  10c6 9002               	bcc +
  1583  10c8 e626               	inc a1+2
  1584  10ca a724               +	lda [a1]
  1585  10cc f017               	beq @end
  1586  10ce 18                 	clc
  1587  10cf a524               	lda a1
  1588  10d1 690600             	adc #LH
  1589  10d4 8520               	sta a0
  1590  10d6 a526               	lda a1+2
  1591  10d8 690000             	adc #0
  1592  10db 8522               	sta a0+2
  1593                          @ok:
  1594  10dd 64006402           	+CLR32 d0
  1595  10e1 a90000             	lda #0
  1596  10e4 60                 	rts
  1597                          @end:
  1598  10e5 a9ffff             	lda #$ffff
  1599  10e8 8500               	sta d0
  1600  10ea 8502               	sta d0+2
  1601  10ec 60                 	rts
  1602                          
  1603                          ; skip spaces at A0, D0 = the next byte (Z set if it's 0)
  1604                          peeka0:
  1605  10ed a72029ff00         	+GETC a0
  1606  10f2 c92000             	cmp #' '
  1607  10f5 d008               	bne +
  1608  10f7 e620d002e622       	+INC32 a0
  1609  10fd 80ee               	bra peeka0
  1610  10ff 4cf80f             +	jmp cr_setd0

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
     9  1102 a734               	lda [a5]
    10  1104 e634d002e636       	+INC32 a5
    11  110a 29ff00             	and #$00ff
    12  110d 8500               	sta d0
    13  110f 60                 	rts
    14                          tk_peek5:				; A = d0 = the byte at A5 (not taken), Z set if 0
    15  1110 a734               	lda [a5]
    16  1112 29ff00             	and #$00ff
    17  1115 8500               	sta d0
    18  1117 60                 	rts
    19                          tk_put:					; the byte at A1 = A, A1 + 1. keeps A
    20  1118 e220               	+A8
    21  111a 8724               	sta [a1]
    22  111c c220               	+A16
    23  111e e624d002e626       	+INC32 a1
    24  1124 60                 	rts
    25                          tk_g1:					; A = the byte at A1 (taken), Z set if 0
    26  1125 a724               	lda [a1]
    27  1127 e624d002e626       	+INC32 a1
    28  112d 29ff00             	and #$00ff
    29  1130 60                 	rts
    30                          tk_chk:					; Line too long unless A1 - A3 < MAXLINE
    31  1131 a524               	lda a1
    32  1133 38                 	sec
    33  1134 e52c               	sbc a3
    34  1136 c9f401             	cmp #MAXLINE
    35  1139 b001               	bcs +
    36  113b 60                 	rts
    37  113c a914004c691f       +	+ERROR E_LL
    38                          tk_wput:				; D_WORD(A6) + D2 = A (a byte), D2 + 1
    39  1142 48                 	pha
    40  1143 a508               	lda d2
    41  1145 18                 	clc
    42  1146 698001             	adc #D_WORD
    43  1149 a8                 	tay
    44  114a 68                 	pla
    45  114b e220               	+A8
    46  114d 9738               	sta [a6],y
    47  114f c220               	+A16
    48  1151 e608               	inc d2
    49  1153 60                 	rts
    50                          
    51                          ; crunch the text at A5 into tokens at A1. Keywords are whole words, so they have to be
    52                          ; separated from names (FOR I=1 TO 10, not FORI=1TO10). Letters outside strings, REM and
    53                          ; DATA are made upper case. Returns A1 after the final zero
    54                          crunch:
    55  1154 a524852ca526852e   	+MOV32 a1,a3			; start, for the length check
    56                          @l:
    57  115c 203111             	jsr tk_chk
    58  115f 200211             	jsr tk_get5
    59  1162 d003               	bne +
    60  1164 82d901             	brl @end
    61  1167 c92200             +	cmp #'"'
    62  116a f02f               	beq @str
    63  116c c93f00             	cmp #'?'
    64  116f f019               	beq @print
    65  1171 c92700             	cmp #$27
    66  1174 f01c               	beq @apos
    67  1176 c92a00             	cmp #'*'
    68  1179 f035               	beq @star
    69  117b 201910             	jsr isalpha
    70  117e b003               	bcs +
    71  1180 829100             	brl @word
    72  1183 a500               +	lda d0
    73  1185 201811             	jsr tk_put
    74  1188 80d2               	bra @l
    75                          @print:
    76  118a a99200             	lda #TK_PRINT
    77  118d 201811             	jsr tk_put
    78  1190 80ca               	bra @l
    79                          @apos:
    80  1192 a9ac00             	lda #TK_APOS
    81  1195 201811             	jsr tk_put
    82  1198 826101             	brl @raw
    83                          @str:
    84  119b 201811             	jsr tk_put
    85                          @sl:
    86  119e 200211             	jsr tk_get5
    87  11a1 d003               	bne +
    88  11a3 829a01             	brl @end
    89  11a6 201811             +	jsr tk_put
    90  11a9 c92200             	cmp #'"'
    91  11ac d0f0               	bne @sl
    92  11ae 80ac               	bra @l
    93                          @star:
    94                          	; *name is a label at the start of a statement or after GOTO, GOSUB, THEN, ELSE,
    95                          	; RESTORE, RUN, RESUME or a comma (ON ... GOTO); anywhere else * multiplies
    96  11b0 201811             	jsr tk_put
    97  11b3 201011             	jsr tk_peek5
    98  11b6 201910             	jsr isalpha
    99  11b9 b0a1               	bcs @l
   100  11bb a524               	lda a1
   101  11bd 18                 	clc				; Y = the offset of the * from the start, minus 1
   102  11be e52c               	sbc a3
   103  11c0 a8                 	tay
   104                          @sb:
   105  11c1 c00000             	cpy #0
   106  11c4 f020               	beq @lab			; the start of the line
   107  11c6 88                 	dey
   108  11c7 b72c               	lda [a3],y
   109  11c9 29ff00             	and #$00ff
   110  11cc c92000             	cmp #' '
   111  11cf f0f0               	beq @sb
   112  11d1 8540               	sta t0
   113  11d3 a20800             	ldx #@aftere-@after-1
   114  11d6 bd0b12             -	lda @after,x
   115  11d9 29ff00             	and #$00ff
   116  11dc c540               	cmp t0
   117  11de f006               	beq @lab
   118  11e0 ca                 	dex
   119  11e1 10f3               	bpl -
   120  11e3 8276ff             	brl @l
   121                          @lab:
   122  11e6 201011             	jsr tk_peek5
   123  11e9 204d10             	jsr islabel
   124  11ec 9003               	bcc +
   125  11ee 826bff             	brl @l
   126  11f1 e634d002e636       +	+INC32 a5
   127  11f7 a500               	lda d0
   128  11f9 c96100             	cmp #'a'
   129  11fc 9008               	bcc @lu
   130  11fe c97b00             	cmp #'z'+1
   131  1201 b003               	bcs @lu
   132  1203 29df00             	and #$00df
   133                          @lu:
   134  1206 201811             	jsr tk_put
   135  1209 80db               	bra @lab
   136                          @after:
   137  120b 3a2c888cc1a28b89...	!byte ':',',',TK_GOTO,TK_GOSUB,TK_THEN,TK_ELSE,TK_RESTORE,TK_RUN,TK_RESUME
   138                          @aftere:
   139                          @word:
   140                          	; a name or a keyword: letters and digits, then maybe $ % &
   141  1214 6408               	stz d2				; length
   142  1216 a534d002c636c634   	+DEC32 a5
   143                          @wl:
   144  121e 201011             	jsr tk_peek5
   145  1221 201910             	jsr isalpha
   146  1224 9005               	bcc @wc
   147  1226 203310             	jsr isdigit
   148  1229 b01c               	bcs @wsfx
   149                          @wc:
   150  122b a500               	lda d0
   151  122d c96100             	cmp #'a'
   152  1230 9003               	bcc @wu
   153  1232 e92000             	sbc #$20
   154                          @wu:
   155  1235 e634d002e636       	+INC32 a5
   156  123b a608               	ldx d2
   157  123d e02800             	cpx #40
   158  1240 b0dc               	bcs @wl				; much too long to be anything; the name check catches it
   159  1242 204211             	jsr tk_wput
   160  1245 80d7               	bra @wl
   161                          @wsfx:
   162  1247 a500               	lda d0
   163  1249 c92400             	cmp #'$'
   164  124c f01c               	beq @ws
   165  124e c92500             	cmp #'%'
   166  1251 f017               	beq @ws
   167  1253 c92600             	cmp #'&'
   168  1256 d01d               	bne @we
   169  1258 a00100             	ldy #1
   170  125b b734               	lda [a5],y
   171  125d 29ff00             	and #$00ff
   172  1260 c94800             	cmp #'H'			; A&H.. would be odd; &H after a name is not a suffix
   173  1263 f010               	beq @we
   174  1265 c96800             	cmp #'h'
   175  1268 f00b               	beq @we
   176                          @ws:
   177  126a e634d002e636       	+INC32 a5
   178  1270 a500               	lda d0
   179  1272 204211             	jsr tk_wput
   180                          @we:
   181  1275 a90000             	lda #0
   182  1278 204211             	jsr tk_wput
   183  127b 205013             	jsr findkw
   184  127e a500               	lda d0
   185  1280 d03f               	bne @kw
   186                          	; FNname / PROCname: the FN or PROC keyword, then the name
   187  1282 a08001             	ldy #D_WORD
   188  1285 b738               	lda [a6],y
   189  1287 c9464e             	cmp #'F'+'N'*256
   190  128a d013               	bne @pr
   191  128c a08201             	ldy #D_WORD+2
   192  128f 204613             	jsr tk_isal
   193  1292 b050               	bcs @name
   194  1294 a9cc00             	lda #TK_FN
   195  1297 201811             	jsr tk_put
   196  129a a98201             	lda #D_WORD+2
   197  129d 8048               	bra @nl0
   198                          @pr:
   199  129f c95052             	cmp #'P'+'R'*256
   200  12a2 d040               	bne @name
   201  12a4 a08201             	ldy #D_WORD+2
   202  12a7 b738               	lda [a6],y
   203  12a9 c94f43             	cmp #'O'+'C'*256
   204  12ac d036               	bne @name
   205  12ae a08401             	ldy #D_WORD+4
   206  12b1 204613             	jsr tk_isal
   207  12b4 b02e               	bcs @name
   208  12b6 a9c000             	lda #TK_PROC
   209  12b9 201811             	jsr tk_put
   210  12bc a98401             	lda #D_WORD+4
   211  12bf 8026               	bra @nl0
   212                          @kw:
   213  12c1 c900ff             	cmp #TK_EXT*256
   214  12c4 900e               	bcc @k1
   215  12c6 48                 	pha
   216  12c7 a9ff00             	lda #TK_EXT			; a two byte token
   217  12ca 201811             	jsr tk_put
   218  12cd 68                 	pla
   219  12ce 201811             	jsr tk_put
   220  12d1 8288fe             	brl @l
   221                          @k1:
   222  12d4 201811             	jsr tk_put
   223  12d7 c98e00             	cmp #TK_REM
   224  12da f020               	beq @raw
   225  12dc c98300             	cmp #TK_DATA
   226  12df f028               	beq @data
   227  12e1 8278fe             	brl @l
   228                          @name:
   229  12e4 a98001             	lda #D_WORD
   230                          @nl0:
   231  12e7 8508               	sta d2
   232                          @nl:
   233  12e9 a408               	ldy d2
   234  12eb b738               	lda [a6],y
   235  12ed 29ff00             	and #$00ff
   236  12f0 d003               	bne +
   237  12f2 8267fe             	brl @l
   238  12f5 201811             +	jsr tk_put
   239  12f8 e608               	inc d2
   240  12fa 80ed               	bra @nl
   241                          @raw:
   242                          	; the rest of the line as it is
   243  12fc 203111             	jsr tk_chk
   244  12ff 200211             	jsr tk_get5
   245  1302 f03c               	beq @end
   246  1304 201811             	jsr tk_put
   247  1307 80f3               	bra @raw
   248                          @data:
   249                          	; as it is, up to a ':' outside quotes
   250  1309 6404               	stz d1				; in quotes
   251                          @dl:
   252  130b 203111             	jsr tk_chk
   253  130e 201011             	jsr tk_peek5
   254  1311 f027               	beq @end0
   255  1313 c92200             	cmp #'"'
   256  1316 d007               	bne @dq
   257  1318 a504               	lda d1
   258  131a 49ff00             	eor #$00ff
   259  131d 8504               	sta d1
   260                          @dq:
   261  131f a504               	lda d1
   262  1321 d00a               	bne @dc
   263  1323 a500               	lda d0
   264  1325 c93a00             	cmp #':'
   265  1328 d003               	bne @dc
   266  132a 822ffe             	brl @l
   267                          @dc:
   268  132d e634d002e636       	+INC32 a5
   269  1333 a500               	lda d0
   270  1335 201811             	jsr tk_put
   271  1338 80d1               	bra @dl
   272                          @end0:
   273  133a e634d002e636       	+INC32 a5
   274                          @end:
   275  1340 a90000             	lda #0
   276  1343 4c1811             	jmp tk_put
   277                          
   278                          ; is the byte at D_WORD+Y(A6) a letter? carry clear if so (d0 = it)
   279                          tk_isal:
   280  1346 b738               	lda [a6],y
   281  1348 29ff00             	and #$00ff
   282  134b 8500               	sta d0
   283  134d 4c1910             	jmp isalpha
   284                          
   285                          ; look up the word at D_WORD. D0 = its token, or 0. keeps the pseudo registers but d0
   286                          findkw:
   287  1350 a20017             	ldx #kwtab
   288  1353 a98000             	lda #$80
   289  1356 206513             	jsr tk_find
   290  1359 d009               	bne @r
   291  135b a2dc13             	ldx #kwtab2
   292  135e a901ff             	lda #TK_EXT*256+1		; two byte tokens
   293  1361 206513             	jsr tk_find
   294                          @r:
   295  1364 60                 	rts
   296                          
   297                          ; look in table X (numbered from A): D0 = the token, Z clear if found
   298                          tk_find:
   299  1365 8540               	sta t0
   300                          @l:
   301  1367 bd0000             	lda+2 0,x
   302  136a 29ff00             	and #$00ff
   303  136d f02a               	beq @no				; end of the table
   304  136f a08001             	ldy #D_WORD
   305  1372 e220               	+A8
   306                          @c:
   307  1374 bd0000             	lda+2 0,x
   308  1377 d738               	cmp [a6],y
   309  1379 d00f               	bne @skip
   310  137b e8                 	inx
   311  137c c8                 	iny
   312  137d c900               	cmp #0
   313  137f d0f3               	bne @c
   314  1381 c220               	+A16
   315  1383 a540               	lda t0
   316  1385 8500               	sta d0
   317  1387 6402               	stz d0+2
   318  1389 60                 	rts
   319                          @skip:
   320  138a c220               	+A16
   321                          @s:
   322  138c bd0000             	lda+2 0,x
   323  138f e8                 	inx
   324  1390 29ff00             	and #$00ff
   325  1393 d0f7               	bne @s
   326  1395 e640               	inc t0
   327  1397 80ce               	bra @l
   328                          @no:
   329  1399 6400               	stz d0
   330  139b 6402               	stz d0+2
   331  139d a90000             	lda #0
   332  13a0 60                 	rts
   333                          
   334                          ; X = the address of string A (0 = the first) of the zero separated table X. uses A, Y
   335                          tk_nth:
   336  13a1 a8                 	tay
   337  13a2 f00c               	beq @r
   338                          @s:
   339  13a4 bd0000             	lda+2 0,x
   340  13a7 e8                 	inx
   341  13a8 29ff00             	and #$00ff
   342  13ab d0f7               	bne @s
   343  13ad 88                 	dey
   344  13ae d0f4               	bne @s
   345                          @r:
   346  13b0 60                 	rts
   347                          
   348                          ; print keyword D0 (a token). keeps the pseudo registers
   349                          putkw:
   350  13b1 a500               	lda d0
   351  13b3 297f00             	and #$007f
   352  13b6 a20017             	ldx #kwtab
   353  13b9 8009               	bra tk_putn
   354                          
   355                          ; print two byte keyword D0 (the TX_ number). keeps the pseudo registers
   356                          putkwx:
   357  13bb a500               	lda d0
   358  13bd 29ff00             	and #$00ff
   359  13c0 3a                 	dec
   360  13c1 a2dc13             	ldx #kwtab2
   361                          ; print string A of table X (code bank). keeps the pseudo registers
   362                          tk_putn:
   363  13c4 20a113             	jsr tk_nth
   364  13c7 d422d420           	+PUSH32 a0
   365  13cb 8620               	stx a0
   366  13cd a91d00             	lda #CB>>16
   367  13d0 8522               	sta a0+2
   368  13d2 207f0e             	jsr puts
   369  13d5 688520688522       	+POP32 a0
   370  13db 60                 	rts
   371                          
   372                          ; the keywords with two byte tokens ($ff, then 1, 2, ...)
   373                          kwtab2:
   374  13dc 54494d4547455400...	!tx "TIMEGET",0,"TIME$",0,"TIMEYEAR",0,"TIMEMONTH",0,"TIMEDOM",0,"TIMEDOW",0
   375  140d 54494d45484f5552...	!tx "TIMEHOUR",0,"TIMEMINUTE",0,"TIMESECOND",0,"TIMEMS",0,"TIMEEPOCH",0
   376  143d 48454c5000504143...	!tx "HELP",0,"PACK",0,"UNPACK",0,"GRADRECTANGLE",0,"GRADCIRCLE",0,"DITHER",0,"DRAWTEXT",0,"TEXTWIDTH",0,"MLIST",0,"INGEST",0
   377  148e 4f50454e00434c4f...	!tx "OPEN",0,"CLOSE",0,"WRITE",0,"KILL",0,"NAME",0,"PREFIX",0,"CATALOG",0,"FILER",0
   378  14be 4d4b44495200524d...	!tx "MKDIR",0,"RMDIR",0
   379  14ca 534c45455000       	!tx "SLEEP",0
   380  14d0 5350524954455300   	!tx "SPRITES",0
   381  14d8 0100               	!byte 1,0
   382  14da 5350524954450053...	!tx "SPRITE",0,"SPRITEMOVE",0,"SPRITESHAPE",0,"SPRITEHIDE",0
   383  1503 5350524954455348...	!tx "SPRITESHOW",0,"SHAPE",0,"SHAPEPLOT",0,"SHAPEROW",0,"SHAPEGRAB",0,"LOADSHAPES",0
   384  153c 5341564553484150...	!tx "SAVESHAPES",0,"SHAPECLEAR",0,"STAMP",0,"SPRITEMEM",0,"FRAME",0
   385  1568 534841504553495a...	!tx "SHAPESIZE",0,"SPRITEX",0,"SPRITEY",0,"SPRITEHIT",0,"TICKS",0
   386  1592 54494c4553005449...	!tx "TILES",0,"TILESET",0,"LOADTILES",0
   387  15aa 0100               	!byte 1,0
   388  15ac 54494c4547524142...	!tx "TILEGRAB",0,"TILEROW",0,"TILEMAP",0,"LOADMAP",0,"SAVEMAP",0,"TILE",0
   389  15da 4d4150524f570053...	!tx "MAPROW",0,"SCROLL",0,"TILEWINDOW",0,"TILEKEY",0,"TILEAT",0
   390  1602 534f554e4453004c...	!tx "SOUNDS",0,"LOADSOUND",0,"SAVESOUND",0,"MAKESOUND",0,"SOUNDLOOP",0,"SOUNDRATE",0
   391  163b 534f554e44434c45...	!tx "SOUNDCLEAR",0,"VOICE",0,"TRIGGER",0,"RELEASE",0,"PLAY",0,"VOICEOFF",0
   392  166a 564f494345524154...	!tx "VOICERATE",0,"VOICEVOL",0,"VOICEPAN",0,"VOICEFILTER",0,"VOICEREG",0,"VOICEMUTE",0
   393  16a5 564f494345534f4c...	!tx "VOICESOLO",0,"SOUNDVOL",0,"SOUNDMIX",0,"SOUND",0
   394  16c7 504c4159494e4700...	!tx "PLAYING",0,"VOICEPOS",0,"SOUNDLEN",0,"SOUNDADDR",0,"SOUNDAVAIL",0,"VOICEEND",0
   395  16ff 00                 	!byte 0
   396                          
   397                          ; the keywords in token order (from $80). A word is a keyword only if it matches exactly
   398                          kwtab:
   399  1700 454e4400464f5200...	!tx "END",0,"FOR",0,"NEXT",0,"DATA",0,"INPUT",0,"DIM",0,"READ",0,"LET",0
   400  1725 474f544f0052554e...	!tx "GOTO",0,"RUN",0,"IF",0,"RESTORE",0,"GOSUB",0,"RETURN",0,"REM",0,"STOP",0
   401  174f 4f4e00504f4b4500...	!tx "ON",0,"POKE",0,"PRINT",0,"CONT",0,"LIST",0,"CLEAR",0,"NEW",0,"CLS",0
   402  1775 4c4f434154450043...	!tx "LOCATE",0,"COLOR",0,"WHILE",0,"WEND",0,"REPEAT",0,"UNTIL",0,"SWITCH",0,"CASE",0
   403  17a6 44454641554c5400...	!tx "DEFAULT",0,"ENDSWITCH",0,"ELSE",0,"ENDIF",0,"CALL",0,"MONITOR",0,"BYE",0,"DELETE",0
   404  17db 52414e444f4d495a...	!tx "RANDOMIZE",0,"TRON",0,"TROFF",0,"LINE",0,"'",0,"LOMEM",0,"HIMEM",0
   405  1803 4752005445585400...	!tx "GR",0,"TEXT",0,"GRCLS",0,"PLOT",0,"GRCOLOR",0,"RECTANGLE",0,"CIRCLE",0
   406  182f 46494c4c52454354...	!tx "FILLRECTANGLE",0,"FILLCIRCLE",0
   407  1848 4445460053574150...	!tx "DEF",0,"SWAP",0,"RENUM",0,"RESUME",0,"ERROR",0,"ELSEIF",0,"LABELS",0,"ARRAYS",0,"PROC",0
   408                          	; $c1
   409  187e 5448454e00544f00...	!tx "THEN",0,"TO",0,"STEP",0,"AND",0,"OR",0,"XOR",0,"NOT",0,"MOD",0,"TAB",0,"SPC",0
   410  18a6 5553494e4700464e...	!tx "USING",0,"FN",0
   411                          	; $cd: functions
   412  18af 53474e00494e5400...	!tx "SGN",0,"INT",0,"FIX",0,"ABS",0,"SQR",0,"RND",0,"LOG",0,"LN",0
   413  18ce 4c4f473130004558...	!tx "LOG10",0,"EXP",0,"SIN",0,"COS",0,"TAN",0,"ATN",0,"ASN",0,"ACS",0
   414  18f0 504900524f4f5400...	!tx "PI",0,"ROOT",0,"PEEK",0,"FRE",0,"LEN",0,"ASC",0,"VAL",0,"CHR$",0
   415  1912 53545224004c4546...	!tx "STR$",0,"LEFT$",0,"RIGHT$",0,"MID$",0,"HEX$",0,"DEC",0,"INSTR",0
   416  1938 535452494e472400...	!tx "STRING$",0,"SPACE$",0,"UCASE$",0,"LCASE$",0,"INKEY$",0,"POS",0,"CINT",0
   417  1965 4552520045524c00...	!tx "ERR",0,"ERL",0,"RNDBYTE",0,"IRND",0,"EOF",0,"LOF",0,"SAVE",0,"LOAD",0,"SAVETEXT",0,"LOADTEXT",0,"EDIT",0,"BEEP",0
   418  19a8 00                 	!byte 0
   419                          
   420                          ; ---------------------------------------------------------------- LIST, DELETE
   421                          
   422                          ; parse a line range at A5: [n][-[m]] -> D6 = from, D7 = to. D5 = 1 if anything was given
   423                          range:
   424  19a9 6418641a           	+CLR32 d6
   425  19ad a9feff851ca9ffff...	+LDI32 DIRECT-1,d7
   426  19b7 64146416           	+CLR32 d5
   427  19bb 20ed0f             	jsr peek
   428  19be 203310             	jsr isdigit
   429  19c1 b01b               	bcs @dash
   430  19c3 20b505             	jsr linenum
   431  19c6 a5008518a502851a   	+MOV32 d0,d6
   432  19ce a500851ca502851e   	+MOV32 d0,d7
   433  19d6 a90100             	lda #1
   434  19d9 8514               	sta d5
   435  19db 20ed0f             	jsr peek
   436                          @dash:
   437  19de a500               	lda d0
   438  19e0 29ff00             	and #$00ff
   439  19e3 c92d00             	cmp #'-'
   440  19e6 d028               	bne @r
   441  19e8 e634d002e636       	+INC32 a5
   442  19ee a90100             	lda #1
   443  19f1 8514               	sta d5
   444  19f3 a9feff851ca9ffff...	+LDI32 DIRECT-1,d7
   445  19fd 20ed0f             	jsr peek
   446  1a00 203310             	jsr isdigit
   447  1a03 b00b               	bcs @r
   448  1a05 20b505             	jsr linenum
   449  1a08 a500851ca502851e   	+MOV32 d0,d7
   450                          @r:
   451  1a10 60                 	rts
   452                          
   453                          ; d0:d1 = 0:the number of line A0. Z set if it's DIRECT (a direct command)
   454                          tk_lnum:
   455  1a11 6400               	stz d0
   456  1a13 6402               	stz d0+2
   457  1a15 a00200             	ldy #LNUM
   458  1a18 b720               	lda [a0],y
   459  1a1a 8504               	sta d1
   460  1a1c c8                 	iny
   461  1a1d c8                 	iny
   462  1a1e b720               	lda [a0],y
   463  1a20 8506               	sta d1+2
   464  1a22 2504               	and d1
   465  1a24 c9ffff             	cmp #$ffff
   466  1a27 60                 	rts
   467                          
   468                          ; A0 = the next line (A0 + its length). A = the next line's length, Z set if it's the end
   469                          tk_nxl:
   470  1a28 18                 	clc
   471  1a29 a720               	lda [a0]
   472  1a2b 6520               	adc a0
   473  1a2d 8520               	sta a0
   474  1a2f a522               	lda a0+2
   475  1a31 690000             	adc #0
   476  1a34 8522               	sta a0+2
   477  1a36 a720               	lda [a0]
   478  1a38 60                 	rts
   479                          
   480                          st_list:
   481  1a39 20a919             	jsr range
   482  1a3c a5188500a51a8502   	+MOV32 d6,d0
   483  1a44 203e0b             	jsr findline
   484  1a47 207fa9             	jsr pgstart
   485                          @l:
   486  1a4a a720               	lda [a0]
   487  1a4c f054               	beq @done
   488  1a4e 20111a             	jsr tk_lnum
   489  1a51 a51ec506d004a51c...	+CMP32 d1,d7			; past the end of the range?
   490  1a5b 9045               	bcc @done
   491  1a5d 20761b             	jsr listline
   492  1a60 20a51a             	jsr linelen			; the rows it took (a long line wraps)
   493  1a63 a25000             	ldx #80
   494  1a66 af20fc1b           	lda IO_VIDMODE
   495  1a6a 29ff00             	and #$00ff
   496  1a6d c90900             	cmp #9
   497  1a70 f003               	beq +
   498  1a72 a22800             	ldx #40
   499  1a75 8640               +	stx t0
   500  1a77 a20100             	ldx #1
   501  1a7a a500               	lda d0
   502  1a7c c540               -	cmp t0
   503  1a7e 9005               	bcc +
   504  1a80 e540               	sbc t0
   505  1a82 e8                 	inx
   506  1a83 80f7               	bra -
   507  1a85 8600               +	stx d0
   508  1a87 6402               	stz d0+2
   509  1a89 d422d420           	+PUSH32 a0
   510  1a8d 2077aa             	jsr pgrows			; a full screen: wait for space
   511  1a90 688520688522       	+POP32 a0
   512  1a96 a500               	lda d0				; (-1: stop)
   513  1a98 3008               	bmi @done
   514  1a9a 20281a             	jsr tk_nxl
   515  1a9d 20fa1b             	jsr brkkey
   516  1aa0 f0a8               	beq @l
   517                          @done:
   518  1aa2 4c9104             	jmp ready
   519                          
   520                          ; how many characters LIST prints for line A0 -> D0. keeps everything else
   521                          linelen:
   522  1aa5 d406d404           	+PUSH32 d1
   523  1aa9 d40ad408           	+PUSH32 d2
   524  1aad d40ed40c           	+PUSH32 d3
   525  1ab1 d422d420           	+PUSH32 a0
   526  1ab5 d42ad428           	+PUSH32 a2
   527  1ab9 a5208528a522852a   	+MOV32 a0,a2
   528  1ac1 20111a             	jsr tk_lnum
   529  1ac4 202e7b             	jsr itoa			; the number
   530  1ac7 a90100             	lda #1				; and the space after it
   531  1aca 850c               	sta d3
   532  1acc a00000             	ldy #0
   533                          @n:
   534  1acf b720               	lda [a0],y
   535  1ad1 29ff00             	and #$00ff
   536  1ad4 f005               	beq @t
   537  1ad6 e60c               	inc d3
   538  1ad8 c8                 	iny
   539  1ad9 80f4               	bra @n
   540                          @t:
   541  1adb a90600             	lda #LH
   542  1ade 8544               	sta t1
   543  1ae0 6408               	stz d2				; in quotes
   544  1ae2 6404               	stz d1				; the last keyword
   545                          @l:
   546  1ae4 a444               	ldy t1
   547  1ae6 b728               	lda [a2],y
   548  1ae8 29ff00             	and #$00ff
   549  1aeb f064               	beq @e
   550  1aed e644               	inc t1
   551  1aef c92200             	cmp #'"'
   552  1af2 d009               	bne @q
   553  1af4 48                 	pha
   554  1af5 a508               	lda d2
   555  1af7 49ff00             	eor #$00ff
   556  1afa 8508               	sta d2
   557  1afc 68                 	pla
   558                          @q:
   559  1afd a608               	ldx d2
   560  1aff d04c               	bne @one
   561  1b01 c98000             	cmp #$80
   562  1b04 9047               	bcc @one
   563  1b06 c9ff00             	cmp #TK_EXT
   564  1b09 d00f               	bne @kw
   565  1b0b a444               	ldy t1
   566  1b0d b728               	lda [a2],y
   567  1b0f e644               	inc t1
   568  1b11 29ff00             	and #$00ff
   569  1b14 3a                 	dec
   570  1b15 a2dc13             	ldx #kwtab2
   571  1b18 8008               	bra @kn
   572                          @kw:
   573  1b1a 8504               	sta d1
   574  1b1c 297f00             	and #$007f
   575  1b1f a20017             	ldx #kwtab
   576                          @kn:
   577  1b22 20a113             	jsr tk_nth
   578                          @kl:
   579  1b25 bd0000             	lda+2 0,x
   580  1b28 e8                 	inx
   581  1b29 29ff00             	and #$00ff
   582  1b2c f004               	beq @kd
   583  1b2e e60c               	inc d3
   584  1b30 80f3               	bra @kl
   585                          @kd:
   586  1b32 a504               	lda d1
   587  1b34 c98e00             	cmp #TK_REM
   588  1b37 f005               	beq @raw
   589  1b39 c9ac00             	cmp #TK_APOS
   590  1b3c d0a6               	bne @l
   591                          @raw:
   592  1b3e a444               	ldy t1
   593  1b40 b728               	lda [a2],y
   594  1b42 29ff00             	and #$00ff
   595  1b45 f00a               	beq @e
   596  1b47 e644               	inc t1
   597  1b49 e60c               	inc d3
   598  1b4b 80f1               	bra @raw
   599                          @one:
   600  1b4d e60c               	inc d3
   601  1b4f 8093               	bra @l
   602                          @e:
   603  1b51 a50c               	lda d3
   604  1b53 8500               	sta d0
   605  1b55 6402               	stz d0+2
   606  1b57 68852868852a       	+POP32 a2
   607  1b5d 688520688522       	+POP32 a0
   608  1b63 68850c68850e       	+POP32 d3
   609  1b69 68850868850a       	+POP32 d2
   610  1b6f 688504688506       	+POP32 d1
   611  1b75 60                 	rts
   612                          
   613                          ; print line A0 (number, a space, the text). keeps A0
   614                          listline:
   615  1b76 d422d420           	+PUSH32 a0
   616  1b7a d426d424           	+PUSH32 a1
   617  1b7e 18                 	clc
   618  1b7f a520               	lda a0
   619  1b81 690600             	adc #LH
   620  1b84 8524               	sta a1
   621  1b86 a522               	lda a0+2
   622  1b88 690000             	adc #0
   623  1b8b 8526               	sta a1+2
   624  1b8d 20111a             	jsr tk_lnum
   625  1b90 20290f             	jsr pint
   626  1b93 20380e             	jsr space
   627  1b96 6404               	stz d1				; in quotes
   628                          @l:
   629  1b98 202511             	jsr tk_g1
   630  1b9b f048               	beq @e
   631  1b9d c92200             	cmp #'"'
   632  1ba0 d009               	bne @t
   633  1ba2 48                 	pha
   634  1ba3 a504               	lda d1
   635  1ba5 49ff00             	eor #$00ff
   636  1ba8 8504               	sta d1
   637  1baa 68                 	pla
   638                          @t:
   639  1bab a604               	ldx d1
   640  1bad d027               	bne @c
   641  1baf c98000             	cmp #$80
   642  1bb2 9022               	bcc @c
   643  1bb4 c9ff00             	cmp #TK_EXT
   644  1bb7 d00a               	bne @k
   645  1bb9 202511             	jsr tk_g1
   646  1bbc 8500               	sta d0
   647  1bbe 20bb13             	jsr putkwx
   648  1bc1 80d5               	bra @l
   649                          @k:
   650  1bc3 8500               	sta d0
   651  1bc5 20b113             	jsr putkw
   652  1bc8 a500               	lda d0
   653  1bca c98e00             	cmp #TK_REM
   654  1bcd f00c               	beq @raw
   655  1bcf c9ac00             	cmp #TK_APOS
   656  1bd2 f007               	beq @raw
   657  1bd4 80c2               	bra @l
   658                          @c:
   659  1bd6 20f51b             	jsr tk_putc
   660  1bd9 80bd               	bra @l
   661                          @raw:
   662  1bdb 202511             	jsr tk_g1
   663  1bde f005               	beq @e
   664  1be0 20f51b             	jsr tk_putc
   665  1be3 80f6               	bra @raw
   666                          @e:
   667  1be5 20330e             	jsr crlf
   668  1be8 688524688526       	+POP32 a1
   669  1bee 688520688522       	+POP32 a0
   670  1bf4 60                 	rts
   671                          
   672                          ; print the byte in A (d0 = it)
   673                          tk_putc:
   674  1bf5 8500               	sta d0
   675  1bf7 4c960d             	jmp putc
   676                          
   677                          ; Ctrl-Z (the break key) waiting? Z clear (and the key taken) if so
   678                          brkkey:
   679  1bfa af00fc1b           	lda IO_KEYQ_SIZE
   680  1bfe 29ff00             	and #$00ff
   681  1c01 f015               	beq @r
   682  1c03 e220               	+A8
   683  1c05 a91a               	lda #BRKKEY
   684  1c07 8f04fc1b           	sta IO_KEYQ_FIND		; anywhere in the queue
   685  1c0b c220               	+A16
   686  1c0d 6402               	stz d0+2
   687  1c0f af05fc1b           	lda IO_KEYQ_FOUND
   688  1c13 29ff00             	and #$00ff
   689  1c16 8500               	sta d0
   690                          @r:
   691  1c18 60                 	rts
   692                          
   693                          st_delete:
   694  1c19 20a919             	jsr range
   695  1c1c a5140516           	+TST32 d5
   696  1c20 f05d               	beq @sn
   697                          @l:
   698  1c22 a5188500a51a8502   	+MOV32 d6,d0
   699  1c2a 203e0b             	jsr findline
   700  1c2d a720               	lda [a0]
   701  1c2f f03c               	beq @done
   702  1c31 20111a             	jsr tk_lnum
   703  1c34 a51ec506d004a51c...	+CMP32 d1,d7
   704  1c3e 902d               	bcc @done
   705  1c40 a5048518a506851a   	+MOV32 d1,d6			; delete this one
   706  1c48 d41ad418           	+PUSH32 d6
   707  1c4c d41ed41c           	+PUSH32 d7
   708  1c50 a504851ca506851e   	+MOV32 d1,d7
   709  1c58 6418641a           	+CLR32 d6
   710  1c5c 20710b             	jsr edit_line
   711  1c5f 68851c68851e       	+POP32 d7
   712  1c65 68851868851a       	+POP32 d6
   713  1c6b 80b5               	bra @l
   714                          @done:
   715  1c6d 200c0d             	jsr clear_all
   716  1c70 a04000a900009738...	+CLRD32 D_CONTPTR
   717  1c7c 4c9104             	jmp ready
   718                          @sn:
   719  1c7f a900004c691f       	+ERROR E_SN
   720                          
   721                          ; ---------------------------------------------------------------- running
   722                          
   723                          ; start the statement at A5 (or the ':' or end of line before it)
   724                          newstmt:
   725  1c85 a05407             	ldy #D_STMTSP			; (STACKTOP, or the base of an FN/PROC call)
   726  1c88 b738               	lda [a6],y
   727  1c8a 1b                 	tcs
   728  1c8b 20fa1b             	jsr brkkey			; Ctrl-Z? (even behind keys typed ahead)
   729  1c8e f003               	beq @nb
   730  1c90 4c4f24             	jmp do_break
   731                          @nb:
   732  1c93 a07207b73829ff00   	+LDDB D_SNDF			; ON SOUND: a voice that ended calls its handler
   733  1c9b f003               	beq @nsd
   734  1c9d 2002af             	jsr sx_poll
   735                          @nsd:
   736  1ca0 a01400b7388500c8...	+LDD32 D_VARBOT,d0		; temporaries start again (below the caller's, in a call)
   737  1cad a05807b7388504c8...	+LDD32 D_TMPBASE,d1
   738  1cba 0504               	ora d1
   739  1cbc f014               	beq @tb
   740  1cbe a506c502d004a504...	+CMP32 d0,d1
   741  1cc8 b008               	bcs @tb
   742  1cca a5048500a5068502   	+MOV32 d1,d0
   743                          @tb:
   744  1cd2 a02000a5009738c8...	+STD32 d0,D_TMPPTR
   745                          	; low on space and some of the heap is dead: compact it now, while no temporary
   746                          	; string can be pointing into it
   747  1cdf a02400b738c8c817...	+TSTD32 D_GARBAGE
   748  1ce8 f023               	beq @s
   749  1cea a01c00             	ldy #D_STRTOP
   750  1ced 38                 	sec
   751  1cee a500               	lda d0
   752  1cf0 f738               	sbc [a6],y
   753  1cf2 8500               	sta d0
   754  1cf4 c8                 	iny
   755  1cf5 c8                 	iny
   756  1cf6 a502               	lda d0+2
   757  1cf8 f738               	sbc [a6],y
   758  1cfa 8502               	sta d0+2
   759  1cfc a502c90200d005a5...	+CMPI32 $22000,d0
   760  1d08 b003               	bcs @s
   761  1d0a 203382             	jsr gc
   762                          @s:
   763  1d0d 200211             	jsr tk_get5
   764  1d10 d003               	bne +
   765  1d12 4ccc1e             	jmp nextline
   766  1d15 c92000             +	cmp #' '
   767  1d18 f0f3               	beq @s
   768  1d1a c93a00             	cmp #':'
   769  1d1d f0ee               	beq @s
   770  1d1f a02c00             	ldy #D_STMT
   771  1d22 a534               	lda a5
   772  1d24 38                 	sec
   773  1d25 e90100             	sbc #1
   774  1d28 9738               	sta [a6],y
   775  1d2a c8                 	iny
   776  1d2b c8                 	iny
   777  1d2c a536               	lda a5+2
   778  1d2e e90000             	sbc #0
   779  1d31 9738               	sta [a6],y
   780  1d33 a500               	lda d0
   781  1d35 c98000             	cmp #$80
   782  1d38 b003               	bcs +
   783  1d3a 4cf31d             	jmp ns_let
   784  1d3d c9e800             +	cmp #TK_MID
   785  1d40 d006               	bne @nm
   786  1d42 20665b             	jsr st_midset
   787  1d45 828e00             	brl after_stmt
   788                          @nm:
   789  1d48 c9f900             	cmp #TK_SAVE
   790  1d4b d006               	bne @nl
   791  1d4d 20489d             	jsr st_save
   792  1d50 828300             	brl after_stmt
   793                          @nl:
   794  1d53 c9fa00             	cmp #TK_LOAD
   795  1d56 d006               	bne @nt
   796  1d58 203ca4             	jsr st_load
   797  1d5b 827800             	brl after_stmt
   798                          @nt:
   799  1d5e c9fb00             	cmp #TK_SAVETEXT
   800  1d61 d006               	bne @nu
   801  1d63 20199f             	jsr st_savetext
   802  1d66 826d00             	brl after_stmt
   803                          @nu:
   804  1d69 c9fc00             	cmp #TK_LOADTEXT
   805  1d6c d006               	bne @nk
   806  1d6e 20b49f             	jsr st_loadtext
   807  1d71 826200             	brl after_stmt
   808                          @nk:
   809  1d74 c9fd00             	cmp #TK_EDIT
   810  1d77 d003               	bne @nb2
   811  1d79 4c32a1             	jmp st_edit			; (it ends at ready)
   812                          @nb2:
   813  1d7c c9fe00             	cmp #TK_BEEP
   814  1d7f d006               	bne @ne
   815  1d81 207687             	jsr st_beep
   816  1d84 824f00             	brl after_stmt
   817                          @ne:
   818  1d87 c9ff00             	cmp #TK_EXT
   819  1d8a d03d               	bne @nx
   820  1d8c 200211             	jsr tk_get5			; a two byte token: TIMEGET, HELP... are statements
   821  1d8f c91600             	cmp #TX_OPEN			; the file statements: from a table
   822  1d92 900f               	bcc @xs
   823  1d94 c92000             	cmp #TX_RMDIR+1
   824  1d97 b00a               	bcs @xs				; (SLEEP: from the table)
   825  1d99 e91500             	sbc #TX_OPEN-1			; (carry clear)
   826  1d9c 0a                 	asl
   827  1d9d aa                 	tax
   828  1d9e fc6392             	jsr (fsttab,x)
   829  1da1 8033               	bra after_stmt
   830                          @xs:
   831  1da3 c92100             	cmp #TX_SPRITES			; the sprites: b816sx.a
   832  1da6 900a               	bcc @xs0
   833  1da8 c96200             	cmp #TX_SNDLAST+1
   834  1dab b005               	bcs @xs0
   835  1dad 2097ab             	jsr sx_stmt
   836  1db0 8024               	bra after_stmt
   837                          @xs0:
   838  1db2 a20000             	ldx #0
   839                          @xl:
   840  1db5 bd1c1e             	lda tk_xst,x
   841  1db8 f033               	beq ns_sn
   842  1dba c500               	cmp d0
   843  1dbc f006               	beq @xf
   844  1dbe e8                 	inx
   845  1dbf e8                 	inx
   846  1dc0 e8                 	inx
   847  1dc1 e8                 	inx
   848  1dc2 80f1               	bra @xl
   849                          @xf:
   850  1dc4 fc1e1e             	jsr (tk_xst+2,x)
   851  1dc7 800d               	bra after_stmt
   852                          @nx:
   853  1dc9 c9c100             	cmp #TK_LASTST+1
   854  1dcc b01f               	bcs ns_sn
   855  1dce 297f00             	and #$007f
   856  1dd1 0a                 	asl
   857  1dd2 aa                 	tax
   858  1dd3 fc4a1e             	jsr (stmttab,x)
   859                          after_stmt:
   860  1dd6 20ed0f             	jsr peek
   861  1dd9 f00f               	beq @ns
   862  1ddb a500               	lda d0
   863  1ddd 29ff00             	and #$00ff
   864  1de0 c93a00             	cmp #':'
   865  1de3 f005               	beq @ns
   866  1de5 c9a200             	cmp #TK_ELSE
   867  1de8 d003               	bne ns_sn
   868                          @ns:
   869  1dea 4c851c             	jmp newstmt
   870                          ns_sn:
   871  1ded a900004c691f       	+ERROR E_SN
   872                          ns_let:
   873  1df3 a500               	lda d0
   874  1df5 c92a00             	cmp #'*'			; *label: nothing to do
   875  1df8 d010               	bne @nl
   876                          @lb:
   877  1dfa 201011             	jsr tk_peek5
   878  1dfd 204d10             	jsr islabel
   879  1e00 b0d4               	bcs after_stmt
   880  1e02 e634d002e636       	+INC32 a5
   881  1e08 80f0               	bra @lb
   882                          @nl:
   883  1e0a a534d002c636c634   	+DEC32 a5
   884  1e12 201910             	jsr isalpha
   885  1e15 b0d6               	bcs ns_sn
   886  1e17 209631             	jsr st_let
   887  1e1a 80ba               	bra after_stmt
   888                          
   889                          ; the two byte statements: TX_ number, routine
   890                          tk_xst:
   891  1e1c 0c0063a60d00076f...	!word TX_HELP,st_help,TX_PACK,st_pack,TX_UNPACK,st_unpack
   892  1e28 0f00524e1000584e...	!word TX_GRADRECT,st_gradrect,TX_GRADCIRCLE,st_gradcircle,TX_DITHER,st_dither
   893  1e34 12002b761400c06a...	!word TX_DRAWTEXT,st_drawtext,TX_MLIST,st_mlist,TX_INGEST,st_ingest
   894  1e40 0100158720001e87...	!word TX_TIMEGET,st_timeget,TX_SLEEP,st_sleep,0
   895                          
   896                          stmttab:
   897  1e4a 79265c2e9c2f4727...	!word st_end,st_for,st_next,st_data,st_input,st_dim,st_read,st_let
   898  1e5a 0829ce289b2a9236...	!word st_goto,st_run,st_if,st_restore,st_gosub,st_return,st_rem,st_stop
   899  1e6a d529a928b631e726...	!word st_on,st_poke,st_print,st_cont,st_list,st_clear,st_new,st_cls
   900  1e7a df2751282f2cac2c...	!word st_locate,st_color,st_while,st_wend,st_repeat,st_until,st_switch,st_case
   901  1e8a 342e2e2c442b2e2c...	!word st_case,st_endsw,st_else,st_endif,st_call,st_monitor,st_monitor,st_delete
   902  1e9a 95277c2789272d35...	!word st_randomize,st_tron,st_troff,st_line,st_rem,st_lomem,st_himem
   903  1ea8 53466f46f546774a...	!word st_gr,st_text,st_grcls,st_plot,st_grcolor,st_rect,st_circle,st_fillrect,st_fillcircle
   904  1eba 9153b15a0e64665d...	!word st_def,st_swap,st_renum,st_resume,st_error,st_elseif,st_labels,st_arrays,st_proc
   905                          
   906                          ; the end of a line: go on to the next one
   907                          nextline:
   908  1ecc a02800b7388520c8...	+LDD32 D_CURLIN,a0
   909  1ed9 20111a             	jsr tk_lnum
   910  1edc f022               	beq @direct
   911  1ede 20281a             	jsr tk_nxl
   912  1ee1 f006               	beq @end
   913  1ee3 20031f             	jsr enterline
   914  1ee6 4c851c             	jmp newstmt
   915                          @end:
   916  1ee9 a06007b738c8c817...	+TSTD32 D_CALLFR		; the end of the program in an FN/PROC body
   917  1ef2 f006               	beq @pend
   918  1ef4 a91b004c691f       	+ERROR E_DF
   919                          @pend:
   920  1efa 201395             	jsr closeall			; the program ended: as END
   921  1efd 20aeae             	jsr sx_halt
   922                          @direct:
   923  1f00 4c9104             	jmp ready
   924                          
   925                          ; make A0 the current line, A5 its start
   926                          enterline:
   927  1f03 a02800a5209738c8...	+STD32 a0,D_CURLIN
   928  1f10 18                 	clc
   929  1f11 a520               	lda a0
   930  1f13 690600             	adc #LH
   931  1f16 8534               	sta a5
   932  1f18 a522               	lda a0+2
   933  1f1a 690000             	adc #0
   934  1f1d 8536               	sta a5+2
   935  1f1f a05800e220a90097...	+CLRDB D_SLIF
   936  1f2a a05900b73829ff00   	+LDDB D_TRACE
   937  1f32 f01f               	beq @r
   938  1f34 a95b00             	lda #'['
   939  1f37 20f51b             	jsr tk_putc
   940  1f3a 20111a             	jsr tk_lnum
   941  1f3d 20290f             	jsr pint
   942  1f40 a95d00             	lda #']'
   943  1f43 20f51b             	jsr tk_putc
   944  1f46 a02800b7388520c8...	+LDD32 D_CURLIN,a0
   945                          @r:
   946  1f53 60                 	rts
   947                          
   948                          ; go to line D0
   949                          goline:
   950  1f54 203e0b             	jsr findline
   951  1f57 a5040506           	+TST32 d1
   952  1f5b f006               	beq @us
   953  1f5d 20031f             	jsr enterline
   954  1f60 4c851c             	jmp newstmt
   955                          @us:
   956  1f63 a902004c691f       	+ERROR E_US
   957                          
   958                          ; ---------------------------------------------------------------- errors and break
   959                          
   960                          ; error A (16 bits)
   961                          error:
   962  1f69 a2ffdf             	ldx #STACKTOP
   963  1f6c 9a                 	txs
   964  1f6d 48                 	pha
   965  1f6e 201ea4             	jsr lsabort			; (LOADTEXT's file, if it was reading one)
   966  1f71 a0fa07b738c8c817...	+TSTD32 D_EDP
   967  1f7a f004               	beq +
   968  1f7c 68                 	pla
   969  1f7d 4ca2a3             	jmp ederr			; EDIT taking in its text: on to the next line
   970  1f80 68                 +	pla
   971  1f81 48                 	pha				; the error
   972  1f82 a06007b738c8c817...	+TSTD32 D_CALLFR		; inside an FN/PROC body: not trapped
   973  1f8b 48                 	pha
   974  1f8c 207d05             	jsr toplevel
   975  1f8f 68                 	pla
   976  1f90 8508               	sta d2
   977  1f92 68                 	pla
   978  1f93 8500               	sta d0
   979  1f95 6402               	stz d0+2
   980  1f97 c91700             	cmp #E_UP
   981  1f9a f013               	beq @num
   982  1f9c aa                 	tax
   983  1f9d bd2124             	lda gwnum,x
   984  1fa0 29ff00             	and #$00ff
   985  1fa3 a02407             	ldy #D_ERRNUM
   986  1fa6 9738               	sta [a6],y
   987  1fa8 c8                 	iny
   988  1fa9 c8                 	iny
   989  1faa a90000             	lda #0
   990  1fad 9738               	sta [a6],y
   991                          @num:
   992  1faf a500               	lda d0
   993  1fb1 a02c079738         	+STD D_ERRCODE
   994  1fb6 a02800b7388520c8...	+LDD32 D_CURLIN,a0
   995  1fc3 20111a             	jsr tk_lnum
   996  1fc6 08                 	php
   997  1fc7 a02807a5049738c8...	+STD32 d1,D_ERRLINE
   998  1fd4 28                 	plp
   999  1fd5 d00e               	bne @p
  1000  1fd7 a02807a900009738...	+CLRD32 D_ERRLINE
  1001  1fe3 806f               	bra @show			; direct commands aren't trapped
  1002                          @p:
  1003  1fe5 a508               	lda d2
  1004  1fe7 d06b               	bne @show
  1005  1fe9 a02e07b73829ff00   	+LDDB D_ONERRF
  1006  1ff1 f061               	beq @show
  1007  1ff3 a02f07b73829ff00   	+LDDB D_INERR
  1008  1ffb d057               	bne @show			; an error in the handler stops the program
  1009  1ffd a00c07a5209738c8...	+STD32 a0,D_ERRLIN
  1010  200a a02c00b7388540c8...	+LDD32 D_STMT,t0
  1011  2017 a01007a5409738c8...	+STD32 t0,D_ERRSTMT
  1012  2024 a500               	lda d0
  1013  2026 851c               	sta d7
  1014  2028 a00807b7388500c8...	+LDD32 D_ONERR,d0
  1015  2035 203e0b             	jsr findline
  1016  2038 a5040506           	+TST32 d1
  1017  203c f012               	beq @nh
  1018  203e a9ff00             	lda #$ff
  1019  2041 a02f07e2209738c2...	+STDB D_INERR
  1020  204a 20031f             	jsr enterline
  1021  204d 4c851c             	jmp newstmt
  1022                          @nh:
  1023  2050 a51c               	lda d7
  1024  2052 8500               	sta d0
  1025                          @show:
  1026  2054 a02f07e220a90097...	+CLRDB D_INERR
  1027  205f a02807b738c8c817...	+TSTD32 D_ERRLINE		; a program stopped: its voices too
  1028  2068 f003               	beq +
  1029  206a 20aeae             	jsr sx_halt
  1030                          +
  1031  206d a02c07b738         	+LDD D_ERRCODE			; (d0 was changed by tk_lnum)
  1032  2072 48                 	pha
  1033  2073 203d46             	jsr textback
  1034  2076 20460e             	jsr col0
  1035  2079 a93f00             	lda #'?'
  1036  207c 20f51b             	jsr tk_putc
  1037  207f 68                 	pla
  1038  2080 a21221             	ldx #errmsgs
  1039  2083 20c413             	jsr tk_putn
  1040  2086 a02c07b738         	+LDD D_ERRCODE
  1041  208b c91700             	cmp #E_UP
  1042  208e d017               	bne @e
  1043  2090 64006402           	+CLR32 d0
  1044  2094 a02407b7388504c8...	+LDD32 D_ERRNUM,d1
  1045  20a1 20380e             	jsr space
  1046  20a4 20290f             	jsr pint
  1047                          @e:
  1048  20a7 20500e             	jsr pstr
  1049  20aa 206572726f7200     	!tx " error",0
  1050  20b1 20f420             	jsr inline
  1051  20b4 a02c07b738         	+LDD D_ERRCODE
  1052  20b9 c92d00             	cmp #E_PM
  1053  20bc d008               	bne tk_stop2
  1054  20be 2026ac             	jsr sx_pmshow			; (what was in the way)
  1055  20c1 8003               	bra tk_stop2
  1056                          ; " in <line>", a new line, no CONT, the control stack empty, and back to Ready
  1057                          tk_stop:
  1058  20c3 20f420             	jsr inline
  1059                          tk_stop2:
  1060  20c6 20330e             	jsr crlf
  1061  20c9 a04000a900009738...	+CLRD32 D_CONTPTR
  1062  20d5 18a5386900288540...	+LEAD D_CSTTOP,t0
  1063  20e4 a03000a5409738c8...	+STD32 t0,D_CSP
  1064  20f1 4c9104             	jmp ready
  1065                          
  1066                          ; print " in <line>" unless it was a direct command
  1067                          inline:
  1068  20f4 a02800b7388520c8...	+LDD32 D_CURLIN,a0
  1069  2101 20111a             	jsr tk_lnum
  1070  2104 f00b               	beq @r
  1071  2106 20500e             	jsr pstr
  1072  2109 20696e2000         	!tx " in ",0
  1073  210e 4c290f             	jmp pint
  1074                          @r:
  1075  2111 60                 	rts
  1076                          
  1077                          errmsgs:
  1078  2112 53796e746178004f...	!tx "Syntax",0,"Out of memory",0,"Undefined line",0,"Type mismatch",0
  1079  2144 4f766572666c6f77...	!tx "Overflow",0,"Division by zero",0,"Illegal function call",0
  1080  2174 4e45585420776974...	!tx "NEXT without FOR",0,"RETURN without GOSUB",0,"Out of DATA",0
  1081  21a6 4261642073756273...	!tx "Bad subscript",0,"Redimensioned array",0,"String too long",0
  1082  21d8 43616e277420636f...	!tx "Can't continue",0,"Formula too complex",0,"WEND without WHILE",0
  1083  220e 554e54494c207769...	!tx "UNTIL without REPEAT",0,"WHILE without WEND",0,"IF without ENDIF",0
  1084  2247 5357495443482077...	!tx "SWITCH without ENDSWITCH",0,"Line too long",0,"Undefined function",0
  1085  2281 524553554d452077...	!tx "RESUME without",0,"Unprintable",0,"Illegal direct",0,"Undefined label",0,"Array not dimensioned",0
  1086  22d1 4445462077697468...	!tx "DEF without END",0,"END FN without RETURN",0,"END PROC without PROC",0
  1087  230d 4e6f742061207061...	!tx "Not a packed program",0,"Packed by another BASIC version",0
  1088  2342 4261642066696c65...	!tx "Bad file number",0,"File not found",0,"Bad file mode",0,"File already open",0
  1089  2381 4465766963652049...	!tx "Device I/O error",0,"File already exists",0,"Disk full",0,"Input past end",0
  1090  23bf 4261642066696c65...	!tx "Bad file name",0,"Too many files",0,"Device unavailable",0,"Permission denied",0
  1091  2401 50617468206e6f74...	!tx "Path not found",0,"Protected memory",0
  1092                          
  1093                          ; the error numbers ERR gives (the GW-BASIC numbers where there is one), by error
  1094                          gwnum:
  1095  2421 0207080d060b0501...	!byte 2,7,8,13,6,11,5,1,3,4,9,10,15,17,16,30,31,29,32,33,23,18,20,0,12,8,35,36,37,38
  1096  243f 2728               	!byte 39,40
  1097  2441 34353637393a3d3e...	!byte 52,53,54,55,57,58,61,62,64,67,68,70,76,41
  1098                          
  1099                          ; Ctrl-Z: stop, remembering where for CONT
  1100                          do_break:
  1101  244f 20a3ae             	jsr sx_sndoff			; (the voices stopped)
  1102  2452 203d46             	jsr textback
  1103  2455 20460e             	jsr col0
  1104  2458 a06007b738c8c817...	+TSTD32 D_CALLFR
  1105  2461 f009               	beq @top
  1106  2463 207d05             	jsr toplevel			; stopped inside an FN/PROC: no CONT
  1107  2466 20b024             	jsr tk_break
  1108  2469 4cc320             	jmp tk_stop
  1109                          @top:
  1110  246c a04000a5349738c8...	+STD32 a5,D_CONTPTR
  1111  2479 a02800b7388520c8...	+LDD32 D_CURLIN,a0
  1112  2486 a03c00a5209738c8...	+STD32 a0,D_CONTLIN
  1113  2493 20111a             	jsr tk_lnum
  1114  2496 d00c               	bne @p
  1115  2498 a04000a900009738...	+CLRD32 D_CONTPTR		; can't continue a direct command
  1116                          @p:
  1117  24a4 20b024             	jsr tk_break
  1118  24a7 20f420             	jsr inline
  1119  24aa 20330e             	jsr crlf
  1120  24ad 4c9104             	jmp ready
  1121                          
  1122                          tk_break:
  1123  24b0 20500e             	jsr pstr
  1124  24b3 427265616b00       	!tx "Break",0
  1125  24b9 60                 	rts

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
    12  24ba 20ed0f             	jsr peek
    13  24bd a500               	lda d0
    14  24bf 29ff00             	and #$00ff
    15  24c2 60                 	rts
    16                          
    17                          ; A = the byte at A0, A0 + 1, Z set if it's 0
    18                          fl_getb:
    19  24c3 a720               	lda [a0]
    20  24c5 e620d002e622       	+INC32 a0
    21  24cb 29ff00             	and #$00ff
    22  24ce 60                 	rts
    23                          
    24                          ; A0 to the next token outside strings: A = it, carry clear. carry set at the end of the
    25                          ; line, or at REM or '
    26                          fl_tok:
    27  24cf 20c324             	jsr fl_getb
    28  24d2 f01d               	beq @no
    29  24d4 c92200             	cmp #34
    30  24d7 d00c               	bne @t
    31                          @q:
    32  24d9 20c324             	jsr fl_getb
    33  24dc f013               	beq @no
    34  24de c92200             	cmp #34
    35  24e1 d0f6               	bne @q
    36  24e3 80ea               	bra fl_tok
    37                          @t:
    38  24e5 c98e00             	cmp #TK_REM
    39  24e8 f007               	beq @no
    40  24ea c9ac00             	cmp #TK_APOS
    41  24ed f002               	beq @no
    42  24ef 18                 	clc
    43  24f0 60                 	rts
    44                          @no:
    45  24f1 38                 	sec
    46  24f2 60                 	rts
    47                          
    48                          ; t0 = the long at [A0],Y
    49                          fl_ld0:
    50  24f3 b720               	lda [a0],y
    51  24f5 8540               	sta t0
    52  24f7 c8                 	iny
    53  24f8 c8                 	iny
    54  24f9 b720               	lda [a0],y
    55  24fb 8542               	sta t0+2
    56  24fd 60                 	rts
    57                          
    58                          ; the long at [A0],Y = t0
    59                          fl_st0:
    60  24fe a540               	lda t0
    61  2500 9720               	sta [a0],y
    62  2502 c8                 	iny
    63  2503 c8                 	iny
    64  2504 a542               	lda t0+2
    65  2506 9720               	sta [a0],y
    66  2508 60                 	rts
    67                          
    68                          ; the long at [A2],Y to the pseudo register at X (a direct page address). Y + 4
    69                          fl_ldl:
    70  2509 b728               	lda [a2],y
    71  250b 9500               	sta 0,x
    72  250d c8                 	iny
    73  250e c8                 	iny
    74  250f b728               	lda [a2],y
    75  2511 9502               	sta 2,x
    76  2513 c8                 	iny
    77  2514 c8                 	iny
    78  2515 60                 	rts
    79                          
    80                          ; copy 16 bytes (fl_cpv) or A words (fl_cpn) in the block: from D_x (X) to D_y (Y)
    81                          fl_cpv:
    82  2516 a90800             	lda #8
    83                          fl_cpn:
    84  2519 8540               	sta t0
    85                          @l:
    86  251b 5a                 	phy
    87  251c 9b                 	txy
    88  251d b738               	lda [a6],y
    89  251f 7a                 	ply
    90  2520 9738               	sta [a6],y
    91  2522 e8                 	inx
    92  2523 e8                 	inx
    93  2524 c8                 	iny
    94  2525 c8                 	iny
    95  2526 c640               	dec t0
    96  2528 d0f1               	bne @l
    97  252a 60                 	rts
    98                          
    99                          ; A = the type of the innermost multi-line FN/PROC call (FN_TYPE), 0 if none. -> A0 frame
   100                          fl_calltype:
   101  252b a06007b7388520c8...	+LDD32 D_CALLFR, a0
   102  2538 0520               	ora a0
   103  253a f005               	beq @r
   104  253c a0d001             	ldy #FN_TYPE
   105  253f b720               	lda [a0],y
   106                          @r:
   107  2541 60                 	rts
   108                          
   109                          ; A0 = D_CSP, A1 = the top of the control stack
   110                          fl_csp:
   111  2542 a03000b7388520c8...	+LDD32 D_CSP, a0
   112  254f 18a5386900288524...	+LEAD D_CSTTOP, a1
   113  255e 60                 	rts
   114                          
   115                          ; A = the type of the frame on top of the control stack (A0), 0 (Z set) if it's empty
   116                          fl_toptype:
   117  255f 204225             	jsr fl_csp
   118                          ; A = the type of the frame at A0, 0 (Z set) if A0 is at the top (A1)
   119                          fl_type:
   120  2562 a522c526d004a520...	+CMP32 a1, a0
   121  256c b003               	bcs @e
   122  256e a720               	lda [a0]			; FR_TYPE
   123  2570 60                 	rts
   124                          @e:
   125  2571 a90000             	lda #0
   126  2574 60                 	rts
   127                          
   128                          ; A0 to the next frame
   129                          fl_skip:
   130  2575 18a5206934008520...	+ADDI32 FRAME, a0
   131  2584 60                 	rts
   132                          
   133                          ; drop the frame at A0 and everything above it: D_CSP = A0 + FRAME
   134                          fl_pop:
   135  2585 207525             	jsr fl_skip
   136  2588 a03000a5209738c8...	+STD32 a0, D_CSP
   137  2595 60                 	rts
   138                          
   139                          ; the frame at A0 -> D_CURLIN, A5, D_SLIF
   140                          fl_resume:
   141  2596 a00800             	ldy #FR_LINE
   142  2599 20f324             	jsr fl_ld0
   143  259c a02800a5409738c8...	+STD32 t0, D_CURLIN
   144  25a9 a00c00             	ldy #FR_TEXT
   145  25ac b720               	lda [a0],y
   146  25ae 8534               	sta a5
   147  25b0 c8                 	iny
   148  25b1 c8                 	iny
   149  25b2 b720               	lda [a0],y
   150  25b4 8536               	sta a5+2
   151  25b6 a03000             	ldy #FR_SLIF
   152  25b9 b720               	lda [a0],y
   153  25bb a05800e2209738c2...	+STDB D_SLIF
   154  25c4 60                 	rts
   155                          
   156                          ; push a frame of type A that comes back to A5 in this line -> A0
   157                          fl_pushf:
   158  25c5 48                 	pha
   159  25c6 203029             	jsr pushframe
   160  25c9 68                 	pla
   161  25ca 8720               	sta [a0]			; FR_TYPE
   162  25cc a02800b7388540c8...	+LDD32 D_CURLIN, t0
   163  25d9 a00800             	ldy #FR_LINE
   164  25dc 20fe24             	jsr fl_st0
   165  25df a5348540a5368542   	+MOV32 a5, t0
   166  25e7 a00c00             	ldy #FR_TEXT
   167  25ea 20fe24             	jsr fl_st0
   168  25ed a05800b73829ff00   	+LDDB D_SLIF
   169  25f5 a03000             	ldy #FR_SLIF
   170  25f8 e220               	+A8
   171  25fa 9720               	sta [a0],y
   172  25fc c220               	+A16
   173  25fe 60                 	rts
   174                          
   175                          ; Z set if FR_VAR of the frame at A0 is D7
   176                          fl_isvar:
   177  25ff a00400             	ldy #FR_VAR
   178  2602 b720               	lda [a0],y
   179  2604 c51c               	cmp d7
   180  2606 d006               	bne @r
   181  2608 c8                 	iny
   182  2609 c8                 	iny
   183  260a b720               	lda [a0],y
   184  260c c51e               	cmp d7+2
   185                          @r:
   186  260e 60                 	rts
   187                          
   188                          ; start scanning statements: A0 = A5, A1 = D_CURLIN, D5 = 0 (nesting), past this statement
   189                          fl_scan0:
   190  260f a5348520a5368522   	+MOV32 a5, a0
   191  2617 a02800b7388524c8...	+LDD32 D_CURLIN, a1
   192  2624 6414               	stz d5
   193  2626 6416               	stz d5+2
   194  2628 4c5e10             	jmp skipstmt
   195                          
   196                          ; the next statement (nextstmt), then its first byte (peeka0): A = it, carry clear.
   197                          ; carry set at the end of the program
   198                          fl_nextpk:
   199  262b 20b010             	jsr nextstmt
   200  262e 300a               	bmi @e
   201  2630 20ed10             	jsr peeka0
   202  2633 a500               	lda d0
   203  2635 29ff00             	and #$00ff
   204  2638 18                 	clc
   205  2639 60                 	rts
   206                          @e:
   207  263a 38                 	sec
   208  263b 60                 	rts
   209                          
   210                          ; carry on at A0 + 1 in line A1 (past the keyword found): after_stmt
   211                          fl_past:
   212  263c e620d002e622       	+INC32 a0
   213  2642 204826             	jsr fl_go
   214  2645 4cd61d             	jmp after_stmt
   215                          
   216                          ; A5 = A0, D_CURLIN = A1, not in a one line IF
   217                          fl_go:
   218  2648 a5208534a5228536   	+MOV32 a0, a5
   219  2650 a02800a5249738c8...	+STD32 a1, D_CURLIN
   220  265d a05800e220a90097...	+CLRDB D_SLIF
   221  2668 60                 	rts
   222                          
   223                          ; RUN: clear everything, no CONT
   224                          fl_clr:
   225  2669 200c0d             	jsr clear_all
   226  266c a04000a900009738...	+CLRD32 D_CONTPTR
   227  2678 60                 	rts
   228                          
   229                          ; ---------------------------------------------------------------- simple statements
   230                          
   231                          st_end:
   232  2679 20ba24             	jsr fl_peek
   233  267c c9c000             	cmp #TK_PROC
   234  267f f01a               	beq @proc
   235  2681 c9cc00             	cmp #TK_FN
   236  2684 f029               	beq @fn
   237  2686 a04000a900009738...	+CLRD32 D_CONTPTR
   238  2692 201395             	jsr closeall
   239  2695 20aeae             	jsr sx_halt			; (the voices stopped)
   240  2698 4c9104             	jmp ready
   241                          @proc:
   242  269b e634d002e636       	+INC32 a5
   243  26a1 202b25             	jsr fl_calltype
   244  26a4 c90200             	cmp #2
   245  26a7 f00c               	beq endcall
   246  26a9 a91d004c691f       	+ERROR E_EP
   247                          @fn:
   248  26af a91c004c691f       	+ERROR E_EF			; an FN has to end with RETURN value
   249                          
   250                          ; the end of a multi-line FN/PROC: drop its control stack, back to ucall
   251                          endcall:
   252  26b5 204225             	jsr fl_csp
   253                          @l:
   254  26b8 206225             	jsr fl_type
   255  26bb f017               	beq @r
   256  26bd c90500             	cmp #F_CALL
   257  26c0 08                 	php
   258  26c1 207525             	jsr fl_skip
   259  26c4 28                 	plp
   260  26c5 d0f1               	bne @l
   261  26c7 a03000a5209738c8...	+STD32 a0, D_CSP
   262                          @r:
   263  26d4 a05407             	ldy #D_STMTSP
   264  26d7 b738               	lda [a6],y
   265  26d9 1b                 	tcs
   266  26da 60                 	rts
   267                          
   268                          st_stop:
   269  26db 4c4f24             	jmp do_break
   270                          
   271                          st_new:
   272  26de 20ec0c             	jsr do_new
   273  26e1 4c9104             	jmp ready
   274                          
   275                          st_clear:
   276  26e4 4c0c0d             	jmp clear_all
   277                          
   278                          st_cont:
   279  26e7 a04000b7388540c8...	+LDD32 D_CONTPTR, t0
   280  26f4 0540               	ora t0
   281  26f6 f03c               	beq @cn
   282  26f8 a5408534a5428536   	+MOV32 t0, a5
   283  2700 a04000a900009738...	+CLRD32 D_CONTPTR
   284  270c a03c00b7388540c8...	+LDD32 D_CONTLIN, t0
   285  2719 a02800a5409738c8...	+STD32 t0, D_CURLIN
   286  2726 a05800e220a90097...	+CLRDB D_SLIF
   287  2731 4c851c             	jmp newstmt
   288                          @cn:
   289  2734 a90d004c691f       	+ERROR E_CN
   290                          
   291                          st_rem:
   292  273a a5348520a5368522   	+MOV32 a5, a0
   293  2742 20a010             	jsr skipeol
   294  2745 800b               	bra fl_seta5
   295                          
   296                          st_data:
   297  2747 a5348520a5368522   	+MOV32 a5, a0
   298  274f 205e10             	jsr skipstmt
   299                          fl_seta5:
   300  2752 a5208534a5228536   	+MOV32 a0, a5
   301  275a 60                 	rts
   302                          
   303                          st_monitor:
   304  275b 20a3ae             	jsr sx_sndoff			; (the voices stopped)
   305  275e e220               	+A8
   306  2760 a900               	lda #0
   307  2762 8f7efc1b           	sta IO_SPRON			; (the sprites off)
   308  2766 8f84fc1b           	sta IO_LAYER			; (and the tile layer)
   309  276a 8f85fc1b           	sta IO_LAYER+1
   310  276e 8f86fc1b           	sta IO_LAYER+2
   311  2772 8f87fc1b           	sta IO_LAYER+3
   312  2776 c220               	+A16
   313  2778 5c03001c           	jml $1c0003
   314                          
   315                          st_tron:
   316  277c a9ff00             	lda #$ff
   317  277f a05900e2209738c2...	+STDB D_TRACE
   318  2788 60                 	rts
   319                          st_troff:
   320  2789 a05900e220a90097...	+CLRDB D_TRACE
   321  2794 60                 	rts
   322                          
   323                          st_randomize:
   324  2795 20ba24             	jsr fl_peek			; the random numbers come from the machine: nothing to seed
   325  2798 f008               	beq @r
   326  279a c93a00             	cmp #':'
   327  279d f003               	beq @r
   328  279f 4c713f             	jmp eval
   329                          @r:
   330  27a2 60                 	rts
   331                          
   332                          st_cls:
   333  27a3 e220               	+A8
   334  27a5 a920               	lda #' '
   335  27a7 8f12fc1b           	sta IO_CON_CHAROUT
   336  27ab a500               	lda d0
   337  27ad 8f10fc1b           	sta IO_CON_CLS
   338  27b1 a900               	lda #0
   339  27b3 8f14fc1b           	sta IO_CON_CURSORH
   340  27b7 8f15fc1b           	sta IO_CON_CURSORV
   341  27bb c220               	+A16
   342  27bd 60                 	rts
   343                          
   344                          ; D0 = 1, D1 = 2: gargs
   345                          fl_g12:
   346  27be a90100             	lda #1
   347  27c1 8500               	sta d0
   348  27c3 6402               	stz d0+2
   349  27c5 1a                 	inc
   350  27c6 8504               	sta d1
   351  27c8 6406               	stz d1+2
   352  27ca 4c8845             	jmp gargs
   353                          
   354                          ; D1 must be below 16
   355                          fl_lt16:
   356  27cd a506               	lda d1+2
   357  27cf d008               	bne fl_fc
   358  27d1 a504               	lda d1
   359  27d3 c91000             	cmp #16
   360  27d6 b001               	bcs fl_fc
   361  27d8 60                 	rts
   362                          
   363                          fl_fc:
   364  27d9 a906004c691f       	+ERROR E_FC
   365                          
   366                          ; LOCATE(column, row) or LOCATE(row): move the text cursor (0 based)
   367                          st_locate:
   368  27df 20be27             	jsr fl_g12
   369  27e2 a0c001b738850cc8...	+LDD32 D_GARG, d3		; column
   370  27ef a0c401b7388508c8...	+LDD32 D_GARG+4, d2		; row
   371  27fc a0e001b738         	+LDD D_GCNT
   372  2801 c90100             	cmp #1
   373  2804 d00c               	bne @chk
   374  2806 a50c8508a50e850a   	+MOV32 d3, d2			; just a row: column 0
   375  280e 640c640e           	+CLR32 d3
   376                          @chk:
   377  2812 a25000             	ldx #80
   378  2815 a02200             	ldy #34
   379  2818 e220               	+A8
   380  281a af20fc1b           	lda IO_VIDMODE
   381  281e c909               	cmp #9
   382  2820 c220               	+A16
   383  2822 f006               	beq @s
   384  2824 a22800             	ldx #40
   385  2827 a01100             	ldy #17
   386                          @s:
   387  282a 8640               	stx t0
   388  282c 8444               	sty t1
   389  282e a50e               	lda d3+2
   390  2830 050a               	ora d2+2
   391  2832 d0a5               	bne fl_fc
   392  2834 a50c               	lda d3
   393  2836 c540               	cmp t0
   394  2838 b09f               	bcs fl_fc
   395  283a a508               	lda d2
   396  283c c544               	cmp t1
   397  283e b099               	bcs fl_fc
   398  2840 e220               	+A8
   399  2842 a50c               	lda d3
   400  2844 8f14fc1b           	sta IO_CON_CURSORH
   401  2848 a508               	lda d2
   402  284a 8f15fc1b           	sta IO_CON_CURSORV
   403  284e c220               	+A16
   404  2850 60                 	rts
   405                          
   406                          ; COLOR(foreground [, background]): text colors, 0-15
   407                          st_color:
   408  2851 20be27             	jsr fl_g12
   409  2854 a0c001b7388504c8...	+LDD32 D_GARG, d1
   410  2861 20cd27             	jsr fl_lt16
   411  2864 e220               	+A8
   412  2866 af11fc1b           	lda IO_CON_COLOR
   413  286a c220               	+A16
   414  286c 29f000             	and #$f0
   415  286f 0504               	ora d1
   416  2871 8508               	sta d2
   417  2873 a0e001b738         	+LDD D_GCNT
   418  2878 c90200             	cmp #2
   419  287b d021               	bne @set
   420  287d a0c401b7388504c8...	+LDD32 D_GARG+4, d1
   421  288a 20cd27             	jsr fl_lt16
   422  288d a504               	lda d1
   423  288f 0a                 	asl
   424  2890 0a                 	asl
   425  2891 0a                 	asl
   426  2892 0a                 	asl
   427  2893 8540               	sta t0
   428  2895 a508               	lda d2
   429  2897 290f00             	and #$0f
   430  289a 0540               	ora t0
   431  289c 8508               	sta d2
   432                          @set:
   433  289e e220               	+A8
   434  28a0 a508               	lda d2
   435  28a2 8f11fc1b           	sta IO_CON_COLOR
   436  28a6 c220               	+A16
   437  28a8 60                 	rts
   438                          
   439                          ; POKE address, byte
   440                          st_poke:
   441  28a9 20dd83             	jsr evaladdr
   442  28ac d406d404           	+PUSH32 d1
   443  28b0 a92c00850020fe0f   	+EXPECT ','
   444  28b8 20e783             	jsr evalbyte
   445  28bb 688520688522       	+POP32 a0
   446  28c1 e220               	+A8
   447  28c3 a504               	lda d1
   448  28c5 8720               	sta [a0]
   449  28c7 c220               	+A16
   450  28c9 60                 	rts
   451                          
   452                          ; CALL address [, D0 [, D1 ...]]
   453                          st_call:
   454  28ca 20bd8c             	jsr docall
   455  28cd 60                 	rts
   456                          
   457                          ; ---------------------------------------------------------------- RUN, GOTO, GOSUB, ON
   458                          
   459                          st_run:
   460  28ce 20ba24             	jsr fl_peek
   461  28d1 204110             	jsr isjump
   462  28d4 b013               	bcs @top
   463  28d6 202e06             	jsr jumpline
   464  28d9 d402d400           	+PUSH32 d0
   465  28dd 206926             	jsr fl_clr
   466  28e0 688500688502       	+POP32 d0
   467  28e6 4c541f             	jmp goline
   468                          @top:
   469  28e9 206926             	jsr fl_clr
   470  28ec 18a5386900408520...	+LEAD D_SIZE, a0
   471  28fb a720               	lda [a0]
   472  28fd f006               	beq @r
   473  28ff 20031f             	jsr enterline
   474  2902 4c851c             	jmp newstmt
   475                          @r:
   476  2905 4c9104             	jmp ready
   477                          
   478                          st_goto:
   479  2908 202e06             	jsr jumpline
   480  290b 4c541f             	jmp goline
   481                          
   482                          st_gosub:
   483  290e 202e06             	jsr jumpline
   484  2911 d402d400           	+PUSH32 d0
   485  2915 202129             	jsr gosubframe
   486  2918 688500688502       	+POP32 d0
   487  291e 4c541f             	jmp goline
   488                          
   489                          ; push a GOSUB frame returning to A5
   490                          gosubframe:
   491  2921 a90200             	lda #F_GOSUB
   492  2924 20c525             	jsr fl_pushf
   493  2927 a00200             	ldy #FR_KIND			; (1: ON SOUND's)
   494  292a a90000             	lda #0
   495  292d 9720               	sta [a0],y
   496  292f 60                 	rts
   497                          
   498                          ; make room for a frame on the control stack -> A0
   499                          pushframe:
   500  2930 a03000b7388520c8...	+LDD32 D_CSP, a0
   501  293d 38a520e934008520...	+SUBI32 FRAME, a0
   502  294c 18a5386900088524...	+LEAD D_CSTBOT, a1
   503  295b a522c526d004a520...	+CMP32 a1, a0
   504  2965 900e               	bcc @om
   505  2967 a03000a5209738c8...	+STD32 a0, D_CSP
   506  2974 60                 	rts
   507                          @om:
   508  2975 a901004c691f       	+ERROR E_OM
   509                          
   510                          st_return:
   511  297b 20ba24             	jsr fl_peek			; RETURN value: the end of an FN
   512  297e f018               	beq @g
   513  2980 c93a00             	cmp #':'
   514  2983 f013               	beq @g
   515  2985 c9a200             	cmp #TK_ELSE
   516  2988 f00e               	beq @g
   517  298a 202b25             	jsr fl_calltype
   518  298d c90100             	cmp #1
   519  2990 d03d               	bne @rg
   520  2992 20713f             	jsr eval
   521  2995 4cb526             	jmp endcall
   522                          @g:
   523  2998 204225             	jsr fl_csp
   524                          @l:
   525  299b 206225             	jsr fl_type
   526  299e f02f               	beq @rg
   527  29a0 c90200             	cmp #F_GOSUB
   528  29a3 f00a               	beq @f
   529  29a5 c90500             	cmp #F_CALL
   530  29a8 f025               	beq @rg
   531  29aa 207525             	jsr fl_skip
   532  29ad 80ec               	bra @l
   533                          @f:
   534  29af 209625             	jsr fl_resume
   535  29b2 a00200             	ldy #FR_KIND
   536  29b5 b720               	lda [a0],y
   537  29b7 48                 	pha
   538  29b8 208525             	jsr fl_pop
   539  29bb 68                 	pla
   540  29bc d003               	bne +
   541  29be 4cd61d             	jmp after_stmt
   542  29c1 a07307e220a90097...+	+CLRDB D_SNDIN			; the end of ON SOUND's handler: back to the statement it
   543  29cc 4c851c             	jmp newstmt			; came before
   544                          @rg:
   545  29cf a908004c691f       	+ERROR E_RG
   546                          
   547                          ; ON expr GOTO/GOSUB line, line, ...
   548                          st_on:
   549  29d5 20ba24             	jsr fl_peek
   550  29d8 c9ff00             	cmp #TK_EXT			; ON SOUND GOSUB
   551  29db d013               	bne @ns
   552  29dd a00100             	ldy #1
   553  29e0 b734               	lda [a5],y
   554  29e2 29ff00             	and #$00ff
   555  29e5 c95b00             	cmp #TX_SOUND
   556  29e8 d003               	bne +
   557  29ea 4c6daf             	jmp sx_onsound
   558  29ed a9ff00             +	lda #TK_EXT
   559                          @ns:
   560  29f0 c9bc00             	cmp #TK_ERROR
   561  29f3 f01e               	beq @oe
   562  29f5 c9f300             	cmp #TK_ERR			; ON ERR GOTO line: the same as ON ERROR GOTO (ON (ERR)
   563  29f8 d01c               	bne @ne				; GOTO ... is the computed GOTO)
   564  29fa d436d434           	+PUSH32 a5
   565  29fe e634d002e636       	+INC32 a5
   566  2a04 20ba24             	jsr fl_peek
   567  2a07 aa                 	tax
   568  2a08 688534688536       	+POP32 a5
   569  2a0e e08800             	cpx #TK_GOTO
   570  2a11 d003               	bne @ne
   571                          @oe:
   572  2a13 4ce65c             	jmp st_onerror
   573                          @ne:
   574  2a16 20c883             	jsr evalint
   575  2a19 a504851ca506851e   	+MOV32 d1, d7			; the choice (only the low long matters if the high is 0)
   576  2a21 a5000502           	+TST32 d0
   577  2a25 f004               	beq @k
   578  2a27 641c641e           	+CLR32 d7			; way out of range: nothing chosen
   579                          @k:
   580  2a2b 20ba24             	jsr fl_peek
   581  2a2e 8518               	sta d6
   582  2a30 c98800             	cmp #TK_GOTO
   583  2a33 f00b               	beq @ok
   584  2a35 c98c00             	cmp #TK_GOSUB
   585  2a38 f006               	beq @ok
   586  2a3a a900004c691f       	+ERROR E_SN
   587                          @ok:
   588  2a40 e634d002e636       	+INC32 a5
   589  2a46 64146416           	+CLR32 d5			; the line chosen, if any
   590  2a4a 6410               	stz d4				; found one
   591                          @l:
   592  2a4c 202e06             	jsr jumpline
   593  2a4f a51cd002c61ec61c   	+DEC32 d7
   594  2a57 a51c051e           	+TST32 d7
   595  2a5b d00a               	bne @n
   596  2a5d a5008514a5028516   	+MOV32 d0, d5
   597  2a65 e610               	inc d4
   598                          @n:
   599  2a67 20ba24             	jsr fl_peek
   600  2a6a c92c00             	cmp #','
   601  2a6d d008               	bne @e
   602  2a6f e634d002e636       	+INC32 a5
   603  2a75 80d5               	bra @l
   604                          @e:
   605  2a77 a510               	lda d4
   606  2a79 f01f               	beq @r
   607  2a7b a518               	lda d6
   608  2a7d c98c00             	cmp #TK_GOSUB
   609  2a80 d00d               	bne @g
   610  2a82 d416d414           	+PUSH32 d5
   611  2a86 202129             	jsr gosubframe
   612  2a89 688514688516       	+POP32 d5
   613                          @g:
   614  2a8f a5148500a5168502   	+MOV32 d5, d0
   615  2a97 4c541f             	jmp goline
   616                          @r:
   617  2a9a 60                 	rts
   618                          
   619                          ; ---------------------------------------------------------------- IF, ELSE, ENDIF
   620                          
   621                          ; IF cond THEN stmts [ELSE stmts]      on one line
   622                          ; IF cond THEN line [ELSE line]
   623                          ; IF cond GOTO line [ELSE ...]
   624                          ; IF cond THEN                         with nothing after THEN: a block, up to ENDIF,
   625                          ;   ... [ELSE ...] ENDIF               with an optional ELSE on a line of its own
   626                          st_if:
   627  2a9b 20ff83             	jsr evaltruth
   628  2a9e a500               	lda d0
   629  2aa0 0502               	ora d0+2
   630  2aa2 851c               	sta d7				; not 0 if true
   631  2aa4 20ba24             	jsr fl_peek
   632  2aa7 c98800             	cmp #TK_GOTO
   633  2aaa f038               	beq @goto
   634  2aac c9c100             	cmp #TK_THEN
   635  2aaf f006               	beq @then
   636  2ab1 a900004c691f       	+ERROR E_SN
   637                          @then:
   638  2ab7 e634d002e636       	+INC32 a5
   639  2abd 20ba24             	jsr fl_peek
   640  2ac0 f032               	beq @block
   641  2ac2 c98e00             	cmp #TK_REM
   642  2ac5 f02d               	beq @block
   643  2ac7 c9ac00             	cmp #TK_APOS
   644  2aca f028               	beq @block
   645  2acc a51c               	lda d7
   646  2ace f03d               	beq @false
   647  2ad0 204110             	jsr isjump
   648  2ad3 9019               	bcc @jl
   649  2ad5 a9ff00             	lda #$ff			; THEN statements
   650  2ad8 a05800e2209738c2...	+STDB D_SLIF
   651  2ae1 4c851c             	jmp newstmt
   652                          @goto:
   653  2ae4 e634d002e636       	+INC32 a5
   654  2aea a51c               	lda d7
   655  2aec f01f               	beq @false
   656                          @jl:
   657  2aee 202e06             	jsr jumpline
   658  2af1 4c541f             	jmp goline
   659                          @block:
   660  2af4 a51c               	lda d7
   661  2af6 f00e               	beq @bfalse
   662  2af8 a5348520a5368522   	+MOV32 a5, a0			; true: on to the next line
   663  2b00 20a010             	jsr skipeol
   664  2b03 4c5227             	jmp fl_seta5
   665                          @bfalse:
   666  2b06 6418               	stz d6				; find ELSE or ENDIF
   667  2b08 641a               	stz d6+2
   668  2b0a 4c632b             	jmp skipblock
   669                          @false:
   670                          	; find this IF's ELSE on the same line (IFs nested on the line have their own ELSEs)
   671  2b0d a5348520a5368522   	+MOV32 a5, a0
   672  2b15 6404               	stz d1
   673                          @fl:
   674  2b17 20cf24             	jsr fl_tok
   675  2b1a b025               	bcs @none
   676  2b1c c98a00             	cmp #TK_IF
   677  2b1f d004               	bne @fe
   678  2b21 e604               	inc d1
   679  2b23 80f2               	bra @fl
   680                          @fe:
   681  2b25 c9a200             	cmp #TK_ELSE
   682  2b28 d0ed               	bne @fl
   683  2b2a c604               	dec d1
   684  2b2c 10e9               	bpl @fl
   685  2b2e a5208534a5228536   	+MOV32 a0, a5			; after the ELSE
   686  2b36 20ba24             	jsr fl_peek
   687  2b39 204110             	jsr isjump
   688  2b3c 90b0               	bcc @jl
   689  2b3e 4c851c             	jmp newstmt
   690                          @none:
   691  2b41 4ccc1e             	jmp nextline
   692                          
   693                          ; ELSE reached by running: the end of a THEN part
   694                          st_else:
   695  2b44 a05800b73829ff00   	+LDDB D_SLIF
   696  2b4c f00e               	beq @block
   697  2b4e a05800e220a90097...	+CLRDB D_SLIF
   698  2b59 4ccc1e             	jmp nextline
   699                          @block:
   700  2b5c a90100             	lda #1				; find ENDIF
   701  2b5f 8518               	sta d6
   702  2b61 641a               	stz d6+2
   703                          	; fall into skipblock
   704                          
   705                          ; skip the rest of an IF block from A5: D6 = 0 to stop after ELSE or ENDIF, 1 for ENDIF only
   706                          skipblock:
   707  2b63 200f26             	jsr fl_scan0
   708                          @l:
   709  2b66 202b26             	jsr fl_nextpk
   710  2b69 b078               	bcs @if
   711  2b6b c98a00             	cmp #TK_IF
   712  2b6e f04d               	beq @nif
   713  2b70 c9a300             	cmp #TK_ENDIF
   714  2b73 f054               	beq @end
   715  2b75 c9a200             	cmp #TK_ELSE
   716  2b78 f05d               	beq @else
   717  2b7a c9bd00             	cmp #TK_ELSEIF
   718  2b7d f005               	beq @elseif
   719                          @sk:
   720  2b7f 205e10             	jsr skipstmt
   721  2b82 80e2               	bra @l
   722                          @elseif:
   723  2b84 a514               	lda d5
   724  2b86 0518               	ora d6
   725  2b88 d045               	bne @sk1
   726                          	; test it: true runs this part, false keeps looking
   727  2b8a 20e92b             	jsr fl_past1
   728  2b8d 20ff83             	jsr evaltruth
   729  2b90 a500               	lda d0
   730  2b92 0502               	ora d0+2
   731  2b94 851c               	sta d7
   732  2b96 20ba24             	jsr fl_peek
   733  2b99 c9c100             	cmp #TK_THEN
   734  2b9c d006               	bne @et
   735  2b9e e634d002e636       	+INC32 a5
   736                          @et:
   737  2ba4 a05800e220a90097...	+CLRDB D_SLIF
   738  2baf a51c               	lda d7
   739  2bb1 f003               	beq @ef
   740  2bb3 4c851c             	jmp newstmt
   741                          @ef:
   742  2bb6 6418               	stz d6
   743  2bb8 200f26             	jsr fl_scan0			; (A0 = A5, A1 = the line, D5 = 0, skipstmt)
   744  2bbb 80a9               	bra @l
   745                          @nif:
   746  2bbd 20f22b             	jsr isblockif
   747  2bc0 d002               	bne @nb
   748  2bc2 e614               	inc d5
   749                          @nb:
   750  2bc4 20a010             	jsr skipeol
   751  2bc7 809d               	bra @l
   752                          @end:
   753  2bc9 c614               	dec d5
   754  2bcb 1002               	bpl @sk1
   755  2bcd 800e               	bra @fd				; found: carry on after ENDIF
   756                          @sk1:
   757  2bcf e620d002e622       	+INC32 a0
   758  2bd5 80a8               	bra @sk
   759                          @else:
   760  2bd7 a514               	lda d5
   761  2bd9 0518               	ora d6
   762  2bdb d0f2               	bne @sk1
   763                          @fd:
   764  2bdd 20e92b             	jsr fl_past1
   765  2be0 4c851c             	jmp newstmt
   766                          @if:
   767  2be3 a912004c691f       	+ERROR E_IF
   768                          
   769                          ; A5 = A0 + 1, D_CURLIN = A1, not in a one line IF
   770                          fl_past1:
   771  2be9 e620d002e622       	+INC32 a0
   772  2bef 4c4826             	jmp fl_go
   773                          
   774                          ; is the IF at A0 the start of a block (nothing after its THEN)? Z set if so. keeps A0
   775                          isblockif:
   776  2bf2 a5208528a522852a   	+MOV32 a0, a2
   777                          @l:
   778  2bfa 20cf24             	jsr fl_tok
   779  2bfd b019               	bcs @no
   780  2bff c9c100             	cmp #TK_THEN
   781  2c02 d0f6               	bne @l
   782                          @s:
   783  2c04 20c324             	jsr fl_getb
   784  2c07 f014               	beq @yes
   785  2c09 c92000             	cmp #' '
   786  2c0c f0f6               	beq @s
   787  2c0e c98e00             	cmp #TK_REM
   788  2c11 f00a               	beq @yes
   789  2c13 c9ac00             	cmp #TK_APOS
   790  2c16 f005               	beq @yes
   791                          @no:
   792  2c18 a20100             	ldx #1
   793  2c1b 8003               	bra @r
   794                          @yes:
   795  2c1d a20000             	ldx #0
   796                          @r:
   797  2c20 a5288520a52a8522   	+MOV32 a2, a0
   798  2c28 6402               	stz d0+2
   799  2c2a 8600               	stx d0
   800  2c2c 8a                 	txa
   801  2c2d 60                 	rts
   802                          
   803                          st_endif:
   804                          st_endsw:
   805  2c2e 60                 	rts
   806                          
   807                          ; ---------------------------------------------------------------- WHILE, REPEAT
   808                          
   809                          st_while:
   810  2c2f 20ff83             	jsr evaltruth
   811  2c32 a500               	lda d0
   812  2c34 0502               	ora d0+2
   813  2c36 f01f               	beq @skip
   814                          	; true: push a frame that comes back to this WHILE, unless it's already there
   815  2c38 20872c             	jsr fl_topwh
   816  2c3b f019               	beq @r
   817  2c3d a90300             	lda #F_WHILE
   818  2c40 20c525             	jsr fl_pushf
   819  2c43 a02c00b7388540c8...	+LDD32 D_STMT, t0
   820  2c50 a00c00             	ldy #FR_TEXT
   821  2c53 4cfe24             	jmp fl_st0
   822                          @r:
   823  2c56 60                 	rts
   824                          @skip:
   825                          	; false: drop this WHILE's frame if it's on top, then go past the matching WEND
   826  2c57 20872c             	jsr fl_topwh
   827  2c5a d003               	bne @s
   828  2c5c 208525             	jsr fl_pop
   829                          @s:
   830  2c5f 200f26             	jsr fl_scan0
   831                          @l:
   832  2c62 202b26             	jsr fl_nextpk
   833  2c65 b01a               	bcs @wh
   834  2c67 c99a00             	cmp #TK_WHILE
   835  2c6a d004               	bne @w
   836  2c6c e614               	inc d5
   837  2c6e 800c               	bra @n
   838                          @w:
   839  2c70 c99b00             	cmp #TK_WEND
   840  2c73 d007               	bne @n
   841  2c75 c614               	dec d5
   842  2c77 1003               	bpl @n
   843  2c79 4c3c26             	jmp fl_past
   844                          @n:
   845  2c7c 205e10             	jsr skipstmt
   846  2c7f 80e1               	bra @l
   847                          @wh:
   848  2c81 a911004c691f       	+ERROR E_WH
   849                          
   850                          ; Z set if the frame on top of the control stack (A0) is this WHILE's (FR_TEXT = D_STMT)
   851                          fl_topwh:
   852  2c87 205f25             	jsr fl_toptype
   853  2c8a c90300             	cmp #F_WHILE
   854  2c8d d01c               	bne @r
   855  2c8f a02c00b7388540c8...	+LDD32 D_STMT, t0
   856  2c9c a00c00             	ldy #FR_TEXT
   857  2c9f b720               	lda [a0],y
   858  2ca1 c540               	cmp t0
   859  2ca3 d006               	bne @r
   860  2ca5 c8                 	iny
   861  2ca6 c8                 	iny
   862  2ca7 b720               	lda [a0],y
   863  2ca9 c542               	cmp t0+2
   864                          @r:
   865  2cab 60                 	rts
   866                          
   867                          ; WEND: back to the WHILE, which tests again
   868                          st_wend:
   869  2cac 205f25             	jsr fl_toptype
   870  2caf c90300             	cmp #F_WHILE
   871  2cb2 d006               	bne @ww
   872  2cb4 209625             	jsr fl_resume
   873  2cb7 4c851c             	jmp newstmt
   874                          @ww:
   875  2cba a90f004c691f       	+ERROR E_WW
   876                          
   877                          st_repeat:
   878  2cc0 a90400             	lda #F_REPEAT
   879  2cc3 4cc525             	jmp fl_pushf
   880                          
   881                          st_until:
   882  2cc6 205f25             	jsr fl_toptype
   883  2cc9 c90400             	cmp #F_REPEAT
   884  2ccc d01f               	bne @ur
   885  2cce 20ff83             	jsr evaltruth
   886  2cd1 a03000b7388520c8...	+LDD32 D_CSP, a0
   887  2cde a500               	lda d0
   888  2ce0 0502               	ora d0+2
   889  2ce2 f003               	beq @again
   890  2ce4 4c8525             	jmp fl_pop
   891                          @again:
   892  2ce7 209625             	jsr fl_resume
   893  2cea 4c851c             	jmp newstmt
   894                          @ur:
   895  2ced a910004c691f       	+ERROR E_UR
   896                          
   897                          ; ---------------------------------------------------------------- SWITCH
   898                          
   899                          ; SWITCH expr
   900                          ; CASE value [, value ...]     (statements for the case; the next CASE/DEFAULT ends them)
   901                          ; DEFAULT                      (statements when no CASE matches)
   902                          ; ENDSWITCH
   903                          st_switch:
   904  2cf3 20713f             	jsr eval
   905  2cf6 a28000             	ldx #D_VA
   906  2cf9 a0c000             	ldy #D_SWVAL
   907  2cfc 201625             	jsr fl_cpv
   908  2cff a05000a900009738...	+CLRD32 D_SWDEFP
   909  2d0b 200f26             	jsr fl_scan0
   910                          @l:
   911  2d0e 202b26             	jsr fl_nextpk
   912  2d11 9006               	bcc @c
   913  2d13 a913004c691f       	+ERROR E_SW
   914                          @c:
   915  2d19 c99e00             	cmp #TK_SWITCH
   916  2d1c f018               	beq @nest
   917  2d1e c9a100             	cmp #TK_ENDSWITCH
   918  2d21 f017               	beq @endsw
   919  2d23 a614               	ldx d5
   920  2d25 d00a               	bne @n
   921  2d27 c9a000             	cmp #TK_DEFAULT
   922  2d2a f04c               	beq @def
   923  2d2c c99f00             	cmp #TK_CASE
   924  2d2f f07c               	beq @case
   925                          @n:
   926  2d31 205e10             	jsr skipstmt
   927  2d34 80d8               	bra @l
   928                          @nest:
   929  2d36 e614               	inc d5
   930  2d38 80f7               	bra @n
   931                          @endsw:
   932  2d3a c614               	dec d5
   933  2d3c 1032               	bpl @n1
   934                          	; no CASE matched
   935  2d3e a05000b7388540c8...	+LDD32 D_SWDEFP, t0
   936  2d4b 0540               	ora t0
   937  2d4d f01b               	beq @past
   938  2d4f a5408520a5428522   	+MOV32 t0, a0
   939  2d57 a05400b7388524c8...	+LDD32 D_SWDEFL, a1
   940  2d64 204826             	jsr fl_go
   941  2d67 4c851c             	jmp newstmt
   942                          @past:
   943  2d6a 20e92b             	jsr fl_past1
   944  2d6d 4c851c             	jmp newstmt
   945                          @n1:
   946  2d70 e620d002e622       	+INC32 a0
   947  2d76 80b9               	bra @n
   948                          @def:
   949  2d78 a05000b738c8c817...	+TSTD32 D_SWDEFP
   950  2d81 d0ed               	bne @n1
   951  2d83 a5208540a5228542   	+MOV32 a0, t0
   952  2d8b e640d002e642       	+INC32 t0
   953  2d91 a05000a5409738c8...	+STD32 t0, D_SWDEFP
   954  2d9e a05400a5249738c8...	+STD32 a1, D_SWDEFL
   955  2dab 80c3               	bra @n1
   956                          @case:
   957  2dad a5208534a5228536   	+MOV32 a0, a5
   958  2db5 e634d002e636       	+INC32 a5
   959  2dbb a02800a5249738c8...	+STD32 a1, D_CURLIN		; for errors in the values
   960                          @cl:
   961  2dc8 20713f             	jsr eval
   962  2dcb a2c000             	ldx #D_SWVAL
   963  2dce a09000             	ldy #D_VB
   964  2dd1 201625             	jsr fl_cpv
   965  2dd4 a91100             	lda #OP_EQ
   966  2dd7 8500               	sta d0
   967  2dd9 6402               	stz d0+2
   968  2ddb 206143             	jsr binop
   969  2dde a08800b738c8c817...	+TSTD32 D_VA+8
   970  2de7 d02a               	bne @match
   971  2de9 20ba24             	jsr fl_peek
   972  2dec c92c00             	cmp #','
   973  2def d008               	bne @cn
   974  2df1 e634d002e636       	+INC32 a5
   975  2df7 80cf               	bra @cl
   976                          @cn:
   977  2df9 a5348520a5368522   	+MOV32 a5, a0
   978  2e01 a02800b7388524c8...	+LDD32 D_CURLIN, a1
   979  2e0e 6414               	stz d5
   980  2e10 821eff             	brl @n
   981                          @match:
   982  2e13 a5348520a5368522   	+MOV32 a5, a0
   983  2e1b 205e10             	jsr skipstmt			; past the rest of the values
   984  2e1e a5208534a5228536   	+MOV32 a0, a5
   985  2e26 a05800e220a90097...	+CLRDB D_SLIF
   986  2e31 4c851c             	jmp newstmt
   987                          
   988                          ; CASE or DEFAULT reached by running: the end of a case. Go past ENDSWITCH
   989                          st_case:
   990  2e34 200f26             	jsr fl_scan0
   991                          @l:
   992  2e37 202b26             	jsr fl_nextpk
   993  2e3a b01a               	bcs @sw
   994  2e3c c99e00             	cmp #TK_SWITCH
   995  2e3f d004               	bne @e
   996  2e41 e614               	inc d5
   997  2e43 800c               	bra @n
   998                          @e:
   999  2e45 c9a100             	cmp #TK_ENDSWITCH
  1000  2e48 d007               	bne @n
  1001  2e4a c614               	dec d5
  1002  2e4c 1003               	bpl @n
  1003  2e4e 4c3c26             	jmp fl_past
  1004                          @n:
  1005  2e51 205e10             	jsr skipstmt
  1006  2e54 80e1               	bra @l
  1007                          @sw:
  1008  2e56 a913004c691f       	+ERROR E_SW
  1009                          
  1010                          ; ---------------------------------------------------------------- FOR, NEXT
  1011                          
  1012                          st_for:
  1013  2e5c 20ec38             	jsr getname
  1014  2e5f a73429ff00         	+GETC a5
  1015  2e64 c92800             	cmp #'('
  1016  2e67 f04e               	beq @sn
  1017  2e69 a51c               	lda d7
  1018  2e6b c90400             	cmp #K_STR
  1019  2e6e d006               	bne @nt
  1020  2e70 a903004c691f       	+ERROR E_TM
  1021                          @nt:
  1022  2e76 209c3a             	jsr scalar			; -> A1
  1023  2e79 a04800a5249738c8...	+STD32 a1, D_FORVAR
  1024  2e86 a51c               	lda d7
  1025  2e88 a05c009738         	+STD D_FORKIND
  1026  2e8d a93d00850020fe0f   	+EXPECT '='
  1027  2e95 20a683             	jsr evalnum
  1028  2e98 a04800b7388524c8...	+LDD32 D_FORVAR, a1
  1029  2ea5 a05c00b738         	+LDD D_FORKIND
  1030  2eaa 851c               	sta d7
  1031  2eac 20743e             	jsr assign
  1032  2eaf 20ba24             	jsr fl_peek
  1033  2eb2 c9c200             	cmp #TK_TO
  1034  2eb5 f006               	beq @to
  1035                          @sn:
  1036  2eb7 a900004c691f       	+ERROR E_SN
  1037                          @to:
  1038  2ebd e634d002e636       	+INC32 a5
  1039  2ec3 20a683             	jsr evalnum
  1040  2ec6 207d2f             	jsr forconv
  1041  2ec9 a28000             	ldx #D_VA
  1042  2ecc a0d000             	ldy #D_FORLIM
  1043  2ecf 201625             	jsr fl_cpv
  1044  2ed2 20ba24             	jsr fl_peek
  1045  2ed5 c9c300             	cmp #TK_STEP
  1046  2ed8 d00b               	bne @one
  1047  2eda e634d002e636       	+INC32 a5
  1048  2ee0 20a683             	jsr evalnum
  1049  2ee3 8028               	bra @st
  1050                          @one:
  1051  2ee5 a90100             	lda #T_INT
  1052  2ee8 a080009738         	+STD D_VA
  1053  2eed a08400a900009738...	+CLRD32 D_VA+4
  1054  2ef9 a08800a900009738...	+CLRD32 D_VA+8
  1055  2f05 a90100             	lda #1
  1056  2f08 a088009738         	+STD D_VA+8
  1057                          @st:
  1058  2f0d 207d2f             	jsr forconv
  1059  2f10 a28000             	ldx #D_VA
  1060  2f13 a0e000             	ldy #D_FORSTEP
  1061  2f16 201625             	jsr fl_cpv
  1062                          	; a FOR for the same variable that's still on the stack goes, with everything above it
  1063  2f19 204225             	jsr fl_csp
  1064  2f1c a04800b738851cc8...	+LDD32 D_FORVAR, d7
  1065                          @fl:
  1066  2f29 206225             	jsr fl_type
  1067  2f2c f019               	beq @push
  1068  2f2e c90500             	cmp #F_CALL
  1069  2f31 f014               	beq @push
  1070  2f33 c90100             	cmp #F_FOR
  1071  2f36 d00a               	bne @fn
  1072  2f38 20ff25             	jsr fl_isvar
  1073  2f3b d005               	bne @fn
  1074  2f3d 208525             	jsr fl_pop
  1075  2f40 8005               	bra @push
  1076                          @fn:
  1077  2f42 207525             	jsr fl_skip
  1078  2f45 80e2               	bra @fl
  1079                          @push:
  1080  2f47 a90100             	lda #F_FOR
  1081  2f4a 20c525             	jsr fl_pushf
  1082  2f4d a05c00b738         	+LDD D_FORKIND
  1083  2f52 a00200             	ldy #FR_KIND
  1084  2f55 9720               	sta [a0],y
  1085  2f57 a04800b7388540c8...	+LDD32 D_FORVAR, t0
  1086  2f64 a00400             	ldy #FR_VAR
  1087  2f67 20fe24             	jsr fl_st0
  1088  2f6a 38                 	sec				; limit and step (they're next to each other)
  1089  2f6b a520               	lda a0
  1090  2f6d e538               	sbc a6
  1091  2f6f 18                 	clc
  1092  2f70 691000             	adc #FR_LIMIT
  1093  2f73 a8                 	tay
  1094  2f74 a2d000             	ldx #D_FORLIM
  1095  2f77 a91000             	lda #16
  1096  2f7a 4c1925             	jmp fl_cpn
  1097                          
  1098                          ; the FOR limit or step in VA to the type of the loop variable
  1099                          forconv:
  1100  2f7d 18a5386980008520...	+LEAD D_VA, a0
  1101  2f8c a05c00b738         	+LDD D_FORKIND
  1102  2f91 c90300             	cmp #K_FLT
  1103  2f94 d003               	bne @i
  1104  2f96 4cea78             	jmp toflt
  1105                          @i:
  1106  2f99 4c9278             	jmp toint
  1107                          
  1108                          st_next:
  1109  2f9c 641c641e           	+CLR32 d7			; variable address, 0 = any
  1110  2fa0 20ba24             	jsr fl_peek
  1111  2fa3 201910             	jsr isalpha
  1112  2fa6 b017               	bcs @find
  1113  2fa8 20ec38             	jsr getname
  1114  2fab 20c939             	jsr findvar
  1115  2fae a5200522           	+TST32 a0
  1116  2fb2 f034               	beq @nf
  1117  2fb4 20773a             	jsr vardata
  1118  2fb7 a524851ca526851e   	+MOV32 a1, d7
  1119                          @find:
  1120  2fbf 204225             	jsr fl_csp
  1121                          @l:
  1122  2fc2 206225             	jsr fl_type
  1123  2fc5 f021               	beq @nf
  1124  2fc7 c90100             	cmp #F_FOR
  1125  2fca d00b               	bne @skip
  1126  2fcc a51c051e           	+TST32 d7
  1127  2fd0 f01c               	beq @found
  1128  2fd2 20ff25             	jsr fl_isvar
  1129  2fd5 f017               	beq @found
  1130                          @skip:
  1131  2fd7 a720               	lda [a0]
  1132  2fd9 c90200             	cmp #F_GOSUB
  1133  2fdc f00a               	beq @nf
  1134  2fde c90500             	cmp #F_CALL
  1135  2fe1 f005               	beq @nf
  1136  2fe3 207525             	jsr fl_skip
  1137  2fe6 80da               	bra @l
  1138                          @nf:
  1139  2fe8 a907004c691f       	+ERROR E_NF
  1140                          @found:
  1141  2fee a03000a5209738c8...	+STD32 a0, D_CSP
  1142  2ffb a5208528a522852a   	+MOV32 a0, a2			; the frame
  1143  3003 a00400             	ldy #FR_VAR
  1144  3006 a22400             	ldx #a1
  1145  3009 200925             	jsr fl_ldl
  1146  300c a00200             	ldy #FR_KIND
  1147  300f b728               	lda [a2],y
  1148  3011 c90300             	cmp #K_FLT
  1149  3014 d003               	bne @int
  1150  3016 4ca130             	jmp @flt
  1151                          @int:
  1152                          	; integer: var += step, compare with the limit
  1153  3019 c90100             	cmp #K_INT
  1154  301c d010               	bne @long
  1155  301e a724               	lda [a1]
  1156  3020 8504               	sta d1
  1157  3022 a00200             	ldy #2
  1158  3025 b724               	lda [a1],y
  1159  3027 8506               	sta d1+2
  1160  3029 206f31             	jsr fl_sx
  1161  302c 800f               	bra @ia
  1162                          @long:
  1163  302e a00000             	ldy #0
  1164  3031 a20000             	ldx #d0
  1165  3034 207c31             	jsr fl_lda1
  1166  3037 a20400             	ldx #d1
  1167  303a 207c31             	jsr fl_lda1
  1168                          @ia:
  1169  303d 18                 	clc
  1170  303e a02800             	ldy #FR_STEP+8
  1171  3041 a504               	lda d1
  1172  3043 7728               	adc [a2],y
  1173  3045 8504               	sta d1
  1174  3047 c8                 	iny
  1175  3048 c8                 	iny
  1176  3049 a506               	lda d1+2
  1177  304b 7728               	adc [a2],y
  1178  304d 8506               	sta d1+2
  1179  304f a02400             	ldy #FR_STEP+4
  1180  3052 a500               	lda d0
  1181  3054 7728               	adc [a2],y
  1182  3056 8500               	sta d0
  1183  3058 c8                 	iny
  1184  3059 c8                 	iny
  1185  305a a502               	lda d0+2
  1186  305c 7728               	adc [a2],y
  1187  305e 8502               	sta d0+2
  1188  3060 a00200             	ldy #FR_KIND
  1189  3063 b728               	lda [a2],y
  1190  3065 c90100             	cmp #K_INT
  1191  3068 d010               	bne @sl
  1192  306a a504               	lda d1
  1193  306c 8724               	sta [a1]
  1194  306e a00200             	ldy #2
  1195  3071 a506               	lda d1+2
  1196  3073 9724               	sta [a1],y
  1197  3075 206f31             	jsr fl_sx			; compare the 32 bit value, sign extended
  1198  3078 800f               	bra @ic
  1199                          @sl:
  1200  307a a00000             	ldy #0
  1201  307d a20000             	ldx #d0
  1202  3080 208931             	jsr fl_sta1
  1203  3083 a20400             	ldx #d1
  1204  3086 208931             	jsr fl_sta1
  1205                          @ic:
  1206  3089 a01400             	ldy #FR_LIMIT+4
  1207  308c a20800             	ldx #d2
  1208  308f 200925             	jsr fl_ldl
  1209  3092 a20c00             	ldx #d3
  1210  3095 200925             	jsr fl_ldl
  1211  3098 202d79             	jsr cmp64			; D4 = 1 equal, 2 less, 4 greater (var vs limit)
  1212  309b a02600             	ldy #FR_STEP+6			; the sign of the step
  1213  309e 829700             	brl @test
  1214                          @flt:
  1215  30a1 a5248520a5268522   	+MOV32 a1, a0
  1216  30a9 a9e0fc852ca91b00...	+LDI32 FPACC, a3
  1217  30b3 20c277             	jsr fcopy
  1218  30b6 a5288520a52a8522   	+MOV32 a2, a0
  1219  30be 18a5206924008520...	+ADDI32 FR_STEP+4, a0
  1220  30cd a9f0fc852ca91b00...	+LDI32 FPARG, a3
  1221  30d7 20c277             	jsr fcopy
  1222  30da e220               	+A8
  1223  30dc a920               	lda #X
  1224  30de 8f44fc1b           	sta FP_ADD
  1225  30e2 c220               	+A16
  1226  30e4 203478             	jsr fcheck
  1227  30e7 a9e0fc8520a91b00...	+LDI32 FPACC, a0
  1228  30f1 a524852ca526852e   	+MOV32 a1, a3
  1229  30f9 20c277             	jsr fcopy
  1230  30fc a5288520a52a8522   	+MOV32 a2, a0
  1231  3104 18a5206914008520...	+ADDI32 FR_LIMIT+4, a0
  1232  3113 a9f0fc852ca91b00...	+LDI32 FPARG, a3
  1233  311d 20c277             	jsr fcopy
  1234  3120 e220               	+A8
  1235  3122 a920               	lda #X
  1236  3124 8f4ffc1b           	sta FP_CMP
  1237  3128 afbffc1b           	lda FPCOND
  1238  312c c220               	+A16
  1239  312e 29ff00             	and #$00ff
  1240  3131 8510               	sta d4
  1241  3133 6412               	stz d4+2
  1242  3135 a02c00             	ldy #FR_STEP+12			; the sign of the step (the byte at +13)
  1243                          @test:
  1244  3138 b728               	lda [a2],y
  1245  313a 3007               	bmi @neg
  1246  313c a510               	lda d4
  1247  313e 290300             	and #3				; step >= 0: go on while var <= limit
  1248  3141 8005               	bra @t
  1249                          @neg:
  1250  3143 a510               	lda d4
  1251  3145 290500             	and #5				; step < 0: go on while var >= limit
  1252                          @t:
  1253  3148 aa                 	tax
  1254  3149 a5288520a52a8522   	+MOV32 a2, a0
  1255  3151 8a                 	txa
  1256  3152 f006               	beq @done
  1257  3154 209625             	jsr fl_resume
  1258  3157 4c851c             	jmp newstmt
  1259                          @done:
  1260  315a 208525             	jsr fl_pop
  1261  315d 20ba24             	jsr fl_peek
  1262  3160 c92c00             	cmp #','
  1263  3163 d009               	bne @r
  1264  3165 e634d002e636       	+INC32 a5
  1265  316b 4c9c2f             	jmp st_next
  1266                          @r:
  1267  316e 60                 	rts
  1268                          
  1269                          ; D0 = the sign of D1, extended
  1270                          fl_sx:
  1271  316f a20000             	ldx #0
  1272  3172 a506               	lda d1+2
  1273  3174 1001               	bpl @p
  1274  3176 ca                 	dex
  1275                          @p:
  1276  3177 8600               	stx d0
  1277  3179 8602               	stx d0+2
  1278  317b 60                 	rts
  1279                          
  1280                          ; the long at [A1],Y to the pseudo register at X (fl_lda1), or back (fl_sta1). Y + 4
  1281                          fl_lda1:
  1282  317c b724               	lda [a1],y
  1283  317e 9500               	sta 0,x
  1284  3180 c8                 	iny
  1285  3181 c8                 	iny
  1286  3182 b724               	lda [a1],y
  1287  3184 9502               	sta 2,x
  1288  3186 c8                 	iny
  1289  3187 c8                 	iny
  1290  3188 60                 	rts
  1291                          fl_sta1:
  1292  3189 b500               	lda 0,x
  1293  318b 9724               	sta [a1],y
  1294  318d c8                 	iny
  1295  318e c8                 	iny
  1296  318f b502               	lda 2,x
  1297  3191 9724               	sta [a1],y
  1298  3193 c8                 	iny
  1299  3194 c8                 	iny
  1300  3195 60                 	rts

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
    11  3196 20d93c             	jsr target			; -> A1, D7
    12  3199 d426d424           	+PUSH32 a1
    13  319d d41c               	pei (d7)
    14  319f a93d00850020fe0f   	+EXPECT '='
    15  31a7 20713f             	jsr eval
    16  31aa 68                 	pla
    17  31ab 851c               	sta d7
    18  31ad 688524688526       	+POP32 a1
    19  31b3 4c743e             	jmp assign
    20                          
    21                          ; PRINT [#n,] items: to file n if there's a #n (D_FOUT, for putc), else to the screen
    22                          st_print:
    23  31b6 206793             	jsr pfile
    24  31b9 201d33             	jsr io_peek
    25  31bc c9cb00             	cmp #TK_USING
    26  31bf d005               	bne @p
    27  31c1 20215e             	jsr st_using
    28  31c4 800f               	bra @r
    29                          @p:
    30  31c6 641c               	stz d7				; 1: the last item was ; or , (no new line)
    31  31c8 641e               	stz d7+2
    32  31ca 8015               	bra @l
    33                          @end:
    34  31cc a51c051e           	+TST32 d7
    35  31d0 d003               	bne @r
    36  31d2 20330e             	jsr crlf
    37                          @r:
    38  31d5 a0f807e220a90097...	+CLRDB D_FOUT			; output back on the screen
    39  31e0 60                 	rts
    40                          @l:
    41  31e1 201d33             	jsr io_peek
    42  31e4 f0e6               	beq @end
    43  31e6 c93a00             	cmp #':'
    44  31e9 f0e1               	beq @end
    45  31eb c9a200             	cmp #TK_ELSE
    46  31ee f0dc               	beq @end
    47  31f0 a20100             	ldx #1
    48  31f3 861c               	stx d7
    49  31f5 641e               	stz d7+2
    50  31f7 c93b00             	cmp #';'
    51  31fa d008               	bne @c
    52  31fc e634d002e636       	+INC32 a5
    53  3202 80dd               	bra @l
    54                          @c:
    55  3204 c92c00             	cmp #','
    56  3207 d04a               	bne @t
    57  3209 e634d002e636       	+INC32 a5
    58  320f a0f807b73829ff00   	+LDDB D_FOUT
    59  3217 d019               	bne @fz
    60                          @z:
    61  3219 20380e             	jsr space			; to the next 14 column zone
    62  321c af14fc1b           	lda IO_CON_CURSORH
    63  3220 29ff00             	and #$00ff
    64                          @m:
    65  3223 c90e00             	cmp #14
    66  3226 9005               	bcc @mz
    67  3228 e90e00             	sbc #14
    68  322b 80f6               	bra @m
    69                          @mz:
    70  322d aa                 	tax
    71  322e d0e9               	bne @z
    72  3230 80af               	bra @l
    73                          @fz:
    74  3232 20a493             	jsr outcol			; a file: 14 - column MOD 14 spaces
    75  3235 a500               	lda d0
    76                          @fm:
    77  3237 c90e00             	cmp #14
    78  323a 9005               	bcc @fmz
    79  323c e90e00             	sbc #14
    80  323f 80f6               	bra @fm
    81                          @fmz:
    82  3241 49ffff             	eor #$ffff
    83  3244 38                 	sec
    84  3245 690e00             	adc #14
    85  3248 8504               	sta d1
    86                          @fzl:
    87  324a 20380e             	jsr space
    88  324d c604               	dec d1
    89  324f d0f9               	bne @fzl
    90  3251 808e               	bra @l
    91                          @t:
    92  3253 c9c900             	cmp #TK_TAB
    93  3256 d017               	bne @s
    94  3258 e634d002e636       	+INC32 a5
    95  325e 20af32             	jsr parenbytep			; TAB(0) is the first column
    96                          @tl:
    97  3261 20a493             	jsr outcol
    98  3264 a500               	lda d0
    99  3266 c504               	cmp d1
   100  3268 b021               	bcs @gl
   101  326a 20380e             	jsr space
   102  326d 80f2               	bra @tl
   103                          @s:
   104  326f c9ca00             	cmp #TK_SPC
   105  3272 d01a               	bne @e
   106  3274 e634d002e636       	+INC32 a5
   107  327a 20af32             	jsr parenbytep
   108                          @sl:
   109  327d a504               	lda d1
   110  327f 29ff00             	and #$00ff
   111  3282 f007               	beq @gl
   112  3284 20380e             	jsr space
   113  3287 c604               	dec d1
   114  3289 80f2               	bra @sl
   115                          @gl:
   116  328b 8253ff             	brl @l
   117                          @e:
   118  328e 20b732             	jsr evalp
   119  3291 20e032             	jsr printva
   120  3294 641c               	stz d7
   121  3296 641e               	stz d7+2
   122  3298 8246ff             	brl @l
   123                          
   124                          ; ( byte expression ) -> D1
   125                          parenbyte:
   126  329b a92800850020fe0f   	+EXPECT '('
   127  32a3 20e783             	jsr evalbyte
   128  32a6 a92900850020fe0f   	+EXPECT ')'
   129  32ae 60                 	rts
   130                          
   131                          ; parenbyte while printing to a file: as evalp
   132                          parenbytep:
   133  32af 20c832             	jsr io_fsave
   134  32b2 209b32             	jsr parenbyte
   135  32b5 8006               	bra io_frest
   136                          
   137                          ; eval while printing (PRINT, WRITE): the expression could call a function that prints
   138                          ; (to the screen or another file), so D_FOUT is 0 while it runs and put back after it
   139                          evalp:
   140  32b7 20c832             	jsr io_fsave
   141  32ba 20713f             	jsr eval
   142                          	; fall into io_frest
   143                          
   144                          ; (branch here) D_FOUT = what io_fsave kept on the stack, then return
   145                          io_frest:
   146  32bd 68                 	pla
   147  32be a0f807e2209738c2...	+STDB D_FOUT
   148  32c7 60                 	rts
   149                          
   150                          ; D_FOUT on the stack (under the return address: the caller pulls it with io_frest), then 0
   151                          io_fsave:
   152  32c8 a0f807b73829ff00   	+LDDB D_FOUT
   153  32d0 aa                 	tax
   154  32d1 68                 	pla
   155  32d2 da                 	phx
   156  32d3 48                 	pha
   157  32d4 a0f807e220a90097...	+CLRDB D_FOUT
   158  32df 60                 	rts
   159                          
   160                          ; print VA: strings as they are, numbers with a space (or -) in front and a space after
   161                          printva:
   162  32e0 a08000b738         	+LDD D_VA
   163  32e5 c90300             	cmp #T_STR
   164  32e8 d01d               	bne @n
   165  32ea a08400b7388520c8...	+LDD32 D_VA+4, a0
   166  32f7 a08800b7388504c8...	+LDD32 D_VA+8, d1
   167  3304 4cca0e             	jmp putn
   168                          @n:
   169  3307 20aa7b             	jsr numtext			; -> A0
   170  330a a720               	lda [a0]
   171  330c 29ff00             	and #$00ff
   172  330f c92d00             	cmp #'-'
   173  3312 f003               	beq @p
   174  3314 20380e             	jsr space
   175                          @p:
   176  3317 207f0e             	jsr puts
   177  331a 4c380e             	jmp space
   178                          
   179                          ; peek, -> A = the character (high byte 0), Z set at the end of the line
   180                          io_peek:
   181  331d 20ed0f             	jsr peek
   182  3320 a500               	lda d0
   183  3322 29ff00             	and #$00ff
   184  3325 60                 	rts
   185                          
   186                          ; peeka0 (skip spaces at A0) for the text at A3: A0 = A3 first
   187                          io_pka3:
   188  3326 a52c8520a52e8522   	+MOV32 a3, a0
   189                          ; skip spaces at A0 -> A = the next byte (high byte 0), Z set if it's 0. keeps all but A0
   190                          io_pka0:
   191  332e a720               	lda [a0]
   192  3330 29ff00             	and #$00ff
   193  3333 c92000             	cmp #' '
   194  3336 d008               	bne @r
   195  3338 e620d002e622       	+INC32 a0
   196  333e 80ee               	bra io_pka0
   197                          @r:
   198  3340 29ff00             	and #$00ff			; Z
   199  3343 60                 	rts
   200                          
   201                          ; ---------------------------------------------------------------- INPUT, LINE INPUT
   202                          
   203                          ; an optional "prompt" followed by ; or , : print it. carry set if it ended with a comma
   204                          io_prompt:
   205  3344 201d33             	jsr io_peek
   206  3347 c92200             	cmp #'"'
   207  334a d01e               	bne @n
   208  334c 20713f             	jsr eval			; the prompt
   209  334f 20e032             	jsr printva
   210  3352 201d33             	jsr io_peek
   211  3355 c92c00             	cmp #','
   212  3358 d008               	bne @s
   213  335a e634d002e636       	+INC32 a5
   214  3360 38                 	sec
   215  3361 60                 	rts
   216                          @s:
   217  3362 a93b00850020fe0f   	+EXPECT ';'
   218                          @n:
   219  336a 18                 	clc
   220  336b 60                 	rts
   221                          
   222                          ; Ctrl-Z in INPUT / LINE INPUT
   223                          io_brk:
   224  336c a02c00b7388534c8...	+LDD32 D_STMT, a5
   225  3379 4c4f24             	jmp do_break
   226                          
   227                          st_input:
   228  337c 201d33             	jsr io_peek
   229  337f c92300             	cmp #'#'
   230  3382 d003               	bne @nf
   231  3384 4cf199             	jmp st_finput
   232                          @nf:
   233  3387 a04c00a5349738c8...	+STD32 a5, D_INSAVE
   234                          @again:
   235  3394 204433             	jsr io_prompt
   236  3397 b006               	bcs @read
   237  3399 20500e             	jsr pstr
   238  339c 3f2000             	!tx "? ",0
   239                          @read:
   240  339f d436d434           	+PUSH32 a5
   241  33a3 204c0f             	jsr inputline
   242  33a6 a500               	lda d0
   243  33a8 30c2               	bmi io_brk
   244  33aa 688534688536       	+POP32 a5
   245  33b0 a520852ca522852e   	+MOV32 a0, a3			; the typed line
   246                          @var:
   247  33b8 d42ed42c           	+PUSH32 a3
   248  33bc 20d93c             	jsr target			; -> A1, D7
   249  33bf 68852c68852e       	+POP32 a3
   250  33c5 a52c8520a52e8522   	+MOV32 a3, a0
   251  33cd 208a34             	jsr field			; -> A0 = text, D1 = length, A3 after the field (keeps A1, D7)
   252  33d0 203534             	jsr io_val
   253  33d3 d03b               	bne @redo
   254  33d5 d42ed42c           	+PUSH32 a3
   255  33d9 20743e             	jsr assign
   256  33dc 68852c68852e       	+POP32 a3
   257  33e2 201d33             	jsr io_peek
   258  33e5 c92c00             	cmp #','
   259  33e8 d00d               	bne @done
   260  33ea e634d002e636       	+INC32 a5
   261  33f0 202633             	jsr io_pka3
   262  33f3 f01b               	beq @redo			; not enough typed
   263  33f5 80c1               	bra @var
   264                          @done:
   265  33f7 202633             	jsr io_pka3
   266  33fa f013               	beq @r
   267  33fc 20500e             	jsr pstr
   268  33ff 3f45787472612069...	!tx "?Extra ignored",13,0
   269                          @r:
   270  340f 60                 	rts
   271                          @redo:
   272  3410 20500e             	jsr pstr
   273  3413 3f5265646f206672...	!tx "?Redo from start",13,0
   274  3425 a04c00b7388534c8...	+LDD32 D_INSAVE, a5
   275  3432 825fff             	brl @again
   276                          
   277                          ; the text at A0 (length D1) into VA for a variable of kind D7: a string as it is, or a
   278                          ; number (strnum). Z set if fine, clear if the text isn't a number. keeps A1, A3, D7
   279                          io_val:
   280  3435 a51c               	lda d7
   281  3437 c90400             	cmp #K_STR
   282  343a f029               	beq io_vstr
   283  343c a5048500a5068502   	+MOV32 d1, d0
   284  3444 d426d424           	+PUSH32 a1
   285  3448 d42ed42c           	+PUSH32 a3
   286  344c d41c               	pei (d7)
   287  344e 20527e             	jsr strnum
   288  3451 68                 	pla
   289  3452 851c               	sta d7
   290  3454 68852c68852e       	+POP32 a3
   291  345a 688524688526       	+POP32 a1
   292  3460 a5000502           	+TST32 d0
   293  3464 60                 	rts
   294                          ; VA = the string at A0, length D1. Z set
   295                          io_vstr:
   296  3465 a08400             	ldy #D_VA+4
   297  3468 a520               	lda a0
   298  346a 9738               	sta [a6],y
   299  346c c8                 	iny
   300  346d c8                 	iny
   301  346e a522               	lda a0+2
   302  3470 9738               	sta [a6],y
   303  3472 c8                 	iny
   304  3473 c8                 	iny
   305  3474 a504               	lda d1
   306  3476 9738               	sta [a6],y
   307  3478 c8                 	iny
   308  3479 c8                 	iny
   309  347a a506               	lda d1+2
   310  347c 9738               	sta [a6],y
   311  347e a90300             	lda #T_STR
   312  3481 a080009738         	+STD D_VA
   313  3486 a90000             	lda #0
   314  3489 60                 	rts
   315                          
   316                          ; the next field of an INPUT line at A0: a quoted string, or text up to a comma (spaces
   317                          ; around it removed). -> A0 = start, D1 = length, A3 = after it (and after its comma)
   318                          field:
   319  348a 202e33             	jsr io_pka0
   320  348d c92200             	cmp #'"'
   321  3490 d00e               	bne @u
   322  3492 e620d002e622       	+INC32 a0
   323  3498 20c734             	jsr io_scanq
   324  349b 202e33             	jsr io_pka0
   325  349e 8006               	bra @comma
   326                          @u:
   327  34a0 a92c00             	lda #','
   328  34a3 20f634             	jsr io_scanu
   329                          @comma:
   330  34a6 a720               	lda [a0]
   331  34a8 29ff00             	and #$00ff
   332  34ab c92c00             	cmp #','
   333  34ae d006               	bne @r
   334  34b0 e620d002e622       	+INC32 a0
   335                          @r:
   336  34b6 a520852ca522852e   	+MOV32 a0, a3
   337  34be a5288520a52a8522   	+MOV32 a2, a0
   338  34c6 60                 	rts
   339                          
   340                          ; A0 just after an opening quote: A2 = A0, D1 = the length up to the closing quote (or the
   341                          ; end of the line), A0 after the closing quote (or at the zero)
   342                          io_scanq:
   343  34c7 a5208528a522852a   	+MOV32 a0, a2
   344  34cf a00000             	ldy #0
   345                          @l:
   346  34d2 b728               	lda [a2],y
   347  34d4 29ff00             	and #$00ff
   348  34d7 f00a               	beq @e
   349  34d9 c8                 	iny
   350  34da c92200             	cmp #'"'
   351  34dd d0f3               	bne @l
   352  34df 98                 	tya
   353  34e0 3a                 	dec
   354  34e1 8001               	bra @s
   355                          @e:
   356  34e3 98                 	tya
   357                          @s:
   358  34e4 8504               	sta d1
   359  34e6 6406               	stz d1+2
   360                          ; A0 = A2 + Y
   361                          io_a0y:
   362  34e8 98                 	tya
   363  34e9 18                 	clc
   364  34ea 6528               	adc a2
   365  34ec 8520               	sta a0
   366  34ee a52a               	lda a2+2
   367  34f0 690000             	adc #0
   368  34f3 8522               	sta a0+2
   369  34f5 60                 	rts
   370                          
   371                          ; text at A0 up to a zero, a comma or the character A: A2 = A0, A0 at the end, D1 = the
   372                          ; length without the spaces at the end
   373                          io_scanu:
   374  34f6 8580               	sta io_stop
   375  34f8 a5208528a522852a   	+MOV32 a0, a2
   376  3500 a00000             	ldy #0
   377                          @l:
   378  3503 b728               	lda [a2],y
   379  3505 29ff00             	and #$00ff
   380  3508 f00c               	beq @e
   381  350a c92c00             	cmp #','
   382  350d f007               	beq @e
   383  350f c580               	cmp io_stop
   384  3511 f003               	beq @e
   385  3513 c8                 	iny
   386  3514 80ed               	bra @l
   387                          @e:
   388  3516 20e834             	jsr io_a0y
   389                          @t:
   390  3519 98                 	tya				; trim spaces off the end
   391  351a f00c               	beq @z
   392  351c 88                 	dey
   393  351d b728               	lda [a2],y
   394  351f 29ff00             	and #$00ff
   395  3522 c92000             	cmp #' '
   396  3525 f0f2               	beq @t
   397  3527 c8                 	iny
   398                          @z:
   399  3528 8404               	sty d1
   400  352a 6406               	stz d1+2
   401  352c 60                 	rts
   402                          
   403                          ; LINE INPUT ["prompt";] string variable: the whole line
   404                          st_line:
   405  352d 201d33             	jsr io_peek
   406  3530 c98400             	cmp #TK_INPUT
   407  3533 f003               	beq @i
   408  3535 4c834a             	jmp st_gline
   409                          @i:
   410  3538 e634d002e636       	+INC32 a5
   411  353e 201d33             	jsr io_peek
   412  3541 c92300             	cmp #'#'
   413  3544 d003               	bne @nf
   414  3546 4ce49a             	jmp st_flinput
   415                          @nf:
   416  3549 204433             	jsr io_prompt
   417  354c 20d93c             	jsr target
   418  354f a51c               	lda d7
   419  3551 c90400             	cmp #K_STR
   420  3554 d03c               	bne @tm
   421  3556 d426d424           	+PUSH32 a1
   422  355a d436d434           	+PUSH32 a5
   423  355e 204c0f             	jsr inputline
   424  3561 a500               	lda d0
   425  3563 1003               	bpl @ok
   426  3565 4c6c33             	jmp io_brk
   427                          @ok:
   428  3568 688534688536       	+POP32 a5
   429  356e 688524688526       	+POP32 a1
   430  3574 a00000             	ldy #0
   431                          @len:
   432  3577 b720               	lda [a0],y
   433  3579 29ff00             	and #$00ff
   434  357c f003               	beq @le
   435  357e c8                 	iny
   436  357f 80f6               	bra @len
   437                          @le:
   438  3581 8404               	sty d1
   439  3583 6406               	stz d1+2
   440  3585 206534             	jsr io_vstr
   441  3588 a90400             	lda #K_STR
   442  358b 851c               	sta d7
   443  358d 641e               	stz d7+2
   444  358f 4c743e             	jmp assign
   445                          @tm:
   446  3592 a903004c691f       	+ERROR E_TM
   447                          
   448                          ; ---------------------------------------------------------------- READ, DATA, RESTORE
   449                          
   450                          st_read:
   451                          @l:
   452  3598 20d93c             	jsr target			; -> A1, D7
   453  359b d426d424           	+PUSH32 a1
   454  359f d41c               	pei (d7)
   455  35a1 20e635             	jsr dataitem			; -> A0, D1
   456  35a4 68                 	pla
   457  35a5 851c               	sta d7
   458  35a7 688524688526       	+POP32 a1
   459  35ad 203534             	jsr io_val
   460  35b0 d014               	bne @sn
   461  35b2 20743e             	jsr assign
   462  35b5 201d33             	jsr io_peek
   463  35b8 c92c00             	cmp #','
   464  35bb d008               	bne @r
   465  35bd e634d002e636       	+INC32 a5
   466  35c3 80d3               	bra @l
   467                          @r:
   468  35c5 60                 	rts
   469                          @sn:
   470  35c6 a03400b7388540c8...	+LDD32 D_DATLIN, t0		; the error is in the DATA line
   471  35d3 a02800a5409738c8...	+STD32 t0, D_CURLIN
   472  35e0 a900004c691f       	+ERROR E_SN
   473                          
   474                          ; the next DATA item -> A0 = text, D1 = length
   475                          dataitem:
   476  35e6 a03800b7388520c8...	+LDD32 D_DATPTR, a0
   477  35f3 a03400b7388524c8...	+LDD32 D_DATLIN, a1
   478  3600 a05a00b73829ff00   	+LDDB D_DATIN
   479  3608 f015               	beq @search
   480  360a c90100             	cmp #1
   481  360d f035               	beq @item
   482  360f 202e33             	jsr io_pka0			; after an item: a comma, or the end of the statement
   483  3612 c92c00             	cmp #','
   484  3615 d008               	bne @search
   485  3617 e620d002e622       	+INC32 a0
   486  361d 8025               	bra @item
   487                          @search:
   488  361f a724               	lda [a1]			; no program at all
   489  3621 f069               	beq @od
   490                          @sl:
   491  3623 202e33             	jsr io_pka0
   492  3626 f00d               	beq @next
   493  3628 c93a00             	cmp #':'
   494  362b f008               	beq @next
   495  362d c98300             	cmp #TK_DATA
   496  3630 f00c               	beq @found
   497  3632 205e10             	jsr skipstmt
   498                          @next:
   499  3635 20b010             	jsr nextstmt
   500  3638 a500               	lda d0
   501  363a 3050               	bmi @od
   502  363c 80e5               	bra @sl
   503                          @found:
   504  363e e620d002e622       	+INC32 a0
   505                          @item:
   506  3644 202e33             	jsr io_pka0
   507  3647 c92200             	cmp #'"'
   508  364a d00b               	bne @u
   509  364c e620d002e622       	+INC32 a0
   510  3652 20c734             	jsr io_scanq
   511  3655 8006               	bra @save
   512                          @u:
   513  3657 a93a00             	lda #':'
   514  365a 20f634             	jsr io_scanu
   515                          @save:
   516  365d a03800a5209738c8...	+STD32 a0, D_DATPTR
   517  366a a03400a5249738c8...	+STD32 a1, D_DATLIN
   518  3677 a90200             	lda #2
   519  367a a05a00e2209738c2...	+STDB D_DATIN
   520  3683 a5288520a52a8522   	+MOV32 a2, a0
   521  368b 60                 	rts
   522                          @od:
   523  368c a909004c691f       	+ERROR E_OD
   524                          
   525                          ; RESTORE [line]
   526                          st_restore:
   527  3692 20ed0f             	jsr peek
   528  3695 204110             	jsr isjump
   529  3698 b00f               	bcs @top
   530  369a 202e06             	jsr jumpline
   531  369d 203e0b             	jsr findline
   532  36a0 a5040506           	+TST32 d1
   533  36a4 f015               	beq @us
   534  36a6 4c6f0d             	jmp restore_at
   535                          @top:
   536  36a9 18a5386900408520...	+LEAD D_SIZE, a0
   537  36b8 4c6f0d             	jmp restore_at
   538                          @us:
   539  36bb a902004c691f       	+ERROR E_US
   540                          
   541                          ; ---------------------------------------------------------------- DIM
   542                          
   543                          ; the SUBBLK bytes on the stack (as the caller sees them at S+1) are at A2 (bank 0)
   544                          st_dim:
   545  36c1 20ec38             	jsr getname
   546  36c4 a734               	lda [a5]
   547  36c6 29ff00             	and #$00ff
   548  36c9 c92800             	cmp #'('
   549  36cc d054               	bne @sn
   550  36ce 3b                 	tsc
   551  36cf 38                 	sec
   552  36d0 e94800             	sbc #SUBBLK
   553  36d3 1b                 	tcs
   554  36d4 20f63b             	jsr subscripts			; -> D6 = number of dimensions, the largest indexes at S+1
   555  36d7 202e37             	jsr io_sub
   556  36da a618               	ldx d6
   557  36dc a00000             	ldy #0
   558                          @c:
   559  36df 18                 	clc				; counts are one more than the largest index
   560  36e0 b728               	lda [a2],y
   561  36e2 690100             	adc #1
   562  36e5 9728               	sta [a2],y
   563  36e7 c8                 	iny
   564  36e8 c8                 	iny
   565  36e9 b728               	lda [a2],y
   566  36eb 690000             	adc #0
   567  36ee 9728               	sta [a2],y
   568  36f0 c8                 	iny
   569  36f1 c8                 	iny
   570  36f2 ca                 	dex
   571  36f3 d0ea               	bne @c
   572  36f5 a51c               	lda d7
   573  36f7 098000             	ora #$80
   574  36fa 851c               	sta d7
   575  36fc 20c939             	jsr findvar
   576  36ff a5200522           	+TST32 a0
   577  3703 d023               	bne @dd
   578  3705 202e37             	jsr io_sub
   579  3708 20b53d             	jsr makearray
   580  370b 3b                 	tsc
   581  370c 18                 	clc
   582  370d 694800             	adc #SUBBLK
   583  3710 1b                 	tcs
   584  3711 201d33             	jsr io_peek
   585  3714 c92c00             	cmp #','
   586  3717 d008               	bne @r
   587  3719 e634d002e636       	+INC32 a5
   588  371f 80a0               	bra st_dim
   589                          @r:
   590  3721 60                 	rts
   591                          @sn:
   592  3722 a900004c691f       	+ERROR E_SN
   593                          @dd:
   594  3728 a90b004c691f       	+ERROR E_DD
   595                          
   596                          ; A2 = the caller's S+1 (S+3 here)
   597                          io_sub:
   598  372e 3b                 	tsc
   599  372f 1a                 	inc
   600  3730 1a                 	inc
   601  3731 1a                 	inc
   602  3732 8528               	sta a2
   603  3734 642a               	stz a2+2
   604  3736 60                 	rts
   605                          
   606                          ; ---------------------------------------------------------------- LOMEM, HIMEM
   607                          
   608                          ; HIMEM address: the last byte the variables can use. Clears the variables
   609                          st_himem:
   610  3737 20dd83             	jsr evaladdr
   611  373a a5048500a5068502   	+MOV32 d1, d0
   612  3742 a502c91700d005a5...	+CMPI32 BASTOP, d0		; (below the file buffers)
   613  374e b06d               	bcs io_fc
   614  3750 a01000b7388508c8...	+LDD32 D_PRGEND, d2
   615  375d 18a5086900048508...	+ADDI32 1024, d2
   616  376c a502c50ad004a500...	+CMP32 d2, d0
   617  3776 9045               	bcc io_fc
   618  3778 a5008504a5028506   	+MOV32 d0, d1			; not over the sprite area or shapes in use
   619  3780 a5388500a53a8502   	+MOV32 a6, d0
   620  3788 201cac             	jsr sx_block
   621  378b a5048500a5068502   	+MOV32 d1, d0
   622  3793 a00800a5009738c8...	+STD32 d0, D_HIMEM
   623  37a0 e600d002e602       	+INC32 d0
   624  37a6 a500               	lda d0
   625  37a8 29feff             	and #$fffe
   626  37ab 8500               	sta d0
   627  37ad a00c00a5009738c8...	+STD32 d0, D_MEMTOP
   628  37ba 4c0c0d             	jmp clear_all
   629                          io_fc:
   630  37bd a906004c691f       	+ERROR E_FC
   631                          
   632                          ; LOMEM address: use the BASIC buffer there, or start a new empty one there
   633                          st_lomem:
   634  37c3 20dd83             	jsr evaladdr
   635  37c6 a5048500a5068502   	+MOV32 d1, d0
   636  37ce a500               	lda d0
   637  37d0 4a                 	lsr
   638  37d1 b0ea               	bcs io_fc
   639  37d3 a502c90100d005a5...	+CMPI32 DEF_LOMEM, d0
   640  37df 90dc               	bcc io_fc
   641  37e1 201395             	jsr closeall			; (the files belong to this block)
   642  37e4 d43ad438           	+PUSH32 a6
   643  37e8 a5008538a502853a   	+MOV32 d0, a6
   644  37f0 208102             	jsr checkblock
   645  37f3 d003               	bne +
   646  37f5 82a500             	brl @use
   647                          +	; nothing there: a new buffer, up to the same HIMEM (or the default HIMEM if the
   648                          	; current one is below the new buffer)
   649  37f8 a301               	lda 1,s
   650  37fa 8520               	sta a0
   651  37fc a303               	lda 3,s
   652  37fe 8522               	sta a0+2
   653  3800 a00800             	ldy #D_HIMEM
   654  3803 b720               	lda [a0],y
   655  3805 8500               	sta d0
   656  3807 c8                 	iny
   657  3808 c8                 	iny
   658  3809 b720               	lda [a0],y
   659  380b 8502               	sta d0+2
   660  380d a502c91700d005a5...	+CMPI32 BASTOP, d0
   661  3819 900a               	bcc @hb
   662  381b a9ffff8500a91600...	+LDI32 DEF_HIMEM, d0
   663                          @hb:
   664  3825 a5388504a53a8506   	+MOV32 a6, d1
   665  382d 18a5046900448504...	+ADDI32 D_SIZE+1024, d1
   666  383c a502c506d004a500...	+CMP32 d1, d0
   667  3846 b01f               	bcs @hm
   668  3848 a9ffff8500a91600...	+LDI32 DEF_HIMEM, d0
   669  3852 a502c506d004a500...	+CMP32 d1, d0
   670  385c b009               	bcs @hm
   671  385e 68853868853a       	+POP32 a6
   672  3864 8256ff             	brl io_fc
   673                          @hm:
   674  3867 a5008504a5028506   	+MOV32 d0, d1			; not over the sprite area or shapes in use (an
   675  386f a5388500a53a8502   	+MOV32 a6, d0			; error goes back to the old block)
   676  3877 a301               	lda 1,s
   677  3879 8538               	sta a6
   678  387b a303               	lda 3,s
   679  387d 853a               	sta a6+2
   680  387f 201cac             	jsr sx_block
   681  3882 a5008538a502853a   	+MOV32 d0, a6
   682  388a a5048500a5068502   	+MOV32 d1, d0
   683  3892 207d03             	jsr setup
   684  3895 20ec0c             	jsr do_new
   685  3898 68                 	pla
   686  3899 68                 	pla
   687  389a 4c9104             	jmp ready
   688                          @use:
   689  389d 68                 	pla
   690  389e 68                 	pla
   691  389f a538               	lda a6
   692  38a1 8f001000           	sta+3 BPTR
   693  38a5 a53a               	lda a6+2
   694  38a7 8f021000           	sta+3 BPTR+2
   695  38ab 206d03             	jsr nofiles			; (closed with the old block: none of its files are open)
   696  38ae a05207e220a90097...	+CLRDB D_LBLOK
   697  38b9 20dc02             	jsr checkprog
   698  38bc f003               	beq @ok
   699  38be 200c0d             	jsr clear_all
   700                          @ok:
   701  38c1 a04000a900009738...	+CLRD32 D_CONTPTR
   702  38cd 18a5386900288520...	+LEAD D_CSTTOP, a0
   703  38dc a03000a5209738c8...	+STD32 a0, D_CSP
   704  38e9 4c9104             	jmp ready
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
    13  38ec 20ed0f             	jsr peek
    14  38ef a500               	lda d0
    15  38f1 29ff00             	and #$00ff
    16  38f4 207039             	jsr xp_alpha
    17  38f7 b071               	bcs @sn
    18  38f9 a06000             	ldy #D_NAME
    19                          @l:
    20  38fc a734               	lda [a5]
    21  38fe 29ff00             	and #$00ff
    22  3901 207039             	jsr xp_alpha
    23  3904 9005               	bcc @c
    24  3906 207d39             	jsr xp_digit
    25  3909 b01c               	bcs @sfx
    26                          @c:
    27  390b c96100             	cmp #'a'			; (crunch made it upper case already, apart from DATA/INPUT text)
    28  390e 9003               	bcc @u
    29  3910 e92000             	sbc #$20
    30                          @u:
    31  3913 e634d002e636       	+INC32 a5
    32  3919 c08000             	cpy #D_NAME+32
    33  391c b04c               	bcs @sn
    34  391e e220               	+A8
    35  3920 9738               	sta [a6],y
    36  3922 c220               	+A16
    37  3924 c8                 	iny
    38  3925 80d5               	bra @l
    39                          @sfx:
    40  3927 aa                 	tax				; the character after the name
    41  3928 98                 	tya
    42  3929 38                 	sec
    43  392a e96000             	sbc #D_NAME
    44  392d a05e009738         	+STD D_NAMELEN
    45  3932 8a                 	txa
    46  3933 a20300             	ldx #K_FLT
    47  3936 c92400             	cmp #'$'
    48  3939 d005               	bne @i
    49  393b a20400             	ldx #K_STR
    50  393e 801f               	bra @t
    51                          @i:
    52  3940 c92500             	cmp #'%'
    53  3943 d005               	bne @lg
    54  3945 a20100             	ldx #K_INT
    55  3948 8015               	bra @t
    56                          @lg:
    57  394a c92600             	cmp #'&'
    58  394d d016               	bne @r
    59  394f a00100             	ldy #1
    60  3952 b734               	lda [a5],y
    61  3954 29ff00             	and #$00ff
    62  3957 c94800             	cmp #'H'			; &H after a name starts a number, not a suffix
    63  395a f009               	beq @r
    64  395c a20200             	ldx #K_LONG
    65                          @t:
    66  395f e634d002e636       	+INC32 a5
    67                          @r:
    68  3965 861c               	stx d7
    69  3967 641e               	stz d7+2
    70  3969 60                 	rts
    71                          @sn:
    72  396a a900004c691f       	+ERROR E_SN
    73                          
    74                          ; A = a character (high byte 0): carry clear if it's a letter. keeps A, X and Y
    75                          xp_alpha:
    76  3970 48                 	pha
    77  3971 29dfff             	and #$ffdf
    78  3974 38                 	sec
    79  3975 e94100             	sbc #'A'
    80  3978 c91a00             	cmp #26
    81  397b 68                 	pla
    82  397c 60                 	rts
    83                          
    84                          ; A = a character (high byte 0): carry clear if it's a digit. keeps A, X and Y
    85                          xp_digit:
    86  397d 48                 	pha
    87  397e 38                 	sec
    88  397f e93000             	sbc #'0'
    89  3982 c90a00             	cmp #10
    90  3985 68                 	pla
    91  3986 60                 	rts
    92                          
    93                          ; xp_key = D7.b | D_NAMELEN.b << 8, t0 = A6+D_NAME-6 (so [t0],y lines up with [entry],y)
    94                          ; -> X = the name length
    95                          xp_mkkey:
    96  3987 a05e00b738         	+LDD D_NAMELEN
    97  398c aa                 	tax
    98  398d eb                 	xba
    99  398e 8580               	sta xp_key
   100  3990 a51c               	lda d7
   101  3992 29ff00             	and #$00ff
   102  3995 0580               	ora xp_key
   103  3997 8580               	sta xp_key
   104  3999 18a538695a008540...	+LEAD D_NAME-6, t0
   105  39a8 60                 	rts
   106                          
   107                          ; the entry at A0: Z set if it's D7/D_NAME (xp_mkkey made the key)
   108                          xp_match:
   109  39a9 a00400             	ldy #4
   110  39ac b720               	lda [a0],y
   111  39ae c580               	cmp xp_key
   112  39b0 d016               	bne @r
   113  39b2 eb                 	xba
   114  39b3 29ff00             	and #$00ff
   115  39b6 aa                 	tax
   116  39b7 a00600             	ldy #6
   117  39ba e220               	+A8
   118                          @c:
   119  39bc b720               	lda [a0],y
   120  39be d740               	cmp [t0],y
   121  39c0 d004               	bne @x
   122  39c2 c8                 	iny
   123  39c3 ca                 	dex
   124  39c4 d0f6               	bne @c
   125                          @x:
   126  39c6 c220               	+A16
   127                          @r:
   128  39c8 60                 	rts
   129                          
   130                          ; find the variable D_NAME of kind D7 (bit 7 = array) -> A0 entry, or 0 (Z set if 0).
   131                          ; keeps D7
   132                          findvar:
   133  39c9 208739             	jsr xp_mkkey
   134  39cc a01407b738c8c817...	+TSTD32 D_FNFRAME
   135  39d5 f059               	beq @vars
   136  39d7 a51c               	lda d7
   137  39d9 29ff00             	and #$00ff
   138  39dc c94000             	cmp #$40
   139  39df b04f               	bcs @vars
   140  39e1 a01407b7388528c8...	+LDD32 D_FNFRAME, a2
   141                          @fr:
   142  39ee a00400             	ldy #FN_CNT
   143  39f1 b728               	lda [a2],y
   144  39f3 8582               	sta xp_cnt
   145  39f5 18                 	clc
   146  39f6 a528               	lda a2
   147  39f8 691000             	adc #FN_ENT
   148  39fb 8520               	sta a0
   149  39fd a52a               	lda a2+2
   150  39ff 690000             	adc #0
   151  3a02 8522               	sta a0+2
   152                          @fl:
   153  3a04 a582               	lda xp_cnt
   154  3a06 f018               	beq @fn
   155  3a08 c682               	dec xp_cnt
   156  3a0a 20a939             	jsr xp_match
   157  3a0d f063               	beq @ok				; a parameter: A0 is laid out like a variable
   158  3a0f 18a5206938008520...	+ADDI32 FN_ESIZE, a0
   159  3a1e 80e4               	bra @fl
   160                          @fn:
   161  3a20 a00200             	ldy #FN_PREV+2			; the next call out
   162  3a23 b728               	lda [a2],y
   163  3a25 aa                 	tax
   164  3a26 a728               	lda [a2]
   165  3a28 8528               	sta a2
   166  3a2a 862a               	stx a2+2
   167  3a2c 052a               	ora a2+2
   168  3a2e d0be               	bne @fr
   169                          @vars:
   170  3a30 a01400b7388520c8...	+LDD32 D_VARBOT, a0
   171  3a3d a00c00b7388528c8...	+LDD32 D_MEMTOP, a2
   172                          @l:
   173  3a4a a522c52ad004a520...	+CMP32 a2, a0
   174  3a54 b018               	bcs @nf
   175  3a56 20a939             	jsr xp_match
   176  3a59 f017               	beq @ok
   177  3a5b 18                 	clc
   178  3a5c a520               	lda a0
   179  3a5e 6720               	adc [a0]
   180  3a60 aa                 	tax
   181  3a61 a00200             	ldy #2
   182  3a64 a522               	lda a0+2
   183  3a66 7720               	adc [a0],y
   184  3a68 8522               	sta a0+2
   185  3a6a 8620               	stx a0
   186  3a6c 80dc               	bra @l
   187                          @nf:
   188  3a6e 64206422           	+CLR32 a0
   189                          @ok:
   190  3a72 a5200522           	+TST32 a0
   191  3a76 60                 	rts
   192                          
   193                          ; A0 = a variable entry -> A1 = its data (D0 = the name length rounded up to even)
   194                          vardata:
   195  3a77 a00500             	ldy #5
   196  3a7a b720               	lda [a0],y
   197  3a7c 29ff00             	and #$00ff
   198  3a7f 1a                 	inc
   199  3a80 29feff             	and #$fffe
   200  3a83 8500               	sta d0
   201  3a85 6402               	stz d0+2
   202  3a87 18                 	clc
   203  3a88 690600             	adc #6
   204  3a8b 6520               	adc a0				; (no carry out of the add above)
   205  3a8d 8524               	sta a1
   206  3a8f a522               	lda a0+2
   207  3a91 690000             	adc #0
   208  3a94 8526               	sta a1+2
   209  3a96 60                 	rts
   210                          
   211                          ; sizes of the kinds
   212                          ksize:
   213  3a97 0004080a08         	!byte 0,4,8,10,8
   214                          
   215                          ; the scalar D_NAME of kind D7: find it or make it -> A1 data. keeps D7
   216                          scalar:
   217  3a9c 20c939             	jsr findvar
   218  3a9f f003               	beq @new
   219  3aa1 4c773a             	jmp vardata
   220                          @new:
   221  3aa4 a51c               	lda d7
   222  3aa6 29ff00             	and #$00ff
   223  3aa9 aa                 	tax
   224  3aaa bd973a             	lda ksize,x
   225  3aad 29ff00             	and #$00ff
   226  3ab0 8518               	sta d6
   227  3ab2 641a               	stz d6+2
   228                          	; fall into newvar
   229                          
   230                          ; make a variable D_NAME of kind D7 with D6 bytes of data (even) -> A0 entry, A1 data
   231                          ; (zeroed). Only done when no temporary strings are in use. keeps D7
   232                          newvar:
   233  3ab4 a05e00b738         	+LDD D_NAMELEN
   234  3ab9 1a                 	inc
   235  3aba 29feff             	and #$fffe
   236  3abd 18                 	clc
   237  3abe 690600             	adc #6
   238  3ac1 8500               	sta d0
   239  3ac3 6402               	stz d0+2
   240  3ac5 18a50065188500a5...	+ADD32 d6, d0			; entry size
   241  3ad2 20b63b             	jsr @room
   242  3ad5 9037               	bcc @ok
   243  3ad7 a02400b738c8c817...	+TSTD32 D_GARBAGE
   244  3ae0 f026               	beq @om
   245  3ae2 d402d400           	+PUSH32 d0
   246  3ae6 d41ad418           	+PUSH32 d6
   247  3aea d41ed41c           	+PUSH32 d7
   248  3aee 203382             	jsr gc
   249  3af1 68851c68851e       	+POP32 d7
   250  3af7 68851868851a       	+POP32 d6
   251  3afd 688500688502       	+POP32 d0
   252  3b03 20b63b             	jsr @room
   253  3b06 9006               	bcc @ok
   254                          @om:
   255  3b08 a901004c691f       	+ERROR E_OM
   256                          @ok:
   257                          	; the new entry goes below any temporary strings still in use (an FN body making a
   258                          	; variable while the caller is half way through an expression); its size then covers
   259                          	; them too, so the table can still be walked
   260  3b0e a02000b7388520c8...	+LDD32 D_TMPPTR, a0
   261  3b1b 38a520e5008520a5...	+SUB32 d0, a0
   262  3b28 a01400b7388504c8...	+LDD32 D_VARBOT, d1
   263  3b35 38a504e5208504a5...	+SUB32 a0, d1
   264  3b42 a01400a5209738c8...	+STD32 a0, D_VARBOT
   265  3b4f a02000a5209738c8...	+STD32 a0, D_TMPPTR
   266  3b5c a504               	lda d1
   267  3b5e 8720               	sta [a0]
   268  3b60 a00200             	ldy #2
   269  3b63 a506               	lda d1+2
   270  3b65 9720               	sta [a0],y
   271  3b67 208739             	jsr xp_mkkey			; -> X = the name length
   272  3b6a a00400             	ldy #4
   273  3b6d a580               	lda xp_key
   274  3b6f 9720               	sta [a0],y			; kind, name length
   275  3b71 a00600             	ldy #6
   276  3b74 e220               	+A8
   277                          @n:
   278  3b76 b740               	lda [t0],y
   279  3b78 9720               	sta [a0],y
   280  3b7a c8                 	iny
   281  3b7b ca                 	dex
   282  3b7c d0f8               	bne @n
   283  3b7e c220               	+A16
   284  3b80 20773a             	jsr vardata
   285  3b83 a5248540a5268542   	+MOV32 a1, t0
   286  3b8b a5188544a51a8546   	+MOV32 d6, t1			; bytes to clear
   287  3b93 a00000             	ldy #0
   288                          @z:
   289  3b96 a90000             	lda #0
   290  3b99 a646               	ldx t1+2
   291  3b9b f00c               	beq @lo
   292                          @zk:					; 64K at a time
   293  3b9d 9740               	sta [t0],y
   294  3b9f c8                 	iny
   295  3ba0 c8                 	iny
   296  3ba1 d0fa               	bne @zk
   297  3ba3 e642               	inc t0+2
   298  3ba5 c646               	dec t1+2
   299  3ba7 80ed               	bra @z
   300                          @lo:
   301  3ba9 a644               	ldx t1
   302  3bab f008               	beq @r
   303                          @zl:
   304  3bad 9740               	sta [t0],y
   305  3baf c8                 	iny
   306  3bb0 c8                 	iny
   307  3bb1 ca                 	dex
   308  3bb2 ca                 	dex
   309  3bb3 d0f8               	bne @zl
   310                          @r:
   311  3bb5 60                 	rts
   312                          @room:					; carry set if D0 bytes don't fit below the variables
   313  3bb6 a02000b7388504c8...	+LDD32 D_TMPPTR, d1
   314  3bc3 a01c00             	ldy #D_STRTOP
   315  3bc6 38                 	sec
   316  3bc7 a504               	lda d1
   317  3bc9 f738               	sbc [a6],y
   318  3bcb 8504               	sta d1
   319  3bcd c8                 	iny
   320  3bce c8                 	iny
   321  3bcf a506               	lda d1+2
   322  3bd1 f738               	sbc [a6],y
   323  3bd3 8506               	sta d1+2
   324  3bd5 38a504e900018504...	+SUBI32 256, d1
   325  3be4 900e               	bcc @no
   326  3be6 a506c502d004a504...	+CMP32 d0, d1
   327  3bf0 9002               	bcc @no
   328  3bf2 18                 	clc
   329  3bf3 60                 	rts
   330                          @no:
   331  3bf4 38                 	sec
   332  3bf5 60                 	rts
   333                          
   334                          ; subscripts in parentheses at A5, for the array D_NAME of kind D7. The caller makes
   335                          ; SUBBLK bytes on the stack: the values go there (up to 8, longs, at S+1 for the caller).
   336                          ; D6 = how many. Keeps the name and D7 (expressions in the subscripts can use other
   337                          ; variables). Block: +0 the values, +32 name length, +34 kind, +36 name, +68 count
   338                          SUBBLK		= 72
   339                          subscripts:
   340  3bf6 a05e00b738         	+LDD D_NAMELEN
   341  3bfb 8323               	sta 3+32,s
   342  3bfd a51c               	lda d7
   343  3bff 8325               	sta 3+34,s
   344  3c01 20a43c             	jsr xp_blk
   345  3c04 a02400             	ldy #36
   346                          @sv:
   347  3c07 b744               	lda [t1],y
   348  3c09 9740               	sta [t0],y
   349  3c0b c8                 	iny
   350  3c0c c8                 	iny
   351  3c0d c04400             	cpy #68
   352  3c10 d0f5               	bne @sv
   353  3c12 a90000             	lda #0
   354  3c15 8347               	sta 3+68,s
   355  3c17 e634d002e636       	+INC32 a5			; the (
   356                          @l:
   357  3c1d 20713f             	jsr eval
   358  3c20 18a5386980008520...	+LEAD D_VA, a0
   359  3c2f 209278             	jsr toint
   360  3c32 a5000502           	+TST32 d0
   361  3c36 d00e               	bne @bs
   362  3c38 a506               	lda d1+2
   363  3c3a c90001             	cmp #$0100
   364  3c3d b007               	bcs @bs
   365  3c3f a347               	lda 3+68,s
   366  3c41 c90800             	cmp #8
   367  3c44 9006               	bcc @k
   368                          @bs:
   369  3c46 a90a004c691f       	+ERROR E_BS
   370                          @k:
   371  3c4c 20a43c             	jsr xp_blk
   372  3c4f a347               	lda 3+68,s
   373  3c51 0a                 	asl
   374  3c52 0a                 	asl
   375  3c53 a8                 	tay
   376  3c54 a504               	lda d1
   377  3c56 9740               	sta [t0],y
   378  3c58 c8                 	iny
   379  3c59 c8                 	iny
   380  3c5a a506               	lda d1+2
   381  3c5c 9740               	sta [t0],y
   382  3c5e a347               	lda 3+68,s
   383  3c60 1a                 	inc
   384  3c61 8347               	sta 3+68,s
   385  3c63 20ed0f             	jsr peek
   386  3c66 e634d002e636       	+INC32 a5
   387  3c6c a500               	lda d0
   388  3c6e 29ff00             	and #$00ff
   389  3c71 c92c00             	cmp #','
   390  3c74 f0a7               	beq @l
   391  3c76 c92900             	cmp #')'
   392  3c79 d023               	bne @sn
   393  3c7b a323               	lda 3+32,s
   394  3c7d a05e009738         	+STD D_NAMELEN
   395  3c82 a325               	lda 3+34,s
   396  3c84 851c               	sta d7
   397  3c86 20a43c             	jsr xp_blk
   398  3c89 a02400             	ldy #36
   399                          @rs:
   400  3c8c b740               	lda [t0],y
   401  3c8e 9744               	sta [t1],y
   402  3c90 c8                 	iny
   403  3c91 c8                 	iny
   404  3c92 c04400             	cpy #68
   405  3c95 d0f5               	bne @rs
   406  3c97 a347               	lda 3+68,s
   407  3c99 8518               	sta d6
   408  3c9b 641a               	stz d6+2
   409  3c9d 60                 	rts
   410                          @sn:
   411  3c9e a900004c691f       	+ERROR E_SN
   412                          
   413                          ; (called by subscripts only) t0 = subscripts' block on the stack, t1 = A6+D_NAME-36
   414                          xp_blk:
   415  3ca4 3b                 	tsc
   416  3ca5 18                 	clc
   417  3ca6 690500             	adc #5
   418  3ca9 8540               	sta t0
   419  3cab 6442               	stz t0+2
   420  3cad 18a538693c008544...	+LEAD D_NAME-36, t1
   421  3cbc 60                 	rts
   422                          
   423                          ; D0 = D0 * D1 (the low 32 bits). keeps the other registers
   424                          xp_mullo:
   425  3cbd a5008560a5028562   	+MOV32 d0, rt_x
   426  3cc5 a5048564a5068566   	+MOV32 d1, rt_y
   427  3ccd 20f600             	jsr rt_mulu32
   428  3cd0 a5688500a56a8502   	+MOV32 rt_r, d0
   429  3cd8 60                 	rts
   430                          
   431                          ; an assignment target at A5 (variable or array element) -> A1 data, D7 kind
   432                          target:
   433  3cd9 20ec38             	jsr getname
   434  3cdc a734               	lda [a5]
   435  3cde 29ff00             	and #$00ff
   436  3ce1 c92800             	cmp #'('
   437  3ce4 f003               	beq @a
   438  3ce6 4c9c3a             	jmp scalar
   439                          @a:
   440  3ce9 a90100             	lda #1				; make the array if it isn't there
   441  3cec 8514               	sta d5
   442  3cee 6416               	stz d5+2
   443                          	; fall into arrayref
   444                          
   445                          ; an array element: D_NAME, kind D7, A5 at the (. The array has to have been made with
   446                          ; DIM (D5 isn't used any more)
   447                          ; -> A1 element, D7 kind
   448                          arrayref:
   449  3cf0 a514               	lda d5
   450  3cf2 48                 	pha
   451  3cf3 3b                 	tsc
   452  3cf4 38                 	sec
   453  3cf5 e94800             	sbc #SUBBLK
   454  3cf8 1b                 	tcs
   455  3cf9 20f63b             	jsr subscripts
   456  3cfc a349               	lda SUBBLK+1,s
   457  3cfe 8514               	sta d5
   458  3d00 a51c               	lda d7
   459  3d02 098000             	ora #$80
   460  3d05 851c               	sta d7
   461  3d07 20c939             	jsr findvar
   462  3d0a d006               	bne @have
   463  3d0c a91a004c691f       	+ERROR E_AN			; no DIM for it
   464                          @have:
   465  3d12 20773a             	jsr vardata			; A1 = ndims.w, counts
   466  3d15 a724               	lda [a1]
   467  3d17 c518               	cmp d6
   468  3d19 f006               	beq @nd
   469                          @bs:
   470  3d1b a90a004c691f       	+ERROR E_BS
   471                          @nd:
   472  3d21 18a5246902008524...	+ADDI32 2, a1
   473                          	; offset = ((i0 * c1 + i1) * c2 + i2) ...
   474  3d30 64006402           	+CLR32 d0
   475  3d34 3b                 	tsc
   476  3d35 1a                 	inc
   477  3d36 8548               	sta t2				; the indexes
   478  3d38 644a               	stz t2+2
   479  3d3a 644c               	stz t3
   480                          @o:
   481  3d3c a724               	lda [a1]			; count
   482  3d3e 8504               	sta d1
   483  3d40 a00200             	ldy #2
   484  3d43 b724               	lda [a1],y
   485  3d45 8506               	sta d1+2
   486  3d47 18a5246904008524...	+ADDI32 4, a1
   487  3d56 a44c               	ldy t3				; index
   488  3d58 b748               	lda [t2],y
   489  3d5a 8508               	sta d2
   490  3d5c c8                 	iny
   491  3d5d c8                 	iny
   492  3d5e b748               	lda [t2],y
   493  3d60 850a               	sta d2+2
   494  3d62 a50ac506d004a508...	+CMP32 d1, d2
   495  3d6c b0ad               	bcs @bs
   496  3d6e 20bd3c             	jsr xp_mullo
   497  3d71 18a50065088500a5...	+ADD32 d2, d0
   498  3d7e a54c               	lda t3
   499  3d80 18                 	clc
   500  3d81 690400             	adc #4
   501  3d84 854c               	sta t3
   502  3d86 4a                 	lsr
   503  3d87 4a                 	lsr
   504  3d88 c518               	cmp d6
   505  3d8a d0b0               	bne @o
   506  3d8c a51c               	lda d7
   507  3d8e 297f00             	and #$007f
   508  3d91 851c               	sta d7
   509  3d93 aa                 	tax
   510  3d94 bd973a             	lda ksize,x
   511  3d97 29ff00             	and #$00ff
   512  3d9a 8504               	sta d1
   513  3d9c 6406               	stz d1+2
   514  3d9e 20bd3c             	jsr xp_mullo
   515  3da1 18a52465008524a5...	+ADD32 d0, a1
   516  3dae 3b                 	tsc
   517  3daf 18                 	clc
   518  3db0 694a00             	adc #SUBBLK+2
   519  3db3 1b                 	tcs
   520  3db4 60                 	rts
   521                          
   522                          ; make array D_NAME of kind D7 (bit 7 set or not) with D6 dimensions, counts at A2
   523                          makearray:
   524  3db5 a51c               	lda d7
   525  3db7 098000             	ora #$80
   526  3dba 851c               	sta d7
   527  3dbc a90100             	lda #1				; elements
   528  3dbf 8510               	sta d4
   529  3dc1 6412               	stz d4+2
   530  3dc3 644c               	stz t3
   531                          @t:
   532  3dc5 a44c               	ldy t3
   533  3dc7 b728               	lda [a2],y
   534  3dc9 8564               	sta rt_y
   535  3dcb c8                 	iny
   536  3dcc c8                 	iny
   537  3dcd b728               	lda [a2],y
   538  3dcf 8566               	sta rt_y+2
   539  3dd1 0564               	ora rt_y
   540  3dd3 f018               	beq @fc
   541  3dd5 a5108560a5128562   	+MOV32 d4, rt_x
   542  3ddd 20f600             	jsr rt_mulu32
   543  3de0 a56c               	lda rt_r+4
   544  3de2 056e               	ora rt_r+6
   545  3de4 d007               	bne @fc
   546  3de6 a56a               	lda rt_r+2
   547  3de8 c90001             	cmp #$0100
   548  3deb 9006               	bcc @k
   549                          @fc:
   550  3ded a906004c691f       	+ERROR E_FC
   551                          @k:
   552  3df3 a5688510a56a8512   	+MOV32 rt_r, d4
   553  3dfb a54c               	lda t3
   554  3dfd 18                 	clc
   555  3dfe 690400             	adc #4
   556  3e01 854c               	sta t3
   557  3e03 4a                 	lsr
   558  3e04 4a                 	lsr
   559  3e05 c518               	cmp d6
   560  3e07 d0bc               	bne @t
   561  3e09 a51c               	lda d7
   562  3e0b 297f00             	and #$007f
   563  3e0e aa                 	tax
   564  3e0f bd973a             	lda ksize,x
   565  3e12 29ff00             	and #$00ff
   566  3e15 8504               	sta d1
   567  3e17 6406               	stz d1+2
   568  3e19 a5108500a5128502   	+MOV32 d4, d0
   569  3e21 20bd3c             	jsr xp_mullo			; bytes of elements
   570  3e24 d41ad418           	+PUSH32 d6
   571  3e28 d42ad428           	+PUSH32 a2
   572  3e2c a518               	lda d6
   573  3e2e 0a                 	asl
   574  3e2f 0a                 	asl
   575  3e30 1a                 	inc
   576  3e31 1a                 	inc
   577  3e32 18                 	clc
   578  3e33 6500               	adc d0
   579  3e35 8518               	sta d6				; data size
   580  3e37 a502               	lda d0+2
   581  3e39 690000             	adc #0
   582  3e3c 851a               	sta d6+2
   583  3e3e 20b43a             	jsr newvar
   584  3e41 68852868852a       	+POP32 a2
   585  3e47 68851868851a       	+POP32 d6
   586  3e4d a518               	lda d6
   587  3e4f 8724               	sta [a1]
   588  3e51 18a5246902008524...	+ADDI32 2, a1
   589  3e60 a518               	lda d6
   590  3e62 0a                 	asl
   591  3e63 0a                 	asl
   592  3e64 854c               	sta t3
   593  3e66 a00000             	ldy #0
   594                          @c:
   595  3e69 b728               	lda [a2],y
   596  3e6b 9724               	sta [a1],y
   597  3e6d c8                 	iny
   598  3e6e c8                 	iny
   599  3e6f c44c               	cpy t3
   600  3e71 d0f6               	bne @c
   601  3e73 60                 	rts
   602                          
   603                          ; store VA in the variable at A1 of kind D7
   604                          assign:
   605  3e74 a51c               	lda d7
   606  3e76 c90400             	cmp #K_STR
   607  3e79 f079               	beq @str
   608  3e7b a08000b738         	+LDD D_VA
   609  3e80 c90300             	cmp #T_STR
   610  3e83 f07c               	beq @tm
   611  3e85 18a5386980008520...	+LEAD D_VA, a0
   612  3e94 a51c               	lda d7
   613  3e96 c90300             	cmp #K_FLT
   614  3e99 f03a               	beq @flt
   615  3e9b d426d424           	+PUSH32 a1
   616  3e9f d41ed41c           	+PUSH32 d7
   617  3ea3 209278             	jsr toint
   618  3ea6 68851c68851e       	+POP32 d7
   619  3eac 688524688526       	+POP32 a1
   620  3eb2 a00000             	ldy #0
   621  3eb5 a51c               	lda d7
   622  3eb7 c90100             	cmp #K_INT
   623  3eba f00e               	beq @i32
   624  3ebc a500               	lda d0
   625  3ebe 8724               	sta [a1]
   626  3ec0 a00200             	ldy #2
   627  3ec3 a502               	lda d0+2
   628  3ec5 9724               	sta [a1],y
   629  3ec7 a00400             	ldy #4
   630                          @i32:
   631  3eca a504               	lda d1
   632  3ecc 9724               	sta [a1],y
   633  3ece c8                 	iny
   634  3ecf c8                 	iny
   635  3ed0 a506               	lda d1+2
   636  3ed2 9724               	sta [a1],y
   637  3ed4 60                 	rts
   638                          @flt:
   639  3ed5 d426d424           	+PUSH32 a1
   640  3ed9 20ea78             	jsr toflt
   641  3edc 68852c68852e       	+POP32 a3
   642  3ee2 18a5386984008520...	+LEAD D_VA+4, a0
   643  3ef1 4cc277             	jmp fcopy
   644                          @str:
   645  3ef4 a08000b738         	+LDD D_VA
   646  3ef9 c90300             	cmp #T_STR
   647  3efc d003               	bne @tm
   648  3efe 4c9180             	jmp strassign
   649                          @tm:
   650  3f01 a903004c691f       	+ERROR E_TM
   651                          
   652                          ; load the variable at A1 of kind D7 into VA
   653                          loadvar:
   654  3f07 18a5386980008520...	+LEAD D_VA, a0
   655  3f16 a51c               	lda d7
   656  3f18 c90100             	cmp #K_INT
   657  3f1b f039               	beq @i32
   658  3f1d a20800             	ldx #8
   659  3f20 a00100             	ldy #T_INT
   660  3f23 c90400             	cmp #K_STR
   661  3f26 d003               	bne @nf
   662  3f28 a00300             	ldy #T_STR
   663                          @nf:
   664  3f2b c90300             	cmp #K_FLT
   665  3f2e d006               	bne @cp
   666  3f30 a00200             	ldy #T_FLT
   667  3f33 a20a00             	ldx #10
   668                          @cp:
   669  3f36 98                 	tya
   670  3f37 8720               	sta [a0]			; the type
   671  3f39 18a5386984008540...	+LEAD D_VA+4, t0
   672  3f48 a00000             	ldy #0
   673                          @l:
   674  3f4b b724               	lda [a1],y
   675  3f4d 9740               	sta [t0],y
   676  3f4f c8                 	iny
   677  3f50 c8                 	iny
   678  3f51 ca                 	dex
   679  3f52 ca                 	dex
   680  3f53 d0f6               	bne @l
   681  3f55 60                 	rts
   682                          @i32:
   683  3f56 a724               	lda [a1]
   684  3f58 8504               	sta d1
   685  3f5a a00200             	ldy #2
   686  3f5d b724               	lda [a1],y
   687  3f5f 8506               	sta d1+2
   688  3f61 a20000             	ldx #0
   689  3f64 c90080             	cmp #$8000
   690  3f67 9001               	bcc @p
   691  3f69 ca                 	dex
   692                          @p:
   693  3f6a 8600               	stx d0
   694  3f6c 8602               	stx d0+2
   695  3f6e 4c5f84             	jmp setint
   696                          
   697                          ; ---------------------------------------------------------------- expressions
   698                          
   699                          ; evaluate the expression at A5 into VA
   700                          eval:
   701  3f71 3b                 	tsc
   702  3f72 c90020             	cmp #STKLIMIT
   703  3f75 b006               	bcs ex_xor
   704  3f77 a90e004c691f       	+ERROR E_ST
   705                          
   706                          ex_xor:
   707  3f7d a20000             	ldx #xp_dxor-xp_d
   708  3f80 8021               	bra xp_level
   709                          ex_or:
   710  3f82 a20800             	ldx #xp_dor-xp_d
   711  3f85 801c               	bra xp_level
   712                          ex_and:
   713  3f87 a21000             	ldx #xp_dand-xp_d
   714  3f8a 8017               	bra xp_level
   715                          ex_add:
   716  3f8c a21800             	ldx #xp_dadd-xp_d
   717  3f8f 8012               	bra xp_level
   718                          ex_mod:
   719  3f91 a22000             	ldx #xp_dmod-xp_d
   720  3f94 800d               	bra xp_level
   721                          ex_idiv:
   722  3f96 a22800             	ldx #xp_didiv-xp_d
   723  3f99 8008               	bra xp_level
   724                          ex_mul:
   725  3f9b a23000             	ldx #xp_dmul-xp_d
   726  3f9e 8003               	bra xp_level
   727                          ex_pow:
   728  3fa0 a23800             	ldx #xp_dpow-xp_d
   729                          	; fall into xp_level
   730                          
   731                          ; a level of binary operators: X = its descriptor in xp_d. left operand, then while one of
   732                          ; the level's operators follows: push VA, the right operand, VA = VB op VA
   733                          xp_level:
   734  3fa3 da                 	phx
   735  3fa4 fc0640             	jsr (xp_d,x)
   736                          @l:
   737  3fa7 20ed0f             	jsr peek
   738  3faa a301               	lda 1,s
   739  3fac aa                 	tax
   740  3fad a500               	lda d0
   741  3faf 29ff00             	and #$00ff
   742  3fb2 8540               	sta t0
   743  3fb4 bd0a40             	lda xp_d+4,x
   744  3fb7 29ff00             	and #$00ff
   745  3fba c540               	cmp t0
   746  3fbc f00f               	beq @o1
   747  3fbe bd0c40             	lda xp_d+6,x
   748  3fc1 29ff00             	and #$00ff
   749  3fc4 c540               	cmp t0
   750  3fc6 d03c               	bne @r
   751  3fc8 bd0d40             	lda xp_d+7,x
   752  3fcb 8003               	bra @o
   753                          @o1:
   754  3fcd bd0b40             	lda xp_d+5,x
   755                          @o:
   756  3fd0 29ff00             	and #$00ff
   757  3fd3 48                 	pha				; the operator
   758  3fd4 e634d002e636       	+INC32 a5
   759  3fda a08e00b738488888...	+PUSHVA
   760  3fe7 a313               	lda 16+2+1,s			; the level (under VA and the operator)
   761  3fe9 aa                 	tax
   762  3fea fc0840             	jsr (xp_d+2,x)
   763  3fed a09000689738c8c8...	+POPVB
   764  3ffa 68                 	pla
   765  3ffb 8500               	sta d0
   766  3ffd 6402               	stz d0+2
   767  3fff 206143             	jsr binop
   768  4002 80a3               	bra @l
   769                          @r:
   770  4004 fa                 	plx
   771  4005 60                 	rts
   772                          
   773                          ; the levels: left operand, right operand, then two operator characters with their
   774                          ; OP_ codes (the same one twice when the level has one operator)
   775                          xp_d:
   776                          xp_dxor:
   777  4006 823f823f           	!word ex_or, ex_or
   778  400a c60ac60a           	!byte TK_XOR, OP_XOR, TK_XOR, OP_XOR
   779                          xp_dor:
   780  400e 873f873f           	!word ex_and, ex_and
   781  4012 c509c509           	!byte TK_OR, OP_OR, TK_OR, OP_OR
   782                          xp_dand:
   783  4016 46404640           	!word ex_not, ex_not
   784  401a c408c408           	!byte TK_AND, OP_AND, TK_AND, OP_AND
   785                          xp_dadd:
   786  401e 913f913f           	!word ex_mod, ex_mod
   787  4022 2b012d02           	!byte '+', OP_ADD, '-', OP_SUB
   788                          xp_dmod:
   789  4026 963f963f           	!word ex_idiv, ex_idiv
   790  402a c806c806           	!byte TK_MOD, OP_MOD, TK_MOD, OP_MOD
   791                          xp_didiv:
   792  402e 9b3f9b3f           	!word ex_mul, ex_mul
   793  4032 5c055c05           	!byte 92, OP_IDIV, 92, OP_IDIV	; backslash
   794                          xp_dmul:
   795  4036 00410041           	!word ex_neg, ex_neg
   796  403a 2a032f04           	!byte '*', OP_MUL, '/', OP_DIV
   797                          xp_dpow:
   798  403e 88410541           	!word primary, powarg		; the right side of ^ can have a sign (2^-1)
   799  4042 5e075e07           	!byte '^', OP_POW, '^', OP_POW
   800                          
   801                          ex_not:
   802  4046 20ed0f             	jsr peek
   803  4049 a500               	lda d0
   804  404b 29ff00             	and #$00ff
   805  404e c9c700             	cmp #TK_NOT
   806  4051 d03a               	bne ex_rel
   807  4053 e634d002e636       	+INC32 a5
   808  4059 204640             	jsr ex_not
   809  405c 18a5386980008520...	+LEAD D_VA, a0
   810  406b 209278             	jsr toint
   811  406e a50049ffff8500a5...	+NOT32 d0
   812  407c a50449ffff8504a5...	+NOT32 d1
   813  408a 4c5f84             	jmp setint
   814                          
   815                          ex_rel:
   816  408d 208c3f             	jsr ex_add
   817                          @l:
   818  4090 20ed0f             	jsr peek
   819  4093 a20000             	ldx #0				; mask
   820  4096 a500               	lda d0
   821                          @o:
   822  4098 29ff00             	and #$00ff
   823  409b c93d00             	cmp #'='
   824  409e d006               	bne @lt
   825  40a0 8a                 	txa
   826  40a1 090100             	ora #1
   827  40a4 8014               	bra @n
   828                          @lt:
   829  40a6 c93c00             	cmp #'<'
   830  40a9 d006               	bne @gt
   831  40ab 8a                 	txa
   832  40ac 090200             	ora #2
   833  40af 8009               	bra @n
   834                          @gt:
   835  40b1 c93e00             	cmp #'>'
   836  40b4 d00f               	bne @e
   837  40b6 8a                 	txa
   838  40b7 090400             	ora #4
   839                          @n:
   840  40ba aa                 	tax
   841  40bb e634d002e636       	+INC32 a5
   842  40c1 a734               	lda [a5]
   843  40c3 80d3               	bra @o
   844                          @e:
   845  40c5 8a                 	txa
   846  40c6 f031               	beq @r
   847  40c8 c90700             	cmp #7				; <=> isn't an operator
   848  40cb f02d               	beq @sn
   849  40cd 48                 	pha
   850  40ce a08e00b738488888...	+PUSHVA
   851  40db 208c3f             	jsr ex_add
   852  40de a09000689738c8c8...	+POPVB
   853  40eb 68                 	pla
   854  40ec 18                 	clc
   855  40ed 691000             	adc #OP_REL
   856  40f0 8500               	sta d0
   857  40f2 6402               	stz d0+2
   858  40f4 206143             	jsr binop
   859  40f7 8097               	bra @l
   860                          @r:
   861  40f9 60                 	rts
   862                          @sn:
   863  40fa a900004c691f       	+ERROR E_SN
   864                          
   865                          ; unary minus binds less tightly than ^ (-2^2 is -4)
   866                          ex_neg:
   867  4100 a2a03f             	ldx #ex_pow
   868  4103 8003               	bra xp_sign
   869                          powarg:					; the right side of ^ can have a sign (2^-1)
   870  4105 a28841             	ldx #primary
   871                          	; fall into xp_sign
   872                          
   873                          ; signs, then the operand: X = the routine for the operand without a sign
   874                          xp_sign:
   875  4108 ca                 	dex
   876  4109 da                 	phx				; rts goes to it
   877                          @l:
   878  410a 20ed0f             	jsr peek
   879  410d a500               	lda d0
   880  410f 29ff00             	and #$00ff
   881  4112 c92b00             	cmp #'+'
   882  4115 d008               	bne @m
   883  4117 e634d002e636       	+INC32 a5
   884  411d 80eb               	bra @l
   885                          @m:
   886  411f c92d00             	cmp #'-'
   887  4122 f001               	beq @n
   888  4124 60                 	rts				; to the routine
   889                          @n:
   890  4125 e634d002e636       	+INC32 a5
   891  412b a301               	lda 1,s
   892  412d aa                 	tax
   893  412e e8                 	inx
   894  412f 200841             	jsr xp_sign
   895  4132 68                 	pla
   896                          	; fall into negva
   897                          
   898                          ; VA = -VA
   899                          negva:
   900  4133 a08000b738         	+LDD D_VA
   901  4138 c90100             	cmp #T_INT
   902  413b d032               	bne @f
   903  413d 18a5386980008520...	+LEAD D_VA, a0
   904  414c 209278             	jsr toint
   905  414f 38                 	sec
   906  4150 a90000             	lda #0
   907  4153 e504               	sbc d1
   908  4155 8504               	sta d1
   909  4157 a90000             	lda #0
   910  415a e506               	sbc d1+2
   911  415c 8506               	sta d1+2
   912  415e a90000             	lda #0
   913  4161 e500               	sbc d0
   914  4163 8500               	sta d0
   915  4165 a90000             	lda #0
   916  4168 e502               	sbc d0+2
   917  416a 8502               	sta d0+2
   918  416c 4c5f84             	jmp setint
   919                          @f:
   920  416f c90200             	cmp #T_FLT
   921  4172 d00e               	bne @tm
   922  4174 a08d00             	ldy #D_VA+13			; the sign is the top bit of the last byte
   923  4177 e220               	+A8
   924  4179 b738               	lda [a6],y
   925  417b 4980               	eor #$80
   926  417d 9738               	sta [a6],y
   927  417f c220               	+A16
   928  4181 60                 	rts
   929                          @tm:
   930  4182 a903004c691f       	+ERROR E_TM
   931                          
   932                          primary:
   933  4188 3b                 	tsc
   934  4189 c90020             	cmp #STKLIMIT
   935  418c 9029               	bcc @st
   936  418e 20ed0f             	jsr peek
   937  4191 a500               	lda d0
   938  4193 29ff00             	and #$00ff
   939  4196 207d39             	jsr xp_digit
   940  4199 9028               	bcc @num
   941  419b c92e00             	cmp #'.'
   942  419e f023               	beq @num
   943  41a0 c92600             	cmp #'&'
   944  41a3 f01e               	beq @num
   945  41a5 c92200             	cmp #34
   946  41a8 f031               	beq @str
   947  41aa c92800             	cmp #'('
   948  41ad f067               	beq @par
   949  41af 207039             	jsr xp_alpha
   950  41b2 9073               	bcc @var
   951  41b4 4c5b42             	jmp xp_ptok
   952                          @st:
   953  41b7 a90e004c691f       	+ERROR E_ST
   954                          @sn:
   955  41bd a900004c691f       	+ERROR E_SN
   956                          @num:
   957  41c3 a5348520a5368522   	+MOV32 a5, a0
   958  41cb 20957c             	jsr parsenum
   959  41ce a500               	lda d0
   960  41d0 30eb               	bmi @sn				; D0 = -1: not a number
   961  41d2 a5208534a5228536   	+MOV32 a0, a5
   962  41da 60                 	rts
   963                          @str:
   964  41db e634d002e636       	+INC32 a5
   965  41e1 a5348500a5368502   	+MOV32 a5, d0			; the pointer
   966  41e9 a00000             	ldy #0
   967                          @sl:
   968  41ec b734               	lda [a5],y
   969  41ee 29ff00             	and #$00ff
   970  41f1 f00c               	beq @se
   971  41f3 c8                 	iny
   972  41f4 c92200             	cmp #34
   973  41f7 d0f3               	bne @sl
   974  41f9 88                 	dey				; the closing quote isn't part of it
   975  41fa 8404               	sty d1
   976  41fc c8                 	iny
   977  41fd 8002               	bra @sz
   978                          @se:
   979  41ff 8404               	sty d1
   980                          @sz:
   981  4201 6406               	stz d1+2
   982  4203 98                 	tya
   983  4204 18                 	clc
   984  4205 6534               	adc a5
   985  4207 8534               	sta a5
   986  4209 a536               	lda a5+2
   987  420b 690000             	adc #0
   988  420e 8536               	sta a5+2
   989  4210 a90300             	lda #T_STR
   990  4213 4cdc42             	jmp xp_setv
   991                          @par:
   992  4216 e634d002e636       	+INC32 a5
   993  421c 20713f             	jsr eval
   994  421f a92900             	lda #')'
   995  4222 8500               	sta d0
   996  4224 4cfe0f             	jmp expect
   997                          @var:
   998  4227 20ec38             	jsr getname
   999  422a a734               	lda [a5]
  1000  422c 29ff00             	and #$00ff
  1001  422f c92800             	cmp #'('
  1002  4232 d00a               	bne @scalar
  1003  4234 6414               	stz d5
  1004  4236 6416               	stz d5+2
  1005  4238 20f03c             	jsr arrayref
  1006  423b 4c073f             	jmp loadvar
  1007                          @scalar:
  1008  423e 20c939             	jsr findvar
  1009  4241 f006               	beq @zero
  1010  4243 20773a             	jsr vardata
  1011  4246 4c073f             	jmp loadvar
  1012                          @zero:
  1013  4249 18a53869b0008524...	+LEAD D_VZERO, a1		; a variable that doesn't exist yet reads as 0 or ""
  1014  4258 4c073f             	jmp loadvar
  1015                          
  1016                          ; primary: a token (a function, CALL, LOMEM, HIMEM, FN, a two byte token)
  1017                          xp_ptok:
  1018  425b c9cd00             	cmp #TK_FIRSTFN
  1019  425e 9013               	bcc @kw
  1020  4260 c9f900             	cmp #TK_LASTFN+1
  1021  4263 b03a               	bcs @ext
  1022  4265 e634d002e636       	+INC32 a5
  1023  426b e9cc00             	sbc #TK_FIRSTFN-1		; carry is clear
  1024  426e 0a                 	asl
  1025  426f aa                 	tax
  1026  4270 7c0943             	jmp (fntab,x)
  1027                          @kw:
  1028  4273 e634d002e636       	+INC32 a5
  1029  4279 c9a400             	cmp #TK_CALL
  1030  427c d003               	bne @k1
  1031  427e 4cc28c             	jmp fn_call
  1032                          @k1:
  1033  4281 c9ad00             	cmp #TK_LOMEM
  1034  4284 d003               	bne @k2
  1035  4286 4ca28c             	jmp fn_lomem
  1036                          @k2:
  1037  4289 c9ae00             	cmp #TK_HIMEM
  1038  428c d003               	bne @k3
  1039  428e 4cad8c             	jmp fn_himem
  1040                          @k3:
  1041  4291 c9cc00             	cmp #TK_FN
  1042  4294 d003               	bne @sn
  1043  4296 4c7456             	jmp fn_user
  1044                          @sn:
  1045  4299 a900004c691f       	+ERROR E_SN
  1046                          ; a two byte token in an expression
  1047                          @ext:
  1048  429f c9ff00             	cmp #TK_EXT
  1049  42a2 d0f5               	bne @sn
  1050  42a4 e634d002e636       	+INC32 a5
  1051  42aa a734               	lda [a5]
  1052  42ac 29ff00             	and #$00ff
  1053  42af e634d002e636       	+INC32 a5
  1054  42b5 c91300             	cmp #TX_TEXTWIDTH
  1055  42b8 d003               	bne @x0
  1056  42ba 4c6277             	jmp fn_textwidth
  1057                          @x0:
  1058  42bd c93200             	cmp #TX_SHAPESIZE		; the sprites: b816sx.a
  1059  42c0 9008               	bcc @x1
  1060  42c2 c96200             	cmp #TX_SNDLAST+1
  1061  42c5 b0d2               	bcs @sn
  1062  42c7 4cd9ab             	jmp sx_fn
  1063                          @x1:
  1064  42ca c90200             	cmp #TX_FIRSTFN
  1065  42cd 90ca               	bcc @sn
  1066  42cf c90c00             	cmp #TX_LASTFN+1
  1067  42d2 b0c5               	bcs @sn
  1068  42d4 e90100             	sbc #TX_FIRSTFN-1		; carry is clear
  1069  42d7 0a                 	asl
  1070  42d8 aa                 	tax
  1071  42d9 7cf542             	jmp (fntab2,x)
  1072                          
  1073                          
  1074                          ; VA = type A, data D0:D1 (8 bytes)
  1075                          xp_setv:
  1076  42dc a08000             	ldy #D_VA
  1077  42df 9738               	sta [a6],y
  1078  42e1 a20000             	ldx #0
  1079  42e4 a08400             	ldy #D_VA+4
  1080                          @l:
  1081  42e7 b500               	lda d0,x
  1082  42e9 9738               	sta [a6],y
  1083  42eb c8                 	iny
  1084  42ec c8                 	iny
  1085  42ed e8                 	inx
  1086  42ee e8                 	inx
  1087  42ef e00800             	cpx #8
  1088  42f2 d0f3               	bne @l
  1089  42f4 60                 	rts
  1090                          
  1091                          fntab2:
  1092  42f5 608ad289e089e789...	!word fn_time,fn_tyear,fn_tmonth,fn_tdom,fn_tdow,fn_thour,fn_tminute,fn_tsecond
  1093  4305 d9890a8a           	!word fn_tms,fn_tepoch
  1094                          
  1095                          fntab:
  1096  4309 6f85b48507861186...	!word fn_sgn,fn_int,fn_fix,fn_abs,fn_sqr,fn_rnd,fn_log,fn_log
  1097  4319 54865f8667866f86...	!word fn_log10,fn_exp,fn_sin,fn_cos,fn_tan,fn_atn,fn_asn,fn_acs
  1098  4329 91864d8b308c488c...	!word fn_pi,fn_root,fn_peek,fn_fre,fn_len,fn_asc,fn_val,fn_chr
  1099  4339 ac8d488e578e838e...	!word fn_str,fn_left,fn_right,fn_mid,fn_hex,fn_dec,fn_instr
  1100  4347 7291e291f491f991...	!word fn_string,fn_space,fn_ucase,fn_lcase,fn_inkey,fn_pos,fn_cint,fn_err,fn_erl,fn_rndbyte,fn_irnd
  1101  435d 239bcd9b           	!word fn_eof,fn_lof
  1102                          
  1103                          ; ---------------------------------------------------------------- operators
  1104                          
  1105                          ; VA = VB op VA, D0 = the operator (D7 = it too, as on the 68000). The operator stays on
  1106                          ; the stack (3,s in xp_bop) so no callee has to keep D7
  1107                          binop:
  1108  4361 a500               	lda d0
  1109  4363 851c               	sta d7
  1110  4365 641e               	stz d7+2
  1111  4367 48                 	pha
  1112  4368 206d43             	jsr xp_bop
  1113  436b 68                 	pla
  1114  436c 60                 	rts
  1115                          
  1116                          xp_bop:
  1117  436d a08000b738         	+LDD D_VA
  1118  4372 aa                 	tax
  1119  4373 a09000b738         	+LDD D_VB
  1120  4378 c90300             	cmp #T_STR
  1121  437b d003               	bne @ns
  1122  437d 4cb744             	jmp @str
  1123                          @ns:
  1124  4380 e00300             	cpx #T_STR
  1125  4383 d003               	bne @nt
  1126  4385 4cd744             	jmp @tm
  1127                          @nt:
  1128  4388 8544               	sta t1				; VB's type
  1129  438a 8640               	stx t0				; VA's
  1130  438c a303               	lda 3,s
  1131  438e c91000             	cmp #OP_REL
  1132  4391 b00e               	bcs @mixed
  1133  4393 aa                 	tax
  1134  4394 bdf044             	lda xp_cls-1,x
  1135  4397 29ff00             	and #$00ff
  1136  439a f005               	beq @mixed
  1137  439c 4a                 	lsr
  1138  439d b06d               	bcs @float
  1139  439f 800e               	bra @int
  1140                          @mixed:
  1141  43a1 a540               	lda t0				; + - * and comparisons: integers if both are
  1142  43a3 c90100             	cmp #T_INT
  1143  43a6 d064               	bne @float
  1144  43a8 a544               	lda t1
  1145  43aa c90100             	cmp #T_INT
  1146  43ad d05d               	bne @float
  1147                          @int:
  1148  43af 18a5386990008520...	+LEAD D_VB, a0
  1149  43be 209278             	jsr toint
  1150  43c1 d402d400           	+PUSH32 d0
  1151  43c5 d406d404           	+PUSH32 d1
  1152  43c9 18a5386980008520...	+LEAD D_VA, a0
  1153  43d8 209278             	jsr toint
  1154  43db a5008508a502850a   	+MOV32 d0, d2
  1155  43e3 a504850ca506850e   	+MOV32 d1, d3
  1156  43eb 688504688506       	+POP32 d1
  1157  43f1 688500688502       	+POP32 d0
  1158                          	; D0:D1 = left, D2:D3 = right
  1159  43f7 a303               	lda 3,s
  1160  43f9 c91000             	cmp #OP_REL
  1161  43fc b008               	bcs @icmp
  1162  43fe 0a                 	asl
  1163  43ff aa                 	tax
  1164  4400 fc0045             	jsr (xp_it-2,x)
  1165  4403 4c5f84             	jmp setint
  1166                          @icmp:
  1167  4406 202d79             	jsr cmp64
  1168  4409 829300             	brl @relres
  1169                          @float:
  1170  440c 18a5386990008520...	+LEAD D_VB, a0
  1171  441b 20ea78             	jsr toflt
  1172  441e 18a5386980008520...	+LEAD D_VA, a0
  1173  442d 20ea78             	jsr toflt
  1174  4430 a09400             	ldy #D_VB+4
  1175  4433 a20000             	ldx #0
  1176  4436 20dd44             	jsr xp_tofp
  1177  4439 a08400             	ldy #D_VA+4
  1178  443c a21000             	ldx #FPARG-FPACC
  1179  443f 20dd44             	jsr xp_tofp
  1180  4442 a303               	lda 3,s
  1181  4444 c91000             	cmp #OP_REL
  1182  4447 b043               	bcs @fcmp
  1183  4449 aa                 	tax
  1184  444a bdfa44             	lda xp_ft-1,x
  1185  444d 29ff00             	and #$00ff
  1186  4450 aa                 	tax
  1187  4451 e220               	+A8
  1188  4453 a920               	lda #X
  1189  4455 9f00fc1b           	sta IO,x
  1190  4459 c220               	+A16
  1191  445b a303               	lda 3,s
  1192  445d c90400             	cmp #OP_DIV
  1193  4460 d009               	bne @fk
  1194  4462 afbffc1b           	lda FPCOND
  1195  4466 298000             	and #$0080
  1196  4469 d066               	bne @dz
  1197                          @fk:
  1198  446b 203478             	jsr fcheck
  1199  446e a20000             	ldx #0
  1200  4471 a08400             	ldy #D_VA+4
  1201                          @fc:
  1202  4474 bfe0fc1b           	lda FPACC,x
  1203  4478 9738               	sta [a6],y
  1204  447a c8                 	iny
  1205  447b c8                 	iny
  1206  447c e8                 	inx
  1207  447d e8                 	inx
  1208  447e e00a00             	cpx #10
  1209  4481 d0f1               	bne @fc
  1210  4483 a90200             	lda #T_FLT
  1211  4486 a080009738         	+STD D_VA
  1212  448b 60                 	rts
  1213                          @fcmp:
  1214  448c e220               	+A8
  1215  448e a920               	lda #X
  1216  4490 8f4ffc1b           	sta FP_CMP
  1217  4494 c220               	+A16
  1218  4496 afbffc1b           	lda FPCOND
  1219  449a 29ff00             	and #$00ff
  1220  449d 8510               	sta d4
  1221                          @relres:
  1222                          	; D4 = what was found (1 equal, 2 less, 4 greater); the operator wants op-OP_REL
  1223  449f a303               	lda 3,s
  1224  44a1 38                 	sec
  1225  44a2 e91000             	sbc #OP_REL
  1226  44a5 2510               	and d4
  1227  44a7 f003               	beq @z
  1228  44a9 a9ffff             	lda #$ffff
  1229                          @z:
  1230  44ac 8500               	sta d0
  1231  44ae 8502               	sta d0+2
  1232  44b0 8504               	sta d1
  1233  44b2 8506               	sta d1+2
  1234  44b4 4c5f84             	jmp setint
  1235                          @str:
  1236  44b7 e00300             	cpx #T_STR
  1237  44ba d01b               	bne @tm
  1238  44bc a303               	lda 3,s
  1239  44be c90100             	cmp #OP_ADD
  1240  44c1 d003               	bne @s1
  1241  44c3 4cc77f             	jmp concat
  1242                          @s1:
  1243  44c6 c91000             	cmp #OP_REL
  1244  44c9 900c               	bcc @tm
  1245  44cb 206379             	jsr strcmp
  1246  44ce 82ceff             	brl @relres
  1247                          @dz:
  1248  44d1 a905004c691f       	+ERROR E_DZ
  1249                          @tm:
  1250  44d7 a903004c691f       	+ERROR E_TM
  1251                          
  1252                          ; 10 bytes from D_xx(A6) (Y) to FPACC+X (X = 0 or 16 for FPARG)
  1253                          xp_tofp:
  1254  44dd b738               	lda [a6],y
  1255  44df 9fe0fc1b           	sta FPACC,x
  1256  44e3 c8                 	iny
  1257  44e4 c8                 	iny
  1258  44e5 e8                 	inx
  1259  44e6 e8                 	inx
  1260  44e7 8a                 	txa
  1261  44e8 290f00             	and #$000f
  1262  44eb c90a00             	cmp #10
  1263  44ee d0ed               	bne xp_tofp
  1264  44f0 60                 	rts
  1265                          
  1266                          ; how each operator 1-10 is done: 0 integers if both are, 1 float, 2 integers
  1267                          xp_cls:
  1268  44f1 0000000102020102...	!byte 0,0,0,1,2,2,1,2,2,2
  1269                          
  1270                          ; the FP command for + - * / and ^ (the low byte of its address)
  1271                          xp_ft:
  1272  44fb 4445424300004e     	!byte <FP_ADD,<FP_SUB,<FP_MUL,<FP_DIV,0,0,<FP_POW
  1273                          
  1274                          ; integer operations: D0:D1 = D0:D1 op D2:D3
  1275                          xp_it:
  1276  4502 16453045027a0000...	!word xp_iadd,xp_isub,mul64,0,divs64,xp_imod,0,xp_iand,xp_ior,xp_ixor
  1277                          
  1278                          xp_iadd:
  1279  4516 18                 	clc
  1280  4517 a504               	lda d1
  1281  4519 650c               	adc d3
  1282  451b 8504               	sta d1
  1283  451d a506               	lda d1+2
  1284  451f 650e               	adc d3+2
  1285  4521 8506               	sta d1+2
  1286  4523 a500               	lda d0
  1287  4525 6508               	adc d2
  1288  4527 8500               	sta d0
  1289  4529 a502               	lda d0+2
  1290  452b 650a               	adc d2+2
  1291  452d 8502               	sta d0+2
  1292  452f 60                 	rts
  1293                          xp_isub:
  1294  4530 38                 	sec
  1295  4531 a504               	lda d1
  1296  4533 e50c               	sbc d3
  1297  4535 8504               	sta d1
  1298  4537 a506               	lda d1+2
  1299  4539 e50e               	sbc d3+2
  1300  453b 8506               	sta d1+2
  1301  453d a500               	lda d0
  1302  453f e508               	sbc d2
  1303  4541 8500               	sta d0
  1304  4543 a502               	lda d0+2
  1305  4545 e50a               	sbc d2+2
  1306  4547 8502               	sta d0+2
  1307  4549 60                 	rts
  1308                          xp_imod:
  1309  454a 20867a             	jsr divs64
  1310  454d a5088500a50a8502   	+MOV32 d2, d0
  1311  4555 a50c8504a50e8506   	+MOV32 d3, d1
  1312  455d 60                 	rts
  1313                          xp_iand:
  1314  455e a20600             	ldx #6
  1315                          @l:
  1316  4561 b500               	lda d0,x
  1317  4563 3508               	and d2,x
  1318  4565 9500               	sta d0,x
  1319  4567 ca                 	dex
  1320  4568 ca                 	dex
  1321  4569 10f6               	bpl @l
  1322  456b 60                 	rts
  1323                          xp_ior:
  1324  456c a20600             	ldx #6
  1325                          @l:
  1326  456f b500               	lda d0,x
  1327  4571 1508               	ora d2,x
  1328  4573 9500               	sta d0,x
  1329  4575 ca                 	dex
  1330  4576 ca                 	dex
  1331  4577 10f6               	bpl @l
  1332  4579 60                 	rts
  1333                          xp_ixor:
  1334  457a a20600             	ldx #6
  1335                          @l:
  1336  457d b500               	lda d0,x
  1337  457f 5508               	eor d2,x
  1338  4581 9500               	sta d0,x
  1339  4583 ca                 	dex
  1340  4584 ca                 	dex
  1341  4585 10f6               	bpl @l
  1342  4587 60                 	rts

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
    65  4588 a504               	lda d1
    66  458a 48                 	pha
    67  458b a500               	lda d0
    68  458d 48                 	pha
    69  458e a90000             	lda #0
    70  4591 a0e001             	ldy #D_GCNT
    71  4594 9738               	sta [a6],y
    72  4596 a92800             	lda #'('
    73  4599 20db45             	jsr gf_skip
    74  459c 48                 	pha				; S+1 parentheses?, S+3 fewest, S+5 most
    75                          @l:
    76  459d 20f545             	jsr gf_int32
    77  45a0 a0e001             	ldy #D_GCNT
    78  45a3 b738               	lda [a6],y
    79  45a5 c305               	cmp 5,s
    80  45a7 b02c               	bcs @sn				; too many
    81  45a9 1a                 	inc
    82  45aa 9738               	sta [a6],y
    83  45ac 3a                 	dec
    84  45ad 0a                 	asl
    85  45ae 0a                 	asl
    86  45af 69c001             	adc #D_GARG
    87  45b2 a8                 	tay
    88  45b3 200d46             	jsr gf_std1
    89  45b6 a92c00             	lda #','
    90  45b9 20db45             	jsr gf_skip
    91  45bc d0df               	bne @l
    92  45be 68                 	pla
    93  45bf f008               	beq @c
    94  45c1 a92900850020fe0f   	+EXPECT ')'
    95                          @c:
    96  45c9 a0e001             	ldy #D_GCNT
    97  45cc b738               	lda [a6],y
    98  45ce c301               	cmp 1,s
    99  45d0 fa                 	plx
   100  45d1 fa                 	plx
   101  45d2 9001               	bcc @sn
   102  45d4 60                 	rts
   103                          @sn:
   104  45d5 a900004c691f       	+ERROR E_SN
   105                          
   106                          ; A = a character: if it's next (after spaces), take it and return A = 1 (Z clear),
   107                          ; otherwise A = 0 (Z set)
   108                          gf_skip:
   109  45db 48                 	pha
   110  45dc 20ed0f             	jsr peek
   111  45df 68                 	pla
   112  45e0 4500               	eor d0
   113  45e2 29ff00             	and #$00ff
   114  45e5 d00a               	bne @n
   115  45e7 e634d002e636       	+INC32 a5
   116  45ed a90100             	lda #1
   117  45f0 60                 	rts
   118                          @n:
   119  45f1 a90000             	lda #0
   120  45f4 60                 	rts
   121                          
   122                          ; a whole number that fits in 32 bits (signed) -> D1
   123                          gf_int32:
   124  45f5 20c883             	jsr evalint
   125  45f8 a506               	lda d1+2
   126  45fa 0a                 	asl
   127  45fb a90000             	lda #0
   128  45fe 9001               	bcc @p
   129  4600 3a                 	dec
   130                          @p:
   131  4601 c500               	cmp d0
   132  4603 d005               	bne @fc
   133  4605 c502               	cmp d0+2
   134  4607 d001               	bne @fc
   135  4609 60                 	rts
   136                          @fc:
   137  460a 4ce284             	jmp fcerr
   138                          
   139                          ; the long at D_xx(A6) (Y = xx) = D1
   140                          gf_std1:
   141  460d a504               	lda d1
   142  460f 9738               	sta [a6],y
   143  4611 c8                 	iny
   144  4612 c8                 	iny
   145  4613 a506               	lda d1+2
   146  4615 9738               	sta [a6],y
   147  4617 60                 	rts
   148                          
   149                          ; gargs with D0 = A, D1 = X
   150                          gf_ga:
   151  4618 8500               	sta d0
   152  461a 8604               	stx d1
   153  461c 4c8845             	jmp gargs
   154                          
   155                          ; one argument -> D0
   156                          gf_arg1:
   157  461f a90100             	lda #1
   158  4622 aa                 	tax
   159  4623 201846             	jsr gf_ga
   160  4626 a0c001b7388500c8...	+LDD32 D_GARG,d0
   161  4633 60                 	rts
   162                          
   163                          ; the video mode = A
   164                          gf_setmode:
   165  4634 e220               	+A8
   166  4636 8f20fc1b           	sta IO_VIDMODE
   167  463a c220               	+A16
   168  463c 60                 	rts
   169                          
   170                          ; after an error or Ctrl-Z in a graphics mode, go back to text so the message shows
   171                          textback:
   172  463d af20fc1b           	lda IO_VIDMODE
   173  4641 29ff00             	and #$00ff
   174  4644 c90800             	cmp #8
   175  4647 b009               	bcs @r
   176  4649 a90900             	lda #9
   177  464c 203446             	jsr gf_setmode
   178  464f 4ca327             	jmp st_cls
   179                          @r:
   180  4652 60                 	rts
   181                          
   182                          ; GR(mode): 0, 1, 2 (16 colors) or 4, 5, 6 (4096 colors). Clears the screen
   183                          st_gr:
   184  4653 201f46             	jsr gf_arg1
   185  4656 a502               	lda d0+2
   186  4658 d012               	bne @fc
   187  465a a500               	lda d0
   188  465c c90700             	cmp #7
   189  465f b00b               	bcs @fc
   190  4661 c90300             	cmp #3
   191  4664 f006               	beq @fc
   192  4666 203446             	jsr gf_setmode
   193  4669 4cf546             	jmp st_grcls
   194                          @fc:
   195  466c 4ce284             	jmp fcerr
   196                          
   197                          ; TEXT(mode): 8 (40 columns) or 9 (80 columns). Clears the screen
   198                          st_text:
   199  466f 201f46             	jsr gf_arg1
   200  4672 a502               	lda d0+2
   201  4674 d012               	bne @fc
   202  4676 a500               	lda d0
   203  4678 c90800             	cmp #8
   204  467b f005               	beq @ok
   205  467d c90900             	cmp #9
   206  4680 d006               	bne @fc
   207                          @ok:
   208  4682 203446             	jsr gf_setmode
   209  4685 4ca327             	jmp st_cls
   210                          @fc:
   211  4688 4ce284             	jmp fcerr
   212                          
   213                          ; the size of the graphics mode now in use -> D_GW, D_GH, D_GROW, D_GDEEP. Not a
   214                          ; graphics mode: Illegal function call
   215                          gsetup:
   216  468b af20fc1b           	lda IO_VIDMODE
   217  468f 29ff00             	and #$00ff
   218  4692 c90700             	cmp #7
   219  4695 b023               	bcs @fc
   220  4697 c90300             	cmp #3
   221  469a f01e               	beq @fc
   222  469c 0a                 	asl
   223  469d 0a                 	asl
   224  469e 0a                 	asl
   225  469f aa                 	tax
   226  46a0 a0e401             	ldy #D_GW
   227                          @l:
   228  46a3 bdbd46             	lda gf_modes,x
   229  46a6 c0ea01             	cpy #D_GDEEP
   230  46a9 f008               	beq @b
   231  46ab 9738               	sta [a6],y
   232  46ad e8                 	inx
   233  46ae e8                 	inx
   234  46af c8                 	iny
   235  46b0 c8                 	iny
   236  46b1 80f0               	bra @l
   237                          @b:
   238  46b3 e220               	+A8
   239  46b5 9738               	sta [a6],y
   240  46b7 c220               	+A16
   241  46b9 60                 	rts
   242                          @fc:
   243  46ba 4ce284             	jmp fcerr
   244                          gf_modes:
   245  46bd 780044003c000000...	!word 120,68,60,0, 240,136,120,0, 480,272,240,0, 0,0,0,0
   246  46dd 78004400f0000100...	!word 120,68,240,1, 240,136,480,1, 480,272,960,1
   247                          
   248                          ; GRCLS: clear the graphics screen to black
   249                          st_grcls:
   250  46f5 208b46             	jsr gsetup
   251  46f8 a0e601             	ldy #D_GH
   252  46fb b738               	lda [a6],y
   253  46fd 8560               	sta rt_x
   254  46ff a0e801             	ldy #D_GROW
   255  4702 b738               	lda [a6],y
   256  4704 8564               	sta rt_y
   257  4706 200800             	jsr rt_mulu16
   258  4709 a5688540a56a8542   	+MOV32 rt_r,t0
   259  4711 46426640           	+LSR32 t0			; words
   260  4715 a900008520a91800...	+LDI32 VIDSTART,a0
   261  471f a00000             	ldy #0
   262                          @c:
   263  4722 a90000             	lda #0
   264  4725 9720               	sta [a0],y
   265  4727 c8                 	iny
   266  4728 c8                 	iny
   267  4729 d002               	bne @n
   268  472b e622               	inc a0+2
   269                          @n:
   270  472d a540d002c642c640   	+DEC32 t0
   271  4735 a5400542           	+TST32 t0
   272  4739 d0e7               	bne @c
   273  473b 60                 	rts
   274                          
   275                          ; GRCOLOR(color): the color for drawing when none is given
   276                          st_grcolor:
   277  473c 201f46             	jsr gf_arg1
   278  473f a502               	lda d0+2
   279  4741 d008               	bne @fc
   280  4743 a500               	lda d0
   281  4745 a0e201             	ldy #D_GRCOLOR
   282  4748 9738               	sta [a6],y
   283  474a 60                 	rts
   284                          @fc:
   285  474b 4ce284             	jmp fcerr
   286                          
   287                          ; D7 = the color to draw with: argument D0 if there are more than D0 arguments, otherwise
   288                          ; GRCOLOR. 16 color modes: 0-15 (GRCOLOR uses its low 4 bits), put in both nibbles.
   289                          ; 4096 color modes: 16 bits (not swapped here: see the top)
   290                          gcolor:
   291  474e a500               	lda d0
   292  4750 a0e001             	ldy #D_GCNT
   293  4753 d738               	cmp [a6],y
   294  4755 b025               	bcs @def
   295  4757 0a                 	asl
   296  4758 0a                 	asl
   297  4759 69c001             	adc #D_GARG
   298  475c a8                 	tay
   299  475d b738               	lda [a6],y
   300  475f 851c               	sta d7
   301  4761 c8                 	iny
   302  4762 c8                 	iny
   303  4763 b738               	lda [a6],y
   304  4765 851e               	sta d7+2
   305  4767 d036               	bne @fc
   306  4769 a0ea01b73829ff00   	+LDDB D_GDEEP
   307  4771 d02b               	bne @r
   308  4773 a51c               	lda d7
   309  4775 c91000             	cmp #16
   310  4778 b025               	bcs @fc
   311  477a 801a               	bra @nib
   312                          @def:
   313  477c 641e               	stz d7+2
   314  477e a0e201             	ldy #D_GRCOLOR
   315  4781 b738               	lda [a6],y
   316  4783 851c               	sta d7
   317  4785 a0ea01b73829ff00   	+LDDB D_GDEEP
   318  478d d00f               	bne @r
   319  478f a51c               	lda d7
   320  4791 290f00             	and #15
   321  4794 851c               	sta d7
   322                          @nib:
   323  4796 0a                 	asl
   324  4797 0a                 	asl
   325  4798 0a                 	asl
   326  4799 0a                 	asl
   327  479a 051c               	ora d7
   328  479c 851c               	sta d7
   329                          @r:
   330  479e 60                 	rts
   331                          @fc:
   332  479f 4ce284             	jmp fcerr
   333                          
   334                          ; coordinates in D_GARG must be within -32768..32767
   335                          gcoords:
   336  47a2 a0e001             	ldy #D_GCNT
   337  47a5 b738               	lda [a6],y
   338  47a7 aa                 	tax
   339  47a8 a0c001             	ldy #D_GARG
   340                          @l:
   341  47ab b738               	lda [a6],y
   342  47ad 0a                 	asl
   343  47ae a90000             	lda #0
   344  47b1 9001               	bcc @p
   345  47b3 3a                 	dec
   346                          @p:
   347  47b4 c8                 	iny
   348  47b5 c8                 	iny
   349  47b6 d738               	cmp [a6],y
   350  47b8 d006               	bne @fc
   351  47ba c8                 	iny
   352  47bb c8                 	iny
   353  47bc ca                 	dex
   354  47bd d0ec               	bne @l
   355  47bf 60                 	rts
   356                          @fc:
   357  47c0 4ce284             	jmp fcerr
   358                          
   359                          ; plot (D2, D3) in color D7 (off the screen: nothing). keeps everything but D0/D1/A0
   360                          pset:
   361  47c3 a50a               	lda d2+2			; whole coordinates: anything off the screen (however
   362  47c5 d053               	bne @r				; far) is left out, never wrapped around onto it
   363  47c7 a50e               	lda d3+2
   364  47c9 d04f               	bne @r
   365  47cb a0e401             	ldy #D_GW
   366  47ce a508               	lda d2
   367  47d0 d738               	cmp [a6],y
   368  47d2 b046               	bcs @r
   369  47d4 a0e601             	ldy #D_GH
   370  47d7 a50c               	lda d3
   371  47d9 d738               	cmp [a6],y
   372  47db b03d               	bcs @r
   373  47dd 8560               	sta rt_x
   374  47df a0e801             	ldy #D_GROW
   375  47e2 b738               	lda [a6],y
   376  47e4 8564               	sta rt_y
   377  47e6 200800             	jsr rt_mulu16
   378  47e9 a568               	lda rt_r
   379  47eb 8520               	sta a0
   380  47ed a56a               	lda rt_r+2
   381  47ef 18                 	clc
   382  47f0 691800             	adc #VIDSTART >> 16
   383  47f3 8522               	sta a0+2
   384  47f5 a0ea01b73829ff00   	+LDDB D_GDEEP
   385  47fd f01c               	beq @n
   386  47ff a06607b73829ff00   	+LDDB D_GRAD
   387  4807 f007               	beq @p
   388  4809 204b52             	jsr gradpix			; -> D0, the pixel
   389  480c a500               	lda d0
   390  480e 8002               	bra @s
   391                          @p:
   392  4810 a51c               	lda d7
   393                          @s:
   394  4812 48                 	pha
   395  4813 a508               	lda d2
   396  4815 0a                 	asl
   397  4816 a8                 	tay
   398  4817 68                 	pla
   399  4818 9720               	sta [a0],y
   400                          @r:
   401  481a 60                 	rts
   402                          @n:
   403  481b a508               	lda d2
   404  481d 4a                 	lsr
   405  481e a8                 	tay				; carry: the odd pixel
   406  481f e220               	+A8
   407  4821 a9f0               	lda #$f0			; the even pixel is the high nibble
   408  4823 9002               	bcc @e
   409  4825 a90f               	lda #$0f
   410                          @e:
   411  4827 8582               	sta gf_m
   412  4829 b720               	lda [a0],y
   413  482b 451c               	eor d7
   414  482d 2582               	and gf_m
   415  482f 5720               	eor [a0],y
   416  4831 9720               	sta [a0],y
   417  4833 c220               	+A16
   418  4835 60                 	rts
   419                          
   420                          ; the long at X (d2 or d3) at least 0 and the one at X+8 (d4 or d5) at most the word at
   421                          ; D_xx(A6) - 1 (Y = xx: D_GW or D_GH)
   422                          gf_clip:
   423  4836 b502               	lda 2,x
   424  4838 1004               	bpl @a
   425  483a 7400               	stz 0,x
   426  483c 7402               	stz 2,x
   427                          @a:
   428  483e b738               	lda [a6],y
   429  4840 3a                 	dec
   430  4841 8540               	sta t0
   431  4843 d508               	cmp 8,x
   432  4845 a90000             	lda #0
   433  4848 f50a               	sbc 10,x
   434  484a 5003               	bvc @v
   435  484c 490080             	eor #$8000
   436                          @v:
   437  484f 1006               	bpl @r
   438  4851 a540               	lda t0
   439  4853 9508               	sta 8,x
   440  4855 740a               	stz 10,x
   441                          @r:
   442  4857 60                 	rts
   443                          
   444                          ; a horizontal line from D2 to D4 on row D3 (D2 <= D4). keeps D2-D7
   445                          hline:
   446  4858 a50e               	lda d3+2			; (unsigned: a row above the screen is huge)
   447  485a d040               	bne @r
   448  485c a0e601             	ldy #D_GH
   449  485f a50c               	lda d3
   450  4861 d738               	cmp [a6],y
   451  4863 b037               	bcs @r
   452  4865 d40ad408           	+PUSH32 d2
   453  4869 d412d410           	+PUSH32 d4
   454  486d a20800             	ldx #d2
   455  4870 a0e401             	ldy #D_GW
   456  4873 203648             	jsr gf_clip
   457                          @b:
   458  4876 a510c508a512e50a...	+gf_slt d4,d2
   459  4883 300b               	bmi @e
   460  4885 20c347             	jsr pset
   461  4888 e608d002e60a       	+INC32 d2
   462  488e 80e6               	bra @b
   463                          @e:
   464  4890 688510688512       	+POP32 d4
   465  4896 68850868850a       	+POP32 d2
   466                          @r:
   467  489c 60                 	rts
   468                          
   469                          ; carry set if the longs at X and X+8 are both negative, or both at least the word at
   470                          ; D_xx(A6) (Y = xx)
   471                          gf_off:
   472  489d b738               	lda [a6],y
   473  489f 8580               	sta gf_k
   474  48a1 b502               	lda 2,x
   475  48a3 350a               	and 10,x
   476  48a5 3016               	bmi @y
   477  48a7 20b248             	jsr @ge
   478  48aa 9014               	bcc @r
   479  48ac 8a                 	txa
   480  48ad 18                 	clc
   481  48ae 690800             	adc #8
   482  48b1 aa                 	tax
   483                          @ge:
   484  48b2 b502               	lda 2,x
   485  48b4 3009               	bmi @n
   486  48b6 d005               	bne @y
   487  48b8 b500               	lda 0,x
   488  48ba c580               	cmp gf_k
   489  48bc 60                 	rts
   490                          @y:
   491  48bd 38                 	sec
   492  48be 60                 	rts
   493                          @n:
   494  48bf 18                 	clc
   495                          @r:
   496  48c0 60                 	rts
   497                          
   498                          ; D0 = the middle of the longs at X and X+8, worked out without overflowing
   499                          gf_mid:
   500  48c1 b502               	lda 2,x
   501  48c3 c90080             	cmp #$8000
   502  48c6 6a                 	ror
   503  48c7 8502               	sta d0+2
   504  48c9 b500               	lda 0,x
   505  48cb 6a                 	ror
   506  48cc 8500               	sta d0
   507  48ce b50a               	lda 10,x
   508  48d0 c90080             	cmp #$8000
   509  48d3 6a                 	ror
   510  48d4 8542               	sta t0+2
   511  48d6 b508               	lda 8,x
   512  48d8 6a                 	ror
   513  48d9 8540               	sta t0
   514  48db b500               	lda 0,x
   515  48dd 3508               	and 8,x
   516  48df 290100             	and #1
   517  48e2 18                 	clc
   518  48e3 6540               	adc t0
   519  48e5 8540               	sta t0
   520  48e7 9002               	bcc @n
   521  48e9 e642               	inc t0+2
   522                          @n:
   523  48eb 18a50065408500a5...	+ADD32 t0,d0
   524  48f8 60                 	rts
   525                          
   526                          ; Z set if the longs at X and X+8 are equal
   527                          gf_eq:
   528  48f9 b500               	lda 0,x
   529  48fb d508               	cmp 8,x
   530  48fd d004               	bne @r
   531  48ff b502               	lda 2,x
   532  4901 d50a               	cmp 10,x
   533                          @r:
   534  4903 60                 	rts
   535                          
   536                          ; a line from (D2, D3) to (D4, D5) in color D7 (Bresenham)
   537                          dline:
   538                          	; wholly to one side of the screen: nothing to draw
   539  4904 a20800             	ldx #d2
   540  4907 a0e401             	ldy #D_GW
   541  490a 209d48             	jsr gf_off
   542  490d b075               	bcs @r
   543  490f a20c00             	ldx #d3
   544  4912 a0e601             	ldy #D_GH
   545  4915 209d48             	jsr gf_off
   546  4918 b06a               	bcs @r
   547                          	; short enough to step along (every end within +-16384)?
   548  491a a20800             	ldx #d2
   549                          @k:
   550  491d b500               	lda 0,x
   551  491f 18                 	clc
   552  4920 690040             	adc #16384
   553  4923 a8                 	tay
   554  4924 b502               	lda 2,x
   555  4926 690000             	adc #0
   556  4929 d00f               	bne @split
   557  492b 98                 	tya
   558  492c 300c               	bmi @split
   559  492e e8                 	inx
   560  492f e8                 	inx
   561  4930 e8                 	inx
   562  4931 e8                 	inx
   563  4932 e01800             	cpx #d5+4
   564  4935 d0e6               	bne @k
   565  4937 4ca749             	jmp dline_raw
   566                          @split:
   567                          	; in two at the middle (worked out without overflowing)
   568  493a d416d414           	+PUSH32 d5
   569  493e d412d410           	+PUSH32 d4
   570  4942 a20c00             	ldx #d3
   571  4945 20c148             	jsr gf_mid
   572  4948 a5008514a5028516   	+MOV32 d0,d5			; the middle y
   573  4950 d402d400           	+PUSH32 d0
   574  4954 a20800             	ldx #d2
   575  4957 20c148             	jsr gf_mid
   576  495a a5008510a5028512   	+MOV32 d0,d4			; the middle x
   577  4962 d402d400           	+PUSH32 d0
   578  4966 200449             	jsr dline			; (x0, y0) to the middle
   579  4969 68850868850a       	+POP32 d2
   580  496f 68850c68850e       	+POP32 d3
   581  4975 688510688512       	+POP32 d4
   582  497b 688514688516       	+POP32 d5
   583  4981 4c0449             	jmp dline			; the middle to (x1, y1)
   584                          @r:
   585  4984 60                 	rts
   586                          
   587                          ; the long at X = its absolute value, the long at X+8 = 1 or -1 (its sign)
   588                          gf_abss:
   589  4985 a90100             	lda #1
   590  4988 9508               	sta 8,x
   591  498a 740a               	stz 10,x
   592  498c b502               	lda 2,x
   593  498e 1016               	bpl @r
   594  4990 a9ffff             	lda #$ffff
   595  4993 9508               	sta 8,x
   596  4995 950a               	sta 10,x
   597  4997 38                 	sec
   598  4998 a90000             	lda #0
   599  499b f500               	sbc 0,x
   600  499d 9500               	sta 0,x
   601  499f a90000             	lda #0
   602  49a2 f502               	sbc 2,x
   603  49a4 9502               	sta 2,x
   604                          @r:
   605  49a6 60                 	rts
   606                          
   607                          ; a line from (D2, D3) to (D4, D5), every end within +-16384 (Bresenham)
   608                          dline_raw:
   609  49a7 38                 	sec
   610  49a8 a510               	lda d4
   611  49aa e508               	sbc d2
   612  49ac 8524               	sta a1
   613  49ae a512               	lda d4+2
   614  49b0 e50a               	sbc d2+2
   615  49b2 8526               	sta a1+2
   616  49b4 a22400             	ldx #a1
   617  49b7 208549             	jsr gf_abss			; a1 = dx, a3 = sx
   618  49ba 38                 	sec
   619  49bb a514               	lda d5
   620  49bd e50c               	sbc d3
   621  49bf 8528               	sta a2
   622  49c1 a516               	lda d5+2
   623  49c3 e50e               	sbc d3+2
   624  49c5 852a               	sta a2+2
   625  49c7 a22800             	ldx #a2
   626  49ca 208549             	jsr gf_abss			; a4 = sy
   627  49cd 38a90000e5288528...	+NEG32 a2			; -dy
   628  49dc a5248518a526851a   	+MOV32 a1,d6
   629  49e4 18a51865288518a5...	+ADD32 a2,d6			; err
   630                          @l:
   631  49f1 20c347             	jsr pset
   632  49f4 a20800             	ldx #d2
   633  49f7 20f948             	jsr gf_eq
   634  49fa d008               	bne @s
   635  49fc a20c00             	ldx #d3
   636  49ff 20f948             	jsr gf_eq
   637  4a02 f05e               	beq @r
   638                          @s:
   639  4a04 a518               	lda d6
   640  4a06 0a                 	asl
   641  4a07 8500               	sta d0
   642  4a09 a51a               	lda d6+2
   643  4a0b 2a                 	rol
   644  4a0c 8502               	sta d0+2			; e2
   645  4a0e a500c528a502e52a...	+gf_slt d0,a2
   646  4a1b 301a               	bmi @n1
   647  4a1d 18a51865288518a5...	+ADD32 a2,d6
   648  4a2a 18a508652c8508a5...	+ADD32 a3,d2
   649                          @n1:
   650  4a37 a524c500a526e502...	+gf_slt a1,d0
   651  4a44 30ab               	bmi @l
   652  4a46 18a51865248518a5...	+ADD32 a1,d6
   653  4a53 18a50c6530850ca5...	+ADD32 a4,d3
   654  4a60 808f               	bra @l
   655                          @r:
   656  4a62 60                 	rts
   657                          
   658                          ; d2-d5 = the first four arguments
   659                          gf_ldargs:
   660  4a63 a20000             	ldx #0
   661  4a66 a0c001             	ldy #D_GARG
   662                          @l:
   663  4a69 b738               	lda [a6],y
   664  4a6b 9508               	sta d2,x
   665  4a6d c8                 	iny
   666  4a6e c8                 	iny
   667  4a6f e8                 	inx
   668  4a70 e8                 	inx
   669  4a71 e01000             	cpx #16
   670  4a74 d0f3               	bne @l
   671  4a76 60                 	rts
   672                          
   673                          ; PLOT(x, y [, color])
   674                          st_plot:
   675  4a77 a90200             	lda #2
   676  4a7a a20300             	ldx #3
   677  4a7d 208f4a             	jsr gf_gac
   678  4a80 4cc347             	jmp pset
   679                          
   680                          ; LINE(x1, y1, x2, y2 [, color])
   681                          st_gline:
   682  4a83 20894a             	jsr gfour
   683  4a86 4c0449             	jmp dline
   684                          
   685                          ; the four corners and the color of LINE, RECTANGLE and CIRCLE -> D2-D5, D7
   686                          gfour:
   687  4a89 a90400             	lda #4
   688  4a8c a20500             	ldx #5
   689                          ; A to X arguments, the last one the color: gsetup, D7 = the color, D2-D5 = the arguments
   690                          gf_gac:
   691  4a8f 48                 	pha
   692  4a90 201846             	jsr gf_ga
   693  4a93 208b46             	jsr gsetup
   694  4a96 68                 	pla
   695  4a97 8500               	sta d0
   696  4a99 204e47             	jsr gcolor
   697  4a9c 4c634a             	jmp gf_ldargs
   698                          
   699                          ; put the corners in order: D2 <= D4, D3 <= D5
   700                          gorder:
   701  4a9f a20800             	ldx #d2
   702  4aa2 20a84a             	jsr gf_ord
   703  4aa5 a20c00             	ldx #d3
   704                          ; swap the longs at X and X+8 if the one at X+8 is less (signed)
   705                          gf_ord:
   706  4aa8 b508               	lda 8,x
   707  4aaa d500               	cmp 0,x
   708  4aac b50a               	lda 10,x
   709  4aae f502               	sbc 2,x
   710  4ab0 5003               	bvc @v
   711  4ab2 490080             	eor #$8000
   712                          @v:
   713  4ab5 3001               	bmi gf_swap
   714  4ab7 60                 	rts
   715                          ; swap the longs at X and X+8
   716                          gf_swap:
   717  4ab8 b500               	lda 0,x
   718  4aba b408               	ldy 8,x
   719  4abc 9508               	sta 8,x
   720  4abe 9400               	sty 0,x
   721  4ac0 b502               	lda 2,x
   722  4ac2 b40a               	ldy 10,x
   723  4ac4 950a               	sta 10,x
   724  4ac6 9402               	sty 2,x
   725  4ac8 60                 	rts
   726                          
   727                          ; RECTANGLE(x1, y1, x2, y2 [, color])
   728                          st_rect:
   729  4ac9 20894a             	jsr gfour
   730  4acc 209f4a             	jsr gorder
   731  4acf 205848             	jsr hline			; top
   732  4ad2 a20c00             	ldx #d3
   733  4ad5 20b84a             	jsr gf_swap
   734  4ad8 205848             	jsr hline			; bottom
   735  4adb a20c00             	ldx #d3
   736  4ade 20b84a             	jsr gf_swap
   737  4ae1 d416d414           	+PUSH32 d5
   738  4ae5 d412d410           	+PUSH32 d4
   739  4ae9 d40ed40c           	+PUSH32 d3
   740  4aed d40ad408           	+PUSH32 d2
   741  4af1 a5088510a50a8512   	+MOV32 d2,d4
   742  4af9 200449             	jsr dline			; left
   743  4afc 68850868850a       	+POP32 d2
   744  4b02 68850c68850e       	+POP32 d3
   745  4b08 688510688512       	+POP32 d4
   746  4b0e 688514688516       	+POP32 d5
   747  4b14 a5108508a512850a   	+MOV32 d4,d2
   748  4b1c 4c0449             	jmp dline			; right
   749                          
   750                          ; FILLRECTANGLE(x1, y1, x2, y2 [, color])
   751                          st_fillrect:
   752  4b1f 20894a             	jsr gfour
   753                          fillrect_core:
   754  4b22 209f4a             	jsr gorder
   755  4b25 a20c00             	ldx #d3				; only the rows on the screen
   756  4b28 a0e601             	ldy #D_GH
   757  4b2b 203648             	jsr gf_clip
   758                          @l:
   759  4b2e a514c50ca516e50e...	+gf_slt d5,d3
   760  4b3b 300b               	bmi @r
   761  4b3d 205848             	jsr hline
   762  4b40 e60cd002e60e       	+INC32 d3
   763  4b46 80e6               	bra @l
   764                          @r:
   765  4b48 60                 	rts
   766                          
   767                          ; CIRCLE(x1, y1, x2, y2 [, color]): the circle (or ellipse) that fits in the rectangle
   768                          st_circle:
   769  4b49 6418               	stz d6
   770  4b4b 641a               	stz d6+2
   771  4b4d 8007               	bra ellipse
   772                          ; FILLCIRCLE(x1, y1, x2, y2 [, color])
   773                          st_fillcircle:
   774  4b4f a90100             	lda #1
   775  4b52 8518               	sta d6
   776  4b54 641a               	stz d6+2
   777                          
   778                          ; Alois Zingl's ellipse in a rectangle. D6 = 1 to fill. The rectangle can be at most 512
   779                          ; pixels wide and high (to keep the arithmetic in 32 bits)
   780                          ellipse:
   781  4b56 d41ad418           	+PUSH32 d6
   782  4b5a 20894a             	jsr gfour
   783  4b5d 68851868851a       	+POP32 d6
   784                          ellipse_core:
   785  4b63 209f4a             	jsr gorder
   786  4b66 a518               	lda d6
   787  4b68 85d8               	sta gf_efill
   788  4b6a 38                 	sec
   789  4b6b a510               	lda d4
   790  4b6d e508               	sbc d2
   791  4b6f 85c0               	sta gf_ea			; a
   792  4b71 a512               	lda d4+2
   793  4b73 e50a               	sbc d2+2
   794  4b75 d01f               	bne @big
   795  4b77 a5c0               	lda gf_ea
   796  4b79 c90102             	cmp #513
   797  4b7c b018               	bcs @big
   798  4b7e 38                 	sec
   799  4b7f a514               	lda d5
   800  4b81 e50c               	sbc d3
   801  4b83 85c4               	sta gf_eb			; b
   802  4b85 a516               	lda d5+2
   803  4b87 e50e               	sbc d3+2
   804  4b89 d00b               	bne @big
   805  4b8b 64c2               	stz gf_ea+2
   806  4b8d 64c6               	stz gf_eb+2
   807  4b8f a5c4               	lda gf_eb
   808  4b91 c90102             	cmp #513
   809  4b94 9003               	bcc @ok
   810                          @big:
   811  4b96 4ce072             	jmp bigellipse			; more than 512 across: row by row instead
   812                          @ok:
   813  4b99 290100             	and #1
   814  4b9c 8518               	sta d6				; b1 = b & 1
   815  4b9e 641a               	stz d6+2
   816                          	; dx = 4*(1-a)*b*b
   817  4ba0 a5c4               	lda gf_eb
   818  4ba2 8560               	sta rt_x
   819  4ba4 8564               	sta rt_y
   820  4ba6 200800             	jsr rt_mulu16			; b*b
   821  4ba9 a56885c8a56a85ca   	+MOV32 rt_r,gf_eb1
   822  4bb1 a5688560a56a8562   	+MOV32 rt_r,rt_x
   823  4bb9 a5c0               	lda gf_ea
   824  4bbb 38                 	sec
   825  4bbc e90100             	sbc #1
   826  4bbf 8564               	sta rt_y
   827  4bc1 a90000             	lda #0
   828  4bc4 e90000             	sbc #0
   829  4bc7 8566               	sta rt_y+2			; a-1
   830  4bc9 20f600             	jsr rt_mulu32			; (the low 32 bits)
   831  4bcc a56885cca56a85ce   	+MOV32 rt_r,gf_edx
   832  4bd4 06cc26ce           	+LSL32 gf_edx
   833  4bd8 06cc26ce           	+LSL32 gf_edx
   834  4bdc 38a90000e5cc85cc...	+NEG32 gf_edx
   835                          	; dy = 4*(b1+1)*a*a
   836  4beb a5c0               	lda gf_ea
   837  4bed 8560               	sta rt_x
   838  4bef 8564               	sta rt_y
   839  4bf1 200800             	jsr rt_mulu16			; a*a
   840  4bf4 a56885dca56a85de   	+MOV32 rt_r,gf_eaa
   841  4bfc a56885d0a56a85d2   	+MOV32 rt_r,gf_edy
   842  4c04 06d026d2           	+LSL32 gf_edy
   843  4c08 06d026d2           	+LSL32 gf_edy
   844  4c0c a518               	lda d6
   845  4c0e f004               	beq @d1
   846  4c10 06d026d2           	+LSL32 gf_edy
   847                          @d1:
   848                          	; err = dx + dy + b1*a*a
   849  4c14 a5cc85d4a5ce85d6   	+MOV32 gf_edx,gf_eerr
   850  4c1c 18a5d465d085d4a5...	+ADD32 gf_edy,gf_eerr
   851  4c29 a518               	lda d6
   852  4c2b f00d               	beq @e1
   853  4c2d 18a5d465dc85d4a5...	+ADD32 gf_eaa,gf_eerr
   854                          @e1:
   855                          	; y0 += (b+1)/2, y1 = y0 - b1
   856  4c3a a5c4               	lda gf_eb
   857  4c3c 1a                 	inc
   858  4c3d 4a                 	lsr
   859  4c3e 18                 	clc
   860  4c3f 650c               	adc d3
   861  4c41 850c               	sta d3
   862  4c43 a50e               	lda d3+2
   863  4c45 690000             	adc #0
   864  4c48 850e               	sta d3+2
   865  4c4a 38                 	sec
   866  4c4b a50c               	lda d3
   867  4c4d e518               	sbc d6
   868  4c4f 8514               	sta d5
   869  4c51 a50e               	lda d3+2
   870  4c53 e90000             	sbc #0
   871  4c56 8516               	sta d5+2
   872                          	; a = 8*a*a, b1 = 8*b*b
   873  4c58 a5dc85c0a5de85c2   	+MOV32 gf_eaa,gf_ea
   874  4c60 a20300             	ldx #3
   875                          @sh:
   876  4c63 06c026c2           	+LSL32 gf_ea
   877  4c67 06c826ca           	+LSL32 gf_eb1
   878  4c6b ca                 	dex
   879  4c6c d0f5               	bne @sh
   880  4c6e a20e00             	ldx #14
   881                          @c:
   882  4c71 b508               	lda d2,x
   883  4c73 95b0               	sta gf_ex0,x
   884  4c75 ca                 	dex
   885  4c76 ca                 	dex
   886  4c77 10f8               	bpl @c
   887                          @loop:
   888  4c79 20794d             	jsr gf_eld			; d2 = x0, d3 = y0, d4 = x1
   889  4c7c 20854d             	jsr gf_row
   890  4c7f a5bc850ca5be850e   	+MOV32 gf_ey1,d3
   891  4c87 20854d             	jsr gf_row
   892  4c8a a5d4               	lda gf_eerr
   893  4c8c 0a                 	asl
   894  4c8d 8500               	sta d0
   895  4c8f a5d6               	lda gf_eerr+2
   896  4c91 2a                 	rol
   897  4c92 8502               	sta d0+2			; e2
   898  4c94 a5d0c500a5d2e502...	+gf_slt gf_edy,d0
   899  4ca1 3028               	bmi @nx
   900  4ca3 e6b4d002e6b6       	+INC32 gf_ey0			; y step
   901  4ca9 a5bcd002c6bec6bc   	+DEC32 gf_ey1
   902  4cb1 18a5d065c085d0a5...	+ADD32 gf_ea,gf_edy
   903  4cbe 18a5d465d085d4a5...	+ADD32 gf_edy,gf_eerr
   904                          @nx:
   905  4ccb a500c5cca502e5ce...	+gf_slt d0,gf_edx
   906  4cd8 1019               	bpl @xs
   907  4cda a5d4               	lda gf_eerr
   908  4cdc 0a                 	asl
   909  4cdd 8504               	sta d1
   910  4cdf a5d6               	lda gf_eerr+2
   911  4ce1 2a                 	rol
   912  4ce2 8506               	sta d1+2
   913  4ce4 a5d0c504a5d2e506...	+gf_slt gf_edy,d1
   914  4cf1 1028               	bpl @ny
   915                          @xs:
   916  4cf3 e6b0d002e6b2       	+INC32 gf_ex0			; x step
   917  4cf9 a5b8d002c6bac6b8   	+DEC32 gf_ex1
   918  4d01 18a5cc65c885cca5...	+ADD32 gf_eb1,gf_edx
   919  4d0e 18a5d465cc85d4a5...	+ADD32 gf_edx,gf_eerr
   920                          @ny:
   921  4d1b a5b8c5b0a5bae5b2...	+gf_slt gf_ex1,gf_ex0
   922  4d28 3003               	bmi @tip
   923  4d2a 4c794c             	jmp @loop
   924                          	; flat ellipses: finish the tips
   925                          @tip:
   926  4d2d 38                 	sec
   927  4d2e a5b4               	lda gf_ey0
   928  4d30 e5bc               	sbc gf_ey1
   929  4d32 8500               	sta d0
   930  4d34 a5b6               	lda gf_ey0+2
   931  4d36 e5be               	sbc gf_ey1+2
   932  4d38 8502               	sta d0+2
   933  4d3a a500c5c4a502e5c6...	+gf_slt d0,gf_eb
   934  4d47 102f               	bpl @done
   935  4d49 20794d             	jsr gf_eld
   936  4d4c a508d002c60ac608   	+DEC32 d2
   937  4d54 e610d002e612       	+INC32 d4
   938  4d5a 20854d             	jsr gf_row
   939  4d5d e6b4d002e6b6       	+INC32 gf_ey0
   940  4d63 a5bc850ca5be850e   	+MOV32 gf_ey1,d3
   941  4d6b 20854d             	jsr gf_row
   942  4d6e a5bcd002c6bec6bc   	+DEC32 gf_ey1
   943  4d76 80b5               	bra @tip
   944                          @done:
   945  4d78 60                 	rts
   946                          
   947                          ; d2-d5 = the ellipse's x0, y0, x1, y1
   948                          gf_eld:
   949  4d79 a20e00             	ldx #14
   950                          @l:
   951  4d7c b5b0               	lda gf_ex0,x
   952  4d7e 9508               	sta d2,x
   953  4d80 ca                 	dex
   954  4d81 ca                 	dex
   955  4d82 10f8               	bpl @l
   956  4d84 60                 	rts
   957                          
   958                          ; row D3: the points D2 and D4, or everything between them
   959                          gf_row:
   960  4d85 a5d8               	lda gf_efill
   961  4d87 f003               	beq @p
   962  4d89 4c5848             	jmp hline
   963                          @p:
   964  4d8c 20c347             	jsr pset
   965  4d8f a20800             	ldx #d2
   966  4d92 20b84a             	jsr gf_swap
   967  4d95 20c347             	jsr pset
   968  4d98 a20800             	ldx #d2
   969  4d9b 4cb84a             	jmp gf_swap
   970                          
   971                          ; ---------------------------------------------------------------- FP unit helpers
   972                          
   973                          ; FARG = A (a positive integer)
   974                          gf_argn:
   975  4d9e 8504               	sta d1
   976  4da0 6406               	stz d1+2
   977  4da2 20ad4d             	jsr gf_wri
   978  4da5 a96000             	lda #XA
   979  4da8 a24700             	ldx #FP_ILOAD-IO
   980  4dab 8021               	bra gf_fa
   981                          ; FPINT = D1, sign extended
   982                          gf_wri:
   983  4dad a504               	lda d1
   984  4daf 8fd8fc1b           	sta FPINT
   985  4db3 a506               	lda d1+2
   986  4db5 8fdafc1b           	sta FPINT+2
   987  4db9 c90080             	cmp #$8000
   988  4dbc a90000             	lda #0
   989  4dbf 9001               	bcc @p
   990  4dc1 3a                 	dec
   991                          @p:
   992  4dc2 8fdcfc1b           	sta FPINT+4
   993  4dc6 8fdefc1b           	sta FPINT+6
   994  4dca 60                 	rts
   995                          
   996                          ; FP command: X = the soft switch (FP_xxx - IO), the command X (gf_fx) or A (gf_fa)
   997                          gf_fx:
   998  4dcb a92000             	lda #X
   999                          gf_fa:
  1000  4dce e220               	+A8
  1001  4dd0 9f00fc1b           	sta IO,x
  1002  4dd4 c220               	+A16
  1003  4dd6 60                 	rts
  1004                          
  1005                          ; FARG (A = xx) = the float at D_xx(A6)
  1006                          gf_argD:
  1007  4dd7 200b4e             	jsr gf_ptr
  1008  4dda a91000             	lda #FPARG-FPACC
  1009  4ddd 8006               	bra gf_get
  1010                          ; FACC = the float at D_xx(A6) (A = xx)
  1011                          gf_accD:
  1012  4ddf 200b4e             	jsr gf_ptr
  1013  4de2 a90000             	lda #0
  1014                          ; FACC (A = 0) or FARG (A = 16) = the float at (gf_p)
  1015                          gf_get:
  1016  4de5 8580               	sta gf_k
  1017  4de7 a00800             	ldy #8
  1018                          @l:
  1019  4dea 98                 	tya
  1020  4deb 0580               	ora gf_k
  1021  4ded aa                 	tax
  1022  4dee b798               	lda [gf_p],y
  1023  4df0 9fe0fc1b           	sta FPACC,x
  1024  4df4 88                 	dey
  1025  4df5 88                 	dey
  1026  4df6 10f2               	bpl @l
  1027  4df8 60                 	rts
  1028                          
  1029                          ; the float at D_xx(A6) (A = xx) = FACC
  1030                          gf_stD:
  1031  4df9 200b4e             	jsr gf_ptr
  1032  4dfc a00800             	ldy #8
  1033                          @l:
  1034  4dff bb                 	tyx
  1035  4e00 bfe0fc1b           	lda FPACC,x
  1036  4e04 9798               	sta [gf_p],y
  1037  4e06 88                 	dey
  1038  4e07 88                 	dey
  1039  4e08 10f5               	bpl @l
  1040  4e0a 60                 	rts
  1041                          
  1042                          ; gf_p = the address of D_xx(A6) (A = xx)
  1043                          gf_ptr:
  1044  4e0b 18                 	clc
  1045  4e0c 6538               	adc a6
  1046  4e0e 8598               	sta gf_p
  1047  4e10 a53a               	lda a6+2
  1048  4e12 690000             	adc #0
  1049  4e15 859a               	sta gf_p+2
  1050  4e17 60                 	rts
  1051                          
  1052                          ; FARG = FACC
  1053                          gf_a2r:
  1054  4e18 a20800             	ldx #8
  1055                          @l:
  1056  4e1b bfe0fc1b           	lda FPACC,x
  1057  4e1f 9ff0fc1b           	sta FPARG,x
  1058  4e23 ca                 	dex
  1059  4e24 ca                 	dex
  1060  4e25 10f4               	bpl @l
  1061  4e27 60                 	rts
  1062                          
  1063                          ; Z clear if FACC is negative
  1064                          gf_neg:
  1065  4e28 a25300             	ldx #FP_CLASS-IO
  1066  4e2b 20cb4d             	jsr gf_fx
  1067  4e2e afbffc1b           	lda FPCOND
  1068  4e32 290200             	and #2
  1069  4e35 60                 	rts
  1070                          
  1071                          ; ---------------------------------------------------------------- gradients
  1072                          
  1073                          ; DITHER(0 or 1): gradients dithered (1, the start) or in plain bands (0)
  1074                          st_dither:
  1075  4e36 201f46             	jsr gf_arg1
  1076  4e39 a502               	lda d0+2
  1077  4e3b d012               	bne @fc
  1078  4e3d a500               	lda d0
  1079  4e3f c90200             	cmp #2
  1080  4e42 b00b               	bcs @fc
  1081  4e44 3a                 	dec				; 0: $ff, no dither
  1082  4e45 a08207e2209738c2...	+STDB D_NODITHER
  1083  4e4e 60                 	rts
  1084                          @fc:
  1085  4e4f 4ce284             	jmp fcerr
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
  1096  4e52 6418               	stz d6
  1097  4e54 641a               	stz d6+2
  1098  4e56 8007               	bra grad
  1099                          st_gradcircle:
  1100  4e58 a90100             	lda #1
  1101  4e5b 8518               	sta d6
  1102  4e5d 641a               	stz d6+2
  1103                          grad:
  1104  4e5f a518               	lda d6
  1105  4e61 48                 	pha
  1106  4e62 a92800             	lda #'('
  1107  4e65 20db45             	jsr gf_skip
  1108  4e68 48                 	pha				; parentheses?
  1109  4e69 a90000             	lda #0
  1110  4e6c 48                 	pha				; the argument
  1111                          @al:
  1112  4e6d 20f545             	jsr gf_int32
  1113  4e70 a301               	lda 1,s
  1114  4e72 c90400             	cmp #4
  1115  4e75 900d               	bcc @st				; a coordinate
  1116  4e77 a506               	lda d1+2			; a color: 12 bits, $RGB
  1117  4e79 d076               	bne @fc
  1118  4e7b a504               	lda d1
  1119  4e7d c90010             	cmp #$1000
  1120  4e80 b06f               	bcs @fc
  1121  4e82 a301               	lda 1,s
  1122                          @st:
  1123  4e84 0a                 	asl
  1124  4e85 0a                 	asl
  1125  4e86 69c001             	adc #D_GARG
  1126  4e89 a8                 	tay
  1127  4e8a 200d46             	jsr gf_std1
  1128  4e8d a92c00850020fe0f   	+EXPECT ','
  1129  4e95 68                 	pla
  1130  4e96 1a                 	inc
  1131  4e97 48                 	pha
  1132  4e98 c90600             	cmp #6
  1133  4e9b 90d0               	bcc @al
  1134  4e9d 68                 	pla
  1135                          	; the angle: 0-360
  1136  4e9e 20a683             	jsr evalnum
  1137  4ea1 18a5386980008520...	+LEAD D_VA,a0
  1138  4eb0 20ea78             	jsr toflt
  1139  4eb3 a98400             	lda #D_VA+4
  1140  4eb6 20df4d             	jsr gf_accD
  1141  4eb9 20284e             	jsr gf_neg
  1142  4ebc d033               	bne @fc				; negative
  1143  4ebe a96801             	lda #360
  1144  4ec1 209e4d             	jsr gf_argn
  1145  4ec4 a24f00             	ldx #FP_CMP-IO
  1146  4ec7 20cb4d             	jsr gf_fx
  1147  4eca afbffc1b           	lda FPCOND
  1148  4ece 290400             	and #4
  1149  4ed1 d01e               	bne @fc				; over 360
  1150  4ed3 68                 	pla
  1151  4ed4 f008               	beq @np
  1152  4ed6 a92900850020fe0f   	+EXPECT ')'
  1153                          @np:
  1154  4ede 208b46             	jsr gsetup			; (not a graphics mode: Illegal function call)
  1155  4ee1 68                 	pla
  1156  4ee2 8518               	sta d6
  1157  4ee4 641a               	stz d6+2
  1158  4ee6 a0ea01b73829ff00   	+LDDB D_GDEEP
  1159  4eee d004               	bne @go
  1160  4ef0 60                 	rts				; modes 0-2: nothing to do
  1161                          @fc:
  1162  4ef1 4ce284             	jmp fcerr
  1163                          @go:
  1164                          	; the direction: the start color at bearing a (0 = up, clockwise) means values grow
  1165                          	; toward the opposite side, along (-sin a, cos a) on the screen (y goes down). In
  1166                          	; fixed point, 4096 = 1
  1167  4ef4 a98400             	lda #D_VA+4
  1168  4ef7 20df4d             	jsr gf_accD
  1169  4efa a97000             	lda #XA+16			; FARG = pi
  1170  4efd a24000             	ldx #FP_INIT-IO
  1171  4f00 20ce4d             	jsr gf_fa
  1172  4f03 a24200             	ldx #FP_MUL-IO
  1173  4f06 20cb4d             	jsr gf_fx
  1174  4f09 a9b400             	lda #180
  1175  4f0c 209e4d             	jsr gf_argn
  1176  4f0f a24300             	ldx #FP_DIV-IO
  1177  4f12 20cb4d             	jsr gf_fx			; radians
  1178  4f15 a9a400             	lda #D_VC+4
  1179  4f18 20f94d             	jsr gf_stD
  1180  4f1b a24a00             	ldx #FP_SIN-IO
  1181  4f1e 20cb4d             	jsr gf_fx
  1182  4f21 20dd50             	jsr @fix
  1183  4f24 a90000             	lda #0
  1184  4f27 38                 	sec
  1185  4f28 e504               	sbc d1
  1186  4f2a a06807             	ldy #D_GDX
  1187  4f2d 9738               	sta [a6],y
  1188  4f2f a9a400             	lda #D_VC+4
  1189  4f32 20df4d             	jsr gf_accD
  1190  4f35 a24b00             	ldx #FP_COS-IO
  1191  4f38 20cb4d             	jsr gf_fx
  1192  4f3b 20dd50             	jsr @fix
  1193  4f3e a504               	lda d1
  1194  4f40 a06a07             	ldy #D_GDY
  1195  4f43 9738               	sta [a6],y
  1196                          	; the colors: $RGB, each channel 0-15 made 0-255 (so the blend can be dithered)
  1197  4f45 a0d001             	ldy #D_GARG+16
  1198  4f48 b738               	lda [a6],y
  1199  4f4a 8592               	sta gf_c0			; start
  1200  4f4c a0d401             	ldy #D_GARG+20
  1201  4f4f b738               	lda [a6],y
  1202  4f51 8594               	sta gf_c1			; end
  1203  4f53 a20000             	ldx #0				; red, then green, then blue
  1204                          @cl:
  1205  4f56 a592               	lda gf_c0
  1206  4f58 200551             	jsr @n17
  1207  4f5b 8580               	sta gf_k
  1208  4f5d 8a                 	txa
  1209  4f5e 18                 	clc
  1210  4f5f 697807             	adc #D_GC1
  1211  4f62 a8                 	tay
  1212  4f63 a580               	lda gf_k
  1213  4f65 e220               	+A8
  1214  4f67 9738               	sta [a6],y
  1215  4f69 c220               	+A16
  1216  4f6b a594               	lda gf_c1
  1217  4f6d 200551             	jsr @n17
  1218  4f70 38                 	sec
  1219  4f71 e580               	sbc gf_k
  1220  4f73 48                 	pha
  1221  4f74 8a                 	txa
  1222  4f75 0a                 	asl
  1223  4f76 697c07             	adc #D_GDR
  1224  4f79 a8                 	tay
  1225  4f7a 68                 	pla
  1226  4f7b 9738               	sta [a6],y
  1227  4f7d a00400             	ldy #4
  1228                          @c4:
  1229  4f80 0692               	asl gf_c0
  1230  4f82 0694               	asl gf_c1
  1231  4f84 88                 	dey
  1232  4f85 d0f9               	bne @c4
  1233  4f87 e8                 	inx
  1234  4f88 e00300             	cpx #3
  1235  4f8b d0c9               	bne @cl
  1236                          	; the corners, in order
  1237  4f8d 20634a             	jsr gf_ldargs
  1238  4f90 209f4a             	jsr gorder
  1239                          	; x and y parts of the value at the corners, 64 bits each: x0*dx x1*dx y0*dy y1*dy
  1240  4f93 a20800             	ldx #d2
  1241  4f96 a06807             	ldy #D_GDX
  1242  4f99 205251             	jsr gf_m64
  1243  4f9c a2b000             	ldx #gf_p0
  1244  4f9f 20bd51             	jsr gf_stq
  1245  4fa2 a21000             	ldx #d4
  1246  4fa5 a06807             	ldy #D_GDX
  1247  4fa8 205251             	jsr gf_m64
  1248  4fab a2b800             	ldx #gf_p1
  1249  4fae 20bd51             	jsr gf_stq
  1250  4fb1 a20c00             	ldx #d3
  1251  4fb4 a06a07             	ldy #D_GDY
  1252  4fb7 205251             	jsr gf_m64
  1253  4fba a2c000             	ldx #gf_p2
  1254  4fbd 20bd51             	jsr gf_stq
  1255  4fc0 a21400             	ldx #d5
  1256  4fc3 a06a07             	ldy #D_GDY
  1257  4fc6 205251             	jsr gf_m64
  1258  4fc9 a2c800             	ldx #gf_p3
  1259  4fcc 20bd51             	jsr gf_stq
  1260  4fcf a518               	lda d6
  1261  4fd1 d016               	bne @ell
  1262                          	; a rectangle: the smallest and largest of the corners' sums
  1263  4fd3 6496               	stz gf_mf
  1264  4fd5 201251             	jsr @mm
  1265  4fd8 a2d000             	ldx #gf_mn
  1266  4fdb 20bd51             	jsr gf_stq			; the min
  1267  4fde a90080             	lda #$8000
  1268  4fe1 8596               	sta gf_mf
  1269  4fe3 201251             	jsr @mm				; the max
  1270  4fe6 829400             	brl @range
  1271                          @ell:
  1272                          	; an ellipse: the middle +- sqrt(A^2 + B^2), A and B half the x and y spans
  1273  4fe9 a2b800             	ldx #gf_p1
  1274  4fec 20ac51             	jsr gf_ldq
  1275  4fef a2b000             	ldx #gf_p0
  1276  4ff2 20e851             	jsr gf_subq
  1277  4ff5 201952             	jsr gf_asrq			; A
  1278  4ff8 203651             	jsr @sq
  1279  4ffb a9a400             	lda #D_VC+4
  1280  4ffe 20f94d             	jsr gf_stD
  1281  5001 a2c800             	ldx #gf_p3
  1282  5004 20ac51             	jsr gf_ldq
  1283  5007 a2c000             	ldx #gf_p2
  1284  500a 20e851             	jsr gf_subq
  1285  500d 201952             	jsr gf_asrq			; B
  1286  5010 203651             	jsr @sq
  1287  5013 a9a400             	lda #D_VC+4
  1288  5016 20d74d             	jsr gf_argD
  1289  5019 a24400             	ldx #FP_ADD-IO
  1290  501c 20cb4d             	jsr gf_fx
  1291  501f a92100             	lda #X+1			; sqrt
  1292  5022 a25200             	ldx #FP_FUNC-IO
  1293  5025 20ce4d             	jsr gf_fa
  1294  5028 a92700             	lda #X+7			; rounded
  1295  502b a25200             	ldx #FP_FUNC-IO
  1296  502e 20ce4d             	jsr gf_fa
  1297  5031 a25400             	ldx #FP_ISAVEC-IO
  1298  5034 20cb4d             	jsr gf_fx
  1299  5037 a20600             	ldx #6
  1300                          @fq:
  1301  503a bfd8fc1b           	lda FPINT,x
  1302  503e 95a8               	sta gf_t,x			; e
  1303  5040 ca                 	dex
  1304  5041 ca                 	dex
  1305  5042 10f6               	bpl @fq
  1306  5044 a2b000             	ldx #gf_p0			; the middle: the sum of all four, halved
  1307  5047 20ac51             	jsr gf_ldq
  1308  504a a2b800             	ldx #gf_p1
  1309  504d 20ce51             	jsr gf_addq
  1310  5050 a2c000             	ldx #gf_p2
  1311  5053 20ce51             	jsr gf_addq
  1312  5056 a2c800             	ldx #gf_p3
  1313  5059 20ce51             	jsr gf_addq
  1314  505c 201952             	jsr gf_asrq
  1315  505f a2d800             	ldx #gf_mx
  1316  5062 20bd51             	jsr gf_stq
  1317  5065 a2a800             	ldx #gf_t
  1318  5068 20e851             	jsr gf_subq			; middle - e
  1319  506b a2d000             	ldx #gf_mn
  1320  506e 20bd51             	jsr gf_stq
  1321  5071 a2d800             	ldx #gf_mx
  1322  5074 20ac51             	jsr gf_ldq
  1323  5077 a2a800             	ldx #gf_t
  1324  507a 20ce51             	jsr gf_addq			; middle + e
  1325                          @range:
  1326                          	; Q = the max: the range is max - min
  1327  507d a2d000             	ldx #gf_mn
  1328  5080 20e851             	jsr gf_subq
  1329  5083 a08c07             	ldy #D_GRANGE
  1330  5086 a2a000             	ldx #gf_q
  1331  5089 202752             	jsr gf_xput
  1332  508c a08407             	ldy #D_GMIN
  1333  508f a2d000             	ldx #gf_mn
  1334  5092 202752             	jsr gf_xput
  1335  5095 6480               	stz gf_k			; the shift that brings it under 65536
  1336                          @sh:
  1337  5097 a5a2               	lda gf_q+2
  1338  5099 05a4               	ora gf_q+4
  1339  509b 05a6               	ora gf_q+6
  1340  509d f00c               	beq @sd
  1341  509f 46a6               	lsr gf_q+6
  1342  50a1 66a4               	ror gf_q+4
  1343  50a3 66a2               	ror gf_q+2
  1344  50a5 66a0               	ror gf_q
  1345  50a7 e680               	inc gf_k
  1346  50a9 80ec               	bra @sh
  1347                          @sd:
  1348  50ab a580               	lda gf_k
  1349  50ad a07407             	ldy #D_GSHIFT
  1350  50b0 9738               	sta [a6],y
  1351  50b2 a5a0               	lda gf_q
  1352  50b4 a07607             	ldy #D_GRNG16
  1353  50b7 9738               	sta [a6],y
  1354  50b9 a9ff00             	lda #$ff
  1355  50bc a06607e2209738c2...	+STDB D_GRAD
  1356  50c5 a518               	lda d6
  1357  50c7 d005               	bne @c
  1358  50c9 20224b             	jsr fillrect_core
  1359  50cc 8003               	bra @done
  1360                          @c:
  1361  50ce 20634b             	jsr ellipse_core		; (D6 = 1: filled)
  1362                          @done:
  1363  50d1 a06607e220a90097...	+CLRDB D_GRAD
  1364  50dc 60                 	rts
  1365                          ; FACC * 4096, rounded -> D1
  1366                          @fix:
  1367  50dd a90010             	lda #4096
  1368  50e0 209e4d             	jsr gf_argn
  1369  50e3 a24200             	ldx #FP_MUL-IO
  1370  50e6 20cb4d             	jsr gf_fx
  1371  50e9 a92700             	lda #X+7
  1372  50ec a25200             	ldx #FP_FUNC-IO
  1373  50ef 20ce4d             	jsr gf_fa
  1374  50f2 a25400             	ldx #FP_ISAVEC-IO
  1375  50f5 20cb4d             	jsr gf_fx
  1376  50f8 afd8fc1b           	lda FPINT
  1377  50fc 8504               	sta d1
  1378  50fe afdafc1b           	lda FPINT+2
  1379  5102 8506               	sta d1+2
  1380  5104 60                 	rts
  1381                          ; the channel in bits 8-11 of A, 0-15, made 0-255
  1382                          @n17:
  1383  5105 eb                 	xba
  1384  5106 290f00             	and #15
  1385  5109 8584               	sta gf_sg
  1386  510b 0a                 	asl
  1387  510c 0a                 	asl
  1388  510d 0a                 	asl
  1389  510e 0a                 	asl
  1390  510f 0584               	ora gf_sg
  1391  5111 60                 	rts
  1392                          ; Q = the min (gf_mf = 0) or max ($8000) of x0*dx and x1*dx, plus that of y0*dy and y1*dy
  1393                          @mm:
  1394  5112 a2b000             	ldx #gf_p0
  1395  5115 20ac51             	jsr gf_ldq
  1396  5118 a2b800             	ldx #gf_p1
  1397  511b 20a451             	jsr gf_mmq
  1398  511e a2a800             	ldx #gf_t
  1399  5121 20bd51             	jsr gf_stq
  1400  5124 a2c000             	ldx #gf_p2
  1401  5127 20ac51             	jsr gf_ldq
  1402  512a a2c800             	ldx #gf_p3
  1403  512d 20a451             	jsr gf_mmq
  1404  5130 a2a800             	ldx #gf_t
  1405  5133 4cce51             	jmp gf_addq
  1406                          ; Q (a 64 bit integer) squared, as a float in FACC
  1407                          @sq:
  1408  5136 a20600             	ldx #6
  1409                          @sl:
  1410  5139 b5a0               	lda gf_q,x
  1411  513b 9fd8fc1b           	sta FPINT,x
  1412  513f ca                 	dex
  1413  5140 ca                 	dex
  1414  5141 10f6               	bpl @sl
  1415  5143 a24700             	ldx #FP_ILOAD-IO
  1416  5146 20cb4d             	jsr gf_fx
  1417  5149 20184e             	jsr gf_a2r
  1418  514c a24200             	ldx #FP_MUL-IO
  1419  514f 4ccb4d             	jmp gf_fx
  1420                          
  1421                          ; Q (gf_q, 64 bits) = the long at X (32 bits, signed) * the word at D_yy(A6) (Y = yy,
  1422                          ; signed)
  1423                          gf_m64:
  1424  5152 6484               	stz gf_sg
  1425  5154 b500               	lda 0,x
  1426  5156 8560               	sta rt_x
  1427  5158 b502               	lda 2,x
  1428  515a 8562               	sta rt_x+2
  1429  515c 1011               	bpl @a
  1430  515e 38a90000e5608560...	+NEG32 rt_x
  1431  516d e684               	inc gf_sg
  1432                          @a:
  1433  516f 6466               	stz rt_y+2
  1434  5171 b738               	lda [a6],y
  1435  5173 1006               	bpl @b
  1436  5175 49ffff             	eor #$ffff
  1437  5178 1a                 	inc
  1438  5179 e684               	inc gf_sg
  1439                          @b:
  1440  517b 8564               	sta rt_y
  1441  517d 20f600             	jsr rt_mulu32
  1442  5180 a20600             	ldx #6
  1443                          @c:
  1444  5183 b568               	lda rt_r,x
  1445  5185 95a0               	sta gf_q,x
  1446  5187 ca                 	dex
  1447  5188 ca                 	dex
  1448  5189 10f8               	bpl @c
  1449  518b a584               	lda gf_sg
  1450  518d 4a                 	lsr
  1451  518e 9013               	bcc @r
  1452  5190 a20000             	ldx #0				; Q = -Q
  1453  5193 38                 	sec
  1454                          @n:
  1455  5194 a90000             	lda #0
  1456  5197 f5a0               	sbc gf_q,x
  1457  5199 95a0               	sta gf_q,x
  1458  519b e8                 	inx
  1459  519c e8                 	inx
  1460  519d 8a                 	txa
  1461  519e 290800             	and #8
  1462  51a1 f0f1               	beq @n
  1463                          @r:
  1464  51a3 60                 	rts
  1465                          
  1466                          ; Q = the smaller (gf_mf = 0) or the larger (gf_mf = $8000) of Q and the 64 bits at X
  1467                          ; (signed)
  1468                          gf_mmq:
  1469  51a4 200252             	jsr gf_cmpq
  1470  51a7 4596               	eor gf_mf
  1471  51a9 1001               	bpl gf_ldq
  1472  51ab 60                 	rts
  1473                          ; Q = the 64 bits at X (direct page)
  1474                          gf_ldq:
  1475  51ac b500               	lda 0,x
  1476  51ae 85a0               	sta gf_q
  1477  51b0 b502               	lda 2,x
  1478  51b2 85a2               	sta gf_q+2
  1479  51b4 b504               	lda 4,x
  1480  51b6 85a4               	sta gf_q+4
  1481  51b8 b506               	lda 6,x
  1482  51ba 85a6               	sta gf_q+6
  1483  51bc 60                 	rts
  1484                          ; the 64 bits at X = Q
  1485                          gf_stq:
  1486  51bd a5a0               	lda gf_q
  1487  51bf 9500               	sta 0,x
  1488  51c1 a5a2               	lda gf_q+2
  1489  51c3 9502               	sta 2,x
  1490  51c5 a5a4               	lda gf_q+4
  1491  51c7 9504               	sta 4,x
  1492  51c9 a5a6               	lda gf_q+6
  1493  51cb 9506               	sta 6,x
  1494  51cd 60                 	rts
  1495                          ; Q = Q + the 64 bits at X
  1496                          gf_addq:
  1497  51ce 18                 	clc
  1498  51cf a5a0               	lda gf_q
  1499  51d1 7500               	adc 0,x
  1500  51d3 85a0               	sta gf_q
  1501  51d5 a5a2               	lda gf_q+2
  1502  51d7 7502               	adc 2,x
  1503  51d9 85a2               	sta gf_q+2
  1504  51db a5a4               	lda gf_q+4
  1505  51dd 7504               	adc 4,x
  1506  51df 85a4               	sta gf_q+4
  1507  51e1 a5a6               	lda gf_q+6
  1508  51e3 7506               	adc 6,x
  1509  51e5 85a6               	sta gf_q+6
  1510  51e7 60                 	rts
  1511                          ; Q = Q - the 64 bits at X
  1512                          gf_subq:
  1513  51e8 38                 	sec
  1514  51e9 a5a0               	lda gf_q
  1515  51eb f500               	sbc 0,x
  1516  51ed 85a0               	sta gf_q
  1517  51ef a5a2               	lda gf_q+2
  1518  51f1 f502               	sbc 2,x
  1519  51f3 85a2               	sta gf_q+2
  1520  51f5 a5a4               	lda gf_q+4
  1521  51f7 f504               	sbc 4,x
  1522  51f9 85a4               	sta gf_q+4
  1523  51fb a5a6               	lda gf_q+6
  1524  51fd f506               	sbc 6,x
  1525  51ff 85a6               	sta gf_q+6
  1526  5201 60                 	rts
  1527                          ; N set (and bit 15 of A) if Q < the 64 bits at X (signed)
  1528                          gf_cmpq:
  1529  5202 38                 	sec
  1530  5203 a5a0               	lda gf_q
  1531  5205 f500               	sbc 0,x
  1532  5207 a5a2               	lda gf_q+2
  1533  5209 f502               	sbc 2,x
  1534  520b a5a4               	lda gf_q+4
  1535  520d f504               	sbc 4,x
  1536  520f a5a6               	lda gf_q+6
  1537  5211 f506               	sbc 6,x
  1538  5213 5003               	bvc @v
  1539  5215 490080             	eor #$8000
  1540                          @v:
  1541  5218 60                 	rts
  1542                          ; Q = Q / 2 (signed)
  1543                          gf_asrq:
  1544  5219 a5a6               	lda gf_q+6
  1545  521b c90080             	cmp #$8000
  1546  521e 66a6               	ror gf_q+6
  1547  5220 66a4               	ror gf_q+4
  1548  5222 66a2               	ror gf_q+2
  1549  5224 66a0               	ror gf_q
  1550  5226 60                 	rts
  1551                          ; the 64 bits at D_yy(A6) (Y = yy) = the 64 bits at X (direct page)
  1552                          gf_xput:
  1553  5227 a90400             	lda #4
  1554  522a 8584               	sta gf_sg
  1555                          @l:
  1556  522c b500               	lda 0,x
  1557  522e 9738               	sta [a6],y
  1558  5230 e8                 	inx
  1559  5231 e8                 	inx
  1560  5232 c8                 	iny
  1561  5233 c8                 	iny
  1562  5234 c684               	dec gf_sg
  1563  5236 d0f4               	bne @l
  1564  5238 60                 	rts
  1565                          ; the 64 bits at X (direct page) = the 64 bits at D_yy(A6) (Y = yy)
  1566                          gf_xget:
  1567  5239 a90400             	lda #4
  1568  523c 8584               	sta gf_sg
  1569                          @l:
  1570  523e b738               	lda [a6],y
  1571  5240 9500               	sta 0,x
  1572  5242 e8                 	inx
  1573  5243 e8                 	inx
  1574  5244 c8                 	iny
  1575  5245 c8                 	iny
  1576  5246 c684               	dec gf_sg
  1577  5248 d0f4               	bne @l
  1578  524a 60                 	rts
  1579                          
  1580                          ; the gradient's color at (D2, D3) -> D0 (a 4096 color pixel, not swapped: see the top).
  1581                          ; keeps everything else
  1582                          gradpix:
  1583  524b a508               	lda d2
  1584  524d 8560               	sta rt_x
  1585  524f a06807             	ldy #D_GDX
  1586  5252 b738               	lda [a6],y
  1587  5254 8564               	sta rt_y
  1588  5256 203100             	jsr rt_muls16
  1589  5259 a56885a0a56a85a2   	+MOV32 rt_r,gf_q
  1590  5261 a50c               	lda d3
  1591  5263 8560               	sta rt_x
  1592  5265 a06a07             	ldy #D_GDY
  1593  5268 b738               	lda [a6],y
  1594  526a 8564               	sta rt_y
  1595  526c 203100             	jsr rt_muls16
  1596  526f 18a5a0656885a0a5...	+ADD32 rt_r,gf_q		; the value here (64 bits)
  1597  527c a5a2               	lda gf_q+2
  1598  527e c90080             	cmp #$8000
  1599  5281 a90000             	lda #0
  1600  5284 9001               	bcc @x
  1601  5286 3a                 	dec
  1602                          @x:
  1603  5287 85a4               	sta gf_q+4
  1604  5289 85a6               	sta gf_q+6
  1605  528b a20000             	ldx #0				; how far along from the start
  1606  528e a08407             	ldy #D_GMIN
  1607  5291 38                 	sec
  1608                          @s:
  1609  5292 b5a0               	lda gf_q,x
  1610  5294 f738               	sbc [a6],y
  1611  5296 95a0               	sta gf_q,x
  1612  5298 c8                 	iny
  1613  5299 c8                 	iny
  1614  529a e8                 	inx
  1615  529b e8                 	inx
  1616  529c 8a                 	txa
  1617  529d 290800             	and #8
  1618  52a0 f0f0               	beq @s
  1619  52a2 a5a6               	lda gf_q+6
  1620  52a4 1008               	bpl @p
  1621  52a6 64a0               	stz gf_q
  1622  52a8 64a2               	stz gf_q+2
  1623  52aa 64a4               	stz gf_q+4
  1624  52ac 64a6               	stz gf_q+6
  1625                          @p:
  1626  52ae a20000             	ldx #0				; no further than the end
  1627  52b1 a08c07             	ldy #D_GRANGE
  1628  52b4 38                 	sec
  1629                          @c:
  1630  52b5 b738               	lda [a6],y
  1631  52b7 f5a0               	sbc gf_q,x
  1632  52b9 c8                 	iny
  1633  52ba c8                 	iny
  1634  52bb e8                 	inx
  1635  52bc e8                 	inx
  1636  52bd 8a                 	txa
  1637  52be 290800             	and #8
  1638  52c1 f0f2               	beq @c
  1639  52c3 b009               	bcs @q
  1640  52c5 a08c07             	ldy #D_GRANGE
  1641  52c8 a2a000             	ldx #gf_q
  1642  52cb 203952             	jsr gf_xget
  1643                          @q:
  1644  52ce 6486               	stz gf_f			; the fraction, 0-256
  1645  52d0 a07607             	ldy #D_GRNG16
  1646  52d3 b738               	lda [a6],y
  1647  52d5 f033               	beq @f
  1648  52d7 8564               	sta rt_y
  1649  52d9 a07407             	ldy #D_GSHIFT			; shift right: then it's under 65536
  1650  52dc b738               	lda [a6],y
  1651  52de aa                 	tax
  1652                          @sl:
  1653  52df ca                 	dex
  1654  52e0 300a               	bmi @sd
  1655  52e2 46a6               	lsr gf_q+6
  1656  52e4 66a4               	ror gf_q+4
  1657  52e6 66a2               	ror gf_q+2
  1658  52e8 66a0               	ror gf_q
  1659  52ea 80f3               	bra @sl
  1660                          @sd:
  1661  52ec a5a0               	lda gf_q			; (that, 16 bits) << 8 / the range
  1662  52ee eb                 	xba
  1663  52ef aa                 	tax
  1664  52f0 2900ff             	and #$ff00
  1665  52f3 8560               	sta rt_x
  1666  52f5 8a                 	txa
  1667  52f6 29ff00             	and #$00ff
  1668  52f9 8562               	sta rt_x+2
  1669  52fb 206300             	jsr rt_divu16
  1670  52fe a568               	lda rt_r
  1671  5300 c90101             	cmp #257
  1672  5303 9003               	bcc @fs
  1673  5305 a90001             	lda #256
  1674                          @fs:
  1675  5308 8586               	sta gf_f
  1676                          @f:
  1677                          	; the dither for this pixel
  1678  530a a50c               	lda d3
  1679  530c 290300             	and #3
  1680  530f 0a                 	asl
  1681  5310 0a                 	asl
  1682  5311 8580               	sta gf_k
  1683  5313 a508               	lda d2
  1684  5315 290300             	and #3
  1685  5318 0580               	ora gf_k
  1686  531a aa                 	tax
  1687  531b a90800             	lda #8				; no dither: round to the nearest level
  1688  531e 8588               	sta gf_dt
  1689  5320 a08207b73829ff00   	+LDDB D_NODITHER
  1690  5328 d008               	bne @nd
  1691  532a bd8153             	lda gf_bayer,x
  1692  532d 29ff00             	and #$00ff
  1693  5330 8588               	sta gf_dt
  1694                          @nd:
  1695                          	; each channel: start + (end - start) * f / 256, then 8 bits -> 4
  1696  5332 6400               	stz d0				; the pixel
  1697  5334 6402               	stz d0+2
  1698  5336 a20000             	ldx #0
  1699                          @ch:
  1700  5339 da                 	phx
  1701  533a 8a                 	txa
  1702  533b 0a                 	asl
  1703  533c 697c07             	adc #D_GDR
  1704  533f a8                 	tay
  1705  5340 b738               	lda [a6],y
  1706  5342 8560               	sta rt_x
  1707  5344 a586               	lda gf_f
  1708  5346 8564               	sta rt_y
  1709  5348 203100             	jsr rt_muls16
  1710  534b a569               	lda rt_r+1			; (asr 8, the low word)
  1711  534d 8580               	sta gf_k
  1712  534f a301               	lda 1,s
  1713  5351 18                 	clc
  1714  5352 697807             	adc #D_GC1
  1715  5355 a8                 	tay
  1716  5356 b738               	lda [a6],y
  1717  5358 29ff00             	and #$00ff
  1718  535b 18                 	clc
  1719  535c 6580               	adc gf_k
  1720  535e 18                 	clc
  1721  535f 6588               	adc gf_dt			; dither
  1722  5361 4a                 	lsr
  1723  5362 4a                 	lsr
  1724  5363 4a                 	lsr
  1725  5364 4a                 	lsr
  1726  5365 c91000             	cmp #16
  1727  5368 9003               	bcc @cc
  1728  536a a90f00             	lda #15
  1729                          @cc:
  1730  536d 8580               	sta gf_k
  1731  536f a500               	lda d0
  1732  5371 0a                 	asl
  1733  5372 0a                 	asl
  1734  5373 0a                 	asl
  1735  5374 0a                 	asl
  1736  5375 0580               	ora gf_k
  1737  5377 8500               	sta d0
  1738  5379 fa                 	plx
  1739  537a e8                 	inx
  1740  537b e00300             	cpx #3
  1741  537e d0b9               	bne @ch
  1742  5380 60                 	rts
  1743                          gf_bayer:
  1744  5381 0008020a0c040e06...	!byte 0,8,2,10, 12,4,14,6, 3,11,1,9, 15,7,13,5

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
    37  5391 a02800b7388520c8...	+LDD32 D_CURLIN,a0
    38  539e a00200             	ldy #LNUM
    39  53a1 b720               	lda [a0],y
    40  53a3 c8                 	iny
    41  53a4 c8                 	iny
    42  53a5 3720               	and [a0],y
    43  53a7 1a                 	inc				; DIRECT ($ffffffff)?
    44  53a8 d006               	bne +
    45  53aa a918004c691f       	+ERROR E_ID
    46  53b0 209f5a             +	jsr df_peek
    47  53b3 a2cc00             	ldx #TK_FN
    48  53b6 c9cc00             	cmp #TK_FN
    49  53b9 f00e               	beq @ok
    50  53bb a2c000             	ldx #TK_PROC
    51  53be c9c000             	cmp #TK_PROC
    52  53c1 f006               	beq @ok
    53                          @sn:
    54  53c3 a900004c691f       	+ERROR E_SN
    55                          @ok:
    56  53c9 8618               	stx d6
    57  53cb 641a               	stz d6+2
    58  53cd e634d002e636       	+INC32 a5
    59  53d3 d418               	pei (d6)
    60  53d5 20ec38             	jsr getname
    61  53d8 68                 	pla
    62  53d9 8518               	sta d6
    63  53db 641a               	stz d6+2
    64  53dd c9c000             	cmp #TK_PROC
    65  53e0 d007               	bne @k
    66  53e2 a90500             	lda #K_PROC
    67  53e5 851c               	sta d7
    68  53e7 641e               	stz d7+2
    69                          @k:
    70  53e9 a51c               	lda d7
    71  53eb 094000             	ora #$40
    72  53ee 851c               	sta d7
    73  53f0 d418               	pei (d6)
    74  53f2 20c939             	jsr findvar
    75  53f5 a5200522           	+TST32 a0
    76  53f9 f005               	beq @new
    77  53fb 20773a             	jsr vardata
    78  53fe 800d               	bra @set
    79                          @new:
    80  5400 a908008518a90000...	+LDI32 8,d6
    81  540a 20b43a             	jsr newvar
    82                          @set:
    83  540d 68                 	pla
    84  540e 8518               	sta d6
    85  5410 641a               	stz d6+2
    86  5412 a534               	lda a5				; the parameters, then = expression or the body
    87  5414 8724               	sta [a1]
    88  5416 a00200             	ldy #2
    89  5419 a536               	lda a5+2
    90  541b 9724               	sta [a1],y
    91  541d a02800             	ldy #D_CURLIN
    92  5420 b738               	lda [a6],y
    93  5422 aa                 	tax
    94  5423 c8                 	iny
    95  5424 c8                 	iny
    96  5425 b738               	lda [a6],y
    97  5427 a00600             	ldy #6
    98  542a 9724               	sta [a1],y
    99  542c 88                 	dey
   100  542d 88                 	dey
   101  542e 8a                 	txa
   102  542f 9724               	sta [a1],y
   103                          	; past the parameters
   104  5431 209f5a             	jsr df_peek
   105  5434 c92800             	cmp #'('
   106  5437 d014               	bne @np
   107                          @pp:
   108  5439 a73429ff00         	+GETC a5
   109  543e aa                 	tax
   110  543f e634d002e636       	+INC32 a5
   111  5445 8a                 	txa
   112  5446 f028               	beq @sn1
   113  5448 c92900             	cmp #')'
   114  544b d0ec               	bne @pp
   115                          @np:
   116  544d 209f5a             	jsr df_peek
   117  5450 c93d00             	cmp #'='
   118  5453 d021               	bne @multi
   119  5455 a518               	lda d6
   120  5457 c9c000             	cmp #TK_PROC
   121  545a f014               	beq @sn1
   122  545c a5348520a5368522   	+MOV32 a5,a0			; one line: nothing to run here
   123  5464 205e10             	jsr skipstmt
   124  5467 a5208534a5228536   	+MOV32 a0,a5
   125  546f 60                 	rts
   126                          @sn1:
   127  5470 a900004c691f       	+ERROR E_SN
   128                          @multi:
   129                          	; running into a multi-line definition: go past its END FN / END PROC
   130  5476 a5348520a5368522   	+MOV32 a5,a0
   131  547e a02800b7388524c8...	+LDD32 D_CURLIN,a1
   132  548b 64146416           	+CLR32 d5			; block IF depth
   133  548f 205e10             	jsr skipstmt
   134                          @l:
   135  5492 20b010             	jsr nextstmt
   136  5495 a500               	lda d0
   137  5497 3077               	bmi @df
   138  5499 20a85a             	jsr df_pk0
   139  549c c98a00             	cmp #TK_IF
   140  549f f04a               	beq @if
   141  54a1 c9a300             	cmp #TK_ENDIF
   142  54a4 f057               	beq @endif
   143  54a6 c98000             	cmp #TK_END
   144  54a9 d060               	bne @n
   145  54ab a5140516           	+TST32 d5
   146  54af d05a               	bne @n
   147  54b1 a00100             	ldy #1
   148                          @e:
   149  54b4 b720               	lda [a0],y
   150  54b6 29ff00             	and #$00ff
   151  54b9 c8                 	iny
   152  54ba c92000             	cmp #' '
   153  54bd f0f5               	beq @e
   154  54bf c518               	cmp d6
   155  54c1 d048               	bne @n
   156  54c3 98                 	tya				; found: carry on after it
   157  54c4 18                 	clc
   158  54c5 6520               	adc a0
   159  54c7 8534               	sta a5
   160  54c9 a522               	lda a0+2
   161  54cb 690000             	adc #0
   162  54ce 8536               	sta a5+2
   163  54d0 a02800a5249738c8...	+STD32 a1,D_CURLIN
   164  54dd a05800e220a90097...	+CLRDB D_SLIF
   165  54e8 4cd61d             	jmp after_stmt
   166                          @if:
   167  54eb 20f22b             	jsr isblockif
   168  54ee a500               	lda d0
   169  54f0 d006               	bne @ie
   170  54f2 e614d002e616       	+INC32 d5
   171                          @ie:
   172  54f8 20a010             	jsr skipeol
   173  54fb 8095               	bra @l
   174                          @endif:
   175  54fd a5140516           	+TST32 d5
   176  5501 f008               	beq @n
   177  5503 a514d002c616c614   	+DEC32 d5
   178                          @n:
   179  550b 205e10             	jsr skipstmt
   180  550e 8082               	bra @l
   181                          @df:
   182  5510 a91b004c691f       	+ERROR E_DF
   183                          
   184                          ; the definition of FN/PROC D_NAME of kind D7 ($40 set) -> A1 = its data (pointer to the
   185                          ; parameters, line). If it hasn't been DEFined yet, it's looked for in the program
   186                          udef:
   187  5516 20c939             	jsr findvar
   188  5519 a5200522           	+TST32 a0
   189  551d f003               	beq +
   190  551f 4c773a             	jmp vardata
   191  5522 d41ad418           +	+PUSH32 d6
   192  5526 d41ed41c           	+PUSH32 d7
   193  552a a9cc00             	lda #TK_FN
   194  552d a61c               	ldx d7
   195  552f e04500             	cpx #$40+K_PROC
   196  5532 d003               	bne +
   197  5534 a9c000             	lda #TK_PROC
   198  5537 8518               +	sta d6
   199  5539 641a               	stz d6+2
   200  553b 18a5386900408524...	+LEAD D_SIZE,a1
   201                          @l:
   202  554a a724               	lda [a1]
   203  554c d012               	bne +
   204  554e 68851c68851e       	+POP32 d7
   205  5554 68851868851a       	+POP32 d6
   206  555a a915004c691f       	+ERROR E_UF
   207  5560 18                 +	clc
   208  5561 a524               	lda a1
   209  5563 690600             	adc #LH
   210  5566 8520               	sta a0
   211  5568 a526               	lda a1+2
   212  556a 690000             	adc #0
   213  556d 8522               	sta a0+2
   214  556f 20a85a             	jsr df_pk0
   215  5572 c9b800             	cmp #TK_DEF
   216  5575 d018               	bne @nx
   217  5577 e620d002e622       	+INC32 a0
   218  557d 20a85a             	jsr df_pk0
   219  5580 c518               	cmp d6
   220  5582 d00b               	bne @nx
   221  5584 e620d002e622       	+INC32 a0
   222  558a 20a85a             	jsr df_pk0
   223  558d 800e               	bra @nm
   224                          @nx:
   225  558f a724               	lda [a1]
   226  5591 18                 	clc
   227  5592 6524               	adc a1
   228  5594 8524               	sta a1
   229  5596 9002               	bcc +
   230  5598 e626               	inc a1+2
   231  559a 4c4a55             +	jmp @l
   232                          @nm:
   233                          	; the same name? (a3 = a0 - D_NAME, so [a3],y and [a6],y go side by side)
   234  559d 38                 	sec
   235  559e a520               	lda a0
   236  55a0 e96000             	sbc #D_NAME
   237  55a3 852c               	sta a3
   238  55a5 a522               	lda a0+2
   239  55a7 e90000             	sbc #0
   240  55aa 852e               	sta a3+2
   241  55ac a05e00b738         	+LDD D_NAMELEN
   242  55b1 18                 	clc
   243  55b2 696000             	adc #D_NAME
   244  55b5 858e               	sta df_t
   245  55b7 a06000             	ldy #D_NAME
   246                          @c:
   247  55ba b72c               	lda [a3],y
   248  55bc 5738               	eor [a6],y
   249  55be 29ff00             	and #$00ff
   250  55c1 d0cc               	bne @nx
   251  55c3 c8                 	iny
   252  55c4 c48e               	cpy df_t
   253  55c6 d0f2               	bne @c
   254  55c8 98                 	tya
   255  55c9 18                 	clc
   256  55ca 652c               	adc a3
   257  55cc 8520               	sta a0
   258  55ce a52e               	lda a3+2
   259  55d0 690000             	adc #0
   260  55d3 8522               	sta a0+2
   261  55d5 a72029ff00         	+GETC a0			; the name has to end here
   262  55da 8500               	sta d0
   263  55dc 201910             	jsr isalpha
   264  55df 90ae               	bcc @nx
   265  55e1 a72029ff00         	+GETC a0
   266  55e6 8500               	sta d0
   267  55e8 203310             	jsr isdigit
   268  55eb 90a2               	bcc @nx
   269                          	; and have the same type
   270  55ed a72029ff00         	+GETC a0
   271  55f2 a20400             	ldx #K_STR
   272  55f5 c92400             	cmp #'$'
   273  55f8 f015               	beq @s3
   274  55fa a20100             	ldx #K_INT
   275  55fd c92500             	cmp #'%'
   276  5600 f00d               	beq @s3
   277  5602 a20200             	ldx #K_LONG
   278  5605 c92600             	cmp #'&'
   279  5608 f005               	beq @s3
   280  560a a20300             	ldx #K_FLT
   281  560d 8006               	bra @s4
   282                          @s3:
   283  560f e620d002e622       	+INC32 a0			; past the suffix
   284                          @s4:
   285  5615 a518               	lda d6
   286  5617 c9c000             	cmp #TK_PROC
   287  561a d008               	bne @s5
   288  561c e00300             	cpx #K_FLT			; a PROC name has no suffix
   289  561f d00b               	bne @nx2
   290  5621 a20500             	ldx #K_PROC
   291                          @s5:
   292  5624 8a                 	txa
   293  5625 094000             	ora #$40
   294  5628 c51c               	cmp d7
   295  562a f003               	beq +
   296                          @nx2:
   297  562c 4c8f55             	jmp @nx
   298                          +	; found: remember it
   299  562f d422d420           	+PUSH32 a0
   300  5633 d426d424           	+PUSH32 a1
   301  5637 a908008518a90000...	+LDI32 8,d6
   302  5641 20b43a             	jsr newvar
   303  5644 68852868852a       	+POP32 a2
   304  564a 688520688522       	+POP32 a0
   305  5650 a520               	lda a0
   306  5652 8724               	sta [a1]
   307  5654 a00200             	ldy #2
   308  5657 a522               	lda a0+2
   309  5659 9724               	sta [a1],y
   310  565b c8                 	iny
   311  565c c8                 	iny
   312  565d a528               	lda a2
   313  565f 9724               	sta [a1],y
   314  5661 c8                 	iny
   315  5662 c8                 	iny
   316  5663 a52a               	lda a2+2
   317  5665 9724               	sta [a1],y
   318  5667 68851c68851e       	+POP32 d7
   319  566d 68851868851a       	+POP32 d6
   320  5673 60                 	rts
   321                          
   322                          ; FNname[(arg, ...)]: a user function
   323                          fn_user:
   324  5674 20ec38             	jsr getname
   325  5677 a51c               	lda d7
   326  5679 094000             	ora #$40
   327  567c 851c               	sta d7
   328  567e a90100             	lda #1
   329  5681 801a               	bra df_uc
   330                          
   331                          ; PROCname[(arg, ...)]: run a procedure
   332                          st_proc:
   333  5683 20ec38             	jsr getname
   334  5686 a51c               	lda d7
   335  5688 c90300             	cmp #K_FLT			; no suffix
   336  568b f006               	beq +
   337  568d a900004c691f       	+ERROR E_SN
   338  5693 a94500             +	lda #$40+K_PROC
   339  5696 851c               	sta d7
   340  5698 641e               	stz d7+2
   341  569a a90200             	lda #2
   342                          df_uc:
   343  569d 8514               	sta d5
   344  569f 6416               	stz d5+2
   345                          	; fall into ucall
   346                          
   347                          ; call FN/PROC D_NAME (kind D7, $40 set; D5 = 1 FN, 2 PROC), A5 at its arguments
   348                          ucall:
   349  56a1 d414               	pei (d5)
   350  56a3 201655             	jsr udef			; -> A1
   351  56a6 68                 	pla
   352  56a7 8514               	sta d5
   353  56a9 3b                 	tsc				; the frame
   354  56aa 38                 	sec
   355  56ab e98802             	sbc #FN_XSIZE
   356  56ae 1b                 	tcs
   357  56af 20d659             	jsr df_setfp
   358  56b2 a0d001             	ldy #FN_TYPE
   359  56b5 a514               	lda d5
   360  56b7 9780               	sta [df_fp],y
   361  56b9 a00400             	ldy #FN_CNT
   362  56bc a90000             	lda #0
   363  56bf 9780               	sta [df_fp],y
   364  56c1 a51c               	lda d7
   365  56c3 293f00             	and #$3f
   366  56c6 a00600             	ldy #FN_KIND
   367  56c9 9780               	sta [df_fp],y
   368  56cb a23400             	ldx #a5
   369  56ce a00800             	ldy #FN_CALLER
   370  56d1 20005a             	jsr df_putl
   371  56d4 a00400             	ldy #4
   372  56d7 b724               	lda [a1],y
   373  56d9 8540               	sta t0
   374  56db c8                 	iny
   375  56dc c8                 	iny
   376  56dd b724               	lda [a1],y
   377  56df 8542               	sta t0+2
   378  56e1 a24000             	ldx #t0
   379  56e4 a0d401             	ldy #FN_LINE
   380  56e7 20005a             	jsr df_putl
   381  56ea a724               	lda [a1]			; the definition
   382  56ec 8534               	sta a5
   383  56ee a00200             	ldy #2
   384  56f1 b724               	lda [a1],y
   385  56f3 8536               	sta a5+2
   386                          	; the parameter names
   387  56f5 209f5a             	jsr df_peek
   388  56f8 c92800             	cmp #'('
   389  56fb d064               	bne @np
   390  56fd e634d002e636       	+INC32 a5
   391                          @pl:
   392  5703 20e459             	jsr df_cnt
   393  5706 c90800             	cmp #FN_MAX
   394  5709 b078               	bcs @sn
   395  570b 20ec38             	jsr getname
   396  570e 20d659             	jsr df_setfp
   397  5711 20e459             	jsr df_cnt
   398  5714 20ea59             	jsr df_ent			; A0 = the entry
   399  5717 a05e00b738         	+LDD D_NAMELEN
   400  571c eb                 	xba				; kind.b, namelen.b
   401  571d 051c               	ora d7
   402  571f a00400             	ldy #4
   403  5722 9720               	sta [a0],y
   404  5724 a05e00b738         	+LDD D_NAMELEN			; the name (padded to even: the pad is before the data)
   405  5729 18                 	clc
   406  572a 696000             	adc #D_NAME
   407  572d 858e               	sta df_t
   408  572f 18                 	clc
   409  5730 a520               	lda a0
   410  5732 69a6ff             	adc #6-D_NAME
   411  5735 852c               	sta a3
   412  5737 642e               	stz a3+2
   413  5739 a06000             	ldy #D_NAME
   414  573c b738               -	lda [a6],y
   415  573e 972c               	sta [a3],y
   416  5740 c8                 	iny
   417  5741 c8                 	iny
   418  5742 c48e               	cpy df_t
   419  5744 90f6               	bcc -
   420  5746 20e459             	jsr df_cnt
   421  5749 1a                 	inc
   422  574a 9780               	sta [df_fp],y
   423  574c 209f5a             	jsr df_peek
   424  574f aa                 	tax
   425  5750 e634d002e636       	+INC32 a5
   426  5756 8a                 	txa
   427  5757 c92c00             	cmp #','
   428  575a f0a7               	beq @pl
   429  575c c92900             	cmp #')'
   430  575f d022               	bne @sn
   431                          @np:
   432  5761 a0d201             	ldy #FN_MULTI
   433  5764 a90000             	lda #0
   434  5767 9780               	sta [df_fp],y
   435  5769 209f5a             	jsr df_peek
   436  576c c93d00             	cmp #'='
   437  576f d01e               	bne @mul
   438  5771 a0d001             	ldy #FN_TYPE
   439  5774 b780               	lda [df_fp],y
   440  5776 c90200             	cmp #2
   441  5779 f008               	beq @sn
   442  577b e634d002e636       	+INC32 a5
   443  5781 8014               	bra @ex
   444                          @sn:
   445  5783 a900004c691f       	+ERROR E_SN
   446                          @tm:
   447  5789 a903004c691f       	+ERROR E_TM
   448                          @mul:
   449  578f a90100             	lda #1				; the body starts after the DEF statement
   450  5792 a0d201             	ldy #FN_MULTI
   451  5795 9780               	sta [df_fp],y
   452                          @ex:
   453  5797 a23400             	ldx #a5
   454  579a a00c00             	ldy #FN_EXPR
   455  579d 20005a             	jsr df_putl
   456                          	; the arguments, worked out where the function is used
   457  57a0 a23400             	ldx #a5
   458  57a3 a00800             	ldy #FN_CALLER
   459  57a6 200b5a             	jsr df_getl
   460  57a9 20e459             	jsr df_cnt
   461  57ac d003               	bne +
   462  57ae 4c3658             	jmp @go
   463  57b1 a92800850020fe0f   +	+EXPECT '('
   464  57b9 a90000             	lda #0
   465                          @al:
   466  57bc 48                 	pha				; the argument's number
   467  57bd 20713f             	jsr eval
   468  57c0 20d159             	jsr df_setfp2
   469  57c3 a301               	lda 1,s
   470  57c5 20ea59             	jsr df_ent			; A0 = the parameter
   471  57c8 a00400             	ldy #4
   472  57cb b720               	lda [a0],y
   473  57cd 29ff00             	and #$00ff
   474  57d0 851c               	sta d7
   475  57d2 641e               	stz d7+2
   476  57d4 20773a             	jsr vardata			; A1 = the parameter's data
   477  57d7 a90000             	lda #0				; (a fresh parameter: nothing to free)
   478  57da a00600             	ldy #6
   479  57dd 9724               -	sta [a1],y
   480  57df 88                 	dey
   481  57e0 88                 	dey
   482  57e1 10fa               	bpl -
   483  57e3 a51c               	lda d7
   484  57e5 c90400             	cmp #K_STR
   485  57e8 d029               	bne @an
   486  57ea a08000b738         	+LDD D_VA
   487  57ef c90300             	cmp #T_STR
   488  57f2 d095               	bne @tm
   489  57f4 38                 	sec				; strings are passed as they are
   490  57f5 a524               	lda a1
   491  57f7 e98400             	sbc #D_VA+4
   492  57fa 852c               	sta a3
   493  57fc a526               	lda a1+2
   494  57fe e90000             	sbc #0
   495  5801 852e               	sta a3+2
   496  5803 a08400             	ldy #D_VA+4
   497  5806 b738               -	lda [a6],y
   498  5808 972c               	sta [a3],y
   499  580a c8                 	iny
   500  580b c8                 	iny
   501  580c c08c00             	cpy #D_VA+12
   502  580f d0f5               	bne -
   503  5811 8003               	bra @ad
   504                          @an:
   505  5813 20743e             	jsr assign
   506                          @ad:
   507  5816 20d159             	jsr df_setfp2
   508  5819 68                 	pla
   509  581a 1a                 	inc
   510  581b a00400             	ldy #FN_CNT
   511  581e d780               	cmp [df_fp],y
   512  5820 f00c               	beq @ae
   513  5822 48                 	pha
   514  5823 a92c00850020fe0f   	+EXPECT ','
   515  582b 68                 	pla
   516  582c 808e               	bra @al
   517                          @ae:
   518  582e a92900850020fe0f   	+EXPECT ')'
   519                          @go:
   520  5836 20d659             	jsr df_setfp
   521  5839 a01407b7388540c8...	+LDD32 D_FNFRAME,t0
   522  5846 a24000             	ldx #t0
   523  5849 a00000             	ldy #FN_PREV
   524  584c 20005a             	jsr df_putl
   525  584f a01407a5809738c8...	+STD32 df_fp,D_FNFRAME
   526  585c a23400             	ldx #a5
   527  585f a00800             	ldy #FN_CALLER
   528  5862 20005a             	jsr df_putl
   529  5865 a0d201             	ldy #FN_MULTI
   530  5868 b780               	lda [df_fp],y
   531  586a d01c               	bne @body
   532                          	; one line: the expression
   533  586c a23400             	ldx #a5
   534  586f a00c00             	ldy #FN_EXPR
   535  5872 200b5a             	jsr df_getl
   536  5875 20713f             	jsr eval
   537  5878 209f5a             	jsr df_peek			; the definition has to end there
   538  587b f008               	beq +
   539  587d c93a00             	cmp #':'
   540  5880 f003               	beq +
   541  5882 82fefe             	brl @sn
   542  5885 82a700             +	brl @end
   543                          @body:
   544                          	; run the body like a program, until RETURN value or END PROC
   545  5888 a90000             	lda #0
   546  588b 20505a             	jsr df_xfer			; save the caller's state
   547  588e 203029             	jsr pushframe
   548  5891 a90500             	lda #F_CALL
   549  5894 a00000             	ldy #FR_TYPE
   550  5897 9720               	sta [a0],y
   551  5899 20d659             	jsr df_setfp
   552  589c a06007a5809738c8...	+STD32 df_fp,D_CALLFR
   553  58a9 a22000             	ldx #D_TMPPTR			; the caller's temporaries stay put
   554  58ac a05807             	ldy #D_TMPBASE
   555  58af 20165a             	jsr df_dd
   556  58b2 a21c00             	ldx #D_STRTOP			; and so do the strings it can see
   557  58b5 a05c07             	ldy #D_GCFLOOR
   558  58b8 20165a             	jsr df_dd
   559  58bb a24000             	ldx #t0
   560  58be a0d401             	ldy #FN_LINE
   561  58c1 200b5a             	jsr df_getl
   562  58c4 a02800a5409738c8...	+STD32 t0,D_CURLIN
   563  58d1 a23400             	ldx #a5
   564  58d4 a00c00             	ldy #FN_EXPR
   565  58d7 200b5a             	jsr df_getl
   566  58da a05800e220a90097...	+CLRDB D_SLIF
   567  58e5 20c159             	jsr @run			; comes back at RETURN value / END PROC
   568  58e8 20d659             	jsr df_setfp
   569  58eb a90100             	lda #1
   570  58ee 20505a             	jsr df_xfer			; and put it back
   571                          	; string parameters given new values in the body own heap blocks: let them go
   572  58f1 a00400             	ldy #FN_CNT
   573  58f4 b780               	lda [df_fp],y
   574  58f6 850c               	sta d3
   575  58f8 18                 	clc
   576  58f9 a580               	lda df_fp
   577  58fb 691000             	adc #FN_ENT
   578  58fe 8520               	sta a0
   579  5900 6422               	stz a0+2
   580                          @fp:
   581  5902 c60c               	dec d3
   582  5904 3029               	bmi @end
   583  5906 a00400             	ldy #4
   584  5909 b720               	lda [a0],y
   585  590b 29ff00             	and #$00ff
   586  590e c90400             	cmp #K_STR
   587  5911 d012               	bne @fx
   588  5913 d40c               	pei (d3)
   589  5915 d420               	pei (a0)
   590  5917 20773a             	jsr vardata
   591  591a 209981             	jsr freestr
   592  591d 68                 	pla
   593  591e 8520               	sta a0
   594  5920 6422               	stz a0+2
   595  5922 68                 	pla
   596  5923 850c               	sta d3
   597                          @fx:
   598  5925 18                 	clc
   599  5926 a520               	lda a0
   600  5928 693800             	adc #FN_ESIZE
   601  592b 8520               	sta a0
   602  592d 80d3               	bra @fp
   603                          @end:
   604  592f 20d659             	jsr df_setfp
   605  5932 a24000             	ldx #t0
   606  5935 a00000             	ldy #FN_PREV
   607  5938 200b5a             	jsr df_getl
   608  593b a01407a5409738c8...	+STD32 t0,D_FNFRAME
   609  5948 a23400             	ldx #a5
   610  594b a00800             	ldy #FN_CALLER
   611  594e 200b5a             	jsr df_getl
   612  5951 a00600             	ldy #FN_KIND
   613  5954 b780               	lda [df_fp],y
   614  5956 851c               	sta d7
   615  5958 641e               	stz d7+2
   616  595a a0d001             	ldy #FN_TYPE
   617  595d b780               	lda [df_fp],y
   618  595f 8514               	sta d5
   619  5961 6416               	stz d5+2
   620  5963 3b                 	tsc				; drop the frame
   621  5964 18                 	clc
   622  5965 698802             	adc #FN_XSIZE
   623  5968 1b                 	tcs
   624  5969 a514               	lda d5
   625  596b c90200             	cmp #2
   626  596e f04a               	beq @rts			; a PROC gives nothing back
   627                          	; the result as the function's type
   628  5970 a08000b738         	+LDD D_VA
   629  5975 a61c               	ldx d7
   630  5977 e00400             	cpx #K_STR
   631  597a d006               	bne @rn
   632  597c c90300             	cmp #T_STR
   633  597f d03a               	bne @tm2
   634  5981 60                 	rts
   635                          @rn:
   636  5982 c90300             	cmp #T_STR
   637  5985 f034               	beq @tm2
   638  5987 18a5386980008520...	+LEAD D_VA,a0
   639  5996 a51c               	lda d7
   640  5998 c90300             	cmp #K_FLT
   641  599b d003               	bne +
   642  599d 4cea78             	jmp toflt
   643  59a0 d41c               +	pei (d7)
   644  59a2 209278             	jsr toint
   645  59a5 68                 	pla
   646  59a6 c90100             	cmp #K_INT
   647  59a9 d00f               	bne @rts
   648  59ab a90000             	lda #0				; 32 bits
   649  59ae a606               	ldx d1+2
   650  59b0 1001               	bpl +
   651  59b2 3a                 	dec
   652  59b3 8500               +	sta d0
   653  59b5 8502               	sta d0+2
   654  59b7 4c5f84             	jmp setint
   655                          @rts:
   656  59ba 60                 	rts
   657                          @tm2:
   658  59bb a903004c691f       	+ERROR E_TM
   659                          @run:
   660  59c1 3b                 	tsc				; each statement in the body starts from here
   661  59c2 a05407             	ldy #D_STMTSP
   662  59c5 9738               	sta [a6],y
   663  59c7 c8                 	iny
   664  59c8 c8                 	iny
   665  59c9 a90000             	lda #0
   666  59cc 9738               	sta [a6],y
   667  59ce 4c851c             	jmp newstmt
   668                          
   669                          ; df_fp = the frame of the call being set up: called from ucall with nothing else on the
   670                          ; stack (df_setfp), or with one word on it (df_setfp2)
   671                          df_setfp2:
   672  59d1 a90500             	lda #5
   673  59d4 8003               	bra +
   674                          df_setfp:
   675  59d6 a90300             	lda #3
   676  59d9 8580               +	sta df_fp
   677  59db 3b                 	tsc
   678  59dc 18                 	clc
   679  59dd 6580               	adc df_fp
   680  59df 8580               	sta df_fp
   681  59e1 6482               	stz df_fp+2
   682  59e3 60                 	rts
   683                          
   684                          ; A = FN_CNT of the frame at df_fp (Z set if 0; Y = FN_CNT)
   685                          df_cnt:
   686  59e4 a00400             	ldy #FN_CNT
   687  59e7 b780               	lda [df_fp],y
   688  59e9 60                 	rts
   689                          
   690                          ; A = a parameter's number -> A0 = its entry in the frame at df_fp
   691                          df_ent:
   692  59ea 0a                 	asl
   693  59eb 0a                 	asl
   694  59ec 0a                 	asl
   695  59ed 858e               	sta df_t			; * 8
   696  59ef 0a                 	asl
   697  59f0 0a                 	asl
   698  59f1 0a                 	asl				; * 64
   699  59f2 38                 	sec
   700  59f3 e58e               	sbc df_t			; * 56
   701  59f5 18                 	clc
   702  59f6 691000             	adc #FN_ENT
   703  59f9 6580               	adc df_fp
   704  59fb 8520               	sta a0
   705  59fd 6422               	stz a0+2
   706  59ff 60                 	rts
   707                          
   708                          ; the long at frame offset Y = the direct page long at X / the other way round
   709                          df_putl:
   710  5a00 b500               	lda 0,x
   711  5a02 9780               	sta [df_fp],y
   712  5a04 c8                 	iny
   713  5a05 c8                 	iny
   714  5a06 b502               	lda 2,x
   715  5a08 9780               	sta [df_fp],y
   716  5a0a 60                 	rts
   717                          df_getl:
   718  5a0b b780               	lda [df_fp],y
   719  5a0d 9500               	sta 0,x
   720  5a0f c8                 	iny
   721  5a10 c8                 	iny
   722  5a11 b780               	lda [df_fp],y
   723  5a13 9502               	sta 2,x
   724  5a15 60                 	rts
   725                          
   726                          ; the long at D_x(A6) (X = x) to D_y(A6) (Y = y)
   727                          df_dd:
   728  5a16 848e               	sty df_t
   729  5a18 9b                 	txy
   730  5a19 b738               	lda [a6],y
   731  5a1b aa                 	tax
   732  5a1c c8                 	iny
   733  5a1d c8                 	iny
   734  5a1e b738               	lda [a6],y
   735  5a20 a48e               	ldy df_t
   736  5a22 c8                 	iny
   737  5a23 c8                 	iny
   738  5a24 9738               	sta [a6],y
   739  5a26 88                 	dey
   740  5a27 88                 	dey
   741  5a28 8a                 	txa
   742  5a29 9738               	sta [a6],y
   743  5a2b 60                 	rts
   744                          
   745                          ; what a multi-line call saves: D_xxx offset, frame offset, bytes
   746                          df_xtab:
   747  5a2c 2800d8010800       	!word D_CURLIN, FN_SCURL, 8	; D_CURLIN, D_STMT
   748  5a32 5407e0011000       	!word D_STMTSP, FN_SSP, 16	; D_STMTSP, D_TMPBASE, D_GCFLOOR, D_CALLFR
   749  5a38 5800f0010100       	!word D_SLIF, FN_SSLIF, 1
   750  5a3e 4800f4013800       	!word 72, FN_SAVE1, 56
   751  5a44 c0002c023000       	!word D_SWVAL, FN_SAVE2, 48
   752  5a4a 18075c022c00       	!word D_UFMT, FN_SAVE3, 44
   753                          df_xend:
   754                          
   755                          ; A = 0: copy the caller's state (df_xtab) into the frame at df_fp; A <> 0: put it back
   756                          df_xfer:
   757  5a50 858c               	sta df_dir
   758  5a52 a20000             	ldx #0
   759                          @e:
   760  5a55 18                 	clc
   761  5a56 a538               	lda a6
   762  5a58 7d2c5a             	adc df_xtab,x
   763  5a5b 8584               	sta df_src
   764  5a5d a53a               	lda a6+2
   765  5a5f 690000             	adc #0
   766  5a62 8586               	sta df_src+2
   767  5a64 18                 	clc
   768  5a65 a580               	lda df_fp
   769  5a67 7d2e5a             	adc df_xtab+2,x
   770  5a6a 8588               	sta df_dst
   771  5a6c 648a               	stz df_dst+2
   772  5a6e a58c               	lda df_dir
   773  5a70 f010               	beq @c
   774  5a72 a584               	lda df_src			; the other way round
   775  5a74 a488               	ldy df_dst
   776  5a76 8588               	sta df_dst
   777  5a78 8484               	sty df_src
   778  5a7a a586               	lda df_src+2
   779  5a7c a48a               	ldy df_dst+2
   780  5a7e 858a               	sta df_dst+2
   781  5a80 8486               	sty df_src+2
   782                          @c:
   783  5a82 bc305a             	ldy df_xtab+4,x
   784  5a85 e220               	+A8
   785  5a87 88                 -	dey
   786  5a88 b784               	lda [df_src],y
   787  5a8a 9788               	sta [df_dst],y
   788  5a8c c00000             	cpy #0
   789  5a8f d0f6               	bne -
   790  5a91 c220               	+A16
   791  5a93 8a                 	txa
   792  5a94 18                 	clc
   793  5a95 690600             	adc #6
   794  5a98 aa                 	tax
   795  5a99 e02400             	cpx #df_xend-df_xtab
   796  5a9c d0b7               	bne @e
   797  5a9e 60                 	rts
   798                          
   799                          ; peek, with A = the character (high byte 0, Z set if it's 0)
   800                          df_peek:
   801  5a9f 20ed0f             	jsr peek
   802  5aa2 a500               	lda d0
   803  5aa4 29ff00             	and #$00ff
   804  5aa7 60                 	rts
   805                          
   806                          ; peeka0, the same way
   807                          df_pk0:
   808  5aa8 20ed10             	jsr peeka0
   809  5aab a500               	lda d0
   810  5aad 29ff00             	and #$00ff
   811  5ab0 60                 	rts
   812                          
   813                          ; ---------------------------------------------------------------- SWAP, MID$ =
   814                          
   815                          ; SWAP var, var (the same type)
   816                          st_swap:
   817  5ab1 20d93c             	jsr target
   818  5ab4 d426d424           	+PUSH32 a1
   819  5ab8 d41c               	pei (d7)
   820  5aba a92c00850020fe0f   	+EXPECT ','
   821  5ac2 20d93c             	jsr target
   822  5ac5 68                 	pla
   823  5ac6 8518               	sta d6
   824  5ac8 68852868852a       	+POP32 a2
   825  5ace a518               	lda d6
   826  5ad0 c51c               	cmp d7
   827  5ad2 d07c               	bne @tm
   828  5ad4 a61c               	ldx d7
   829  5ad6 bd973a             	lda ksize,x
   830  5ad9 29ff00             	and #$00ff
   831  5adc aa                 	tax
   832  5add a00000             	ldy #0
   833                          @s:
   834  5ae0 b724               	lda [a1],y
   835  5ae2 48                 	pha
   836  5ae3 b728               	lda [a2],y
   837  5ae5 9724               	sta [a1],y
   838  5ae7 68                 	pla
   839  5ae8 9728               	sta [a2],y
   840  5aea c8                 	iny
   841  5aeb c8                 	iny
   842  5aec ca                 	dex
   843  5aed ca                 	dex
   844  5aee d0f0               	bne @s
   845  5af0 a51c               	lda d7
   846  5af2 c90400             	cmp #K_STR
   847  5af5 d058               	bne @r
   848                          	; the heap blocks know who owns them
   849  5af7 a5248520a5268522   	+MOV32 a1,a0
   850  5aff a528852ca52a852e   	+MOV32 a2,a3
   851  5b07 201a5b             	jsr @own
   852  5b0a a5288520a52a8522   	+MOV32 a2,a0
   853  5b12 a524852ca526852e   	+MOV32 a1,a3
   854                          @own:					; A0 now holds what A3 had
   855  5b1a a720               	lda [a0]
   856  5b1c 8530               	sta a4
   857  5b1e a00200             	ldy #2
   858  5b21 b720               	lda [a0],y
   859  5b23 8532               	sta a4+2
   860  5b25 0530               	ora a4
   861  5b27 f026               	beq @r
   862  5b29 38a530e908008530...	+SUBI32 8,a4
   863  5b38 a730               	lda [a4]
   864  5b3a c52c               	cmp a3
   865  5b3c d011               	bne @r
   866  5b3e a00200             	ldy #2
   867  5b41 b730               	lda [a4],y
   868  5b43 c52e               	cmp a3+2
   869  5b45 d008               	bne @r
   870  5b47 a520               	lda a0
   871  5b49 8730               	sta [a4]
   872  5b4b a522               	lda a0+2
   873  5b4d 9730               	sta [a4],y
   874                          @r:
   875  5b4f 60                 	rts
   876                          @tm:
   877  5b50 a903004c691f       	+ERROR E_TM
   878                          
   879                          ; evalint, which has to fit in 32 bits (D0 = 0) -> D1
   880                          df_eint:
   881  5b56 20c883             	jsr evalint
   882  5b59 a5000502           	+TST32 d0
   883  5b5d d001               	bne df_fc
   884  5b5f 60                 	rts
   885                          df_fc:
   886  5b60 a906004c691f       	+ERROR E_FC
   887                          
   888                          ; MID$(var$, start [, n]) = string: replace characters (the length doesn't change)
   889                          st_midset:
   890  5b66 a92800850020fe0f   	+EXPECT '('
   891  5b6e 20d93c             	jsr target
   892  5b71 a51c               	lda d7
   893  5b73 c90400             	cmp #K_STR
   894  5b76 f006               	beq +
   895  5b78 a903004c691f       	+ERROR E_TM
   896  5b7e d426d424           +	+PUSH32 a1
   897  5b82 a92c00850020fe0f   	+EXPECT ','
   898  5b8a 20565b             	jsr df_eint
   899  5b8d a5040506           	+TST32 d1
   900  5b91 f0cd               	beq df_fc
   901  5b93 d406d404           	+PUSH32 d1
   902  5b97 a9ffff8504a90000...	+LDI32 65535,d1
   903  5ba1 209f5a             	jsr df_peek
   904  5ba4 c92c00             	cmp #','
   905  5ba7 d009               	bne @nn
   906  5ba9 e634d002e636       	+INC32 a5
   907  5baf 20565b             	jsr df_eint
   908                          @nn:
   909  5bb2 d406d404           	+PUSH32 d1
   910  5bb6 a92900850020fe0f   	+EXPECT ')'
   911  5bbe a93d00850020fe0f   	+EXPECT '='
   912  5bc6 20b783             	jsr evalstr
   913  5bc9 68850868850a       	+POP32 d2			; n
   914  5bcf 688504688506       	+POP32 d1			; start
   915  5bd5 688524688526       	+POP32 a1			; the variable
   916  5bdb a00400             	ldy #4				; its length
   917  5bde b724               	lda [a1],y
   918  5be0 850c               	sta d3
   919  5be2 c8                 	iny
   920  5be3 c8                 	iny
   921  5be4 b724               	lda [a1],y
   922  5be6 850e               	sta d3+2
   923  5be8 a50ec506d004a50c...	+CMP32 d1,d3
   924  5bf2 b003               	bcs +
   925  5bf4 4c605b             	jmp df_fc
   926  5bf7 38a50ce504850ca5...+	+SUB32 d1,d3
   927  5c04 e60cd002e60e       	+INC32 d3			; room from start to the end
   928  5c0a a08800b7388500c8...	+LDD32 D_VA+8,d0
   929  5c17 a502c50ad004a500...	+CMP32 d2,d0
   930  5c21 9008               	bcc +
   931  5c23 a5088500a50a8502   	+MOV32 d2,d0
   932  5c2b a502c50ed004a500...+	+CMP32 d3,d0
   933  5c35 9008               	bcc +
   934  5c37 a50c8500a50e8502   	+MOV32 d3,d0
   935  5c3f a724               +	lda [a1]
   936  5c41 18                 	clc
   937  5c42 6504               	adc d1
   938  5c44 aa                 	tax
   939  5c45 a00200             	ldy #2
   940  5c48 b724               	lda [a1],y
   941  5c4a 6506               	adc d1+2
   942  5c4c 8526               	sta a1+2
   943  5c4e 8624               	stx a1
   944  5c50 a524d002c626c624   	+DEC32 a1
   945  5c58 a08400b7388520c8...	+LDD32 D_VA+4,a0
   946  5c65 4c685c             	jmp movebytes
   947                          
   948                          ; copy D0 bytes from A0 to A1, the right way round if they overlap
   949                          movebytes:
   950  5c68 a5000502           	+TST32 d0
   951  5c6c f06d               	beq @r
   952  5c6e a526c522d004a524...	+CMP32 a0,a1
   953  5c78 b003               	bcs +
   954  5c7a 4c547f             	jmp copyb
   955  5c7d f05c               +	beq @r
   956  5c7f 18a52065008520a5...	+ADD32 d0,a0
   957  5c8c 18a52465008524a5...	+ADD32 d0,a1
   958                          @c:					; backwards, up to 32K at a time
   959  5c99 a500               	lda d0
   960  5c9b a602               	ldx d0+2
   961  5c9d f003               	beq +
   962  5c9f a90080             	lda #$8000
   963  5ca2 8590               +	sta df_n
   964  5ca4 38                 	sec
   965  5ca5 a520               	lda a0
   966  5ca7 e590               	sbc df_n
   967  5ca9 8520               	sta a0
   968  5cab b002               	bcs +
   969  5cad c622               	dec a0+2
   970  5caf 38                 +	sec
   971  5cb0 a524               	lda a1
   972  5cb2 e590               	sbc df_n
   973  5cb4 8524               	sta a1
   974  5cb6 b002               	bcs +
   975  5cb8 c626               	dec a1+2
   976  5cba 38                 +	sec
   977  5cbb a500               	lda d0
   978  5cbd e590               	sbc df_n
   979  5cbf 8500               	sta d0
   980  5cc1 b002               	bcs +
   981  5cc3 c602               	dec d0+2
   982  5cc5 a490               +	ldy df_n
   983  5cc7 e220               	+A8
   984  5cc9 88                 -	dey
   985  5cca b720               	lda [a0],y
   986  5ccc 9724               	sta [a1],y
   987  5cce c00000             	cpy #0
   988  5cd1 d0f6               	bne -
   989  5cd3 c220               	+A16
   990  5cd5 a5000502           	+TST32 d0
   991  5cd9 d0be               	bne @c
   992                          @r:
   993  5cdb 60                 	rts
   994                          
   995                          ; ELSEIF reached by running: the end of a THEN part, go past ENDIF
   996                          st_elseif:
   997  5cdc a90100             	lda #1
   998  5cdf 8518               	sta d6
   999  5ce1 641a               	stz d6+2
  1000  5ce3 4c632b             	jmp skipblock
  1001                          
  1002                          ; ---------------------------------------------------------------- ON ERROR, RESUME, ERROR
  1003                          
  1004                          ; ON ERROR GOTO line (0 = off)
  1005                          st_onerror:
  1006  5ce6 e634d002e636       	+INC32 a5
  1007  5cec 209f5a             	jsr df_peek
  1008  5cef c98800             	cmp #TK_GOTO
  1009  5cf2 d04a               	bne @sn
  1010  5cf4 e634d002e636       	+INC32 a5
  1011  5cfa 202e06             	jsr jumpline
  1012  5cfd a5000502           	+TST32 d0
  1013  5d01 f01a               	beq @off
  1014  5d03 a00807a5009738c8...	+STD32 d0,D_ONERR
  1015  5d10 a9ff00             	lda #$ff
  1016  5d13 a02e07e2209738c2...	+STDB D_ONERRF
  1017  5d1c 60                 	rts
  1018                          @off:
  1019  5d1d a02e07e220a90097...	+CLRDB D_ONERRF
  1020  5d28 a02f07b73829ff00   	+LDDB D_INERR
  1021  5d30 f00b               	beq @r
  1022                          	; inside the handler: stop with the error after all
  1023  5d32 20445d             	jsr df_rsm
  1024  5d35 a02c07b738         	+LDD D_ERRCODE
  1025  5d3a 4c691f             	jmp error
  1026                          @r:
  1027  5d3d 60                 	rts
  1028                          @sn:
  1029  5d3e a900004c691f       	+ERROR E_SN
  1030                          
  1031                          ; leave the handler: back in the line of the error -> A0 = its statement
  1032                          df_rsm:
  1033  5d44 a02f07e220a90097...	+CLRDB D_INERR
  1034  5d4f a20c07             	ldx #D_ERRLIN
  1035  5d52 a02800             	ldy #D_CURLIN
  1036  5d55 20165a             	jsr df_dd
  1037  5d58 a01007b7388520c8...	+LDD32 D_ERRSTMT,a0
  1038  5d65 60                 	rts
  1039                          
  1040                          ; RESUME [0 | NEXT | line]
  1041                          st_resume:
  1042  5d66 a02f07b73829ff00   	+LDDB D_INERR
  1043  5d6e f04c               	beq @rw
  1044  5d70 209f5a             	jsr df_peek
  1045  5d73 f026               	beq @same
  1046  5d75 c93a00             	cmp #':'
  1047  5d78 f021               	beq @same
  1048  5d7a c9a200             	cmp #TK_ELSE
  1049  5d7d f01c               	beq @same
  1050  5d7f c98200             	cmp #TK_NEXT
  1051  5d82 f01c               	beq @next
  1052  5d84 202e06             	jsr jumpline
  1053  5d87 a5000502           	+TST32 d0
  1054  5d8b f00e               	beq @same
  1055  5d8d a02f07e220a90097...	+CLRDB D_INERR
  1056  5d98 4c541f             	jmp goline
  1057                          @same:
  1058  5d9b 20445d             	jsr df_rsm
  1059  5d9e 8006               	bra @go
  1060                          @next:
  1061  5da0 20445d             	jsr df_rsm
  1062  5da3 205e10             	jsr skipstmt
  1063                          @go:
  1064  5da6 a5208534a5228536   	+MOV32 a0,a5
  1065  5dae a05800e220a90097...	+CLRDB D_SLIF
  1066  5db9 4c851c             	jmp newstmt
  1067                          @rw:
  1068  5dbc a916004c691f       	+ERROR E_RW
  1069                          
  1070                          ; ERROR n: cause error n (1-255)
  1071                          st_error:
  1072  5dc2 a0fc01             	ldy #D_PMWHAT			; ERROR 41 has no range to show
  1073  5dc5 a90000             	lda #0
  1074  5dc8 9738               	sta [a6],y
  1075  5dca c8                 	iny
  1076  5dcb c8                 	iny
  1077  5dcc 9738               	sta [a6],y
  1078  5dce 20565b             	jsr df_eint
  1079  5dd1 a506               	lda d1+2
  1080  5dd3 d030               	bne @fc
  1081  5dd5 a504               	lda d1
  1082  5dd7 f02c               	beq @fc
  1083  5dd9 c90001             	cmp #256
  1084  5ddc b027               	bcs @fc
  1085  5dde a20000             	ldx #0
  1086                          @l:
  1087  5de1 bd2124             	lda gwnum,x
  1088  5de4 29ff00             	and #$00ff
  1089  5de7 c504               	cmp d1
  1090  5de9 f016               	beq @e
  1091  5deb e8                 	inx
  1092  5dec e02e00             	cpx #E_LAST+1
  1093  5def 90f0               	bcc @l
  1094  5df1 a02407a5049738c8...	+STD32 d1,D_ERRNUM
  1095  5dfe a21700             	ldx #E_UP
  1096                          @e:
  1097  5e01 8a                 	txa
  1098  5e02 4c691f             	jmp error
  1099                          @fc:
  1100  5e05 4c605b             	jmp df_fc
  1101                          
  1102                          fn_err:
  1103  5e08 a02407             	ldy #D_ERRNUM
  1104  5e0b 8003               	bra +
  1105                          fn_erl:
  1106  5e0d a02807             	ldy #D_ERRLINE
  1107  5e10 b738               +	lda [a6],y
  1108  5e12 8504               	sta d1
  1109  5e14 c8                 	iny
  1110  5e15 c8                 	iny
  1111  5e16 b738               	lda [a6],y
  1112  5e18 8506               	sta d1+2
  1113  5e1a 64006402           	+CLR32 d0
  1114  5e1e 4c5f84             	jmp setint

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
    24  5e21 e634d002e636       	+INC32 a5
    25  5e27 a0f807b73829ff00   	+LDDB D_FOUT			; (as evalp)
    26  5e2f 48                 	pha
    27  5e30 a0f807e220a90097...	+CLRDB D_FOUT
    28  5e3b 20b783             	jsr evalstr
    29  5e3e 68                 	pla
    30  5e3f a0f807e2209738c2...	+STDB D_FOUT
    31  5e48 a08400b7388540c8...	+LDD32 D_VA+4, t0
    32  5e55 a01807a5409738c8...	+STD32 t0, D_UFMT
    33  5e62 a08800b7388540c8...	+LDD32 D_VA+8, t0
    34  5e6f a01c07a5409738c8...	+STD32 t0, D_UFLEN
    35  5e7c a5400542           	+TST32 t0
    36  5e80 d006               	bne +
    37  5e82 a906004c691f       	+ERROR E_FC
    38  5e88 a02007a900009738...+	+CLRD32 D_UPOS
    39  5e94 a03007e220a90097...	+CLRDB D_UNL
    40  5e9f 20405f             	jsr us_peek
    41  5ea2 c93b00             	cmp #';'
    42  5ea5 f00b               	beq @s
    43  5ea7 c92c00             	cmp #','
    44  5eaa f006               	beq @s
    45  5eac a900004c691f       	+ERROR E_SN
    46                          @s:
    47  5eb2 e634d002e636       	+INC32 a5
    48                          @item:
    49  5eb8 20405f             	jsr us_peek
    50  5ebb f06a               	beq @fin
    51  5ebd c93a00             	cmp #':'
    52  5ec0 f065               	beq @fin
    53  5ec2 c9a200             	cmp #TK_ELSE
    54  5ec5 f060               	beq @fin
    55  5ec7 a90100             	lda #1				; print up to the next field, going round if need be
    56  5eca 8500               	sta d0
    57  5ecc 20525f             	jsr ufield
    58  5ecf 20b732             	jsr evalp
    59  5ed2 a03107b73829ff00   	+LDDB D_UTYPE
    60  5eda c90100             	cmp #1
    61  5edd f00f               	beq @num
    62  5edf a08000b738         	+LDD D_VA
    63  5ee4 c90300             	cmp #T_STR
    64  5ee7 d051               	bne @tm
    65  5ee9 20b561             	jsr ustr
    66  5eec 800d               	bra @sep
    67                          @num:
    68  5eee a08000b738         	+LDD D_VA
    69  5ef3 c90300             	cmp #T_STR
    70  5ef6 f042               	beq @tm
    71  5ef8 203362             	jsr unum
    72                          @sep:
    73  5efb a03007e220a90097...	+CLRDB D_UNL
    74  5f06 20405f             	jsr us_peek
    75  5f09 c93b00             	cmp #';'
    76  5f0c f005               	beq @more
    77  5f0e c92c00             	cmp #','
    78  5f11 d014               	bne @fin
    79                          @more:
    80  5f13 e634d002e636       	+INC32 a5
    81  5f19 a9ff00             	lda #$ff
    82  5f1c a03007e2209738c2...	+STDB D_UNL
    83  5f25 8091               	bra @item
    84                          @fin:
    85  5f27 6400               	stz d0				; the text after the last field
    86  5f29 20525f             	jsr ufield
    87  5f2c a03007b73829ff00   	+LDDB D_UNL
    88  5f34 d003               	bne @r
    89  5f36 20330e             	jsr crlf
    90                          @r:
    91  5f39 60                 	rts
    92                          @tm:
    93  5f3a a903004c691f       	+ERROR E_TM
    94                          
    95                          ; peek, then A = the character (high byte 0), Z set at the end of the line
    96                          us_peek:
    97  5f40 20ed0f             	jsr peek
    98  5f43 a500               	lda d0
    99  5f45 29ff00             	and #$00ff
   100  5f48 60                 	rts
   101                          
   102                          ; D_UPOS = D_UPOS + 1 -> A (the format is at most 65535 bytes: the high word stays 0)
   103                          us_incpos:
   104  5f49 a02007             	ldy #D_UPOS
   105  5f4c b738               	lda [a6],y
   106  5f4e 1a                 	inc
   107  5f4f 9738               	sta [a6],y
   108  5f51 60                 	rts
   109                          
   110                          ; print the format's text from D_UPOS up to the next field and read that field into D_U...
   111                          ; D0 = 1: go round to the start at the end (there must be a field somewhere); 0: stop at
   112                          ; the end
   113                          ufield:
   114  5f52 a500               	lda d0
   115  5f54 8510               	sta d4
   116  5f56 6414               	stz d5				; went round already
   117  5f58 a01807b7388528c8...	+LDD32 D_UFMT, a2
   118                          @l:
   119  5f65 a02007b738         	+LDD D_UPOS
   120  5f6a 850c               	sta d3
   121  5f6c a01c07             	ldy #D_UFLEN
   122  5f6f d738               	cmp [a6],y
   123  5f71 9018               	bcc @c
   124  5f73 a510               	lda d4
   125  5f75 f052               	beq @none
   126  5f77 a514               	lda d5
   127  5f79 d05a               	bne @fc
   128  5f7b e614               	inc d5
   129  5f7d a02007a900009738...	+CLRD32 D_UPOS
   130  5f89 80da               	bra @l
   131                          @c:
   132  5f8b 18                 	clc				; A0 = the format + D_UPOS
   133  5f8c a528               	lda a2
   134  5f8e 650c               	adc d3
   135  5f90 8520               	sta a0
   136  5f92 a52a               	lda a2+2
   137  5f94 690000             	adc #0
   138  5f97 8522               	sta a0+2
   139  5f99 20f15f             	jsr ustart			; a field here?
   140  5f9c a03107b73829ff00   	+LDDB D_UTYPE
   141  5fa4 d02e               	bne @r
   142  5fa6 a72029ff00         	+GETC a0
   143  5fab c95f00             	cmp #'_'			; _ prints the next character as it is
   144  5fae d00f               	bne @p
   145  5fb0 20495f             	jsr us_incpos
   146  5fb3 a01c07             	ldy #D_UFLEN
   147  5fb6 d738               	cmp [a6],y
   148  5fb8 b0ab               	bcs @l
   149  5fba a00100             	ldy #1
   150  5fbd b720               	lda [a0],y
   151                          @p:
   152  5fbf 8500               	sta d0
   153  5fc1 20960d             	jsr putc
   154  5fc4 20495f             	jsr us_incpos
   155  5fc7 809c               	bra @l
   156                          @none:
   157  5fc9 a03107e220a90097...	+CLRDB D_UTYPE
   158                          @r:
   159  5fd4 60                 	rts
   160                          @fc:
   161  5fd5 a906004c691f       	+ERROR E_FC
   162                          
   163                          ; D_UTYPE = A, D_UPOS = D_UPOS + Y
   164                          us_settype:
   165  5fdb 8482               	sty us_tmp
   166  5fdd a03107e2209738c2...	+STDB D_UTYPE
   167  5fe6 a02007             	ldy #D_UPOS
   168  5fe9 b738               	lda [a6],y
   169  5feb 18                 	clc
   170  5fec 6582               	adc us_tmp
   171  5fee 9738               	sta [a6],y
   172  5ff0 60                 	rts
   173                          
   174                          ; is there a field at A0 (position D_UPOS)? sets D_UTYPE (0 = no) and moves D_UPOS past it
   175                          ; (Y below is the 68000's A3 - A0, us_rem is A1 - A0)
   176                          ustart:
   177  5ff1 a03107e220a90097...	+CLRDB D_UTYPE
   178  5ffc a01c07             	ldy #D_UFLEN
   179  5fff b738               	lda [a6],y
   180  6001 a02007             	ldy #D_UPOS
   181  6004 38                 	sec
   182  6005 f738               	sbc [a6],y
   183  6007 8580               	sta us_rem
   184  6009 a72029ff00         	+GETC a0
   185  600e c92100             	cmp #'!'
   186  6011 d005               	bne @bs
   187  6013 a90200             	lda #2
   188  6016 8008               	bra @one
   189                          @bs:
   190  6018 c92600             	cmp #'&'
   191  601b d008               	bne @bk
   192  601d a90400             	lda #4
   193                          @one:
   194  6020 a00100             	ldy #1
   195  6023 80b6               	bra us_settype
   196                          @bk:
   197  6025 c95c00             	cmp #92				; backslash
   198  6028 d023               	bne @n
   199  602a a00100             	ldy #1
   200                          @bl:
   201  602d 205861             	jsr us_chr
   202  6030 b01a               	bcs @no				; no closing \: just text
   203  6032 c92000             	cmp #' '
   204  6035 d003               	bne @be
   205  6037 c8                 	iny
   206  6038 80f3               	bra @bl
   207                          @be:
   208  603a c95c00             	cmp #92
   209  603d d00d               	bne @no
   210  603f c8                 	iny
   211  6040 98                 	tya
   212  6041 a040079738         	+STD D_UWID
   213  6046 a8                 	tay
   214  6047 a90300             	lda #3
   215  604a 808f               	bra us_settype
   216                          @no:
   217  604c 60                 	rts
   218                          @n:
   219                          	; a number field? + # . $$ ** **$
   220  604d a20c00             	ldx #12
   221  6050 7484               -	stz us_f,x			; UBEF UDIG UDEC UPT UCOMMA UPLUS UTRAIL USTAR UDOLLAR UEXP
   222  6052 ca                 	dex
   223  6053 ca                 	dex
   224  6054 10fa               	bpl -
   225  6056 a00000             	ldy #0
   226  6059 c92b00             	cmp #'+'
   227  605c d00e               	bne @st
   228                          	; + only starts a field if # or . (then #) or $$ or ** follows
   229  605e c8                 	iny
   230  605f 206c61             	jsr us_numahead
   231  6062 b0e8               	bcs @no
   232  6064 a28c00             	ldx #us_plus
   233  6067 206261             	jsr us_setff
   234  606a e684               	inc us_bef
   235                          @st:
   236  606c 20a561             	jsr us_is2star
   237  606f d018               	bne @dl
   238  6071 a28e00             	ldx #us_star
   239  6074 206261             	jsr us_setff
   240  6077 e684               	inc us_bef
   241  6079 e684               	inc us_bef
   242  607b c8                 	iny
   243  607c c8                 	iny
   244  607d 205861             	jsr us_chr
   245  6080 b02c               	bcs @digs
   246  6082 c92400             	cmp #'$'
   247  6085 d027               	bne @digs
   248  6087 8015               	bra @dol1
   249                          @dl:
   250  6089 205861             	jsr us_chr
   251  608c c92400             	cmp #'$'
   252  608f d018               	bne @digs0
   253  6091 c8                 	iny
   254  6092 205861             	jsr us_chr
   255  6095 b0b5               	bcs @no
   256  6097 c92400             	cmp #'$'
   257  609a d0b0               	bne @no
   258  609c e684               	inc us_bef
   259                          @dol1:
   260  609e a28f00             	ldx #us_dollar
   261  60a1 206261             	jsr us_setff
   262  60a4 e684               	inc us_bef
   263  60a6 c8                 	iny
   264  60a7 8005               	bra @digs
   265                          @digs0:
   266                          	; it has to start with # or .#
   267  60a9 206c61             	jsr us_numahead
   268  60ac b09e               	bcs @no
   269                          @digs:
   270  60ae 205861             	jsr us_chr
   271  60b1 9003               	bcc +
   272  60b3 828700             	brl @end
   273  60b6 c92300             +	cmp #'#'
   274  60b9 d007               	bne @cm
   275  60bb e684               	inc us_bef
   276  60bd e686               	inc us_dig
   277  60bf c8                 	iny
   278  60c0 80ec               	bra @digs
   279                          @cm:
   280  60c2 c92c00             	cmp #','
   281  60c5 d00f               	bne @pt
   282  60c7 a584               	lda us_bef			; a comma only counts inside the digits
   283  60c9 f072               	beq @end
   284  60cb a28b00             	ldx #us_comma
   285  60ce 206261             	jsr us_setff
   286  60d1 e684               	inc us_bef
   287  60d3 c8                 	iny
   288  60d4 80d8               	bra @digs
   289                          @pt:
   290  60d6 c92e00             	cmp #'.'
   291  60d9 d016               	bne @ex
   292  60db a28a00             	ldx #us_pt
   293  60de 206261             	jsr us_setff
   294  60e1 c8                 	iny
   295                          @dd:
   296  60e2 205861             	jsr us_chr
   297  60e5 b056               	bcs @end
   298  60e7 c92300             	cmp #'#'
   299  60ea d005               	bne @ex
   300  60ec e688               	inc us_dec
   301  60ee c8                 	iny
   302  60ef 80f1               	bra @dd
   303                          @ex:
   304                          	; ^^^^
   305  60f1 98                 	tya
   306  60f2 18                 	clc
   307  60f3 690400             	adc #4
   308  60f6 c580               	cmp us_rem
   309  60f8 f002               	beq +
   310  60fa b01c               	bcs @tr
   311  60fc bb                 +	tyx
   312  60fd b720               	lda [a0],y
   313  60ff c95e5e             	cmp #'^'+'^'*256
   314  6102 d013               	bne @tr0
   315  6104 c8                 	iny
   316  6105 c8                 	iny
   317  6106 b720               	lda [a0],y
   318  6108 c95e5e             	cmp #'^'+'^'*256
   319  610b d00a               	bne @tr0
   320  610d a29000             	ldx #us_exp
   321  6110 206261             	jsr us_setff
   322  6113 c8                 	iny
   323  6114 c8                 	iny
   324  6115 8001               	bra @tr
   325                          @tr0:
   326  6117 9b                 	txy
   327                          @tr:
   328  6118 205861             	jsr us_chr
   329  611b b020               	bcs @end
   330  611d c92d00             	cmp #'-'
   331  6120 d005               	bne @tp
   332  6122 a90100             	lda #1
   333  6125 800f               	bra @tset
   334                          @tp:
   335  6127 c92b00             	cmp #'+'
   336  612a d011               	bne @end
   337  612c a58c               	lda us_plus
   338  612e 29ff00             	and #$00ff
   339  6131 d00a               	bne @end
   340  6133 a90200             	lda #2
   341                          @tset:
   342  6136 a28d00             	ldx #us_trail
   343  6139 206561             	jsr us_setb
   344  613c c8                 	iny
   345                          @end:
   346  613d a20000             	ldx #0				; the field's description to D_UBEF..D_UEXP
   347  6140 5a                 	phy
   348  6141 a03207             	ldy #D_UBEF
   349  6144 b584               -	lda us_f,x
   350  6146 9738               	sta [a6],y
   351  6148 e8                 	inx
   352  6149 e8                 	inx
   353  614a c8                 	iny
   354  614b c8                 	iny
   355  614c e00e00             	cpx #14
   356  614f d0f3               	bne -
   357  6151 7a                 	ply
   358  6152 a90100             	lda #1
   359  6155 4cdb5f             	jmp us_settype
   360                          
   361                          ; the format byte at A0+Y -> A (carry clear), or carry set at the end of the format
   362                          us_chr:
   363  6158 c480               	cpy us_rem
   364  615a b005               	bcs +
   365  615c b720               	lda [a0],y
   366  615e 29ff00             	and #$00ff
   367  6161 60                 +	rts
   368                          
   369                          ; the byte at direct page X = $ff (us_setff) or A (us_setb)
   370                          us_setff:
   371  6162 a9ff00             	lda #$ff
   372                          us_setb:
   373  6165 e220               	+A8
   374  6167 9500               	sta 0,x
   375  6169 c220               	+A16
   376  616b 60                 	rts
   377                          
   378                          ; does a number field start at A0+Y? (# or .# or $$ or **) carry clear if so. keeps Y
   379                          us_numahead:
   380  616c 5a                 	phy
   381  616d 205861             	jsr us_chr
   382  6170 b02d               	bcs @nah
   383  6172 c92300             	cmp #'#'
   384  6175 f02b               	beq @yes
   385  6177 c92e00             	cmp #'.'
   386  617a d00d               	bne @na2
   387  617c c8                 	iny
   388  617d 205861             	jsr us_chr
   389  6180 b01d               	bcs @nah
   390  6182 c92300             	cmp #'#'
   391  6185 f01b               	beq @yes
   392  6187 8016               	bra @nah
   393                          @na2:
   394  6189 c92400             	cmp #'$'
   395  618c f005               	beq @na3
   396  618e c92a00             	cmp #'*'
   397  6191 d00c               	bne @nah
   398                          @na3:
   399  6193 8582               	sta us_tmp
   400  6195 c8                 	iny
   401  6196 205861             	jsr us_chr
   402  6199 b004               	bcs @nah
   403  619b c582               	cmp us_tmp
   404  619d f003               	beq @yes
   405                          @nah:
   406  619f 7a                 	ply
   407  61a0 38                 	sec
   408  61a1 60                 	rts
   409                          @yes:
   410  61a2 7a                 	ply
   411  61a3 18                 	clc
   412  61a4 60                 	rts
   413                          
   414                          ; ** at A0+Y? Z set if so. keeps Y
   415                          us_is2star:
   416  61a5 98                 	tya
   417  61a6 1a                 	inc
   418  61a7 c580               	cmp us_rem
   419  61a9 b006               	bcs +
   420  61ab b720               	lda [a0],y
   421  61ad c92a2a             	cmp #'*'+'*'*256
   422  61b0 60                 	rts
   423  61b1 a90100             +	lda #1
   424  61b4 60                 	rts
   425                          
   426                          ; print the string VA in the field just read
   427                          ustr:
   428  61b5 a08400b7388520c8...	+LDD32 D_VA+4, a0
   429  61c2 a08800b7388504c8...	+LDD32 D_VA+8, d1
   430  61cf a03107b73829ff00   	+LDDB D_UTYPE
   431  61d7 c90400             	cmp #4
   432  61da d003               	bne +
   433  61dc 4cca0e             	jmp putn			; & all of it
   434  61df a20100             +	ldx #1				; ! one character
   435  61e2 c90200             	cmp #2
   436  61e5 f006               	beq @w
   437  61e7 a04007b738         	+LDD D_UWID
   438  61ec aa                 	tax
   439                          @w:
   440  61ed 8608               	stx d2
   441  61ef 640a               	stz d2+2
   442  61f1 a50ac506d004a508...	+CMP32 d1, d2			; D1 <= D2: all of it
   443  61fb b008               	bcs @p
   444  61fd a5088504a50a8506   	+MOV32 d2, d1
   445                          @p:
   446  6205 38a508e5048508a5...	+SUB32 d1, d2			; padding
   447  6212 d408               	pei (d2)
   448  6214 20ca0e             	jsr putn
   449  6217 68                 	pla
   450  6218 8508               	sta d2
   451                          @sp:
   452  621a a508               	lda d2
   453  621c f007               	beq @r
   454  621e 20380e             	jsr space
   455  6221 c608               	dec d2
   456  6223 80f5               	bra @sp
   457                          @r:
   458  6225 60                 	rts
   459                          
   460                          ; A (low byte) to (A1)+, for unum. keeps X and Y
   461                          us_out:
   462  6226 e220               	+A8
   463  6228 8724               	sta [a1]
   464  622a c220               	+A16
   465  622c e624d002e626       	+INC32 a1
   466  6232 60                 	rts
   467                          
   468                          ; print the number VA in the field just read
   469                          unum:
   470  6233 18a5386980008520...	+LEAD D_VA, a0
   471  6242 20ea78             	jsr toflt
   472  6245 a20000             	ldx #0				; the float to FPACC (both little endian)
   473  6248 a08400             	ldy #D_VA+4
   474  624b b738               -	lda [a6],y
   475  624d 9fe0fc1b           	sta FPACC,x
   476  6251 c8                 	iny
   477  6252 c8                 	iny
   478  6253 e8                 	inx
   479  6254 e8                 	inx
   480  6255 e00a00             	cpx #10
   481  6258 d0f1               	bne -
   482  625a e220               	+A8
   483  625c a920               	lda #X
   484  625e 8f53fc1b           	sta FP_CLASS
   485  6262 c220               	+A16
   486  6264 afbffc1b           	lda FPCOND
   487  6268 290200             	and #2
   488  626b 851c               	sta d7				; D7 = negative
   489  626d 641e               	stz d7+2
   490  626f e220               	+A8
   491  6271 a922               	lda #X+2			; |x|
   492  6273 8f52fc1b           	sta FP_FUNC
   493  6277 c220               	+A16
   494  6279 a03e07b73829ff00   	+LDDB D_UEXP
   495  6281 aa                 	tax
   496  6282 a03607b738         	+LDD D_UDEC
   497  6287 c91400             	cmp #20
   498  628a 9003               	bcc +
   499  628c a91300             	lda #19
   500  628f 092000             +	ora #X
   501  6292 e220               	+A8
   502  6294 e00000             	cpx #0
   503  6297 d006               	bne @e
   504  6299 8f55fc1b           	sta FP_TOAF
   505  629d 8004               	bra @t
   506                          @e:
   507  629f 8f56fc1b           	sta FP_TOAE
   508                          @t:
   509  62a3 afbffc1b           	lda FPCOND
   510  62a7 c220               	+A16
   511  62a9 292000             	and #$20
   512  62ac f003               	beq +
   513  62ae 824f01             	brl @over
   514                          +	; the digits before the point (or the mantissa's one digit), then the rest
   515  62b1 a20000             	ldx #0				; integer digits
   516  62b4 a04001             	ldy #D_SCRATCH
   517  62b7 e220               	+A8
   518                          @i:
   519  62b9 bfc0fc1b           	lda FPASCII,x
   520  62bd f00e               	beq @ie
   521  62bf c92e               	cmp #'.'
   522  62c1 f00a               	beq @ie
   523  62c3 c945               	cmp #'E'
   524  62c5 f006               	beq @ie
   525  62c7 9738               	sta [a6],y
   526  62c9 e8                 	inx
   527  62ca c8                 	iny
   528  62cb 80ec               	bra @i
   529                          @ie:
   530  62cd c220               	+A16
   531  62cf 860c               	stx d3
   532  62d1 8a                 	txa				; A4 = the rest: .digits and/or E+nn
   533  62d2 18                 	clc
   534  62d3 69c0fc             	adc #FPASCII & $ffff
   535  62d6 8530               	sta a4
   536  62d8 a91b00             	lda #FPASCII >> 16
   537  62db 8532               	sta a4+2
   538                          	; "0" with no # before the point prints nothing there
   539  62dd e00100             	cpx #1
   540  62e0 d016               	bne @bl
   541  62e2 a04001b73829ff00   	+LDDB D_SCRATCH
   542  62ea c93000             	cmp #'0'
   543  62ed d009               	bne @bl
   544  62ef a03407b738         	+LDD D_UDIG
   545  62f4 d002               	bne @bl
   546  62f6 640c               	stz d3
   547                          @bl:
   548                          	; build the left part at D_NUMBUF: sign, $, digits with commas
   549  62f8 18a5386900018524...	+LEAD D_NUMBUF, a1
   550  6307 a03a07b73829ff00   	+LDDB D_UPLUS
   551  630f f00f               	beq @ns
   552  6311 a92b00             	lda #'+'
   553  6314 a61c               	ldx d7
   554  6316 f003               	beq @ps
   555  6318 a92d00             	lda #'-'
   556                          @ps:
   557  631b 202662             	jsr us_out
   558  631e 8014               	bra @dol
   559                          @ns:
   560  6320 a03b07b73829ff00   	+LDDB D_UTRAIL
   561  6328 d00a               	bne @dol
   562  632a a51c               	lda d7
   563  632c f006               	beq @dol
   564  632e a92d00             	lda #'-'
   565  6331 202662             	jsr us_out
   566                          @dol:
   567  6334 a03d07b73829ff00   	+LDDB D_UDOLLAR
   568  633c f006               	beq @dg
   569  633e a92400             	lda #'$'
   570  6341 202662             	jsr us_out
   571                          @dg:
   572  6344 a03907b73829ff00   	+LDDB D_UCOMMA
   573  634c 8544               	sta t1
   574  634e a50c               	lda d3
   575  6350 8510               	sta d4				; digits left
   576  6352 a04001             	ldy #D_SCRATCH
   577  6355 8020               	bra @de
   578                          @dl:
   579  6357 b738               	lda [a6],y
   580  6359 c8                 	iny
   581  635a 202662             	jsr us_out
   582  635d c610               	dec d4
   583  635f f016               	beq @de
   584  6361 a544               	lda t1
   585  6363 f012               	beq @de
   586  6365 a510               	lda d4				; a comma when the digits left are a multiple of 3
   587  6367 38                 	sec
   588  6368 e90300             -	sbc #3
   589  636b f004               	beq +
   590  636d b0f9               	bcs -
   591  636f 8006               	bra @de
   592  6371 a92c00             +	lda #','
   593  6374 202662             	jsr us_out
   594                          @de:
   595  6377 a510               	lda d4
   596  6379 d0dc               	bne @dl
   597                          	; pad to the width
   598  637b a524               	lda a1
   599  637d 38                 	sec
   600  637e e538               	sbc a6
   601  6380 38                 	sec
   602  6381 e90001             	sbc #D_NUMBUF
   603  6384 8540               	sta t0				; length
   604  6386 a90000             	lda #0
   605  6389 202662             	jsr us_out
   606  638c a03207b738         	+LDD D_UBEF
   607  6391 38                 	sec
   608  6392 e540               	sbc t0
   609  6394 b00b               	bcs @pad
   610  6396 a92500             	lda #'%'			; too wide: % and all of it
   611  6399 8500               	sta d0
   612  639b 20960d             	jsr putc
   613  639e a90000             	lda #0
   614                          @pad:
   615  63a1 8508               	sta d2
   616  63a3 a22000             	ldx #' '
   617  63a6 a03c07b73829ff00   	+LDDB D_USTAR
   618  63ae f003               	beq +
   619  63b0 a22a00             	ldx #'*'
   620  63b3 8600               +	stx d0
   621                          @pl:
   622  63b5 a508               	lda d2
   623  63b7 f007               	beq @pp
   624  63b9 20960d             	jsr putc
   625  63bc c608               	dec d2
   626  63be 80f5               	bra @pl
   627                          @pp:
   628  63c0 18a5386900018520...	+LEAD D_NUMBUF, a0
   629  63cf 207f0e             	jsr puts
   630                          	; the point, the decimals and the exponent
   631  63d2 a5308520a5328522   	+MOV32 a4, a0
   632  63da 207f0e             	jsr puts
   633                          	; a trailing sign
   634  63dd a03b07b73829ff00   	+LDDB D_UTRAIL
   635  63e5 f018               	beq @r
   636  63e7 aa                 	tax
   637  63e8 a92d00             	lda #'-'
   638  63eb a41c               	ldy d7
   639  63ed d00b               	bne @tc
   640  63ef a92000             	lda #' '
   641  63f2 e00200             	cpx #2
   642  63f5 d003               	bne @tc
   643  63f7 a92b00             	lda #'+'
   644                          @tc:
   645  63fa 8500               	sta d0
   646  63fc 4c960d             	jmp putc
   647                          @r:
   648  63ff 60                 	rts
   649                          @over:
   650  6400 a92500             	lda #'%'			; doesn't fit at all
   651  6403 8500               	sta d0
   652  6405 20960d             	jsr putc
   653  6408 20aa7b             	jsr numtext
   654  640b 4c7f0e             	jmp puts
   655                          
   656                          ; ---------------------------------------------------------------- RENUM
   657                          
   658                          ; RENUM [new [, from [, step]]]: renumber the lines from line "from" on (default: all),
   659                          ; starting at new (default 10), step apart (default 10), and change the line numbers in
   660                          ; GOTO, GOSUB, THEN, ELSE, ON ... GOTO/GOSUB, RESTORE, RUN and RESUME to match
   661                          st_renum:
   662  640e a90000             	lda #0				; D_RNEW, D_RFROM, D_RSTEP
   663  6411 a04407             	ldy #D_RNEW
   664  6414 9738               -	sta [a6],y
   665  6416 c8                 	iny
   666  6417 c8                 	iny
   667  6418 c05007             	cpy #D_RNEW+12
   668  641b d0f7               	bne -
   669  641d a90a00             	lda #10
   670  6420 a04407             	ldy #D_RNEW
   671  6423 9738               	sta [a6],y
   672  6425 a04c07             	ldy #D_RSTEP
   673  6428 9738               	sta [a6],y
   674  642a a94407             	lda #D_RNEW
   675  642d 8508               	sta d2
   676  642f 207965             	jsr us_optnum
   677  6432 d02d               	bne @go
   678  6434 e634d002e636       	+INC32 a5
   679  643a a94807             	lda #D_RFROM
   680  643d 8508               	sta d2
   681  643f 207965             	jsr us_optnum
   682  6442 d01d               	bne @go
   683  6444 e634d002e636       	+INC32 a5
   684  644a 20b505             	jsr linenum
   685  644d a5000502           	+TST32 d0
   686  6451 d006               	bne +
   687  6453 a906004c691f       	+ERROR E_FC
   688  6459 a94c07             +	lda #D_RSTEP
   689  645c 8508               	sta d2
   690  645e 209365             	jsr us_stnum
   691                          @go:
   692                          	; the line before "from" has to stay below the new numbers, and the last new number
   693                          	; has to fit
   694  6461 64106412           	+CLR32 d4			; lines being renumbered
   695  6465 a9ffff             	lda #$ffff			; the line before "from" (none)
   696  6468 8514               	sta d5
   697  646a 8516               	sta d5+2
   698  646c 20a065             	jsr us_first
   699                          @c:
   700  646f f020               	beq @ce
   701  6471 20bf65             	jsr us_cmpfrom
   702  6474 b010               	bcs @in
   703  6476 a00200             	ldy #LNUM
   704  6479 b720               	lda [a0],y
   705  647b 8514               	sta d5
   706  647d a00400             	ldy #LNUM+2
   707  6480 b720               	lda [a0],y
   708  6482 8516               	sta d5+2
   709  6484 8006               	bra @cn
   710                          @in:
   711  6486 e610d002e612       	+INC32 d4
   712                          @cn:
   713  648c 20b165             	jsr us_next
   714  648f 80de               	bra @c
   715                          @ce:
   716  6491 a5100512           	+TST32 d4
   717  6495 d003               	bne +
   718  6497 82cd00             	brl @done
   719  649a a514               +	lda d5
   720  649c 2516               	and d5+2
   721  649e c9ffff             	cmp #$ffff
   722  64a1 f019               	beq @lo
   723  64a3 a04407b7388540c8...	+LDD32 D_RNEW, t0
   724  64b0 a516c542d004a514...	+CMP32 t0, d5
   725  64ba b062               	bcs @fc
   726                          @lo:
   727  64bc a5108500a5128502   	+MOV32 d4, d0
   728  64c4 a500d002c602c600   	+DEC32 d0
   729  64cc a04c07b7388504c8...	+LDD32 D_RSTEP, d1
   730  64d9 20db79             	jsr umul32
   731  64dc a5000502           	+TST32 d0
   732  64e0 d03c               	bne @fc
   733  64e2 a04407b7388540c8...	+LDD32 D_RNEW, t0
   734  64ef 18a50465408504a5...	+ADD32 t0, d1
   735  64fc b020               	bcs @fc
   736  64fe a504               	lda d1
   737  6500 2506               	and d1+2
   738  6502 c9ffff             	cmp #$ffff			; DIRECT
   739  6505 f017               	beq @fc
   740                          	; pass 1: the references (the line numbers aren't changed yet)
   741  6507 20a065             	jsr us_first
   742                          @p1:
   743  650a f018               	beq @p2
   744  650c d422d420           	+PUSH32 a0
   745  6510 207366             	jsr rnline
   746  6513 688520688522       	+POP32 a0
   747  6519 20b165             	jsr us_next
   748  651c 80ec               	bra @p1
   749                          @fc:
   750  651e a906004c691f       	+ERROR E_FC
   751                          @p2:
   752                          	; pass 2: the line numbers
   753  6524 a04407b7388504c8...	+LDD32 D_RNEW, d1
   754  6531 20a065             	jsr us_first
   755                          @q:
   756  6534 f031               	beq @done
   757  6536 20bf65             	jsr us_cmpfrom
   758  6539 9027               	bcc @qn
   759  653b a00200             	ldy #LNUM
   760  653e a504               	lda d1
   761  6540 9720               	sta [a0],y
   762  6542 c8                 	iny
   763  6543 c8                 	iny
   764  6544 a506               	lda d1+2
   765  6546 9720               	sta [a0],y
   766  6548 a04c07b7388540c8...	+LDD32 D_RSTEP, t0
   767  6555 18a50465408504a5...	+ADD32 t0, d1
   768                          @qn:
   769  6562 20b165             	jsr us_next
   770  6565 80cd               	bra @q
   771                          @done:
   772  6567 200c0d             	jsr clear_all
   773  656a a04000a900009738...	+CLRD32 D_CONTPTR
   774  6576 4c9104             	jmp ready
   775                          
   776                          ; an optional line number at A5 to the long at D2(A6), then Z set if a comma follows
   777                          us_optnum:
   778  6579 20405f             	jsr us_peek
   779  657c 203310             	jsr isdigit
   780  657f b009               	bcs +
   781  6581 20b505             	jsr linenum
   782  6584 209365             	jsr us_stnum
   783  6587 20ed0f             	jsr peek
   784  658a a500               +	lda d0
   785  658c 29ff00             	and #$00ff
   786  658f c92c00             	cmp #','
   787  6592 60                 	rts
   788                          
   789                          ; the long at D2(A6) = D0
   790                          us_stnum:
   791  6593 a408               	ldy d2
   792  6595 a500               	lda d0
   793  6597 9738               	sta [a6],y
   794  6599 c8                 	iny
   795  659a c8                 	iny
   796  659b a502               	lda d0+2
   797  659d 9738               	sta [a6],y
   798  659f 60                 	rts
   799                          
   800                          ; A0 = the first program line, then as us_next
   801                          us_first:
   802  65a0 18a5386900408520...	+LEAD D_SIZE, a0
   803  65af 800b               	bra +
   804                          ; A0 = the next line; A = its length word, Z set at the end of the program
   805                          us_next:
   806  65b1 18                 	clc
   807  65b2 a720               	lda [a0]
   808  65b4 6520               	adc a0
   809  65b6 8520               	sta a0
   810  65b8 9002               	bcc +
   811  65ba e622               	inc a0+2
   812  65bc a720               +	lda [a0]
   813  65be 60                 	rts
   814                          
   815                          ; compare line A0's number with D_RFROM: carry set if LNUM(A0) >= D_RFROM. keeps X
   816                          us_cmpfrom:
   817  65bf a00400             	ldy #LNUM+2
   818  65c2 b720               	lda [a0],y
   819  65c4 a04a07             	ldy #D_RFROM+2
   820  65c7 d738               	cmp [a6],y
   821  65c9 d00a               	bne +
   822  65cb a00200             	ldy #LNUM
   823  65ce b720               	lda [a0],y
   824  65d0 a04807             	ldy #D_RFROM
   825  65d3 d738               	cmp [a6],y
   826  65d5 60                 +	rts
   827                          
   828                          ; the new number for old line D0 -> D1, carry set if there's no such line
   829                          rnmap:
   830  65d6 d40ad408           	+PUSH32 d2
   831  65da d422d420           	+PUSH32 a0
   832  65de 6408640a           	+CLR32 d2			; index among the renumbered lines
   833  65e2 20a065             	jsr us_first
   834                          @l:
   835  65e5 f064               	beq @no
   836  65e7 a00200             	ldy #LNUM
   837  65ea b720               	lda [a0],y
   838  65ec c500               	cmp d0
   839  65ee d04b               	bne @n
   840  65f0 a00400             	ldy #LNUM+2
   841  65f3 b720               	lda [a0],y
   842  65f5 c502               	cmp d0+2
   843  65f7 d042               	bne @n
   844  65f9 a5008504a5028506   	+MOV32 d0, d1			; found; it keeps its number if it's before "from"
   845  6601 20bf65             	jsr us_cmpfrom
   846  6604 9032               	bcc @yes
   847  6606 a5088500a50a8502   	+MOV32 d2, d0
   848  660e a04c07b7388504c8...	+LDD32 D_RSTEP, d1
   849  661b 20cf79             	jsr mul32lo
   850  661e a04407b7388504c8...	+LDD32 D_RNEW, d1
   851  662b 18a50465008504a5...	+ADD32 d0, d1
   852                          @yes:
   853  6638 18                 	clc
   854  6639 8011               	bra +
   855                          @n:
   856  663b 20bf65             	jsr us_cmpfrom
   857  663e 9006               	bcc @nx
   858  6640 e608d002e60a       	+INC32 d2
   859                          @nx:
   860  6646 20b165             	jsr us_next
   861  6649 809a               	bra @l
   862                          @no:
   863  664b 38                 	sec
   864  664c 688520688522       +	+POP32 a0			; (POP32 keeps the carry)
   865  6652 68850868850a       	+POP32 d2
   866  6658 60                 	rts
   867                          
   868                          ; (A2)+ -> (A3)+ and A, Z set if it's 0
   869                          us_mv:
   870  6659 a728               	lda [a2]
   871  665b 29ff00             	and #$00ff
   872  665e e628d002e62a       	+INC32 a2
   873                          ; A (low byte) -> (A3)+. keeps A and gives Z for it
   874                          us_st3:
   875  6664 aa                 	tax
   876  6665 e220               	+A8
   877  6667 872c               	sta [a3]
   878  6669 c220               	+A16
   879  666b e62cd002e62e       	+INC32 a3
   880  6671 8a                 	txa
   881  6672 60                 	rts
   882                          
   883                          ; rewrite the references in line A0 (into D_CRUNCH, then back into the line)
   884                          rnline:
   885  6673 a5208530a5228532   	+MOV32 a0, a4			; the line
   886  667b 18                 	clc				; from
   887  667c a520               	lda a0
   888  667e 690600             	adc #LH
   889  6681 8528               	sta a2
   890  6683 a522               	lda a0+2
   891  6685 690000             	adc #0
   892  6688 852a               	sta a2+2
   893  668a 18a538690003852c...	+LEAD D_CRUNCH, a3		; to
   894                          @l:
   895  6699 205966             	jsr us_mv
   896  669c d003               	bne +
   897  669e 82f701             	brl @end
   898  66a1 c92200             +	cmp #34
   899  66a4 f05a               	beq @str
   900  66a6 c98e00             	cmp #TK_REM
   901  66a9 f064               	beq @raw
   902  66ab c9ac00             	cmp #TK_APOS
   903  66ae f05f               	beq @raw
   904  66b0 c98300             	cmp #TK_DATA
   905  66b3 f065               	beq @data
   906  66b5 c98800             	cmp #TK_GOTO
   907  66b8 f023               	beq @list
   908  66ba c98c00             	cmp #TK_GOSUB
   909  66bd f01e               	beq @list
   910  66bf c9c100             	cmp #TK_THEN
   911  66c2 f014               	beq @one
   912  66c4 c9a200             	cmp #TK_ELSE
   913  66c7 f00f               	beq @one
   914  66c9 c98b00             	cmp #TK_RESTORE
   915  66cc f00a               	beq @one
   916  66ce c98900             	cmp #TK_RUN
   917  66d1 f005               	beq @one
   918  66d3 c9bb00             	cmp #TK_RESUME
   919  66d6 d0c1               	bne @l
   920                          @one:
   921  66d8 203f67             	jsr @num
   922  66db 80bc               	bra @l
   923                          @list:
   924  66dd 203f67             	jsr @num
   925  66e0 b0b7               	bcs @l
   926                          @ll:
   927  66e2 a728               	lda [a2]			; , another number (ON ... GOTO)
   928  66e4 29ff00             	and #$00ff
   929  66e7 c92000             	cmp #' '
   930  66ea d005               	bne @lc
   931  66ec 205966             	jsr us_mv
   932  66ef 80f1               	bra @ll
   933                          @lc:
   934  66f1 c92c00             	cmp #','
   935  66f4 d0a3               	bne @l
   936  66f6 205966             	jsr us_mv
   937  66f9 203f67             	jsr @num
   938  66fc 90e4               	bcc @ll
   939  66fe 8099               	bra @l
   940                          @str:
   941  6700 205966             	jsr us_mv
   942  6703 d003               	bne +
   943  6705 829001             	brl @end
   944  6708 c92200             +	cmp #34
   945  670b d0f3               	bne @str
   946  670d 808a               	bra @l
   947                          @raw:
   948  670f 205966             	jsr us_mv
   949  6712 d0fb               	bne @raw
   950  6714 828101             	brl @end
   951                          @tol:
   952  6717 827fff             	brl @l
   953                          @data:
   954  671a 6404               	stz d1
   955                          @dl:
   956  671c a728               	lda [a2]
   957  671e 29ff00             	and #$00ff
   958  6721 f0f4               	beq @tol
   959  6723 c92200             	cmp #34
   960  6726 d009               	bne @dq
   961  6728 aa                 	tax
   962  6729 a504               	lda d1
   963  672b 490100             	eor #1
   964  672e 8504               	sta d1
   965  6730 8a                 	txa
   966                          @dq:
   967  6731 a604               	ldx d1
   968  6733 d005               	bne @dc
   969  6735 c93a00             	cmp #':'
   970  6738 f0dd               	beq @tol
   971                          @dc:
   972  673a 205966             	jsr us_mv
   973  673d 80dd               	bra @dl
   974                          ; spaces, then a line number to change. carry set if there was no number
   975                          @num:
   976  673f a728               	lda [a2]
   977  6741 29ff00             	and #$00ff
   978  6744 c92000             	cmp #' '
   979  6747 d005               	bne @nd
   980  6749 205966             	jsr us_mv
   981  674c 80f1               	bra @num
   982                          @nd:
   983  674e 8500               	sta d0
   984  6750 203310             	jsr isdigit
   985  6753 9001               	bcc +
   986  6755 60                 	rts				; carry set: no number
   987                          +	; read it (an overflowing number is left alone)
   988  6756 a5288524a52a8526   	+MOV32 a2, a1
   989  675e 64006402           	+CLR32 d0
   990                          @nr:
   991  6762 a728               	lda [a2]
   992  6764 29ff00             	and #$00ff
   993  6767 38                 	sec
   994  6768 e93000             	sbc #'0'
   995  676b 9055               	bcc @ne
   996  676d c90a00             	cmp #10
   997  6770 b050               	bcs @ne
   998  6772 8504               	sta d1
   999  6774 e628d002e62a       	+INC32 a2
  1000  677a a502c99919d005a5...	+CMPI32 429496730, d0
  1001  6786 b031               	bcs @nbig
  1002  6788 a5008540a5028542   	+MOV32 d0, t0			; D0 = D0 * 10 + the digit
  1003  6790 06002602           	+LSL32 d0
  1004  6794 06002602           	+LSL32 d0
  1005  6798 18a50065408500a5...	+ADD32 t0, d0
  1006  67a5 06002602           	+LSL32 d0
  1007  67a9 18                 	clc
  1008  67aa a500               	lda d0
  1009  67ac 6504               	adc d1
  1010  67ae 8500               	sta d0
  1011  67b0 a502               	lda d0+2
  1012  67b2 690000             	adc #0
  1013  67b5 8502               	sta d0+2
  1014  67b7 90a9               	bcc @nr
  1015                          @nbig:
  1016  67b9 a9ffff             	lda #$ffff
  1017  67bc 8500               	sta d0
  1018  67be 8502               	sta d0+2
  1019  67c0 80a0               	bra @nr
  1020                          @ne:
  1021  67c2 a5008514a5028516   	+MOV32 d0, d5
  1022  67ca 20d665             	jsr rnmap
  1023  67cd b039               	bcs @nf
  1024                          	; write the new number
  1025  67cf 64006402           	+CLR32 d0
  1026  67d3 d42ad428           	+PUSH32 a2
  1027  67d7 d42ed42c           	+PUSH32 a3
  1028  67db d432d430           	+PUSH32 a4
  1029  67df 202e7b             	jsr itoa
  1030  67e2 688530688532       	+POP32 a4
  1031  67e8 68852c68852e       	+POP32 a3
  1032  67ee 68852868852a       	+POP32 a2
  1033                          @nw:
  1034  67f4 a72029ff00         	+GETC a0
  1035  67f9 f00b               	beq @nok
  1036  67fb 206466             	jsr us_st3
  1037  67fe e620d002e622       	+INC32 a0
  1038  6804 80ee               	bra @nw
  1039                          @nok:
  1040  6806 18                 	clc
  1041  6807 60                 	rts
  1042                          @nf:
  1043                          	; no such line: leave it, and say so
  1044  6808 d426d424           	+PUSH32 a1
  1045  680c d42ad428           	+PUSH32 a2
  1046  6810 d42ed42c           	+PUSH32 a3
  1047  6814 d432d430           	+PUSH32 a4
  1048  6818 20500e             	jsr pstr
  1049  681b 556e646566696e65...	!tx "Undefined line ",0
  1050  682b 64006402           	+CLR32 d0
  1051  682f a5148504a5168506   	+MOV32 d5, d1
  1052  6837 20290f             	jsr pint
  1053  683a 20500e             	jsr pstr
  1054  683d 20696e2000         	!tx " in ",0
  1055  6842 a301               	lda 1,s				; A4 again (pint can change it)
  1056  6844 8530               	sta a4
  1057  6846 a303               	lda 3,s
  1058  6848 8532               	sta a4+2
  1059  684a 64006402           	+CLR32 d0
  1060  684e a00200             	ldy #LNUM
  1061  6851 b730               	lda [a4],y
  1062  6853 8504               	sta d1
  1063  6855 a00400             	ldy #LNUM+2
  1064  6858 b730               	lda [a4],y
  1065  685a 8506               	sta d1+2
  1066  685c 20290f             	jsr pint
  1067  685f 20330e             	jsr crlf
  1068  6862 688530688532       	+POP32 a4
  1069  6868 68852c68852e       	+POP32 a3
  1070  686e 68852868852a       	+POP32 a2
  1071  6874 688524688526       	+POP32 a1
  1072                          @nc:
  1073  687a a526c52ad004a524...	+CMP32 a2, a1
  1074  6884 b010               	bcs @nok2
  1075  6886 a72429ff00         	+GETC a1
  1076  688b 206466             	jsr us_st3
  1077  688e e624d002e626       	+INC32 a1
  1078  6894 80e4               	bra @nc
  1079                          @nok2:
  1080  6896 18                 	clc
  1081  6897 60                 	rts
  1082                          @end:
  1083                          	; put it back in the line, which may be longer or shorter now
  1084  6898 a52c               	lda a3
  1085  689a 38                 	sec
  1086  689b e538               	sbc a6
  1087  689d 38                 	sec
  1088  689e e90003             	sbc #D_CRUNCH
  1089  68a1 8518               	sta d6				; the text with its zero
  1090  68a3 641a               	stz d6+2
  1091  68a5 c9f501             	cmp #MAXLINE+1
  1092  68a8 9006               	bcc +
  1093  68aa a914004c691f       	+ERROR E_LL
  1094  68b0 18                 +	clc
  1095  68b1 690700             	adc #LH+1
  1096  68b4 29feff             	and #$fffe
  1097  68b7 8514               	sta d5				; the new size
  1098  68b9 6416               	stz d5+2
  1099  68bb a730               	lda [a4]
  1100  68bd 8510               	sta d4				; the old size
  1101  68bf 6412               	stz d4+2
  1102  68c1 a514               	lda d5
  1103  68c3 38                 	sec
  1104  68c4 e510               	sbc d4
  1105  68c6 8504               	sta d1				; how much longer
  1106  68c8 a90000             	lda #0
  1107  68cb e90000             	sbc #0
  1108  68ce 8506               	sta d1+2
  1109  68d0 a504               	lda d1
  1110  68d2 d003               	bne +
  1111  68d4 824701             	brl @copy
  1112  68d7 d406d404           +	+PUSH32 d1
  1113  68db d416d414           	+PUSH32 d5
  1114  68df d41ad418           	+PUSH32 d6
  1115  68e3 d432d430           	+PUSH32 a4
  1116  68e7 a506               	lda d1+2
  1117  68e9 1003               	bpl +
  1118  68eb 829b00             	brl @shrink
  1119  68ee a01000b7388524c8...+	+LDD32 D_PRGEND, a1
  1120  68fb 18a52465048524a5...	+ADD32 d1, a1
  1121  6908 18a5246902048524...	+ADDI32 2+1024, a1
  1122  6917 a00c00b7388540c8...	+LDD32 D_MEMTOP, t0
  1123  6924 a526c542d004a524...	+CMP32 t0, a1
  1124  692e 9006               	bcc +
  1125  6930 a901004c691f       	+ERROR E_OM
  1126  6936 a5308520a5328522   +	+MOV32 a4, a0			; the rest of the program moves up
  1127  693e 18a52065108520a5...	+ADD32 d4, a0
  1128  694b a01000b7388524c8...	+LDD32 D_PRGEND, a1
  1129  6958 18a5246902008524...	+ADDI32 2, a1
  1130  6967 a5048514a5068516   	+MOV32 d1, d5
  1131  696f a5248504a5268506   	+MOV32 a1, d1
  1132  6977 38a504e5208504a5...	+SUB32 a0, d1
  1133  6984 20b40c             	jsr moveup
  1134  6987 8056               	bra @moved
  1135                          @shrink:
  1136  6989 a5308524a5328526   	+MOV32 a4, a1			; the rest of the program moves down
  1137  6991 18a52465108524a5...	+ADD32 d4, a1
  1138  699e a5308528a532852a   	+MOV32 a4, a2
  1139  69a6 18a52865148528a5...	+ADD32 d5, a2
  1140  69b3 a01000b7388504c8...	+LDD32 D_PRGEND, d1
  1141  69c0 18a5046902008504...	+ADDI32 2, d1
  1142  69cf 38a504e5248504a5...	+SUB32 a1, d1
  1143  69dc 208c0c             	jsr movedown
  1144                          @moved:
  1145  69df 688530688532       	+POP32 a4
  1146  69e5 68851868851a       	+POP32 d6
  1147  69eb 688514688516       	+POP32 d5
  1148  69f1 688504688506       	+POP32 d1
  1149  69f7 a01000b7388540c8...	+LDD32 D_PRGEND, t0
  1150  6a04 18a54065048540a5...	+ADD32 d1, t0
  1151  6a11 a01000a5409738c8...	+STD32 t0, D_PRGEND
  1152                          @copy:
  1153  6a1e a514               	lda d5
  1154  6a20 8730               	sta [a4]
  1155  6a22 18a53869fa028540...	+LEAD D_CRUNCH-LH, t0		; D_CRUNCH to LH(A4), D6 bytes
  1156  6a31 a518               	lda d6
  1157  6a33 18                 	clc
  1158  6a34 690600             	adc #LH
  1159  6a37 8544               	sta t1
  1160  6a39 a00600             	ldy #LH
  1161  6a3c e220               	+A8
  1162  6a3e b740               -	lda [t0],y
  1163  6a40 9730               	sta [a4],y
  1164  6a42 c8                 	iny
  1165  6a43 c444               	cpy t1
  1166  6a45 d0f7               	bne -
  1167  6a47 a518               	lda d6				; LH + an odd length: there's a padding byte
  1168  6a49 4a                 	lsr
  1169  6a4a 9004               	bcc +
  1170  6a4c a900               	lda #0
  1171  6a4e 9730               	sta [a4],y
  1172  6a50 c220               +	+A16
  1173  6a52 60                 	rts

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
    12  6a53 20656a             	jsr pk_inblk
    13  6a56 a542c91700d005a5...	+CMPI32 BASTOP+1,t0		; ends above BASTOP (the file buffers)?
    14  6a62 b04a               	bcs pk_fc
    15  6a64 60                 	rts
    16                          
    17                          ; [A1, A1+D4) at or above DEF_LOMEM and not in the block (else Illegal function call).
    18                          ; t0 = A1+D4 afterwards. keeps everything else
    19                          pk_inblk:
    20  6a65 a526c90100d005a5...	+CMPI32 DEF_LOMEM,a1
    21  6a71 903b               	bcc pk_fc
    22  6a73 18                 	clc
    23  6a74 a524               	lda a1
    24  6a76 6510               	adc d4
    25  6a78 8540               	sta t0
    26  6a7a a526               	lda a1+2
    27  6a7c 6512               	adc d4+2
    28  6a7e 8542               	sta t0+2
    29  6a80 a00800b7388544c8...	+LDD32 D_HIMEM,t1
    30  6a8d e644d002e646       	+INC32 t1			; the block is [LOMEM, HIMEM+1)
    31  6a93 a526c546d004a524...	+CMP32 t1,a1
    32  6a9d b00e               	bcs @ok				; starts above it
    33  6a9f a542c53ad004a540...	+CMP32 a6,t0
    34  6aa9 f002               	beq @ok
    35  6aab b001               	bcs pk_fc			; ends inside or above its start
    36                          @ok:
    37  6aad 60                 	rts
    38                          pk_fc:
    39  6aae a906004c691f       	+ERROR E_FC
    40                          
    41                          ; A0 = A0 + the word at (A0): the next line
    42                          pk_nxt:
    43  6ab4 a720               	lda [a0]
    44  6ab6 18                 	clc
    45  6ab7 6520               	adc a0
    46  6ab9 8520               	sta a0
    47  6abb 9002               	bcc @r
    48  6abd e622               	inc a0+2
    49                          @r:
    50  6abf 60                 	rts
    51                          
    52                          ; MLIST address: the program listing (as LIST shows it, each line ending with a line
    53                          ; feed) at address, then a zero byte. Says how long that is, the zero included
    54                          st_mlist:
    55  6ac0 20dd83             	jsr evaladdr
    56  6ac3 a5048524a5068526   	+MOV32 d1,a1
    57  6acb 20f66a             	jsr mltlen
    58  6ace 20536a             	jsr memrange
    59  6ad1 d412d410           	+PUSH32 d4
    60  6ad5 d426d424           	+PUSH32 a1
    61  6ad9 201a6b             	jsr mlistto
    62  6adc 20500e             	jsr pstr
    63  6adf 4c69737465642000   	!tx "Listed ",0
    64  6ae7 688514688516       	+POP32 d5
    65  6aed 688510688512       	+POP32 d4
    66  6af3 4c626b             	jmp pk_tail
    67                          
    68                          ; the length of the program's listing as MLIST makes it (every line with its line feed,
    69                          ; then a zero) -> D4. Keeps A1
    70                          mltlen:
    71  6af6 a90100             	lda #1
    72  6af9 8510               	sta d4
    73  6afb 6412               	stz d4+2
    74  6afd 209d6b             	jsr pk_first
    75                          @n:
    76  6b00 a720               	lda [a0]
    77  6b02 f015               	beq @ne
    78  6b04 20a51a             	jsr linelen
    79  6b07 38                 	sec				; + 1
    80  6b08 a510               	lda d4
    81  6b0a 6500               	adc d0
    82  6b0c 8510               	sta d4
    83  6b0e a512               	lda d4+2
    84  6b10 6502               	adc d0+2
    85  6b12 8512               	sta d4+2
    86  6b14 20b46a             	jsr pk_nxt
    87  6b17 80e7               	bra @n
    88                          @ne:
    89  6b19 60                 	rts
    90                          
    91                          ; list the program at A1, as LIST shows it, each line ending with a line feed, then a
    92                          ; zero (the room was checked: mltlen). Keeps D4
    93                          mlistto:
    94  6b1a d412d410           	+PUSH32 d4
    95  6b1e a0d007a5249738c8...	+STD32 a1,D_OUTPTR		; putc writes there now
    96  6b2b 209d6b             	jsr pk_first
    97                          @l:
    98  6b2e a720               	lda [a0]
    99  6b30 f008               	beq @e
   100  6b32 20761b             	jsr listline
   101  6b35 20b46a             	jsr pk_nxt
   102  6b38 80f4               	bra @l
   103                          @e:
   104  6b3a a0d007b7388520c8...	+LDD32 D_OUTPTR,a0
   105  6b47 e220               	+A8
   106  6b49 a900               	lda #0
   107  6b4b 8720               	sta [a0]
   108  6b4d c220               	+A16
   109  6b4f a0d007a900009738...	+CLRD32 D_OUTPTR		; back on the screen
   110  6b5b 688510688512       	+POP32 d4
   111  6b61 60                 	rts
   112                          
   113                          ; print D4 as pdechex does, then " bytes at $" and D5 in 6 hex digits, a new line
   114                          pk_tail:
   115  6b62 d416d414           	+PUSH32 d5
   116  6b66 a5108504a5128506   	+MOV32 d4,d1
   117  6b6e 209d6e             	jsr pdechex
   118  6b71 20500e             	jsr pstr
   119  6b74 2062797465732061...	!tx " bytes at $",0
   120  6b80 688504688506       	+POP32 d1
   121  6b86 a90600             	lda #6
   122  6b89 208f6b             	jsr pk_hex
   123  6b8c 4c330e             	jmp crlf
   124                          
   125                          ; print D1 in hex, at least A digits
   126                          pk_hex:
   127  6b8f 8508               	sta d2
   128  6b91 640a               	stz d2+2
   129  6b93 64006402           	+CLR32 d0
   130  6b97 20088f             	jsr hextext
   131  6b9a 4c7f0e             	jmp puts
   132                          
   133                          ; A0 = the first line (D_SIZE(A6))
   134                          pk_first:
   135  6b9d a90040             	lda #D_SIZE
   136  6ba0 a22000             	ldx #a0
   137                          	; fall into pk_lea
   138                          
   139                          ; the pseudo register at X = A6 + A
   140                          pk_lea:
   141  6ba3 18                 	clc
   142  6ba4 6538               	adc a6
   143  6ba6 9500               	sta 0,x
   144  6ba8 a53a               	lda a6+2
   145  6baa 690000             	adc #0
   146  6bad 9502               	sta 2,x
   147  6baf 60                 	rts
   148                          
   149                          ; INGEST address: the text at address, up to a zero byte, is merged into the program a
   150                          ; line at a time, as if it had been typed: a numbered line goes in (replacing one with
   151                          ; that number), a number on its own deletes that line. Blank lines are skipped; lines
   152                          ; end with a line feed, a carriage return, or both. The variables are cleared afterwards
   153                          st_ingest:
   154  6bb0 20dd83             	jsr evaladdr
   155  6bb3 a5048528a506852a   	+MOV32 d1,a2
   156  6bbb a5048520a5068522   	+MOV32 d1,a0			; find the end
   157                          @z:
   158  6bc3 a522c92000d005a5...	+CMPI32 X1CEND,a0
   159  6bcf 9003               	bcc @z1
   160  6bd1 4cae6a             	jmp pk_fc			; no zero before the end of memory
   161                          @z1:
   162  6bd4 a720               	lda [a0]
   163  6bd6 e620d002e622       	+INC32 a0
   164  6bdc 29ff00             	and #$00ff
   165  6bdf d0e2               	bne @z
   166  6be1 a5208510a5228512   	+MOV32 a0,d4
   167  6be9 38a510e5288510a5...	+SUB32 a2,d4			; its length (with the zero)
   168  6bf6 a5288524a52a8526   	+MOV32 a2,a1
   169  6bfe 20656a             	jsr pk_inblk			; it mustn't be where the program goes (or in low memory)
   170  6c01 a0d407a5289738c8...	+STD32 a2,D_INGP
   171  6c0e a0d807a900009738...	+CLRD32 D_INGN
   172  6c1a a0dc07a900009738...	+CLRD32 D_INGL
   173                          @line:
   174  6c26 a0dc07             	ldy #D_INGL
   175  6c29 20046e             	jsr pk_incd
   176  6c2c a0d407b7388528c8...	+LDD32 D_INGP,a2
   177  6c39 208e6c             	jsr ingline			; -> A2 at the line's end
   178                          @eol:
   179  6c3c a728               	lda [a2]			; past the line end: CR, LF or CR LF
   180  6c3e 29ff00             	and #$00ff
   181  6c41 f02b               	beq @done
   182  6c43 e628d002e62a       	+INC32 a2
   183  6c49 c90d00             	cmp #13
   184  6c4c d010               	bne @nx
   185  6c4e a728               	lda [a2]
   186  6c50 29ff00             	and #$00ff
   187  6c53 c90a00             	cmp #10
   188  6c56 d006               	bne @nx
   189  6c58 e628d002e62a       	+INC32 a2
   190                          @nx:
   191  6c5e a0d407a5289738c8...	+STD32 a2,D_INGP
   192  6c6b 4c266c             	jmp @line
   193                          @done:
   194  6c6e 20136e             	jsr pk_clr
   195  6c71 20500e             	jsr pstr
   196  6c74 496e676573746564...	!tx "Ingested ",0
   197  6c7e a0d807b7388504c8...	+LDD32 D_INGN,d1
   198  6c8b 4c236e             	jmp pk_lines
   199                          
   200                          ; one line of text at A2 (ending with a zero, a CR or a LF) into the program, as if it
   201                          ; had been typed: a numbered line goes in (replacing one with that number), a number on
   202                          ; its own deletes that line, a blank line is skipped (INGEST, LOADTEXT). -> A2 at the
   203                          ; line's end. The variables are cleared (clear_all). A line without a number: a message
   204                          ; ("Line D_INGL of the text ...") and Syntax error; one too long: Line too long. Changes
   205                          ; A5 and every pseudo register but A6
   206                          ingline:
   207                          @sp:
   208  6c8e a728               	lda [a2]			; leading spaces and tabs
   209  6c90 29ff00             	and #$00ff
   210  6c93 c92000             	cmp #' '
   211  6c96 f005               	beq @sk
   212  6c98 c90900             	cmp #9
   213  6c9b d008               	bne @se
   214                          @sk:
   215  6c9d e628d002e62a       	+INC32 a2
   216  6ca3 80e9               	bra @sp
   217                          @se:
   218  6ca5 c90000             	cmp #0
   219  6ca8 d001               	bne @s1
   220  6caa 60                 	rts
   221                          @s1:
   222  6cab c90d00             	cmp #13
   223  6cae f005               	beq @e1				; a blank line
   224  6cb0 c90a00             	cmp #10
   225  6cb3 d001               	bne @s2
   226                          @e1:
   227  6cb5 60                 	rts
   228                          @s2:
   229                          	; the line, up to its end, into a temporary copy (tabs made spaces)
   230  6cb6 a00000             	ldy #0
   231                          @ll:
   232  6cb9 b728               	lda [a2],y
   233  6cbb 29ff00             	and #$00ff
   234  6cbe f013               	beq @le
   235  6cc0 c90d00             	cmp #13
   236  6cc3 f00e               	beq @le
   237  6cc5 c90a00             	cmp #10
   238  6cc8 f009               	beq @le
   239  6cca c8                 	iny
   240  6ccb d0ec               	bne @ll				; (65536 or more: too long)
   241                          @ls:
   242  6ccd a914004c691f       	+ERROR E_LL
   243                          @le:
   244  6cd3 c0ffff             	cpy #$ffff
   245  6cd6 f0f5               	beq @ls				; (with the zero, more than 65535)
   246  6cd8 840c               	sty d3
   247  6cda 640e               	stz d3+2
   248  6cdc c8                 	iny
   249  6cdd 8400               	sty d0
   250  6cdf 6402               	stz d0+2
   251  6ce1 d42ad428           	+PUSH32 a2
   252  6ce5 d40ed40c           	+PUSH32 d3
   253  6ce9 20147f             	jsr talloc			; -> A0
   254  6cec 68850c68850e       	+POP32 d3
   255  6cf2 68852868852a       	+POP32 a2
   256  6cf8 a5208534a5228536   	+MOV32 a0,a5
   257  6d00 a00000             	ldy #0
   258  6d03 e220               	+A8
   259                          @cl:
   260  6d05 c40c               	cpy d3
   261  6d07 f00d               	beq @ce
   262  6d09 b728               	lda [a2],y
   263  6d0b c909               	cmp #9
   264  6d0d d002               	bne @cs
   265  6d0f a920               	lda #' '
   266                          @cs:
   267  6d11 9720               	sta [a0],y
   268  6d13 c8                 	iny
   269  6d14 80ef               	bra @cl
   270                          @ce:
   271  6d16 a900               	lda #0
   272  6d18 9720               	sta [a0],y
   273  6d1a c220               	+A16
   274  6d1c 18a528650c8528a5...	+ADD32 d3,a2
   275  6d29 a0d407a5289738c8...	+STD32 a2,D_INGP		; (at the end of this line)
   276  6d36 a73429ff00         	+GETC a5
   277  6d3b 8500               	sta d0
   278  6d3d 6402               	stz d0+2
   279  6d3f 203310             	jsr isdigit
   280  6d42 9003               	bcc @dg
   281  6d44 4cab6d             	jmp @nonum
   282                          @dg:
   283                          	; the same as a line typed in
   284  6d47 20b505             	jsr linenum
   285  6d4a a500851ca502851e   	+MOV32 d0,d7
   286  6d52 20da0f             	jsr skipsp
   287  6d55 a90003             	lda #D_CRUNCH
   288  6d58 a22400             	ldx #a1
   289  6d5b 20a36b             	jsr pk_lea
   290  6d5e 205411             	jsr crunch
   291  6d61 a5248518a526851a   	+MOV32 a1,d6
   292  6d69 a90003             	lda #D_CRUNCH
   293  6d6c a22000             	ldx #a0
   294  6d6f 20a36b             	jsr pk_lea
   295  6d72 38a518e5208518a5...	+SUB32 a0,d6
   296  6d7f a51ac90000d005a5...	+CMPI32 1,d6
   297  6d8b d004               	bne @ins
   298  6d8d 6418641a           	+CLR32 d6			; just a number: delete that line
   299                          @ins:
   300  6d91 20710b             	jsr edit_line
   301  6d94 200c0d             	jsr clear_all
   302  6d97 a0d807             	ldy #D_INGN
   303  6d9a 20046e             	jsr pk_incd
   304  6d9d a0d407b7388528c8...	+LDD32 D_INGP,a2
   305  6daa 60                 	rts
   306                          @nonum:
   307  6dab 20136e             	jsr pk_clr
   308  6dae 20500e             	jsr pstr
   309  6db1 4c696e652000       	!tx "Line ",0
   310  6db7 64006402           	+CLR32 d0
   311  6dbb a0dc07b7388504c8...	+LDD32 D_INGL,d1
   312  6dc8 20290f             	jsr pint
   313  6dcb 20500e             	jsr pstr
   314  6dce 206f662074686520...	!tx " of the text has no line number: ",0
   315  6df0 a5348520a5368522   	+MOV32 a5,a0
   316  6df8 207f0e             	jsr puts
   317  6dfb 20330e             	jsr crlf
   318  6dfe a900004c691f       	+ERROR E_SN
   319                          
   320                          ; the long at D_x(A6) (Y = x) plus one
   321                          pk_incd:
   322  6e04 b738               	lda [a6],y
   323  6e06 1a                 	inc
   324  6e07 9738               	sta [a6],y
   325  6e09 d007               	bne @r
   326  6e0b c8                 	iny
   327  6e0c c8                 	iny
   328  6e0d b738               	lda [a6],y
   329  6e0f 1a                 	inc
   330  6e10 9738               	sta [a6],y
   331                          @r:
   332  6e12 60                 	rts
   333                          
   334                          ; the program has changed: clear the variables, can't CONTinue
   335                          pk_clr:
   336  6e13 200c0d             	jsr clear_all
   337  6e16 a04000a900009738...	+CLRD32 D_CONTPTR
   338  6e22 60                 	rts
   339                          
   340                          ; print D1 (unsigned), then " lines", a new line, and back to Ready
   341                          pk_lines:
   342  6e23 64006402           	+CLR32 d0
   343  6e27 20290f             	jsr pint
   344  6e2a 20500e             	jsr pstr
   345  6e2d 206c696e65730d00   	!tx " lines",13,0
   346  6e35 4c9104             	jmp ready			; (the program has changed: anything running stops)
   347                          
   348                          ; ---------------------------------------------------------------- PACK, UNPACK
   349                          
   350                          ; a big endian long at A0 (any address) -> D0, A0 after it
   351                          getlong:
   352  6e38 a00200             	ldy #2
   353  6e3b b720               	lda [a0],y
   354  6e3d eb                 	xba
   355  6e3e 8500               	sta d0
   356  6e40 a720               	lda [a0]
   357  6e42 eb                 	xba
   358  6e43 8502               	sta d0+2
   359  6e45 18a5206904008520...	+ADDI32 4,a0
   360  6e54 60                 	rts
   361                          ; D0 as a big endian long at A1 (any address), A1 after it. keeps D0
   362                          putlong:
   363  6e55 a502               	lda d0+2
   364  6e57 eb                 	xba
   365  6e58 8724               	sta [a1]
   366  6e5a a00200             	ldy #2
   367  6e5d a500               	lda d0
   368  6e5f eb                 	xba
   369  6e60 9724               	sta [a1],y
   370  6e62 18a5246904008524...	+ADDI32 4,a1
   371  6e71 60                 	rts
   372                          
   373                          ; the sum of D1 bytes at A0 -> D0 (a byte sum: the same whichever way round the words
   374                          ; and longs are). changes A0, D1
   375                          cksum:
   376  6e72 64006402           	+CLR32 d0
   377  6e76 a00000             	ldy #0
   378                          @l:
   379  6e79 a5040506           	+TST32 d1
   380  6e7d f01d               	beq @r
   381  6e7f b720               	lda [a0],y
   382  6e81 29ff00             	and #$00ff
   383  6e84 18                 	clc
   384  6e85 6500               	adc d0
   385  6e87 8500               	sta d0
   386  6e89 9002               	bcc @n
   387  6e8b e602               	inc d0+2
   388                          @n:
   389  6e8d c8                 	iny
   390  6e8e d002               	bne @d
   391  6e90 e622               	inc a0+2			; on to the next 64K
   392                          @d:
   393  6e92 a504d002c606c604   	+DEC32 d1
   394  6e9a 80dd               	bra @l
   395                          @r:
   396  6e9c 60                 	rts
   397                          
   398                          ; print D1 as decimal, then " ($hex)"
   399                          pdechex:
   400  6e9d d406d404           	+PUSH32 d1
   401  6ea1 64006402           	+CLR32 d0
   402  6ea5 20290f             	jsr pint
   403  6ea8 20500e             	jsr pstr
   404  6eab 20282400           	!tx " ($",0
   405  6eaf 688504688506       	+POP32 d1
   406  6eb5 a90100             	lda #1
   407  6eb8 208f6b             	jsr pk_hex
   408  6ebb a92900             	lda #')'
   409  6ebe 8500               	sta d0
   410  6ec0 4c960d             	jmp putc
   411                          
   412                          ; one line header from A0 to A1 with its words and long the other way round (A0 = A1
   413                          ; is fine): little endian <-> big endian. -> X = the length word as it was at A0, A =
   414                          ; that word swapped
   415                          pk_swl:
   416  6ec3 a00400             	ldy #4
   417  6ec6 b720               	lda [a0],y
   418  6ec8 eb                 	xba
   419  6ec9 48                 	pha
   420  6eca a00200             	ldy #2
   421  6ecd b720               	lda [a0],y
   422  6ecf eb                 	xba
   423  6ed0 a00400             	ldy #4
   424  6ed3 9724               	sta [a1],y			; (the high and low words change places too)
   425  6ed5 68                 	pla
   426  6ed6 a00200             	ldy #2
   427  6ed9 9724               	sta [a1],y
   428  6edb a720               	lda [a0]
   429  6edd aa                 	tax
   430  6ede eb                 	xba
   431  6edf 8724               	sta [a1]
   432  6ee1 60                 	rts
   433                          
   434                          ; the line headers from A0 to A1 (the text is already there), up to the zero word.
   435                          ; Carry set: A0 is little endian (PACK); clear: A0 is big endian (UNPACK). A0 ends at
   436                          ; the zero word
   437                          pk_conv:
   438  6ee2 08                 	php
   439                          @l:
   440  6ee3 a720               	lda [a0]
   441  6ee5 f01e               	beq @d
   442  6ee7 20c36e             	jsr pk_swl
   443  6eea 28                 	plp
   444  6eeb 08                 	php
   445  6eec 9001               	bcc @a
   446  6eee 8a                 	txa
   447                          @a:
   448  6eef 48                 	pha
   449  6ef0 18                 	clc
   450  6ef1 6520               	adc a0
   451  6ef3 8520               	sta a0
   452  6ef5 9002               	bcc @b
   453  6ef7 e622               	inc a0+2
   454                          @b:
   455  6ef9 68                 	pla
   456  6efa 18                 	clc
   457  6efb 6524               	adc a1
   458  6efd 8524               	sta a1
   459  6eff 90e2               	bcc @l
   460  6f01 e626               	inc a1+2
   461  6f03 80de               	bra @l
   462                          @d:
   463  6f05 28                 	plp
   464  6f06 60                 	rts
   465                          
   466                          ; PACK address: the program, packed (see PACKVER) at address
   467                          st_pack:
   468  6f07 20dd83             	jsr evaladdr
   469  6f0a a5048524a5068526   	+MOV32 d1,a1			; where
   470  6f12 203b6f             	jsr pklen
   471                          	; it has to be in RAM, not in the stack's low memory, not in BASIC's own block
   472  6f15 20536a             	jsr memrange
   473  6f18 d426d424           	+PUSH32 a1
   474  6f1c 207c6f             	jsr packto
   475  6f1f 688514688516       	+POP32 d5
   476  6f25 20500e             	jsr pstr
   477  6f28 5061636b65642000   	!tx "Packed ",0
   478  6f30 4c626b             	jmp pk_tail
   479                          pk_sig:
   480  6f33 494d4c4250524f47   	!tx "IMLBPROG"
   481                          
   482                          ; D3.L = the program's lines' length (with the zero word), D4.L = the length of a pack of
   483                          ; them. Keeps the rest
   484                          pklen:
   485  6f3b a01000b738850cc8...	+LDD32 D_PRGEND,d3
   486  6f48 18a50c6902c0850c...	+ADDI32 2-D_SIZE,d3
   487  6f57 38a50ce538850ca5...	+SUB32 a6,d3
   488  6f64 a50c8510a50e8512   	+MOV32 d3,d4
   489  6f6c 18a5106914008510...	+ADDI32 PK_HDR,d4
   490  6f7b 60                 	rts
   491                          
   492                          ; pack the program (D3 from pklen) at A1: the header, then the lines, their headers big
   493                          ; endian as the 68000 has them. Keeps D3-D7/A2-A6
   494                          packto:
   495  6f7c d426d424           	+PUSH32 a1
   496  6f80 a00600             	ldy #6
   497                          @s:
   498  6f83 b9336f             	lda pk_sig,y
   499  6f86 9724               	sta [a1],y
   500  6f88 88                 	dey
   501  6f89 88                 	dey
   502  6f8a 10f7               	bpl @s
   503  6f8c 18a5246908008524...	+ADDI32 8,a1
   504  6f9b a904008500a90000...	+LDI32 PACKVER,d0
   505  6fa5 20556e             	jsr putlong
   506  6fa8 a50c8500a50e8502   	+MOV32 d3,d0
   507  6fb0 20556e             	jsr putlong
   508  6fb3 209d6b             	jsr pk_first
   509  6fb6 a50c8504a50e8506   	+MOV32 d3,d1
   510  6fbe 20726e             	jsr cksum
   511  6fc1 20556e             	jsr putlong
   512  6fc4 209d6b             	jsr pk_first			; the lines
   513  6fc7 a50c8500a50e8502   	+MOV32 d3,d0
   514  6fcf 20547f             	jsr copyb
   515                          	; their headers big endian, as the 68000 has them
   516  6fd2 a301               	lda 1,s
   517  6fd4 8524               	sta a1
   518  6fd6 a303               	lda 3,s
   519  6fd8 8526               	sta a1+2
   520  6fda 18a5246914008524...	+ADDI32 PK_HDR,a1
   521  6fe9 209d6b             	jsr pk_first
   522  6fec 38                 	sec
   523  6fed 20e26e             	jsr pk_conv
   524  6ff0 68                 	pla
   525  6ff1 68                 	pla
   526  6ff2 60                 	rts
   527                          
   528                          ; UNPACK address: replace the program with the one packed at address (the variables
   529                          ; are cleared). Everything is checked before the program is touched
   530                          st_unpack:
   531  6ff3 20dd83             	jsr evaladdr
   532  6ff6 a5048528a506852a   	+MOV32 d1,a2			; the pack
   533  6ffe a90000851ca92000...	+LDI32 X1CEND,d7		; (it can be anywhere in memory)
   534  7008 202370             	jsr unpackfrom
   535  700b 20500e             	jsr pstr
   536  700e 556e7061636b6564...	!tx "Unpacked ",0
   537  7018 a5148504a5168506   	+MOV32 d5,d1
   538  7020 4c236e             	jmp pk_lines
   539                          
   540                          ; replace the program with the pack at A2, which can't go past D7 (the variables are
   541                          ; cleared, the files closed) -> D5.L = the lines. Everything is checked before the program
   542                          ; is touched: Not a packed program, Packed by another BASIC version, Out of memory
   543                          unpackfrom:
   544  7023 a5288500a52a8502   	+MOV32 a2,d0
   545  702b 18a5006914008500...	+ADDI32 PK_HDR,d0
   546  703a a502c51ed004a500...	+CMP32 d7,d0
   547  7044 f002               	beq +
   548  7046 b044               	bcs @np
   549                          +
   550  7048 a00600             	ldy #6
   551                          @s:
   552  704b b728               	lda [a2],y
   553  704d d9336f             	cmp pk_sig,y
   554  7050 d03a               	bne @np
   555  7052 88                 	dey
   556  7053 88                 	dey
   557  7054 10f5               	bpl @s
   558  7056 a5288520a52a8522   	+MOV32 a2,a0
   559  705e 18a5206908008520...	+ADDI32 8,a0
   560  706d 20386e             	jsr getlong
   561  7070 a500d002c602c600   	+DEC32 d0			; (1 or 2)
   562  7078 a502c90000d005a5...	+CMPI32 PACKVER,d0
   563  7084 9012               	bcc @v
   564  7086 a91f004c691f       	+ERROR E_PV
   565                          @np:
   566  708c a91e004c691f       	+ERROR E_NP
   567                          @om:
   568  7092 a901004c691f       	+ERROR E_OM
   569                          @v:
   570  7098 20386e             	jsr getlong
   571  709b a500850ca502850e   	+MOV32 d0,d3			; the lines' length
   572  70a3 20386e             	jsr getlong
   573  70a6 a5008510a5028512   	+MOV32 d0,d4			; their checksum
   574                          	; a sensible length that fits (with room to spare) in this block
   575  70ae a50ec90000d005a5...	+CMPI32 2,d3			; (2: an empty program, just the zero word)
   576  70ba 90d0               	bcc @np
   577  70bc a50c               	lda d3
   578  70be 4a                 	lsr
   579  70bf b0cb               	bcs @np
   580  70c1 a5288500a52a8502   	+MOV32 a2,d0
   581  70c9 18a5006914008500...	+ADDI32 PK_HDR,d0
   582  70d8 18a500650c8500a5...	+ADD32 d3,d0
   583  70e5 a502c51ed004a500...	+CMP32 d7,d0
   584  70ef f002               	beq +
   585  70f1 b099               	bcs @np
   586                          +
   587  70f3 a90044             	lda #D_SIZE+1024
   588  70f6 a22000             	ldx #a0
   589  70f9 20a36b             	jsr pk_lea
   590  70fc 18a520650c8520a5...	+ADD32 d3,a0
   591  7109 a00c00b7388540c8...	+LDD32 D_MEMTOP,t0
   592  7116 a522c542d004a520...	+CMP32 t0,a0
   593  7120 9003               	bcc @o1
   594  7122 4c9270             	jmp @om
   595                          @o1:
   596  7125 205572             	jsr pk_pkl			; A0 = the pack's lines
   597  7128 a50c8504a50e8506   	+MOV32 d3,d1
   598  7130 20726e             	jsr cksum
   599  7133 a502c512d004a500...	+CMP32 d4,d0
   600  713d f003               	beq @c1
   601  713f 4c8c70             	jmp @np
   602                          @c1:
   603                          	; the lines: each one's length is even and big enough, the numbers go up, the
   604                          	; text ends with a zero, and the zero word comes right at the end
   605  7142 205572             	jsr pk_pkl			; this line
   606  7145 a520852ca522852e   	+MOV32 a0,a3
   607  714d 18a52c650c852ca5...	+ADD32 d3,a3
   608  715a 38a52ce90200852c...	+SUBI32 2,a3			; where the zero word has to be
   609  7169 64146416           	+CLR32 d5			; lines
   610  716d 6418641a           	+CLR32 d6			; the next number has to be at least this
   611                          @ln:
   612  7171 a720               	lda [a0]			; the length (big endian)
   613  7173 eb                 	xba
   614  7174 8500               	sta d0
   615  7176 6402               	stz d0+2
   616  7178 a500               	lda d0				; (xba sets Z from 8 bits only)
   617  717a d003               	bne @nz
   618  717c 4c0872             	jmp @end
   619                          @nz:
   620  717f 4a                 	lsr
   621  7180 b072               	bcs @np2
   622  7182 a500               	lda d0
   623  7184 c90700             	cmp #LH+1
   624  7187 906b               	bcc @np2
   625  7189 a5208524a5228526   	+MOV32 a0,a1
   626  7191 18a52465008524a5...	+ADD32 d0,a1			; the next line
   627  719e a526c52ed004a524...	+CMP32 a3,a1
   628  71a8 f002               	beq @in
   629  71aa b048               	bcs @np2
   630                          @in:
   631  71ac a00200             	ldy #2				; the number (big endian)
   632  71af b720               	lda [a0],y
   633  71b1 eb                 	xba
   634  71b2 8506               	sta d1+2
   635  71b4 a00400             	ldy #4
   636  71b7 b720               	lda [a0],y
   637  71b9 eb                 	xba
   638  71ba 8504               	sta d1
   639  71bc a506c9ffffd005a5...	+CMPI32 DIRECT,d1
   640  71c8 b02a               	bcs @np2
   641  71ca a506c51ad004a504...	+CMP32 d6,d1
   642  71d4 901e               	bcc @np2
   643  71d6 a5048518a506851a   	+MOV32 d1,d6
   644  71de e618d002e61a       	+INC32 d6
   645  71e4 a400               	ldy d0				; the text's zero (or the padding after it)
   646  71e6 88                 	dey
   647  71e7 88                 	dey
   648  71e8 b720               	lda [a0],y
   649  71ea 8900ff             	bit #$ff00
   650  71ed f008               	beq @zok
   651  71ef 89ff00             	bit #$00ff
   652  71f2 f003               	beq @zok
   653                          @np2:
   654  71f4 4c8c70             	jmp @np
   655                          @zok:
   656  71f7 e614d002e616       	+INC32 d5
   657  71fd a5248520a5268522   	+MOV32 a1,a0
   658  7205 4c7171             	jmp @ln
   659                          @end:
   660  7208 a522c52ed004a520...	+CMP32 a3,a0
   661  7212 d0e0               	bne @np2
   662                          	; all good: in it goes
   663  7214 d416d414           	+PUSH32 d5
   664  7218 205572             	jsr pk_pkl
   665  721b a90040             	lda #D_SIZE
   666  721e a22400             	ldx #a1
   667  7221 20a36b             	jsr pk_lea
   668  7224 a50c8500a50e8502   	+MOV32 d3,d0
   669  722c 20685c             	jsr movebytes
   670  722f 209d6b             	jsr pk_first			; the headers little endian
   671  7232 a5208524a5228526   	+MOV32 a0,a1
   672  723a 18                 	clc
   673  723b 20e26e             	jsr pk_conv
   674  723e a01000a5209738c8...	+STD32 a0,D_PRGEND		; (the zero word)
   675  724b 20136e             	jsr pk_clr
   676  724e 688514688516       	+POP32 d5
   677  7254 60                 	rts
   678                          
   679                          ; A0 = the pack's lines (A2 + PK_HDR)
   680                          pk_pkl:
   681  7255 a5288520a52a8522   	+MOV32 a2,a0
   682  725d 18a5206914008520...	+ADDI32 PK_HDR,a0
   683  726c 60                 	rts
   684                          
   685                          ; ---------------------------------------------------------------- big ellipses
   686                          
   687                          ; FACC (or FARG) = ((the long at X) op (the long at Y)) / 2, op: carry clear +, set -;
   688                          ; then stored at D_xxx(A6), A = xxx
   689                          pk_eh:
   690  726d 48                 	pha
   691  726e 08                 	php
   692  726f 5a                 	phy
   693  7270 209472             	jsr pk_ldx
   694  7273 207f75             	jsr bf_ldi
   695  7276 fa                 	plx
   696  7277 209472             	jsr pk_ldx
   697  727a 208475             	jsr bf_argi
   698  727d a20400             	ldx #FP_ADD-FP_INIT
   699  7280 28                 	plp
   700  7281 9001               	bcc @a
   701  7283 e8                 	inx				; FP_SUB
   702                          @a:
   703  7284 20d475             	jsr pk_fx
   704  7287 20c875             	jsr bf_half
   705  728a 68                 	pla
   706  728b a22c00             	ldx #a3
   707  728e 20a36b             	jsr pk_lea
   708  7291 4cb075             	jmp bf_st
   709                          
   710                          ; D1 = the pseudo register at X
   711                          pk_ldx:
   712  7294 b500               	lda 0,x
   713  7296 8504               	sta d1
   714  7298 b502               	lda 2,x
   715  729a 8506               	sta d1+2
   716  729c 60                 	rts
   717                          
   718                          ; A1-A4 = the four D_E.. addresses from pk_etab+Y (Y = 0 rows, 8 columns)
   719                          pk_ld4:
   720  729d a22400             	ldx #a1
   721                          @l:
   722  72a0 b9b272             	lda pk_etab,y
   723  72a3 20a36b             	jsr pk_lea
   724  72a6 c8                 	iny
   725  72a7 c8                 	iny
   726  72a8 e8                 	inx
   727  72a9 e8                 	inx
   728  72aa e8                 	inx
   729  72ab e8                 	inx
   730  72ac e03400             	cpx #a1+16
   731  72af d0ef               	bne @l
   732  72b1 60                 	rts
   733                          pk_etab:
   734  72b2 a007b8079407ac07   	!word D_ECY, D_EB, D_ECX, D_EA	; rows
   735  72ba 9407ac07a007b807   	!word D_ECX, D_EA, D_ECY, D_EB	; columns
   736                          
   737                          ; is the loop over: the pseudo register at X (not negative) >= A (the screen size), or
   738                          ; greater than D0 (signed)? carry set if so
   739                          pk_lim:
   740  72c2 8540               	sta t0
   741  72c4 b502               	lda 2,x
   742  72c6 d016               	bne @y
   743  72c8 b500               	lda 0,x
   744  72ca c540               	cmp t0
   745  72cc b010               	bcs @y
   746  72ce 38                 	sec
   747  72cf a500               	lda d0
   748  72d1 f500               	sbc 0,x
   749  72d3 a502               	lda d0+2
   750  72d5 f502               	sbc 2,x
   751  72d7 5003               	bvc @v
   752  72d9 490080             	eor #$8000
   753                          @v:
   754  72dc 0a                 	asl				; carry = the sign of D0 - it
   755  72dd 60                 	rts
   756                          @y:
   757  72de 38                 	sec
   758  72df 60                 	rts
   759                          
   760                          ; an ellipse in the rectangle D2-D5 (in order) more than 512 pixels across: worked out a
   761                          ; row (and, for the outline, a column) at a time on the screen, with floats. D6 = fill
   762                          ; (stack, after the pushes: D2 at 1,s, D3 5, D4 9, D5 13, D6 17, D7 21)
   763                          bigellipse:
   764  72e0 a50ac512d004a508...	+CMP32 d4,d2
   765  72ea d003               	bne @w
   766  72ec 4c0449             	jmp dline			; no width: a line (D4 = D2 already)
   767                          @w:
   768  72ef a50ec516d004a50c...	+CMP32 d5,d3
   769  72f9 d003               	bne @h
   770  72fb 4c5848             	jmp hline			; no height
   771                          @h:
   772  72fe d41ed41c           	+PUSH32 d7
   773  7302 d41ad418           	+PUSH32 d6
   774  7306 d416d414           	+PUSH32 d5
   775  730a d412d410           	+PUSH32 d4
   776  730e d40ed40c           	+PUSH32 d3
   777  7312 d40ad408           	+PUSH32 d2
   778                          	; the middle and the half sizes
   779  7316 a20800             	ldx #d2
   780  7319 a01000             	ldy #d4
   781  731c a99407             	lda #D_ECX
   782  731f 18                 	clc
   783  7320 206d72             	jsr pk_eh
   784  7323 a21000             	ldx #d4
   785  7326 a00800             	ldy #d2
   786  7329 a9ac07             	lda #D_EA
   787  732c 38                 	sec
   788  732d 206d72             	jsr pk_eh
   789  7330 a20c00             	ldx #d3
   790  7333 a01400             	ldy #d5
   791  7336 a9a007             	lda #D_ECY
   792  7339 18                 	clc
   793  733a 206d72             	jsr pk_eh
   794  733d a21400             	ldx #d5
   795  7340 a00c00             	ldy #d3
   796  7343 a9b807             	lda #D_EB
   797  7346 38                 	sec
   798  7347 206d72             	jsr pk_eh
   799                          	; the rows on the screen: x = middle +- a * sqrt(1 - ((y - middle) / b)^2)
   800  734a a305               	lda 5,s
   801  734c 850c               	sta d3
   802  734e a307               	lda 7,s
   803  7350 850e               	sta d3+2
   804  7352 1004               	bpl @rl
   805  7354 640c640e           	+CLR32 d3
   806                          @rl:
   807  7358 a30d               	lda 13,s
   808  735a 8500               	sta d0
   809  735c a30f               	lda 15,s
   810  735e 8502               	sta d0+2
   811  7360 a0e601b738         	+LDD D_GH
   812  7365 a20c00             	ldx #d3
   813  7368 20c272             	jsr pk_lim
   814  736b b044               	bcs @rd
   815  736d a50c8504a50e8506   	+MOV32 d3,d1
   816  7375 a00000             	ldy #0
   817  7378 209d72             	jsr pk_ld4
   818  737b 204a74             	jsr bf_span			; -> D2, D4 (or N set: no span)
   819  737e 3029               	bmi @rn
   820  7380 a315               	lda 21,s			; the color
   821  7382 851c               	sta d7
   822  7384 a317               	lda 23,s
   823  7386 851e               	sta d7+2
   824  7388 a311               	lda 17,s			; fill?
   825  738a 0313               	ora 19,s
   826  738c d018               	bne @rf
   827  738e 20c347             	jsr pset
   828  7391 a508               	lda d2				; exg d2,d4
   829  7393 a610               	ldx d4
   830  7395 8510               	sta d4
   831  7397 8608               	stx d2
   832  7399 a50a               	lda d2+2
   833  739b a612               	ldx d4+2
   834  739d 8512               	sta d4+2
   835  739f 860a               	stx d2+2
   836  73a1 20c347             	jsr pset
   837  73a4 8003               	bra @rn
   838                          @rf:
   839  73a6 205848             	jsr hline
   840                          @rn:
   841  73a9 e60cd002e60e       	+INC32 d3
   842  73af 80a7               	bra @rl
   843                          @rd:
   844  73b1 a311               	lda 17,s
   845  73b3 0313               	ora 19,s
   846  73b5 d06e               	bne @done
   847                          	; the outline needs the columns too (where it's steep, rows leave gaps)
   848  73b7 a301               	lda 1,s
   849  73b9 8508               	sta d2
   850  73bb a303               	lda 3,s
   851  73bd 850a               	sta d2+2
   852  73bf 1004               	bpl @cl
   853  73c1 6408640a           	+CLR32 d2
   854                          @cl:
   855  73c5 a309               	lda 9,s
   856  73c7 8500               	sta d0
   857  73c9 a30b               	lda 11,s
   858  73cb 8502               	sta d0+2
   859  73cd a0e401b738         	+LDD D_GW
   860  73d2 a20800             	ldx #d2
   861  73d5 20c272             	jsr pk_lim
   862  73d8 b04b               	bcs @done
   863  73da a5088504a50a8506   	+MOV32 d2,d1
   864  73e2 d40ad408           	+PUSH32 d2
   865  73e6 a00800             	ldy #8
   866  73e9 209d72             	jsr pk_ld4
   867  73ec 204a74             	jsr bf_span			; -> D2, D4: the top and bottom
   868  73ef 3026               	bmi @cn
   869  73f1 a508850ca50a850e   	+MOV32 d2,d3
   870  73f9 a301               	lda 1,s
   871  73fb 8508               	sta d2
   872  73fd a303               	lda 3,s
   873  73ff 850a               	sta d2+2
   874  7401 a319               	lda 25,s
   875  7403 851c               	sta d7
   876  7405 a31b               	lda 27,s
   877  7407 851e               	sta d7+2
   878  7409 20c347             	jsr pset
   879  740c a510850ca512850e   	+MOV32 d4,d3
   880  7414 20c347             	jsr pset
   881                          @cn:
   882  7417 68850868850a       	+POP32 d2
   883  741d e608d002e60a       	+INC32 d2
   884  7423 80a0               	bra @cl
   885                          @done:
   886  7425 68850868850a       	+POP32 d2
   887  742b 68850c68850e       	+POP32 d3
   888  7431 688510688512       	+POP32 d4
   889  7437 688514688516       	+POP32 d5
   890  743d 68851868851a       	+POP32 d6
   891  7443 68851c68851e       	+POP32 d7
   892  7449 60                 	rts
   893                          
   894                          ; for row (or column) D1 of an ellipse with middle (A1) and half size (A2) that way,
   895                          ; and middle (A3) and half size (A4) the other way: the two ends of the span across it
   896                          ; -> D2, D4 (clamped to -1..32767). N set (D0 = -1) if it doesn't reach that row. keeps
   897                          ; D3, D5-D7, A1-A4
   898                          bf_span:
   899  744a d42ed42c           	+PUSH32 a3			; the other middle
   900  744e 207f75             	jsr bf_ldi			; ((D1 - middle) / half) ^ 2
   901  7451 a5248520a5268522   	+MOV32 a1,a0
   902  7459 209875             	jsr bf_arg
   903  745c a20500             	ldx #FP_SUB-FP_INIT
   904  745f 20d475             	jsr pk_fx
   905  7462 a5288520a52a8522   	+MOV32 a2,a0
   906  746a 209875             	jsr bf_arg
   907  746d a20300             	ldx #FP_DIV-FP_INIT
   908  7470 20d475             	jsr pk_fx
   909  7473 a9e0fc8520a91b00...	+LDI32 FPACC,a0
   910  747d 209875             	jsr bf_arg
   911  7480 a20200             	ldx #FP_MUL-FP_INIT
   912  7483 20d475             	jsr pk_fx
   913  7486 206075             	jsr pk_stet
   914  7489 a92100             	lda #X+1			; 1 - that
   915  748c a20000             	ldx #0
   916  748f 20d775             	jsr pk_fv
   917  7492 206b75             	jsr pk_aret
   918  7495 a20500             	ldx #FP_SUB-FP_INIT
   919  7498 20d475             	jsr pk_fx
   920  749b a21300             	ldx #FP_CLASS-FP_INIT
   921  749e 20d475             	jsr pk_fx
   922  74a1 e220               	+A8
   923  74a3 afbffc1b           	lda FPCOND
   924  74a7 c220               	+A16
   925  74a9 290200             	and #2
   926  74ac d047               	bne @none			; negative: the ellipse doesn't reach this far
   927  74ae a92100             	lda #X+1			; sqrt * the other half: how far either side
   928  74b1 a21200             	ldx #FP_FUNC-FP_INIT
   929  74b4 20d775             	jsr pk_fv
   930  74b7 a5308520a5328522   	+MOV32 a4,a0
   931  74bf 209875             	jsr bf_arg
   932  74c2 a20200             	ldx #FP_MUL-FP_INIT
   933  74c5 20d475             	jsr pk_fx
   934  74c8 206075             	jsr pk_stet
   935  74cb a20500             	ldx #FP_SUB-FP_INIT		; other middle - that
   936  74ce 200975             	jsr pk_end
   937  74d1 a5048508a506850a   	+MOV32 d1,d2
   938  74d9 a20400             	ldx #FP_ADD-FP_INIT		; other middle + that
   939  74dc 200975             	jsr pk_end
   940  74df a5048510a5068512   	+MOV32 d1,d4
   941  74e7 68852c68852e       	+POP32 a3
   942  74ed 64006402           	+CLR32 d0
   943  74f1 a90000             	lda #0
   944  74f4 60                 	rts
   945                          @none:
   946  74f5 68852c68852e       	+POP32 a3
   947  74fb a9ffff8500a9ffff...	+LDI32 -1,d0
   948  7505 a9ffff             	lda #$ffff
   949  7508 60                 	rts
   950                          
   951                          ; (bf_span) FACC = the other middle (pushed by bf_span) op D_ET (X = op) -> D1
   952                          pk_end:
   953  7509 da                 	phx
   954  750a a305               	lda 5,s
   955  750c 8520               	sta a0
   956  750e a307               	lda 7,s
   957  7510 8522               	sta a0+2
   958  7512 a9e0fc852ca91b00...	+LDI32 FPACC,a3
   959  751c 20c277             	jsr fcopy
   960  751f 206b75             	jsr pk_aret
   961  7522 fa                 	plx
   962  7523 20d475             	jsr pk_fx
   963                          	; fall into bf_int
   964                          
   965                          ; FACC rounded -> D1, clamped to -1..32767 (off the screen either way)
   966                          bf_int:
   967  7526 a92700             	lda #X+7
   968  7529 a21200             	ldx #FP_FUNC-FP_INIT
   969  752c 20d775             	jsr pk_fv
   970  752f a21400             	ldx #FP_ISAVEC-FP_INIT
   971  7532 20d475             	jsr pk_fx
   972  7535 205b78             	jsr rdfpint
   973  7538 a502               	lda d0+2
   974  753a 300e               	bmi @neg
   975  753c 0500               	ora d0
   976  753e 0506               	ora d1+2
   977  7540 d013               	bne @big
   978  7542 a504               	lda d1
   979  7544 c90080             	cmp #32768
   980  7547 b00c               	bcs @big
   981  7549 60                 	rts
   982                          @neg:
   983  754a a9ffff8504a9ffff...	+LDI32 -1,d1
   984  7554 60                 	rts
   985                          @big:
   986  7555 a9ff7f8504a90000...	+LDI32 32767,d1
   987  755f 60                 	rts
   988                          
   989                          ; D_ET(A6) = FACC; FARG = D_ET(A6)
   990                          pk_stet:
   991  7560 a9c407             	lda #D_ET
   992  7563 a22c00             	ldx #a3
   993  7566 20a36b             	jsr pk_lea
   994  7569 8045               	bra bf_st
   995                          pk_aret:
   996  756b a9c407             	lda #D_ET
   997  756e a22000             	ldx #a0
   998  7571 20a36b             	jsr pk_lea
   999  7574 8022               	bra bf_arg
  1000                          
  1001                          ; A = the sign of D1 as a word ($0000 or $ffff)
  1002                          pk_sgn:
  1003  7576 a90000             	lda #0
  1004  7579 a606               	ldx d1+2
  1005  757b 1001               	bpl @r
  1006  757d 3a                 	dec
  1007                          @r:
  1008  757e 60                 	rts
  1009                          
  1010                          ; D1 (32 bits, signed) -> FACC / FARG (D0 = its sign; keeps D1)
  1011                          bf_ldi:
  1012  757f a92000             	lda #X
  1013  7582 8003               	bra pk_ild
  1014                          bf_argi:
  1015  7584 a96000             	lda #XA
  1016                          pk_ild:
  1017  7587 48                 	pha
  1018  7588 207675             	jsr pk_sgn
  1019  758b 8500               	sta d0
  1020  758d 8502               	sta d0+2
  1021  758f 204278             	jsr wrfpint
  1022  7592 68                 	pla
  1023  7593 a20700             	ldx #FP_ILOAD-FP_INIT
  1024  7596 803f               	bra pk_fv
  1025                          ; FARG = the float at A0
  1026                          bf_arg:
  1027  7598 d42ed42c           	+PUSH32 a3
  1028  759c a9f0fc852ca91b00...	+LDI32 FPARG,a3
  1029  75a6 20c277             	jsr fcopy
  1030  75a9 68852c68852e       	+POP32 a3
  1031  75af 60                 	rts
  1032                          ; the float at A3 = FACC
  1033                          bf_st:
  1034  75b0 d422d420           	+PUSH32 a0
  1035  75b4 a9e0fc8520a91b00...	+LDI32 FPACC,a0
  1036  75be 20c277             	jsr fcopy
  1037  75c1 688520688522       	+POP32 a0
  1038  75c7 60                 	rts
  1039                          ; FACC = FACC / 2
  1040                          bf_half:
  1041  75c8 a96200             	lda #XA+2
  1042  75cb a20000             	ldx #0
  1043  75ce 20d775             	jsr pk_fv
  1044  75d1 a20300             	ldx #FP_DIV-FP_INIT
  1045                          	; fall into pk_fx
  1046                          
  1047                          ; an FP command: A (8 bits) to FP_INIT+X; pk_fx sends X (FACC, 80 bit)
  1048                          pk_fx:
  1049  75d4 a92000             	lda #X
  1050                          pk_fv:
  1051  75d7 e220               	+A8
  1052  75d9 9f40fc1b           	sta FP_INIT,x
  1053  75dd c220               	+A16
  1054  75df 60                 	rts
  1055                          
  1056                          
  1057                          ; ---------------------------------------------------------------- DRAWTEXT, TEXTWIDTH
  1058                          
  1059                          ; A1 = the glyph in "font" of character A (not in the font: the box)
  1060                          pk_glyph:
  1061  75e0 38                 	sec
  1062  75e1 e92000             	sbc #32
  1063  75e4 9005               	bcc @box
  1064  75e6 c95f00             	cmp #95
  1065  75e9 9003               	bcc @g
  1066                          @box:
  1067  75eb a95f00             	lda #95
  1068                          @g:
  1069  75ee 8524               	sta a1				; * 10
  1070  75f0 0a                 	asl
  1071  75f1 0a                 	asl
  1072  75f2 6524               	adc a1
  1073  75f4 0a                 	asl
  1074  75f5 18                 	clc
  1075  75f6 69001d             	adc #font & $ffff
  1076  75f9 8524               	sta a1
  1077  75fb a91c00             	lda #(font >> 16) & $ffff
  1078  75fe 690000             	adc #0
  1079  7601 8526               	sta a1+2
  1080  7603 60                 	rts
  1081                          
  1082                          ; a whole number (32 bits) to the long at D_xxx(A6), A = xxx
  1083                          pk_crd:
  1084  7604 48                 	pha
  1085  7605 20c883             	jsr evalint
  1086  7608 207675             	jsr pk_sgn
  1087  760b c500               	cmp d0
  1088  760d d010               	bne @fc
  1089  760f c502               	cmp d0+2
  1090  7611 d00c               	bne @fc
  1091  7613 7a                 	ply
  1092  7614 a504               	lda d1
  1093  7616 9738               	sta [a6],y
  1094  7618 c8                 	iny
  1095  7619 c8                 	iny
  1096  761a a506               	lda d1+2
  1097  761c 9738               	sta [a6],y
  1098  761e 60                 	rts
  1099                          @fc:
  1100  761f 4ce284             	jmp fcerr
  1101                          
  1102                          ; D0 = the next character (peek): A = it, 8 bits
  1103                          pk_peek:
  1104  7622 20ed0f             	jsr peek
  1105  7625 a500               	lda d0
  1106  7627 29ff00             	and #$00ff
  1107  762a 60                 	rts
  1108                          
  1109                          ; DRAWTEXT(x, y, text$ [, color]): text in BASIC's font (see "font" at the end), the top
  1110                          ; left corner of the first letter at (x, y), in GRCOLOR or the color given. Only the
  1111                          ; letters' pixels are drawn; anything off the screen is left out
  1112                          st_drawtext:
  1113  762b f40000             	pea 0				; parentheses?
  1114  762e 202276             	jsr pk_peek
  1115  7631 c92800             	cmp #'('
  1116  7634 d00b               	bne @a
  1117  7636 e634d002e636       	+INC32 a5
  1118  763c a90100             	lda #1
  1119  763f 8301               	sta 1,s
  1120                          @a:
  1121  7641 a9c001             	lda #D_GARG
  1122  7644 200476             	jsr pk_crd
  1123  7647 a92c00850020fe0f   	+EXPECT ','
  1124  764f a9c401             	lda #D_GARG+4
  1125  7652 200476             	jsr pk_crd
  1126  7655 a92c00850020fe0f   	+EXPECT ','
  1127  765d 20b783             	jsr evalstr
  1128  7660 a08600             	ldy #D_VA+6			; the text: pointer, then length (on top)
  1129  7663 b738               	lda [a6],y
  1130  7665 48                 	pha
  1131  7666 a08400             	ldy #D_VA+4
  1132  7669 b738               	lda [a6],y
  1133  766b 48                 	pha
  1134  766c a08a00             	ldy #D_VA+10
  1135  766f b738               	lda [a6],y
  1136  7671 48                 	pha
  1137  7672 a08800             	ldy #D_VA+8
  1138  7675 b738               	lda [a6],y
  1139  7677 48                 	pha
  1140  7678 a90200             	lda #2
  1141  767b a0e0019738         	+STD D_GCNT
  1142  7680 202276             	jsr pk_peek
  1143  7683 c92c00             	cmp #','
  1144  7686 d014               	bne @nc
  1145  7688 e634d002e636       	+INC32 a5
  1146  768e a9c801             	lda #D_GARG+8
  1147  7691 200476             	jsr pk_crd
  1148  7694 a90300             	lda #3
  1149  7697 a0e0019738         	+STD D_GCNT
  1150                          @nc:
  1151  769c a309               	lda 9,s
  1152  769e f008               	beq @np
  1153  76a0 a92900850020fe0f   	+EXPECT ')'
  1154                          @np:
  1155  76a8 208b46             	jsr gsetup			; (not a graphics mode: Illegal function call)
  1156  76ab a90200             	lda #2
  1157  76ae 8500               	sta d0
  1158  76b0 6402               	stz d0+2
  1159  76b2 204e47             	jsr gcolor			; -> D7
  1160  76b5 688510688512       	+POP32 d4			; characters
  1161  76bb 68852868852a       	+POP32 a2
  1162  76c1 68                 	pla
  1163  76c2 a0c001b7388514c8...	+LDD32 D_GARG,d5		; x
  1164  76cf a0c401b7388518c8...	+LDD32 D_GARG+4,d6		; y
  1165                          @ch:
  1166  76dc a5100512           	+TST32 d4
  1167  76e0 f07f               	beq @r
  1168  76e2 a510d002c612c610   	+DEC32 d4
  1169  76ea a728               	lda [a2]
  1170  76ec 29ff00             	and #$00ff
  1171  76ef e628d002e62a       	+INC32 a2
  1172  76f5 20e075             	jsr pk_glyph
  1173  76f8 a724               	lda [a1]			; its width
  1174  76fa 29ff00             	and #$00ff
  1175  76fd 48                 	pha
  1176  76fe e624d002e626       	+INC32 a1
  1177  7704 a518850ca51a850e   	+MOV32 d6,d3			; row by row
  1178  770c a90800             	lda #8
  1179  770f 8530               	sta a4
  1180                          @row:
  1181  7711 a724               	lda [a1]
  1182  7713 29ff00             	and #$00ff
  1183  7716 852c               	sta a3
  1184  7718 e624d002e626       	+INC32 a1
  1185  771e a52c               	lda a3
  1186  7720 f025               	beq @rn				; nothing on this row
  1187  7722 a5148508a516850a   	+MOV32 d5,d2
  1188                          @col:
  1189  772a a508               	lda d2
  1190  772c 38                 	sec
  1191  772d e514               	sbc d5
  1192  772f c301               	cmp 1,s
  1193  7731 b014               	bcs @rn
  1194  7733 062c               	asl a3				; bit 7 is the left pixel
  1195  7735 a52c               	lda a3
  1196  7737 890001             	bit #$0100
  1197  773a f003               	beq @cn
  1198  773c 20c347             	jsr pset
  1199                          @cn:
  1200  773f e608d002e60a       	+INC32 d2
  1201  7745 80e3               	bra @col
  1202                          @rn:
  1203  7747 e60cd002e60e       	+INC32 d3
  1204  774d c630               	dec a4
  1205  774f 10c0               	bpl @row
  1206  7751 68                 	pla
  1207  7752 38                 	sec				; on to the next letter, a pixel further
  1208  7753 6514               	adc d5
  1209  7755 8514               	sta d5
  1210  7757 a516               	lda d5+2
  1211  7759 690000             	adc #0
  1212  775c 8516               	sta d5+2
  1213  775e 4cdc76             	jmp @ch
  1214                          @r:
  1215  7761 60                 	rts
  1216                          
  1217                          ; TEXTWIDTH(text$): how many pixels wide DRAWTEXT draws it (the letters and the 1 pixel
  1218                          ; gaps between them; 0 for "")
  1219                          fn_textwidth:
  1220  7762 204b84             	jsr pstrarg
  1221  7765 a08400b7388528c8...	+LDD32 D_VA+4,a2
  1222  7772 a08800b7388510c8...	+LDD32 D_VA+8,d4
  1223  777f 64046406           	+CLR32 d1			; the width
  1224  7783 a5100512           	+TST32 d4
  1225  7787 f032               	beq @r
  1226                          @l:
  1227  7789 a728               	lda [a2]
  1228  778b 29ff00             	and #$00ff
  1229  778e e628d002e62a       	+INC32 a2
  1230  7794 20e075             	jsr pk_glyph
  1231  7797 a724               	lda [a1]
  1232  7799 29ff00             	and #$00ff
  1233  779c 38                 	sec				; and the gap after it
  1234  779d 6504               	adc d1
  1235  779f 8504               	sta d1
  1236  77a1 9002               	bcc @n
  1237  77a3 e606               	inc d1+2
  1238                          @n:
  1239  77a5 a510d002c612c610   	+DEC32 d4
  1240  77ad a5100512           	+TST32 d4
  1241  77b1 d0d6               	bne @l
  1242  77b3 a504d002c606c604   	+DEC32 d1			; (no gap after the last one)
  1243                          @r:
  1244  77bb 64006402           	+CLR32 d0
  1245  77bf 4c5f84             	jmp setint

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
    29  77c2 a00800             	ldy #8
    30  77c5 b720               -	lda [a0],y
    31  77c7 972c               	sta [a3],y
    32  77c9 88                 	dey
    33  77ca 88                 	dey
    34  77cb 10f8               	bpl -
    35  77cd 60                 	rts
    36                          
    37                          ; FPACC = the 10 bytes at D_VA+4 / at A0+4; and back. They keep the pseudo registers
    38                          nm_vain:
    39  77ce 200278             	jsr nm_pva
    40                          nm_fin:
    41  77d1 a00000             	ldy #0
    42  77d4 bb                 -	tyx
    43  77d5 b780               	lda [nm_p],y
    44  77d7 9fe0fc1b           	sta FPACC,x
    45  77db c8                 	iny
    46  77dc c8                 	iny
    47  77dd c00a00             	cpy #10
    48  77e0 d0f2               	bne -
    49  77e2 60                 	rts
    50                          nm_a0in:
    51  77e3 201278             	jsr nm_pa0
    52  77e6 80e9               	bra nm_fin
    53                          nm_vaout:
    54  77e8 200278             	jsr nm_pva
    55  77eb 8003               	bra nm_fout
    56                          nm_a0out:
    57  77ed 201278             	jsr nm_pa0
    58                          nm_fout:
    59  77f0 a00000             	ldy #0
    60  77f3 bb                 -	tyx
    61  77f4 bfe0fc1b           	lda FPACC,x
    62  77f8 9780               	sta [nm_p],y
    63  77fa c8                 	iny
    64  77fb c8                 	iny
    65  77fc c00a00             	cpy #10
    66  77ff d0f2               	bne -
    67  7801 60                 	rts
    68                          nm_pva:
    69  7802 18a5386984008580...	+LEAD D_VA+4,nm_p
    70  7811 60                 	rts
    71                          nm_pa0:
    72  7812 18                 	clc
    73  7813 a520               	lda a0
    74  7815 690400             	adc #4
    75  7818 8580               	sta nm_p
    76  781a a522               	lda a0+2
    77  781c 690000             	adc #0
    78  781f 8582               	sta nm_p+2
    79  7821 60                 	rts
    80                          
    81                          ; FP_CLASS on FACC -> A = FPCOND
    82                          nm_class:
    83  7822 e220               	+A8
    84  7824 a920               	lda #X
    85  7826 8f53fc1b           	sta FP_CLASS
    86  782a afbffc1b           	lda FPCOND
    87  782e c220               	+A16
    88  7830 29ff00             	and #$00ff
    89  7833 60                 	rts
    90                          
    91                          ; FACC after an operation: infinite -> Overflow, not a number -> Illegal function call
    92                          fcheck:
    93  7834 202278             	jsr nm_class
    94  7837 892000             	bit #$20
    95  783a d038               	bne nm_ov
    96  783c 891000             	bit #$10
    97  783f d039               	bne nm_fc
    98  7841 60                 	rts
    99                          
   100                          ; D0:D1 to FPINT (little endian). keeps all registers
   101                          wrfpint:
   102  7842 a504               	lda d1
   103  7844 8fd8fc1b           	sta FPINT
   104  7848 a506               	lda d1+2
   105  784a 8fdafc1b           	sta FPINT+2
   106  784e a500               	lda d0
   107  7850 8fdcfc1b           	sta FPINT+4
   108  7854 a502               	lda d0+2
   109  7856 8fdefc1b           	sta FPINT+6
   110  785a 60                 	rts
   111                          
   112                          ; FPINT -> D0:D1
   113                          rdfpint:
   114  785b afd8fc1b           	lda FPINT
   115  785f 8504               	sta d1
   116  7861 afdafc1b           	lda FPINT+2
   117  7865 8506               	sta d1+2
   118  7867 afdcfc1b           	lda FPINT+4
   119  786b 8500               	sta d0
   120  786d afdefc1b           	lda FPINT+6
   121  7871 8502               	sta d0+2
   122  7873 60                 	rts
   123                          
   124                          nm_ov:
   125  7874 a904004c691f       	+ERROR E_OV
   126                          nm_fc:
   127  787a a906004c691f       	+ERROR E_FC
   128                          nm_tm:
   129  7880 a903004c691f       	+ERROR E_TM
   130                          nm_om:
   131  7886 a901004c691f       	+ERROR E_OM
   132                          nm_ls:
   133  788c a90c004c691f       	+ERROR E_LS
   134                          
   135                          ; the value at A0 to an integer (floats are rounded), in place -> D0:D1. keeps A0-A2
   136                          toint:
   137  7892 a720               	lda [a0]
   138  7894 c90100             	cmp #T_INT
   139  7897 d014               	bne @f
   140  7899 a00400             	ldy #4				; D0:D1 = the 8 bytes at A0+4 (high long first)
   141  789c a20000             	ldx #0
   142  789f b720               -	lda [a0],y
   143  78a1 9500               	sta d0,x
   144  78a3 c8                 	iny
   145  78a4 c8                 	iny
   146  78a5 e8                 	inx
   147  78a6 e8                 	inx
   148  78a7 e00800             	cpx #8
   149  78aa d0f3               	bne -
   150  78ac 60                 	rts
   151                          @f:
   152  78ad c90200             	cmp #T_FLT
   153  78b0 d0ce               	bne nm_tm
   154  78b2 20e377             	jsr nm_a0in
   155  78b5 e220               	+A8
   156  78b7 a927               	lda #X+7			; round
   157  78b9 8f52fc1b           	sta FP_FUNC
   158  78bd a920               	lda #X
   159  78bf 8f54fc1b           	sta FP_ISAVEC
   160  78c3 afbffc1b           	lda FPCOND
   161  78c7 c220               	+A16
   162  78c9 292000             	and #$20
   163  78cc d0a6               	bne nm_ov
   164  78ce 205b78             	jsr rdfpint
   165  78d1 a90100             	lda #T_INT
   166  78d4 8720               	sta [a0]
   167  78d6 a00400             	ldy #4
   168  78d9 a20000             	ldx #0
   169  78dc b500               -	lda d0,x
   170  78de 9720               	sta [a0],y
   171  78e0 c8                 	iny
   172  78e1 c8                 	iny
   173  78e2 e8                 	inx
   174  78e3 e8                 	inx
   175  78e4 e00800             	cpx #8
   176  78e7 d0f3               	bne -
   177  78e9 60                 	rts
   178                          
   179                          ; the value at A0 to a float, in place. keeps A0-A2 (and all the others)
   180                          toflt:
   181  78ea a720               	lda [a0]
   182  78ec c90200             	cmp #T_FLT
   183  78ef f03b               	beq @r
   184  78f1 c90100             	cmp #T_INT
   185  78f4 d08a               	bne nm_tm
   186  78f6 a00800             	ldy #8				; FPINT = the low long, then the high long
   187  78f9 b720               	lda [a0],y
   188  78fb 8fd8fc1b           	sta FPINT
   189  78ff a00a00             	ldy #10
   190  7902 b720               	lda [a0],y
   191  7904 8fdafc1b           	sta FPINT+2
   192  7908 a00400             	ldy #4
   193  790b b720               	lda [a0],y
   194  790d 8fdcfc1b           	sta FPINT+4
   195  7911 a00600             	ldy #6
   196  7914 b720               	lda [a0],y
   197  7916 8fdefc1b           	sta FPINT+6
   198  791a e220               	+A8
   199  791c a920               	lda #X
   200  791e 8f47fc1b           	sta FP_ILOAD
   201  7922 c220               	+A16
   202  7924 a90200             	lda #T_FLT
   203  7927 8720               	sta [a0]
   204  7929 20ed77             	jsr nm_a0out
   205                          @r:
   206  792c 60                 	rts
   207                          
   208                          ; compare D0:D1 with D2:D3 (signed) -> D4 = 1 equal, 2 less, 4 greater
   209                          cmp64:
   210  792d a50a               	lda d2+2
   211  792f 490080             	eor #$8000
   212  7932 8598               	sta nm_s
   213  7934 a502               	lda d0+2
   214  7936 490080             	eor #$8000
   215  7939 c598               	cmp nm_s
   216  793b d012               	bne @ne
   217  793d a500               	lda d0
   218  793f c508               	cmp d2
   219  7941 d00c               	bne @ne
   220  7943 a506               	lda d1+2
   221  7945 c50e               	cmp d3+2
   222  7947 d006               	bne @ne
   223  7949 a504               	lda d1
   224  794b c50c               	cmp d3
   225  794d f00c               	beq nm_eq
   226                          @ne:
   227  794f 9005               	bcc nm_lt
   228                          nm_gt:
   229  7951 a90400             	lda #4
   230  7954 8008               	bra nm_d4
   231                          nm_lt:
   232  7956 a90200             	lda #2
   233  7959 8003               	bra nm_d4
   234                          nm_eq:
   235  795b a90100             	lda #1
   236                          nm_d4:
   237  795e 8510               	sta d4
   238  7960 6412               	stz d4+2
   239  7962 60                 	rts
   240                          
   241                          ; compare the strings VB and VA -> D4 = 1 equal, 2 less, 4 greater
   242                          strcmp:
   243  7963 a09400b7388520c8...	+LDD32 D_VB+4,a0
   244  7970 a09800b7388500c8...	+LDD32 D_VB+8,d0
   245  797d a08400b7388524c8...	+LDD32 D_VA+4,a1
   246  798a a08800b7388504c8...	+LDD32 D_VA+8,d1
   247  7997 a502c506d004a500...	+CMP32 d1,d0			; the shorter length (strings are at most 65535 long)
   248  79a1 a600               	ldx d0
   249  79a3 9002               	bcc @m
   250  79a5 a604               	ldx d1
   251                          @m:
   252  79a7 a00000             	ldy #0
   253  79aa e00000             	cpx #0
   254  79ad f010               	beq @len
   255                          @l:
   256  79af e220               	+A8
   257  79b1 b720               	lda [a0],y
   258  79b3 d724               	cmp [a1],y
   259  79b5 c220               	+A16
   260  79b7 909d               	bcc nm_lt
   261  79b9 d096               	bne nm_gt
   262  79bb c8                 	iny
   263  79bc ca                 	dex
   264  79bd d0f0               	bne @l
   265                          @len:
   266  79bf a502c506d004a500...	+CMP32 d1,d0
   267  79c9 908b               	bcc nm_lt
   268  79cb d084               	bne nm_gt
   269  79cd 808c               	bra nm_eq
   270                          
   271                          ; D0 = D0 * D1, the low 32 bits. keeps D1-D7
   272                          mul32lo:
   273  79cf 20ef79             	jsr nm_mu
   274  79d2 a5688500a56a8502   	+MOV32 rt_r,d0
   275  79da 60                 	rts
   276                          
   277                          ; D0:D1 = D0 * D1 (unsigned 32 x 32 -> 64). keeps D2-D7
   278                          umul32:
   279  79db 20ef79             	jsr nm_mu
   280  79de a5688504a56a8506   	+MOV32 rt_r,d1
   281  79e6 a56c8500a56e8502   	+MOV32 rt_r+4,d0
   282  79ee 60                 	rts
   283                          
   284                          nm_mu:
   285  79ef a5008560a5028562   	+MOV32 d0,rt_x
   286  79f7 a5048564a5068566   	+MOV32 d1,rt_y
   287  79ff 4cf600             	jmp rt_mulu32
   288                          
   289                          ; D0:D1 = D0:D1 * D2:D3 (the low 64 bits). keeps D2-D7
   290                          mul64:
   291  7a02 a5048560a5068562   	+MOV32 d1,rt_x			; alo*blo, 64 bits
   292  7a0a a50c8564a50e8566   	+MOV32 d3,rt_y
   293  7a12 20f600             	jsr rt_mulu32
   294  7a15 a20600             	ldx #6
   295  7a18 b568               -	lda rt_r,x
   296  7a1a 9588               	sta nm_w,x
   297  7a1c ca                 	dex
   298  7a1d ca                 	dex
   299  7a1e 10f8               	bpl -
   300  7a20 a5008560a5028562   	+MOV32 d0,rt_x			; + ahi*blo << 32
   301  7a28 a50c8564a50e8566   	+MOV32 d3,rt_y
   302  7a30 20577a             	jsr nm_mad
   303  7a33 a5048560a5068562   	+MOV32 d1,rt_x			; + alo*bhi << 32
   304  7a3b a5088564a50a8566   	+MOV32 d2,rt_y
   305  7a43 20577a             	jsr nm_mad
   306  7a46 a5888504a58a8506   	+MOV32 nm_w,d1
   307  7a4e a58c8500a58e8502   	+MOV32 nm_w+4,d0
   308  7a56 60                 	rts
   309                          
   310                          nm_mad:
   311  7a57 20f600             	jsr rt_mulu32
   312  7a5a 18                 	clc
   313  7a5b a58c               	lda nm_w+4
   314  7a5d 6568               	adc rt_r
   315  7a5f 858c               	sta nm_w+4
   316  7a61 a58e               	lda nm_w+6
   317  7a63 656a               	adc rt_r+2
   318  7a65 858e               	sta nm_w+6
   319  7a67 60                 	rts
   320                          
   321                          ; the 64 bit number at direct page X (high long), X+4 (low long) = -itself
   322                          nm_neg64:
   323  7a68 38                 	sec
   324  7a69 a90000             	lda #0
   325  7a6c f504               	sbc 4,x
   326  7a6e 9504               	sta 4,x
   327  7a70 a90000             	lda #0
   328  7a73 f506               	sbc 6,x
   329  7a75 9506               	sta 6,x
   330  7a77 a90000             	lda #0
   331  7a7a f500               	sbc 0,x
   332  7a7c 9500               	sta 0,x
   333  7a7e a90000             	lda #0
   334  7a81 f502               	sbc 2,x
   335  7a83 9502               	sta 2,x
   336  7a85 60                 	rts
   337                          
   338                          ; D0:D1 / D2:D3 (signed, rounding toward zero) -> D0:D1 quotient, D2:D3 remainder (with
   339                          ; the sign of the dividend). keeps D4-D7
   340                          divs64:
   341  7a86 a508               	lda d2
   342  7a88 050a               	ora d2+2
   343  7a8a 050c               	ora d3
   344  7a8c 050e               	ora d3+2
   345  7a8e d006               	bne @go
   346  7a90 a905004c691f       	+ERROR E_DZ
   347                          @go:
   348  7a96 6498               	stz nm_s
   349  7a98 a502               	lda d0+2
   350  7a9a 100b               	bpl @p1
   351  7a9c a20000             	ldx #d0
   352  7a9f 20687a             	jsr nm_neg64
   353  7aa2 a90300             	lda #3
   354  7aa5 8598               	sta nm_s
   355                          @p1:
   356  7aa7 a50a               	lda d2+2
   357  7aa9 100d               	bpl @p2
   358  7aab a20800             	ldx #d2
   359  7aae 20687a             	jsr nm_neg64
   360  7ab1 a598               	lda nm_s
   361  7ab3 490100             	eor #1
   362  7ab6 8598               	sta nm_s
   363                          @p2:
   364  7ab8 6488               	stz nm_w			; the remainder (little endian)
   365  7aba 648a               	stz nm_w+2
   366  7abc 648c               	stz nm_w+4
   367  7abe 648e               	stz nm_w+6
   368  7ac0 a24000             	ldx #64
   369                          @l:
   370  7ac3 0604               	asl d1
   371  7ac5 2606               	rol d1+2
   372  7ac7 2600               	rol d0
   373  7ac9 2602               	rol d0+2
   374  7acb 2688               	rol nm_w
   375  7acd 268a               	rol nm_w+2
   376  7acf 268c               	rol nm_w+4
   377  7ad1 268e               	rol nm_w+6
   378  7ad3 a58e               	lda nm_w+6
   379  7ad5 c50a               	cmp d2+2
   380  7ad7 d010               	bne @c
   381  7ad9 a58c               	lda nm_w+4
   382  7adb c508               	cmp d2
   383  7add d00a               	bne @c
   384  7adf a58a               	lda nm_w+2
   385  7ae1 c50e               	cmp d3+2
   386  7ae3 d004               	bne @c
   387  7ae5 a588               	lda nm_w
   388  7ae7 c50c               	cmp d3
   389                          @c:
   390  7ae9 901b               	bcc @nx
   391  7aeb 38                 	sec
   392  7aec a588               	lda nm_w
   393  7aee e50c               	sbc d3
   394  7af0 8588               	sta nm_w
   395  7af2 a58a               	lda nm_w+2
   396  7af4 e50e               	sbc d3+2
   397  7af6 858a               	sta nm_w+2
   398  7af8 a58c               	lda nm_w+4
   399  7afa e508               	sbc d2
   400  7afc 858c               	sta nm_w+4
   401  7afe a58e               	lda nm_w+6
   402  7b00 e50a               	sbc d2+2
   403  7b02 858e               	sta nm_w+6
   404  7b04 e604               	inc d1				; a quotient bit (bit 0 is clear after the shift)
   405                          @nx:
   406  7b06 ca                 	dex
   407  7b07 d0ba               	bne @l
   408  7b09 a588850ca58a850e   	+MOV32 nm_w,d3
   409  7b11 a58c8508a58e850a   	+MOV32 nm_w+4,d2
   410  7b19 4698               	lsr nm_s
   411  7b1b 9006               	bcc @q
   412  7b1d a20000             	ldx #d0
   413  7b20 20687a             	jsr nm_neg64
   414                          @q:
   415  7b23 4698               	lsr nm_s
   416  7b25 9006               	bcc @r
   417  7b27 a20800             	ldx #d2
   418  7b2a 20687a             	jsr nm_neg64
   419                          @r:
   420  7b2d 60                 	rts
   421                          
   422                          ; D0:D1 as signed decimal text -> A0 (zero terminated, in D_NUMBUF). keeps D0-D7/A1-A6
   423                          itoa:
   424  7b2e a5008588a502858a   	+MOV32 d0,nm_w			; nm_w = |D0:D1| (high long first)
   425  7b36 a504858ca506858e   	+MOV32 d1,nm_w+4
   426  7b3e 6498               	stz nm_s
   427  7b40 a502               	lda d0+2
   428  7b42 1008               	bpl @p
   429  7b44 e698               	inc nm_s
   430  7b46 a28800             	ldx #nm_w
   431  7b49 20687a             	jsr nm_neg64
   432                          @p:
   433  7b4c a02801             	ldy #D_NUMBUF+40
   434  7b4f a90000             	lda #0
   435                          @l:
   436  7b52 e220               	+A8
   437  7b54 9738               	sta [a6],y
   438  7b56 c220               	+A16
   439  7b58 a90000             	lda #0				; nm_w = nm_w / 10, A = the remainder
   440  7b5b a24000             	ldx #64
   441                          @d:
   442  7b5e 068c               	asl nm_w+4
   443  7b60 268e               	rol nm_w+6
   444  7b62 2688               	rol nm_w
   445  7b64 268a               	rol nm_w+2
   446  7b66 2a                 	rol
   447  7b67 c90a00             	cmp #10
   448  7b6a 9005               	bcc @n
   449  7b6c e90a00             	sbc #10
   450  7b6f e68c               	inc nm_w+4
   451                          @n:
   452  7b71 ca                 	dex
   453  7b72 d0ea               	bne @d
   454  7b74 093000             	ora #'0'
   455  7b77 88                 	dey
   456  7b78 a688               	ldx nm_w
   457  7b7a d0d6               	bne @l
   458  7b7c a68a               	ldx nm_w+2
   459  7b7e d0d2               	bne @l
   460  7b80 a68c               	ldx nm_w+4
   461  7b82 d0ce               	bne @l
   462  7b84 a68e               	ldx nm_w+6
   463  7b86 d0ca               	bne @l
   464  7b88 e220               	+A8
   465  7b8a 9738               	sta [a6],y
   466  7b8c c220               	+A16
   467  7b8e a598               	lda nm_s
   468  7b90 f00a               	beq nm_a0y
   469  7b92 88                 	dey
   470  7b93 a92d00             	lda #'-'
   471  7b96 e220               	+A8
   472  7b98 9738               	sta [a6],y
   473  7b9a c220               	+A16
   474                          ; A0 = A6 + Y
   475                          nm_a0y:
   476  7b9c 98                 	tya
   477  7b9d 18                 	clc
   478  7b9e 6538               	adc a6
   479  7ba0 8520               	sta a0
   480  7ba2 a53a               	lda a6+2
   481  7ba4 690000             	adc #0
   482  7ba7 8522               	sta a0+2
   483  7ba9 60                 	rts
   484                          
   485                          ; VA (a number) as text -> A0 (zero terminated), no spaces added
   486                          numtext:
   487  7baa a08000b738         	+LDD D_VA
   488  7baf c90100             	cmp #T_INT
   489  7bb2 d01d               	bne @f
   490  7bb4 a08400b7388500c8...	+LDD32 D_VA+4,d0
   491  7bc1 a08800b7388504c8...	+LDD32 D_VA+8,d1
   492  7bce 4c2e7b             	jmp itoa
   493                          @f:
   494  7bd1 20ce77             	jsr nm_vain
   495  7bd4 e220               	+A8
   496  7bd6 a932               	lda #X+18			; 18 significant digits
   497  7bd8 8f51fc1b           	sta FP_TOA
   498  7bdc a20000             	ldx #0
   499  7bdf a00001             	ldy #D_NUMBUF
   500  7be2 bfc0fc1b           -	lda FPASCII,x
   501  7be6 9738               	sta [a6],y
   502  7be8 f00b               	beq @z
   503  7bea e8                 	inx
   504  7beb c8                 	iny
   505  7bec e02000             	cpx #32
   506  7bef d0f1               	bne -
   507  7bf1 a900               	lda #0
   508  7bf3 9738               	sta [a6],y
   509                          @z:
   510  7bf5 c220               	+A16
   511  7bf7 a00001             	ldy #D_NUMBUF
   512  7bfa 209c7b             	jsr nm_a0y
   513  7bfd a720               	lda [a0]			; -0 is 0
   514  7bff c92d30             	cmp #'-'+'0'*256
   515  7c02 d010               	bne @r
   516  7c04 a00200             	ldy #2
   517  7c07 b720               	lda [a0],y
   518  7c09 29ff00             	and #$00ff
   519  7c0c d006               	bne @r
   520  7c0e e620d002e622       	+INC32 a0
   521                          @r:
   522  7c14 60                 	rts
   523                          
   524                          ; is the character in A (low byte) a hex digit? -> carry clear and A = its value if so
   525                          nm_hexa:
   526  7c15 29ff00             	and #$00ff
   527  7c18 c96100             	cmp #'a'
   528  7c1b 9003               	bcc @u
   529  7c1d e92000             	sbc #$20
   530                          @u:
   531  7c20 38                 	sec
   532  7c21 e93000             	sbc #'0'
   533  7c24 9014               	bcc @no
   534  7c26 c90a00             	cmp #10
   535  7c29 900d               	bcc @ok
   536  7c2b e90700             	sbc #7
   537  7c2e c90a00             	cmp #10
   538  7c31 9007               	bcc @no
   539  7c33 c91000             	cmp #16
   540  7c36 b001               	bcs @r
   541                          @ok:
   542  7c38 18                 	clc
   543                          @r:
   544  7c39 60                 	rts
   545                          @no:
   546  7c3a 38                 	sec
   547  7c3b 60                 	rts
   548                          
   549                          ; is the character in A a digit? carry clear if so. keeps A
   550                          nm_dig:
   551  7c3c c93000             	cmp #'0'
   552  7c3f 9004               	bcc @no
   553  7c41 c93a00             	cmp #'9'+1
   554  7c44 60                 	rts
   555                          @no:
   556  7c45 38                 	sec
   557  7c46 60                 	rts
   558                          
   559                          ; is D0.B a hex digit? -> D0 = its value, carry clear if so
   560                          hexval:
   561  7c47 a500               	lda d0
   562  7c49 20157c             	jsr nm_hexa
   563  7c4c b002               	bcs @r
   564  7c4e 8500               	sta d0
   565                          @r:
   566  7c50 60                 	rts
   567                          
   568                          ; D0:D1 = D0:D1 << 1
   569                          nm_x2:
   570  7c51 0604               	asl d1
   571  7c53 2606               	rol d1+2
   572  7c55 2600               	rol d0
   573  7c57 2602               	rol d0+2
   574  7c59 60                 	rts
   575                          
   576                          ; hex digits at A0 -> D0:D1, D2 = how many. Overflow if more than 16
   577                          hexnum:
   578  7c5a 64006402           	+CLR32 d0
   579  7c5e 64046406           	+CLR32 d1
   580  7c62 6408640a           	+CLR32 d2
   581                          @l:
   582  7c66 a720               	lda [a0]
   583  7c68 20157c             	jsr nm_hexa
   584  7c6b b024               	bcs @e
   585  7c6d 850c               	sta d3
   586  7c6f 640e               	stz d3+2
   587  7c71 e620d002e622       	+INC32 a0
   588  7c77 e608               	inc d2
   589  7c79 a508               	lda d2
   590  7c7b c91100             	cmp #17
   591  7c7e b012               	bcs @ov
   592  7c80 a20400             	ldx #4
   593  7c83 20517c             -	jsr nm_x2
   594  7c86 ca                 	dex
   595  7c87 d0fa               	bne -
   596  7c89 a504               	lda d1
   597  7c8b 050c               	ora d3
   598  7c8d 8504               	sta d1
   599  7c8f 80d5               	bra @l
   600                          @e:
   601  7c91 60                 	rts
   602                          @ov:
   603  7c92 4c7478             	jmp nm_ov
   604                          
   605                          ; a number at A0 -> VA, A0 after it. N set (D0 = -1) if there isn't one. Forms: 123 (an
   606                          ; integer), 1.5 or 1E10 (a float), &HFF or 0FFh (hex, 64 bits)
   607                          parsenum:
   608  7c95 a720               	lda [a0]
   609  7c97 29ff00             	and #$00ff
   610  7c9a c92600             	cmp #'&'
   611  7c9d d02b               	bne @h
   612  7c9f a00100             	ldy #1
   613  7ca2 b720               	lda [a0],y
   614  7ca4 29ff00             	and #$00ff
   615  7ca7 c94800             	cmp #'H'
   616  7caa f005               	beq @amp
   617  7cac c96800             	cmp #'h'
   618  7caf d016               	bne @fl
   619                          @amp:
   620  7cb1 18a5206902008520...	+ADDI32 2,a0
   621  7cc0 205a7c             	jsr hexnum
   622  7cc3 a508               	lda d2
   623  7cc5 d02d               	bne @int
   624                          @fl:
   625  7cc7 828001             	brl @fail
   626                          @h:
   627  7cca a00000             	ldy #0				; hex with an h at the end? (it has to start with a digit)
   628                          @hl:
   629  7ccd b720               	lda [a0],y
   630  7ccf 20157c             	jsr nm_hexa
   631  7cd2 b003               	bcs @he
   632  7cd4 c8                 	iny
   633  7cd5 80f6               	bra @hl
   634                          @he:
   635  7cd7 c00000             	cpy #0
   636  7cda f023               	beq @dec
   637  7cdc b720               	lda [a0],y
   638  7cde 29ff00             	and #$00ff
   639  7ce1 c94800             	cmp #'H'
   640  7ce4 f005               	beq @hx
   641  7ce6 c96800             	cmp #'h'
   642  7ce9 d014               	bne @dec
   643                          @hx:
   644  7ceb 205a7c             	jsr hexnum
   645  7cee e620d002e622       	+INC32 a0			; the h
   646                          @int:
   647  7cf4 205f84             	jsr setint
   648  7cf7 a90000             	lda #0
   649  7cfa 8500               	sta d0
   650  7cfc 8502               	sta d0+2
   651  7cfe 60                 	rts
   652                          @dec:
   653  7cff a00000             	ldy #0				; Y: length so far
   654  7d02 a20000             	ldx #0				; digits
   655  7d05 649a               	stz nm_f			; float?
   656                          @d1:
   657  7d07 b720               	lda [a0],y
   658  7d09 29ff00             	and #$00ff
   659  7d0c 203c7c             	jsr nm_dig
   660  7d0f b004               	bcs @pt
   661  7d11 c8                 	iny
   662  7d12 e8                 	inx
   663  7d13 80f2               	bra @d1
   664                          @pt:
   665  7d15 c92e00             	cmp #'.'
   666  7d18 d011               	bne @ex
   667  7d1a e69a               	inc nm_f
   668  7d1c c8                 	iny
   669                          @d2:
   670  7d1d b720               	lda [a0],y
   671  7d1f 29ff00             	and #$00ff
   672  7d22 203c7c             	jsr nm_dig
   673  7d25 b004               	bcs @ex
   674  7d27 c8                 	iny
   675  7d28 e8                 	inx
   676  7d29 80f2               	bra @d2
   677                          @ex:
   678  7d2b 869c               	stx nm_n
   679  7d2d 8a                 	txa
   680  7d2e f03b               	beq @chk			; no digits: fails below
   681  7d30 b720               	lda [a0],y
   682  7d32 29ff00             	and #$00ff
   683  7d35 c94500             	cmp #'E'
   684  7d38 f005               	beq @e1
   685  7d3a c96500             	cmp #'e'
   686  7d3d d02c               	bne @chk
   687                          @e1:
   688  7d3f bb                 	tyx				; in case it isn't an exponent
   689  7d40 c8                 	iny
   690  7d41 b720               	lda [a0],y
   691  7d43 29ff00             	and #$00ff
   692  7d46 c92b00             	cmp #'+'
   693  7d49 f005               	beq @e2
   694  7d4b c92d00             	cmp #'-'
   695  7d4e d001               	bne @e3
   696                          @e2:
   697  7d50 c8                 	iny
   698                          @e3:
   699  7d51 b720               	lda [a0],y
   700  7d53 29ff00             	and #$00ff
   701  7d56 203c7c             	jsr nm_dig
   702  7d59 9003               	bcc @e4
   703  7d5b 9b                 	txy				; not an exponent after all
   704  7d5c 800d               	bra @chk
   705                          @e4:
   706  7d5e e69a               	inc nm_f
   707                          @e5:
   708  7d60 c8                 	iny
   709  7d61 b720               	lda [a0],y
   710  7d63 29ff00             	and #$00ff
   711  7d66 203c7c             	jsr nm_dig
   712  7d69 90f5               	bcc @e5
   713                          @chk:
   714  7d6b 849e               	sty nm_len			; nm_st = the start, A0 after the number
   715  7d6d a52085a0a52285a2   	+MOV32 a0,nm_st
   716  7d75 98                 	tya
   717  7d76 18                 	clc
   718  7d77 6520               	adc a0
   719  7d79 8520               	sta a0
   720  7d7b a522               	lda a0+2
   721  7d7d 690000             	adc #0
   722  7d80 8522               	sta a0+2
   723  7d82 a59c               	lda nm_n
   724  7d84 d003               	bne @nz
   725  7d86 4c4a7e             	jmp @fail
   726                          @nz:
   727  7d89 a59a               	lda nm_f
   728  7d8b d075               	bne @flt
   729  7d8d a59c               	lda nm_n
   730  7d8f c91400             	cmp #20
   731  7d92 b06e               	bcs @flt
   732                          	; an integer of up to 19 digits (too big for 64 bits signed: a float)
   733  7d94 64006402           	+CLR32 d0
   734  7d98 64046406           	+CLR32 d1
   735  7d9c a00000             	ldy #0
   736                          @il:
   737  7d9f c49e               	cpy nm_len
   738  7da1 f058               	beq @ichk
   739  7da3 20517c             	jsr nm_x2			; *2
   740  7da6 a5008590a5028592   	+MOV32 d0,nm_t
   741  7dae a5048594a5068596   	+MOV32 d1,nm_t+4
   742  7db6 20517c             	jsr nm_x2			; *8
   743  7db9 20517c             	jsr nm_x2
   744  7dbc b7a0               	lda [nm_st],y			; + the digit
   745  7dbe 29ff00             	and #$00ff
   746  7dc1 38                 	sec
   747  7dc2 e93000             	sbc #'0'
   748  7dc5 18                 	clc
   749  7dc6 6504               	adc d1
   750  7dc8 8504               	sta d1
   751  7dca a506               	lda d1+2
   752  7dcc 690000             	adc #0
   753  7dcf 8506               	sta d1+2
   754  7dd1 a500               	lda d0
   755  7dd3 690000             	adc #0
   756  7dd6 8500               	sta d0
   757  7dd8 a502               	lda d0+2
   758  7dda 690000             	adc #0
   759  7ddd 8502               	sta d0+2
   760  7ddf 18                 	clc				; + *2
   761  7de0 a504               	lda d1
   762  7de2 6594               	adc nm_t+4
   763  7de4 8504               	sta d1
   764  7de6 a506               	lda d1+2
   765  7de8 6596               	adc nm_t+6
   766  7dea 8506               	sta d1+2
   767  7dec a500               	lda d0
   768  7dee 6590               	adc nm_t
   769  7df0 8500               	sta d0
   770  7df2 a502               	lda d0+2
   771  7df4 6592               	adc nm_t+2
   772  7df6 8502               	sta d0+2
   773  7df8 c8                 	iny
   774  7df9 80a4               	bra @il
   775                          @ichk:
   776  7dfb a502               	lda d0+2
   777  7dfd 3003               	bmi @flt
   778  7dff 4cf47c             	jmp @int
   779                          @flt:
   780                          	; the driver reads it
   781  7e02 a59e               	lda nm_len
   782  7e04 c92000             	cmp #32
   783  7e07 b041               	bcs @fail
   784  7e09 a00000             	ldy #0
   785  7e0c e220               	+A8
   786  7e0e c49e               -	cpy nm_len
   787  7e10 f00a               	beq +
   788  7e12 b7a0               	lda [nm_st],y
   789  7e14 bb                 	tyx
   790  7e15 9fc0fc1b           	sta FPASCII,x
   791  7e19 c8                 	iny
   792  7e1a 80f2               	bra -
   793  7e1c bb                 +	tyx
   794  7e1d a900               	lda #0
   795  7e1f 9fc0fc1b           	sta FPASCII,x
   796  7e23 a920               	lda #X
   797  7e25 8f50fc1b           	sta FP_FROMA
   798  7e29 afbffc1b           	lda FPCOND
   799  7e2d c220               	+A16
   800  7e2f 294000             	and #$40
   801  7e32 d016               	bne @fail
   802  7e34 203478             	jsr fcheck
   803  7e37 20e877             	jsr nm_vaout
   804  7e3a a90200             	lda #T_FLT
   805  7e3d a080009738         	+STD D_VA
   806  7e42 a90000             	lda #0
   807  7e45 8500               	sta d0
   808  7e47 8502               	sta d0+2
   809  7e49 60                 	rts
   810                          @fail:
   811  7e4a a9ffff             	lda #$ffff
   812  7e4d 8500               	sta d0
   813  7e4f 8502               	sta d0+2
   814  7e51 60                 	rts
   815                          
   816                          ; text at A0, length D0, to a number in VA. D0 = 0 if it was all a number (spaces around
   817                          ; it are fine), 1 if a number had other text after it, -1 if there was no number (VA = 0)
   818                          strnum:
   819  7e52 a502               	lda d0+2
   820  7e54 d007               	bne @63
   821  7e56 a500               	lda d0
   822  7e58 c94000             	cmp #64
   823  7e5b 9003               	bcc @c
   824                          @63:
   825  7e5d a93f00             	lda #63
   826                          @c:
   827  7e60 aa                 	tax
   828  7e61 18a5386940018524...	+LEAD D_SCRATCH,a1
   829  7e70 a00000             	ldy #0
   830  7e73 e220               	+A8
   831  7e75 e00000             	cpx #0
   832  7e78 f008               	beq @z
   833  7e7a b720               -	lda [a0],y
   834  7e7c 9724               	sta [a1],y
   835  7e7e c8                 	iny
   836  7e7f ca                 	dex
   837  7e80 d0f8               	bne -
   838                          @z:
   839  7e82 a900               	lda #0
   840  7e84 9724               	sta [a1],y
   841  7e86 c220               	+A16
   842  7e88 a5248520a5268522   	+MOV32 a1,a0
   843  7e90 20ed10             	jsr peeka0
   844  7e93 641c641e           	+CLR32 d7			; negative
   845  7e97 a500               	lda d0
   846  7e99 29ff00             	and #$00ff
   847  7e9c c92d00             	cmp #'-'
   848  7e9f d004               	bne @pl
   849  7ea1 e61c               	inc d7
   850  7ea3 8005               	bra @sg
   851                          @pl:
   852  7ea5 c92b00             	cmp #'+'
   853  7ea8 d006               	bne @n
   854                          @sg:
   855  7eaa e620d002e622       	+INC32 a0
   856                          @n:
   857  7eb0 a720               	lda [a0]
   858  7eb2 29ff00             	and #$00ff
   859  7eb5 c92e00             	cmp #'.'
   860  7eb8 f00a               	beq @p
   861  7eba c92600             	cmp #'&'
   862  7ebd f005               	beq @p
   863  7ebf 203c7c             	jsr nm_dig
   864  7ec2 b02a               	bcs @none
   865                          @p:
   866  7ec4 20957c             	jsr parsenum			; (keeps D7)
   867  7ec7 a502               	lda d0+2
   868  7ec9 3023               	bmi @none
   869  7ecb a51c               	lda d7
   870  7ecd f00d               	beq @e
   871  7ecf d422d420           	+PUSH32 a0
   872  7ed3 203341             	jsr negva
   873  7ed6 688520688522       	+POP32 a0
   874                          @e:
   875  7edc 20ed10             	jsr peeka0
   876  7edf a500               	lda d0
   877  7ee1 29ff00             	and #$00ff
   878  7ee4 f003               	beq @s
   879  7ee6 a90100             	lda #1
   880                          @s:
   881  7ee9 6402               	stz d0+2
   882  7eeb 8500               	sta d0
   883  7eed 60                 	rts
   884                          @none:
   885  7eee 64006402           	+CLR32 d0
   886  7ef2 64046406           	+CLR32 d1
   887  7ef6 205f84             	jsr setint
   888  7ef9 a9ffff             	lda #$ffff
   889  7efc 8500               	sta d0
   890  7efe 8502               	sta d0+2
   891  7f00 60                 	rts
   892                          
   893                          ; ---------------------------------------------------------------- strings
   894                          
   895                          ; D1 = (D0 + 1) and -2
   896                          nm_even:
   897  7f01 18                 	clc
   898  7f02 a500               	lda d0
   899  7f04 690100             	adc #1
   900  7f07 29feff             	and #$fffe
   901  7f0a 8504               	sta d1
   902  7f0c a502               	lda d0+2
   903  7f0e 690000             	adc #0
   904  7f11 8506               	sta d1+2
   905  7f13 60                 	rts
   906                          
   907                          ; room for D0 bytes of temporary string -> A0. keeps D0
   908                          talloc:
   909  7f14 20017f             	jsr nm_even
   910  7f17 a02000b7388520c8...	+LDD32 D_TMPPTR,a0
   911  7f24 38a520e5048520a5...	+SUB32 d1,a0
   912  7f31 a01e00             	ldy #D_STRTOP+2
   913  7f34 a522               	lda a0+2
   914  7f36 d738               	cmp [a6],y
   915  7f38 d007               	bne @c
   916  7f3a a01c00             	ldy #D_STRTOP
   917  7f3d a520               	lda a0
   918  7f3f d738               	cmp [a6],y
   919                          @c:
   920  7f41 b003               	bcs @ok
   921  7f43 4c8678             	jmp nm_om
   922                          @ok:
   923  7f46 a02000a5209738c8...	+STD32 a0,D_TMPPTR
   924  7f53 60                 	rts
   925                          
   926                          ; copy D0 bytes from A0 to A1 (A0 and A1 end after them, D0 = 0)
   927                          copyb:
   928  7f54 a500               	lda d0
   929  7f56 0502               	ora d0+2
   930  7f58 f03f               	beq @r
   931  7f5a a00000             	ldy #0
   932  7f5d a600               	ldx d0				; X: the count mod 65536, D0+2: the 64K rounds left
   933  7f5f d002               	bne @l
   934  7f61 c602               	dec d0+2
   935                          @l:
   936  7f63 e220               	+A8
   937  7f65 b720               	lda [a0],y
   938  7f67 9724               	sta [a1],y
   939  7f69 c220               	+A16
   940  7f6b c8                 	iny
   941  7f6c d004               	bne @n
   942  7f6e e622               	inc a0+2
   943  7f70 e626               	inc a1+2
   944                          @n:
   945  7f72 ca                 	dex
   946  7f73 d0ee               	bne @l
   947  7f75 a502               	lda d0+2
   948  7f77 f004               	beq @d
   949  7f79 c602               	dec d0+2
   950  7f7b 80e6               	bra @l
   951                          @d:
   952  7f7d 6400               	stz d0
   953  7f7f 98                 	tya
   954  7f80 18                 	clc
   955  7f81 6520               	adc a0
   956  7f83 8520               	sta a0
   957  7f85 a522               	lda a0+2
   958  7f87 690000             	adc #0
   959  7f8a 8522               	sta a0+2
   960  7f8c 98                 	tya
   961  7f8d 18                 	clc
   962  7f8e 6524               	adc a1
   963  7f90 8524               	sta a1
   964  7f92 a526               	lda a1+2
   965  7f94 690000             	adc #0
   966  7f97 8526               	sta a1+2
   967                          @r:
   968  7f99 60                 	rts
   969                          
   970                          ; VA = a new temporary string of D0 bytes -> A0 = where to put them. keeps D0
   971                          mkstr:
   972  7f9a a502               	lda d0+2
   973  7f9c d026               	bne nm_lsj
   974  7f9e 20147f             	jsr talloc
   975                          nm_setstr:
   976  7fa1 a90300             	lda #T_STR
   977  7fa4 a080009738         	+STD D_VA
   978  7fa9 a08400a5209738c8...	+STD32 a0,D_VA+4
   979  7fb6 a08800a5009738c8...	+STD32 d0,D_VA+8
   980  7fc3 60                 	rts
   981                          nm_lsj:
   982  7fc4 4c8c78             	jmp nm_ls
   983                          
   984                          ; VA = VB + VA (strings)
   985                          concat:
   986  7fc7 a09800b7388500c8...	+LDD32 D_VB+8,d0
   987  7fd4 a08800             	ldy #D_VA+8
   988  7fd7 18                 	clc
   989  7fd8 a500               	lda d0
   990  7fda 7738               	adc [a6],y
   991  7fdc 8500               	sta d0
   992  7fde c8                 	iny
   993  7fdf c8                 	iny
   994  7fe0 a502               	lda d0+2
   995  7fe2 7738               	adc [a6],y
   996  7fe4 8502               	sta d0+2
   997  7fe6 d0dc               	bne nm_lsj
   998  7fe8 20147f             	jsr talloc
   999  7feb a5208524a5228526   	+MOV32 a0,a1
  1000  7ff3 d422d420           	+PUSH32 a0
  1001  7ff7 d402d400           	+PUSH32 d0
  1002  7ffb a09400b7388520c8...	+LDD32 D_VB+4,a0
  1003  8008 a09800b7388500c8...	+LDD32 D_VB+8,d0
  1004  8015 20547f             	jsr copyb
  1005  8018 a08400b7388520c8...	+LDD32 D_VA+4,a0
  1006  8025 a08800b7388500c8...	+LDD32 D_VA+8,d0
  1007  8032 20547f             	jsr copyb
  1008  8035 688500688502       	+POP32 d0
  1009  803b 688520688522       	+POP32 a0
  1010  8041 825dff             	brl nm_setstr
  1011                          
  1012                          ; nm_sz = the size of a heap block holding as many characters as the long at direct
  1013                          ; page X (BLKSIZE: ((n + 1) and -2) + 8)
  1014                          nm_bsz:
  1015  8044 18                 	clc
  1016  8045 b500               	lda 0,x
  1017  8047 690900             	adc #9
  1018  804a 29feff             	and #$fffe
  1019  804d 85ac               	sta nm_sz
  1020  804f b502               	lda 2,x
  1021  8051 690000             	adc #0
  1022  8054 85ae               	sta nm_sz+2
  1023  8056 60                 	rts
  1024                          
  1025                          ; D1 = BLKSIZE(D0)
  1026                          nm_blksz:
  1027  8057 a20000             	ldx #d0
  1028  805a 204480             	jsr nm_bsz
  1029  805d a5ac8504a5ae8506   	+MOV32 nm_sz,d1
  1030  8065 60                 	rts
  1031                          
  1032                          ; A0 = STRTOP, A2 = A0 + D1: carry set if A2 <= TMPPTR (it fits)
  1033                          nm_fit:
  1034  8066 a01c00b7388520c8...	+LDD32 D_STRTOP,a0
  1035  8073 18                 	clc
  1036  8074 a520               	lda a0
  1037  8076 6504               	adc d1
  1038  8078 8528               	sta a2
  1039  807a a522               	lda a0+2
  1040  807c 6506               	adc d1+2
  1041  807e 852a               	sta a2+2
  1042  8080 a02200             	ldy #D_TMPPTR+2
  1043  8083 b738               	lda [a6],y
  1044  8085 c52a               	cmp a2+2
  1045  8087 d007               	bne @r
  1046  8089 a02000             	ldy #D_TMPPTR
  1047  808c b738               	lda [a6],y
  1048  808e c528               	cmp a2
  1049                          @r:
  1050  8090 60                 	rts
  1051                          
  1052                          ; store the string VA in the descriptor at A1 (a string variable)
  1053                          strassign:
  1054  8091 a08800b7388500c8...	+LDD32 D_VA+8,d0
  1055  809e a500               	lda d0
  1056  80a0 0502               	ora d0+2
  1057  80a2 d018               	bne @ne
  1058  80a4 209981             	jsr freestr			; empty
  1059  80a7 a90000             	lda #0
  1060  80aa 8724               	sta [a1]
  1061  80ac a00200             	ldy #2
  1062  80af 9724               	sta [a1],y
  1063  80b1 a00400             	ldy #4
  1064  80b4 9724               	sta [a1],y
  1065  80b6 a00600             	ldy #6
  1066  80b9 9724               	sta [a1],y
  1067  80bb 60                 	rts
  1068                          @ne:
  1069  80bc 205780             	jsr nm_blksz
  1070  80bf 206680             	jsr nm_fit
  1071  80c2 b045               	bcs @ok
  1072  80c4 d402d400           	+PUSH32 d0
  1073  80c8 d406d404           	+PUSH32 d1
  1074  80cc d426d424           	+PUSH32 a1
  1075  80d0 18a5386984008540...	+LEAD D_VA+4,t0			; the source can move too
  1076  80df a04400a5409738c8...	+STD32 t0,D_GCROOT
  1077  80ec 203382             	jsr gc
  1078  80ef 688524688526       	+POP32 a1
  1079  80f5 688504688506       	+POP32 d1
  1080  80fb 688500688502       	+POP32 d0
  1081  8101 206680             	jsr nm_fit
  1082  8104 b003               	bcs @ok
  1083  8106 4c8678             	jmp nm_om
  1084                          @ok:
  1085  8109 a01c00a5289738c8...	+STD32 a2,D_STRTOP
  1086  8116 a524               	lda a1				; owner
  1087  8118 8720               	sta [a0]
  1088  811a a00200             	ldy #2
  1089  811d a526               	lda a1+2
  1090  811f 9720               	sta [a0],y
  1091  8121 a00400             	ldy #4				; length
  1092  8124 a500               	lda d0
  1093  8126 9720               	sta [a0],y
  1094  8128 a00600             	ldy #6
  1095  812b a502               	lda d0+2
  1096  812d 9720               	sta [a0],y
  1097  812f 18a5206908008520...	+ADDI32 8,a0
  1098  813e a520852ca522852e   	+MOV32 a0,a3			; the characters
  1099  8146 d402d400           	+PUSH32 d0
  1100  814a d426d424           	+PUSH32 a1
  1101  814e d42ed42c           	+PUSH32 a3
  1102  8152 a5208524a5228526   	+MOV32 a0,a1
  1103  815a a08400b7388520c8...	+LDD32 D_VA+4,a0
  1104  8167 20547f             	jsr copyb
  1105  816a 68852c68852e       	+POP32 a3
  1106  8170 688524688526       	+POP32 a1
  1107  8176 688500688502       	+POP32 d0
  1108  817c 209981             	jsr freestr
  1109  817f a52c               	lda a3
  1110  8181 8724               	sta [a1]
  1111  8183 a00200             	ldy #2
  1112  8186 a52e               	lda a3+2
  1113  8188 9724               	sta [a1],y
  1114  818a a00400             	ldy #4
  1115  818d a500               	lda d0
  1116  818f 9724               	sta [a1],y
  1117  8191 a00600             	ldy #6
  1118  8194 a502               	lda d0+2
  1119  8196 9724               	sta [a1],y
  1120                          nm_rts:
  1121  8198 60                 	rts
  1122                          
  1123                          ; the descriptor at A1 lets go of its heap block. keeps D0/A1/A3
  1124                          freestr:
  1125  8199 a724               	lda [a1]
  1126  819b 8508               	sta d2
  1127  819d a00200             	ldy #2
  1128  81a0 b724               	lda [a1],y
  1129  81a2 850a               	sta d2+2
  1130  81a4 0508               	ora d2
  1131  81a6 f0f0               	beq nm_rts
  1132  81a8 a508               	lda d2				; only a heap block can be let go of (a parameter can
  1133  81aa 4a                 	lsr				; point at program text or a temporary string)
  1134  81ab b0eb               	bcs nm_rts
  1135  81ad a01800b7388540c8...	+LDD32 D_STRBOT,t0
  1136  81ba a50ac542d004a508...	+CMP32 t0,d2
  1137  81c4 906c               	bcc @r
  1138  81c6 a01c00b7388540c8...	+LDD32 D_STRTOP,t0
  1139  81d3 a50ac542d004a508...	+CMP32 t0,d2
  1140  81dd b053               	bcs @r
  1141  81df 38                 	sec
  1142  81e0 a508               	lda d2
  1143  81e2 e90800             	sbc #8
  1144  81e5 8528               	sta a2
  1145  81e7 a50a               	lda d2+2
  1146  81e9 e90000             	sbc #0
  1147  81ec 852a               	sta a2+2
  1148  81ee a728               	lda [a2]			; the block's owner must be A1
  1149  81f0 c524               	cmp a1
  1150  81f2 d03e               	bne @r
  1151  81f4 a00200             	ldy #2
  1152  81f7 b728               	lda [a2],y
  1153  81f9 c526               	cmp a1+2
  1154  81fb d035               	bne @r
  1155  81fd a90000             	lda #0
  1156  8200 8728               	sta [a2]
  1157  8202 9728               	sta [a2],y
  1158  8204 a00400             	ldy #4				; its length
  1159  8207 b728               	lda [a2],y
  1160  8209 8540               	sta t0
  1161  820b a00600             	ldy #6
  1162  820e b728               	lda [a2],y
  1163  8210 8542               	sta t0+2
  1164  8212 a24000             	ldx #t0
  1165  8215 204480             	jsr nm_bsz
  1166  8218 a5ac8504a5ae8506   	+MOV32 nm_sz,d1
  1167  8220 a02400             	ldy #D_GARBAGE
  1168  8223 18                 	clc
  1169  8224 b738               	lda [a6],y
  1170  8226 6504               	adc d1
  1171  8228 9738               	sta [a6],y
  1172  822a c8                 	iny
  1173  822b c8                 	iny
  1174  822c b738               	lda [a6],y
  1175  822e 6506               	adc d1+2
  1176  8230 9738               	sta [a6],y
  1177                          @r:
  1178  8232 60                 	rts
  1179                          
  1180                          ; garbage collection: slide the live strings in the heap down over the dead ones. A live
  1181                          ; block's owner still points at it. D_GCROOT, if set, is one more string pointer to update.
  1182                          ; keeps all the pseudo registers
  1183                          gc:
  1184  8233 a05c07b7388580c8...	+LDD32 D_GCFLOOR,nm_p		; in an FN/PROC call: only what the call made
  1185  8240 a5800582           	+TST32 nm_p
  1186  8244 d00d               	bne @fl
  1187  8246 a01800b7388580c8...	+LDD32 D_STRBOT,nm_p
  1188                          @fl:
  1189  8253 a5808584a5828586   	+MOV32 nm_p,nm_q		; nm_p: from, nm_q: to
  1190  825b a01c00b73885a4c8...	+LDD32 D_STRTOP,nm_top
  1191  8268 a04400b73885b4c8...	+LDD32 D_GCROOT,nm_root
  1192                          @l:
  1193  8275 a582c5a6d004a580...	+CMP32 nm_top,nm_p
  1194  827f 9042               	bcc @go
  1195  8281 a01c00a5849738c8...	+STD32 nm_q,D_STRTOP
  1196  828e a02400a900009738...	+CLRD32 D_GARBAGE
  1197  829a a04400a900009738...	+CLRD32 D_GCROOT
  1198  82a6 60                 	rts
  1199                          @same:
  1200  82a7 18a58465ac8584a5...	+ADD32 nm_sz,nm_q
  1201                          @dead:
  1202  82b4 18a58065ac8580a5...	+ADD32 nm_sz,nm_p
  1203  82c1 80b2               	bra @l
  1204                          @go:
  1205  82c3 a00400             	ldy #4				; the length
  1206  82c6 b780               	lda [nm_p],y
  1207  82c8 85a8               	sta nm_bl
  1208  82ca c8                 	iny
  1209  82cb c8                 	iny
  1210  82cc b780               	lda [nm_p],y
  1211  82ce 85aa               	sta nm_bl+2
  1212  82d0 a2a800             	ldx #nm_bl
  1213  82d3 204480             	jsr nm_bsz
  1214  82d6 a780               	lda [nm_p]			; owner
  1215  82d8 85b0               	sta nm_own
  1216  82da a00200             	ldy #2
  1217  82dd b780               	lda [nm_p],y
  1218  82df 85b2               	sta nm_own+2
  1219  82e1 05b0               	ora nm_own
  1220  82e3 f0cf               	beq @dead
  1221  82e5 18                 	clc				; nm_e = from + 8
  1222  82e6 a580               	lda nm_p
  1223  82e8 690800             	adc #8
  1224  82eb 85bc               	sta nm_e
  1225  82ed a582               	lda nm_p+2
  1226  82ef 690000             	adc #0
  1227  82f2 85be               	sta nm_e+2
  1228  82f4 a7b0               	lda [nm_own]
  1229  82f6 c5bc               	cmp nm_e
  1230  82f8 d0ba               	bne @dead
  1231  82fa b7b0               	lda [nm_own],y
  1232  82fc c5be               	cmp nm_e+2
  1233  82fe d0b4               	bne @dead
  1234  8300 18                 	clc				; the owner points at the new place
  1235  8301 a584               	lda nm_q
  1236  8303 690800             	adc #8
  1237  8306 87b0               	sta [nm_own]
  1238  8308 a586               	lda nm_q+2
  1239  830a 690000             	adc #0
  1240  830d 97b0               	sta [nm_own],y
  1241  830f a5b4               	lda nm_root
  1242  8311 05b6               	ora nm_root+2
  1243  8313 f04c               	beq @mv
  1244  8315 a7b4               	lda [nm_root]			; root pointer
  1245  8317 85b8               	sta nm_r
  1246  8319 b7b4               	lda [nm_root],y
  1247  831b 85ba               	sta nm_r+2
  1248  831d a5bac5bed004a5b8...	+CMP32 nm_e,nm_r
  1249  8327 9038               	bcc @mv
  1250  8329 18a5bc65a885bca5...	+ADD32 nm_bl,nm_e
  1251  8336 a5bac5bed004a5b8...	+CMP32 nm_e,nm_r
  1252  8340 f002               	beq @rt
  1253  8342 b01d               	bcs @mv
  1254                          @rt:
  1255  8344 18                 	clc
  1256  8345 a5b8               	lda nm_r
  1257  8347 6584               	adc nm_q
  1258  8349 85b8               	sta nm_r
  1259  834b a5ba               	lda nm_r+2
  1260  834d 6586               	adc nm_q+2
  1261  834f 85ba               	sta nm_r+2
  1262  8351 38                 	sec
  1263  8352 a5b8               	lda nm_r
  1264  8354 e580               	sbc nm_p
  1265  8356 87b4               	sta [nm_root]
  1266  8358 a00200             	ldy #2
  1267  835b a5ba               	lda nm_r+2
  1268  835d e582               	sbc nm_p+2
  1269  835f 97b4               	sta [nm_root],y
  1270                          @mv:
  1271  8361 a586c582d004a584...	+CMP32 nm_p,nm_q
  1272  836b d003               	bne @cp
  1273  836d 4ca782             	jmp @same
  1274                          @cp:
  1275  8370 a5ae               	lda nm_sz+2			; X = words to move
  1276  8372 4a                 	lsr
  1277  8373 a5ac               	lda nm_sz
  1278  8375 6a                 	ror
  1279  8376 aa                 	tax
  1280  8377 a00000             	ldy #0
  1281                          @c:
  1282  837a b780               	lda [nm_p],y
  1283  837c 9784               	sta [nm_q],y
  1284  837e c8                 	iny
  1285  837f c8                 	iny
  1286  8380 d004               	bne @cn
  1287  8382 e682               	inc nm_p+2
  1288  8384 e686               	inc nm_q+2
  1289                          @cn:
  1290  8386 ca                 	dex
  1291  8387 d0f1               	bne @c
  1292  8389 98                 	tya
  1293  838a 18                 	clc
  1294  838b 6580               	adc nm_p
  1295  838d 8580               	sta nm_p
  1296  838f a582               	lda nm_p+2
  1297  8391 690000             	adc #0
  1298  8394 8582               	sta nm_p+2
  1299  8396 98                 	tya
  1300  8397 18                 	clc
  1301  8398 6584               	adc nm_q
  1302  839a 8584               	sta nm_q
  1303  839c a586               	lda nm_q+2
  1304  839e 690000             	adc #0
  1305  83a1 8586               	sta nm_q+2
  1306  83a3 82cffe             	brl @l
  1307                          
  1308                          ; ---------------------------------------------------------------- evaluation helpers
  1309                          
  1310                          evalnum:
  1311  83a6 20713f             	jsr eval
  1312  83a9 a08000b738         	+LDD D_VA
  1313  83ae c90300             	cmp #T_STR
  1314  83b1 f001               	beq @tm
  1315  83b3 60                 	rts
  1316                          @tm:
  1317  83b4 4c8078             	jmp nm_tm
  1318                          
  1319                          evalstr:
  1320  83b7 20713f             	jsr eval
  1321  83ba a08000b738         	+LDD D_VA
  1322  83bf c90300             	cmp #T_STR
  1323  83c2 d001               	bne @tm
  1324  83c4 60                 	rts
  1325                          @tm:
  1326  83c5 4c8078             	jmp nm_tm
  1327                          
  1328                          ; -> D0:D1
  1329                          evalint:
  1330  83c8 20a683             	jsr evalnum
  1331  83cb 18a5386980008520...	+LEAD D_VA,a0
  1332  83da 4c9278             	jmp toint
  1333                          
  1334                          ; a 24 bit address -> D1
  1335                          evaladdr:
  1336  83dd 20c883             	jsr evalint
  1337  83e0 a506               	lda d1+2
  1338  83e2 c90001             	cmp #$0100
  1339  83e5 800c               	bra nm_chk
  1340                          
  1341                          ; 0-255 -> D1
  1342                          evalbyte:
  1343  83e7 20c883             	jsr evalint
  1344  83ea a506               	lda d1+2
  1345  83ec d00e               	bne nm_fcj
  1346  83ee a504               	lda d1
  1347  83f0 c90001             	cmp #256
  1348                          nm_chk:					; carry clear and D0 = 0, or Illegal function call
  1349  83f3 b007               	bcs nm_fcj
  1350  83f5 a500               	lda d0
  1351  83f7 0502               	ora d0+2
  1352  83f9 d001               	bne nm_fcj
  1353  83fb 60                 	rts
  1354                          nm_fcj:
  1355  83fc 4c7a78             	jmp nm_fc
  1356                          
  1357                          ; a condition -> D0 = 0 if false (Z set if so)
  1358                          evaltruth:
  1359  83ff 20a683             	jsr evalnum
  1360  8402 a08000b738         	+LDD D_VA
  1361  8407 c90100             	cmp #T_INT
  1362  840a d021               	bne @f
  1363  840c a08400b7388500c8...	+LDD32 D_VA+4,d0
  1364  8419 a08800             	ldy #D_VA+8
  1365  841c b738               	lda [a6],y
  1366  841e 0500               	ora d0
  1367  8420 8500               	sta d0
  1368  8422 c8                 	iny
  1369  8423 c8                 	iny
  1370  8424 b738               	lda [a6],y
  1371  8426 0502               	ora d0+2
  1372  8428 8502               	sta d0+2
  1373  842a 0500               	ora d0
  1374  842c 60                 	rts
  1375                          @f:
  1376  842d 20ce77             	jsr nm_vain
  1377  8430 202278             	jsr nm_class
  1378  8433 290100             	and #1
  1379  8436 490100             	eor #1
  1380  8439 6402               	stz d0+2
  1381  843b 8500               	sta d0
  1382  843d 60                 	rts
  1383                          
  1384                          ; ( number ) -> VA
  1385                          pnum:
  1386  843e a92800850020fe0f   	+EXPECT '('
  1387  8446 20a683             	jsr evalnum
  1388  8449 800b               	bra nm_close
  1389                          
  1390                          ; ( string ) -> VA
  1391                          pstrarg:
  1392  844b a92800850020fe0f   	+EXPECT '('
  1393  8453 20b783             	jsr evalstr
  1394                          nm_close:
  1395  8456 a92900850020fe0f   	+EXPECT ')'
  1396  845e 60                 	rts
  1397                          
  1398                          ; VA = the integer D0:D1
  1399                          setint:
  1400  845f a90100             	lda #T_INT
  1401  8462 a080009738         	+STD D_VA
  1402  8467 a08400             	ldy #D_VA+4
  1403  846a a20000             	ldx #0
  1404  846d b500               -	lda d0,x
  1405  846f 9738               	sta [a6],y
  1406  8471 c8                 	iny
  1407  8472 c8                 	iny
  1408  8473 e8                 	inx
  1409  8474 e8                 	inx
  1410  8475 e00800             	cpx #8
  1411  8478 d0f3               	bne -
  1412  847a 60                 	rts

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
    16  847b 203e84             	jsr pnum
    17  847e 20e884             	jsr fu_vaflt
    18  8481 a08400             	ldy #D_VA+4
    19                          ; the float at D_Y(A6) -> FACC (fu_yarg: -> FARG). changes A, X, Y, t0
    20                          fu_yacc:
    21  8484 a20000             	ldx #0
    22                          fu_yfp:
    23  8487 a90500             	lda #5
    24  848a 8540               	sta t0
    25  848c b738               -	lda [a6],y
    26  848e 9fe0fc1b           	sta FPACC,x
    27  8492 c8                 	iny
    28  8493 c8                 	iny
    29  8494 e8                 	inx
    30  8495 e8                 	inx
    31  8496 c640               	dec t0
    32  8498 d0f2               	bne -
    33  849a 60                 	rts
    34                          fu_yarg:
    35  849b a21000             	ldx #FPARG-FPACC
    36  849e 80e7               	bra fu_yfp
    37                          
    38                          ; FACC -> the float at D_Y(A6). changes A, X, Y
    39                          fu_accy:
    40  84a0 a20000             	ldx #0
    41  84a3 bfe0fc1b           -	lda FPACC,x
    42  84a7 9738               	sta [a6],y
    43  84a9 c8                 	iny
    44  84aa c8                 	iny
    45  84ab e8                 	inx
    46  84ac e8                 	inx
    47  84ad e00a00             	cpx #10
    48  84b0 d0f1               	bne -
    49  84b2 60                 	rts
    50                          
    51                          ; FP command: write A (8 bits) to the switch at IO+X -> A = FPCOND (16 bits, Z if 0)
    52                          fu_class:
    53  84b3 a92000             	lda #X
    54  84b6 a25300             	ldx #FP_CLASS-IO
    55                          fu_fp:
    56  84b9 e220               	+A8
    57  84bb 9f00fc1b           	sta IO,x
    58  84bf c220               	+A16
    59  84c1 afbffc1b           	lda FPCOND
    60  84c5 29ff00             	and #$00ff
    61  84c8 60                 	rts
    62                          
    63                          fu_positive:
    64  84c9 20b384             	jsr fu_class
    65  84cc 290300             	and #3
    66  84cf d011               	bne fcerr
    67  84d1 60                 	rts
    68                          
    69                          ; A = the byte limit check: D0:D1 must be 0-255 (fu_u8) or 0-65535 (fu_u16)
    70                          fu_u8:
    71  84d2 a504               	lda d1
    72  84d4 c90001             	cmp #256
    73  84d7 b009               	bcs fcerr
    74                          fu_u16:
    75  84d9 a500               	lda d0
    76  84db 0502               	ora d0+2
    77  84dd 0506               	ora d1+2
    78  84df d001               	bne fcerr
    79  84e1 60                 	rts
    80                          
    81                          fcerr:
    82  84e2 a906004c691f       	+ERROR E_FC
    83                          
    84                          ; VA to a float / an integer (-> D0:D1), in place
    85                          fu_vaflt:
    86  84e8 18a5386980008520...	+LEAD D_VA,a0
    87  84f7 4cea78             	jmp toflt
    88                          fu_vaint:
    89  84fa 18a5386980008520...	+LEAD D_VA,a0
    90  8509 4c9278             	jmp toint
    91                          
    92                          ; VA (a string) -> A0 = its text, D0 = its length
    93                          fu_vastr:
    94  850c a08400b7388520c8...	+LDD32 D_VA+4,a0
    95  8519 a08800b7388500c8...	+LDD32 D_VA+8,d0
    96  8526 60                 	rts
    97                          
    98                          ; Z set if the next character at A5 (after spaces) is A. fu_take also takes it
    99                          fu_isnext:
   100  8527 48                 	pha
   101  8528 20ed0f             	jsr peek
   102  852b 68                 	pla
   103  852c 4500               	eor d0
   104  852e 29ff00             	and #$00ff
   105  8531 60                 	rts
   106                          fu_take:
   107  8532 202785             	jsr fu_isnext
   108  8535 d009               	bne +
   109  8537 e634d002e636       	+INC32 a5
   110  853d a90000             	lda #0
   111  8540 60                 +	rts
   112                          
   113                          ; VA = an integer: fu_setsx: A (signed 16 bits); fu_set32s: D1 (signed 32 bits);
   114                          ; fu_setb: A.b; fu_setw: A.w; fu_setd1: D1 (unsigned); fu_zero: 0
   115                          fu_setsx:
   116  8541 8504               	sta d1
   117  8543 0a                 	asl
   118  8544 a90000             	lda #0
   119  8547 9001               	bcc +
   120  8549 3a                 	dec
   121  854a 8506               +	sta d1+2
   122  854c 801a               	bra fu_setd0a
   123                          fu_set32s:
   124  854e a506               	lda d1+2
   125  8550 0a                 	asl
   126  8551 a90000             	lda #0
   127  8554 9012               	bcc fu_setd0a
   128  8556 3a                 	dec
   129  8557 800f               	bra fu_setd0a
   130                          fu_zero:
   131  8559 a90000             	lda #0
   132  855c 8003               	bra fu_setw
   133                          fu_setb:
   134  855e 29ff00             	and #$00ff
   135                          fu_setw:
   136  8561 8504               	sta d1
   137  8563 6406               	stz d1+2
   138                          fu_setd1:
   139  8565 a90000             	lda #0
   140                          fu_setd0a:
   141  8568 8500               	sta d0
   142  856a 8502               	sta d0+2
   143  856c 4c5f84             	jmp setint
   144                          
   145                          fn_sgn:
   146  856f 203e84             	jsr pnum
   147  8572 a08000b738         	+LDD D_VA
   148  8577 c90100             	cmp #T_INT
   149  857a d01a               	bne @f
   150  857c a08600             	ldy #D_VA+6
   151  857f b738               	lda [a6],y			; the top word
   152  8581 302c               	bmi @neg
   153  8583 a08400             	ldy #D_VA+4
   154  8586 1738               	ora [a6],y
   155  8588 a08800             	ldy #D_VA+8
   156  858b 1738               	ora [a6],y
   157  858d a08a00             	ldy #D_VA+10
   158  8590 1738               	ora [a6],y
   159  8592 f0ad               	beq fu_setsx
   160  8594 800f               	bra @one
   161                          @f:
   162  8596 a08400             	ldy #D_VA+4
   163  8599 208484             	jsr fu_yacc
   164  859c 20b384             	jsr fu_class
   165  859f 4a                 	lsr
   166  85a0 b008               	bcs @zero
   167  85a2 4a                 	lsr
   168  85a3 b00a               	bcs @neg
   169                          @one:
   170  85a5 a90100             	lda #1
   171  85a8 8097               	bra fu_setsx
   172                          @zero:
   173  85aa a90000             	lda #0
   174  85ad 8092               	bra fu_setsx
   175                          @neg:
   176  85af a9ffff             	lda #$ffff
   177  85b2 808d               	bra fu_setsx
   178                          
   179                          ; INT(number or string): the largest integer not above it. A string that isn't a number is 0
   180                          ; (fn_round: A = the FP_FUNC command instead of D6)
   181                          fn_int:
   182  85b4 a92400             	lda #X+4			; floor
   183                          fn_round:
   184  85b7 48                 	pha
   185  85b8 20848c             	jsr pnum0
   186  85bb a08000b738         	+LDD D_VA
   187  85c0 c90300             	cmp #T_STR
   188  85c3 d00f               	bne @n
   189  85c5 200c85             	jsr fu_vastr
   190  85c8 20527e             	jsr strnum
   191  85cb a5000502           	+TST32 d0
   192  85cf f003               	beq @n
   193  85d1 68                 	pla
   194  85d2 8085               	bra fu_zero
   195                          @n:
   196  85d4 a08000b738         	+LDD D_VA
   197  85d9 c90100             	cmp #T_INT
   198  85dc f021               	beq @r
   199  85de a08400             	ldy #D_VA+4
   200  85e1 208484             	jsr fu_yacc
   201  85e4 68                 	pla
   202  85e5 a25200             	ldx #FP_FUNC-IO
   203  85e8 20b984             	jsr fu_fp
   204  85eb a92000             	lda #X
   205  85ee a25400             	ldx #FP_ISAVEC-IO
   206  85f1 20b984             	jsr fu_fp
   207  85f4 292000             	and #$20
   208  85f7 d008               	bne @ov
   209  85f9 205b78             	jsr rdfpint
   210  85fc 4c5f84             	jmp setint
   211                          @r:
   212  85ff 68                 	pla
   213  8600 60                 	rts
   214                          @ov:
   215  8601 a904004c691f       	+ERROR E_OV
   216                          
   217                          fn_fix:
   218  8607 a92600             	lda #X+6			; toward zero
   219  860a 80ab               	bra fn_round
   220                          fn_cint:
   221  860c a92700             	lda #X+7			; nearest
   222  860f 80a6               	bra fn_round
   223                          
   224                          fn_abs:
   225  8611 203e84             	jsr pnum
   226  8614 a08000b738         	+LDD D_VA
   227  8619 c90100             	cmp #T_INT
   228  861c d00a               	bne @f
   229  861e a08600             	ldy #D_VA+6
   230  8621 b738               	lda [a6],y
   231  8623 100d               	bpl @r
   232  8625 4c3341             	jmp negva
   233                          @f:
   234  8628 a08c00             	ldy #D_VA+12			; the sign and exponent word
   235  862b b738               	lda [a6],y
   236  862d 29ff7f             	and #$7fff
   237  8630 9738               	sta [a6],y
   238                          @r:
   239  8632 60                 	rts
   240                          
   241                          fn_sqr:
   242  8633 207b84             	jsr pflt
   243  8636 20b384             	jsr fu_class
   244  8639 290200             	and #2
   245  863c f003               	beq +
   246  863e 4ce284             	jmp fcerr
   247  8641 a92100             +	lda #X+1
   248  8644 805f               	bra fu_fpfunc
   249                          
   250                          fn_log:
   251  8646 207b84             	jsr pflt
   252  8649 20c984             	+POSITIVE
   253  864c a92000             	lda #X
   254  864f a24600             	ldx #FP_LN-IO
   255  8652 8054               	bra fu_fpres
   256                          
   257                          fn_log10:
   258  8654 207b84             	jsr pflt
   259  8657 20c984             	+POSITIVE
   260  865a a92000             	lda #X+0
   261  865d 8046               	bra fu_fpfunc
   262                          
   263                          fn_exp:
   264  865f a92000             	lda #X
   265  8662 a24900             	ldx #FP_EXP-IO
   266  8665 8035               	bra fu_pfx
   267                          fn_sin:
   268  8667 a92000             	lda #X
   269  866a a24a00             	ldx #FP_SIN-IO
   270  866d 802d               	bra fu_pfx
   271                          fn_cos:
   272  866f a92000             	lda #X
   273  8672 a24b00             	ldx #FP_COS-IO
   274  8675 8025               	bra fu_pfx
   275                          fn_tan:
   276  8677 a92000             	lda #X
   277  867a a24c00             	ldx #FP_TAN-IO
   278  867d 801d               	bra fu_pfx
   279                          fn_atn:
   280  867f a92000             	lda #X
   281  8682 a24d00             	ldx #FP_ATN-IO
   282  8685 8015               	bra fu_pfx
   283                          fn_asn:
   284  8687 a92800             	lda #X+8
   285  868a 800d               	bra fu_pffunc
   286                          fn_acs:
   287  868c a92900             	lda #X+9
   288  868f 8008               	bra fu_pffunc
   289                          
   290                          fn_pi:
   291  8691 a93000             	lda #X+16
   292  8694 a24000             	ldx #FP_INIT-IO
   293  8697 800f               	bra fu_fpres
   294                          
   295                          ; ( number ) to FACC, then the FP command A at IO+X, then fresult (fu_pffunc: an FP_FUNC)
   296                          fu_pffunc:
   297  8699 a25200             	ldx #FP_FUNC-IO
   298                          fu_pfx:
   299  869c 48                 	pha
   300  869d da                 	phx
   301  869e 207b84             	jsr pflt
   302  86a1 fa                 	plx
   303  86a2 68                 	pla
   304  86a3 8003               	bra fu_fpres
   305                          fu_fpfunc:
   306  86a5 a25200             	ldx #FP_FUNC-IO
   307                          fu_fpres:
   308  86a8 20b984             	jsr fu_fp
   309                          ; FACC -> VA, after checking it
   310                          fresult:
   311  86ab 203478             	jsr fcheck
   312  86ae a08400             	ldy #D_VA+4
   313  86b1 20a084             	jsr fu_accy
   314  86b4 a90200             	lda #T_FLT
   315  86b7 a080009738         	+STD D_VA
   316  86bc 60                 	rts
   317                          
   318                          ; D0:D1 = 8 random bytes
   319                          fu_rnd8:
   320  86bd a20700             	ldx #7
   321  86c0 e220               	+A8
   322  86c2 8f21fc1b           -	sta IO_RANDBYTE			; makes a new random byte
   323  86c6 af21fc1b           	lda IO_RANDBYTE
   324  86ca 9500               	sta d0,x
   325  86cc ca                 	dex
   326  86cd 10f3               	bpl -
   327  86cf c220               	+A16
   328  86d1 60                 	rts
   329                          
   330                          ; RND or RND(x): a random number from 0 up to (not including) 1
   331                          fn_rnd:
   332  86d2 a92800             	lda #'('
   333  86d5 202785             	jsr fu_isnext
   334  86d8 d003               	bne @g
   335  86da 203e84             	jsr pnum
   336                          @g:
   337  86dd 20bd86             	jsr fu_rnd8
   338  86e0 a502               	lda d0+2
   339  86e2 29ff3f             	and #$3fff			; 62 bits
   340  86e5 8502               	sta d0+2
   341  86e7 204278             	jsr wrfpint
   342  86ea a92000             	lda #X
   343  86ed a24700             	ldx #FP_ILOAD-IO
   344  86f0 20b984             	jsr fu_fp
   345  86f3 a900008500a90040...	+LDI32 $40000000,d0		; 2^62
   346  86fd 64046406           	+CLR32 d1
   347  8701 204278             	jsr wrfpint
   348  8704 a96000             	lda #XA
   349  8707 a24700             	ldx #FP_ILOAD-IO
   350  870a 20b984             	jsr fu_fp
   351  870d a92000             	lda #X
   352  8710 a24300             	ldx #FP_DIV-IO
   353  8713 8093               	bra fu_fpres
   354                          
   355                          ; ---------------------------------------------------------------- time
   356                          
   357                          ; TIMEGET: read the clock. TIME$ and the TIME... variables all describe that moment
   358                          st_timeget:
   359  8715 e220               	+A8
   360  8717 8fb2fc1b           	sta IO_CLOCK_UPDATE
   361  871b c220               	+A16
   362  871d 60                 	rts
   363                          
   364                          ; ---------------------------------------------------------------- SLEEP, BEEP
   365                          
   366                          ; SLEEP ms: wait ms milliseconds (0 to 2^32 - 1), by the clock; Ctrl-Z stops it. It waits
   367                          ; up to 30000 ms at a time (beepnow counts within a minute). t4 = the ms left (32 bits),
   368                          ; t5 = this time's, t2 = when it began
   369                          st_sleep:
   370  871e 20c883             	jsr evalint
   371  8721 a5000502           	+TST32 d0
   372  8725 d04c               	bne @fc
   373  8727 a504               	lda d1
   374  8729 8550               	sta t4
   375  872b a506               	lda d1+2
   376  872d 8552               	sta t4+2
   377                          @chunk:
   378  872f a550               	lda t4
   379  8731 0552               	ora t4+2
   380  8733 d001               	bne +
   381  8735 60                 	rts
   382  8736 a552               +	lda t4+2			; this time's: up to 30000
   383  8738 d007               	bne @big
   384  873a a550               	lda t4
   385  873c c93175             	cmp #30001
   386  873f 9003               	bcc @small
   387                          @big:
   388  8741 a93075             	lda #30000
   389                          @small:
   390  8744 8554               	sta t5
   391  8746 a550               	lda t4
   392  8748 38                 	sec
   393  8749 e554               	sbc t5
   394  874b 8550               	sta t4
   395  874d a552               	lda t4+2
   396  874f e90000             	sbc #0
   397  8752 8552               	sta t4+2
   398  8754 201f89             	jsr beepnow
   399  8757 8548               	sta t2
   400                          @w:
   401  8759 20fa1b             	jsr brkkey			; Ctrl-Z?
   402  875c f003               	beq @nb
   403  875e 4c4f24             	jmp do_break
   404                          @nb:
   405  8761 201f89             	jsr beepnow
   406  8764 38                 	sec
   407  8765 e548               	sbc t2
   408  8767 b004               	bcs +
   409  8769 18                 	clc
   410  876a 6960ea             	adc #60000			; (past a minute)
   411  876d c554               +	cmp t5
   412  876f 90e8               	bcc @w
   413  8771 80bc               	bra @chunk
   414                          @fc:
   415  8773 4c7a78             	jmp nm_fc
   416                          
   417                          
   418                          ; BEEP frequency, ms [, volume [, pan]]: a sine wave of 1-7000 Hz for 0-30000 ms, at a
   419                          ; volume of 0-65535 (default $B000) and a pan of -32768 (left) to 32767 (right; default
   420                          ; 0, the middle), on voice 31 (docs/audio.md), then silence. It waits (Ctrl-Z stops it). One cycle of the sine plays over and over:
   421                          ; the longest of the tables (64 samples ... 4) that the rate (frequency x samples, up to
   422                          ; 28000 a second) allows. t4 = the frequency, t5 = the time, t4+2 = the volume, t5+2 =
   423                          ; the pan, t6 = the table, t7 = its samples, t3 = the rate, t2 = when it started
   424                          st_beep:
   425  8776 20c883             	jsr evalint
   426  8779 a5000502           	+TST32 d0
   427  877d d02f               	bne @fc1
   428  877f a506               	lda d1+2
   429  8781 d02b               	bne @fc1
   430  8783 a504               	lda d1
   431  8785 f027               	beq @fc1
   432  8787 c9591b             	cmp #7001
   433  878a b022               	bcs @fc1
   434  878c 8550               	sta t4
   435  878e a92c00850020fe0f   	+EXPECT ','
   436  8796 20c883             	jsr evalint
   437  8799 a5000502           	+TST32 d0
   438  879d d00f               	bne @fc1
   439  879f a506               	lda d1+2
   440  87a1 d00b               	bne @fc1
   441  87a3 a504               	lda d1
   442  87a5 c93175             	cmp #30001
   443  87a8 b004               	bcs @fc1
   444  87aa 8554               	sta t5
   445  87ac 8003               	bra +
   446                          @fc1:
   447  87ae 4c7a78             	jmp nm_fc
   448  87b1 a900b0             +	lda #$b000			; (the volume and the pan, if they aren't given)
   449  87b4 8552               	sta t4+2
   450  87b6 6456               	stz t5+2
   451  87b8 20ed0f             	jsr peek
   452  87bb c92c00             	cmp #','
   453  87be d050               	bne @args
   454  87c0 e634d002e636       	+INC32 a5
   455  87c6 20c883             	jsr evalint			; the volume: 0-65535
   456  87c9 a5000502           	+TST32 d0
   457  87cd d0df               	bne @fc1
   458  87cf a506               	lda d1+2
   459  87d1 d0db               	bne @fc1
   460  87d3 a504               	lda d1
   461  87d5 8552               	sta t4+2
   462  87d7 20ed0f             	jsr peek
   463  87da c92c00             	cmp #','
   464  87dd d031               	bne @args
   465  87df e634d002e636       	+INC32 a5
   466  87e5 20c883             	jsr evalint			; the pan: -32768 to 32767
   467  87e8 a500               	lda d0
   468  87ea 2502               	and d0+2
   469  87ec c9ffff             	cmp #$ffff
   470  87ef f010               	beq @neg
   471  87f1 a5000502           	+TST32 d0
   472  87f5 d0b7               	bne @fc1
   473  87f7 a506               	lda d1+2
   474  87f9 d0b3               	bne @fc1
   475  87fb a504               	lda d1
   476  87fd 3039               	bmi @fc				; (32768 and up)
   477  87ff 800b               	bra @pan
   478                          @neg:
   479  8801 a506               	lda d1+2			; (negative: D0 is -1, D1 at least -32768)
   480  8803 c9ffff             	cmp #$ffff
   481  8806 d0a6               	bne @fc1
   482  8808 a504               	lda d1
   483  880a 10a2               	bpl @fc1
   484                          @pan:
   485  880c a504               	lda d1
   486  880e 8556               	sta t5+2
   487                          @args:
   488  8810 a554               	lda t5
   489  8812 d001               	bne +
   490  8814 60                 	rts
   491  8815 a94a89             +	lda #beepsine			; the table: 64 samples while they fit
   492  8818 8558               	sta t6
   493  881a a94000             	lda #64
   494  881d 855c               	sta t7
   495  881f a20000             	ldx #0
   496                          @t:
   497  8822 a550               	lda t4
   498  8824 dd4089             	cmp beeplim,x
   499  8827 9012               	bcc @ok
   500  8829 f010               	beq @ok
   501  882b a558               	lda t6				; (the next table follows)
   502  882d 18                 	clc
   503  882e 655c               	adc t7
   504  8830 8558               	sta t6
   505  8832 465c               	lsr t7
   506  8834 e8                 	inx
   507  8835 e8                 	inx
   508  8836 80ea               	bra @t
   509                          @fc:
   510  8838 4c7a78             	jmp nm_fc
   511                          @ok:
   512  883b a550               	lda t4				; the rate: the frequency x the samples
   513  883d a65c               	ldx t7
   514                          @m:
   515  883f e00100             	cpx #1
   516  8842 f008               	beq @g
   517  8844 0a                 	asl
   518  8845 48                 	pha
   519  8846 8a                 	txa
   520  8847 4a                 	lsr
   521  8848 aa                 	tax
   522  8849 68                 	pla
   523  884a 80f3               	bra @m
   524                          @g:
   525  884c 854c               	sta t3
   526  884e af11fd1b           	lda IO_SND_ON			; the sound on, if it isn't (and then the mix / 1:
   527  8852 298000             	and #$0080			; BEEP alone at its full level)
   528  8855 d010               	bne +
   529  8857 e220               	+A8
   530  8859 a980               	lda #$80
   531  885b 8f11fd1b           	sta IO_SND_ON
   532  885f a900               	lda #0
   533  8861 8f28fd1b           	sta IO_SND_MIX
   534  8865 c220               	+A16
   535  8867 a91d00             +	lda #(CB >> 16)			; start, end, loop start, loop end: the cycle
   536  886a 8506               	sta d1+2
   537  886c a558               	lda t6
   538  886e 8504               	sta d1
   539  8870 a20000             	ldx #0
   540  8873 200089             	jsr beepreg
   541  8876 a558               	lda t6
   542  8878 18                 	clc
   543  8879 655c               	adc t7
   544  887b 3a                 	dec
   545  887c 8504               	sta d1
   546  887e a20100             	ldx #1
   547  8881 200089             	jsr beepreg
   548  8884 a558               	lda t6
   549  8886 8504               	sta d1
   550  8888 a20200             	ldx #2
   551  888b 200089             	jsr beepreg
   552  888e a558               	lda t6
   553  8890 18                 	clc
   554  8891 655c               	adc t7
   555  8893 3a                 	dec
   556  8894 8504               	sta d1
   557  8896 a20300             	ldx #3
   558  8899 200089             	jsr beepreg
   559  889c 6406               	stz d1+2			; the rate
   560  889e a54c               	lda t3
   561  88a0 8504               	sta d1
   562  88a2 a20400             	ldx #4
   563  88a5 200089             	jsr beepreg
   564  88a8 a552               	lda t4+2			; the volume, the pan, no filter
   565  88aa 8504               	sta d1
   566  88ac a20500             	ldx #5
   567  88af 200089             	jsr beepreg
   568  88b2 a556               	lda t5+2
   569  88b4 8504               	sta d1
   570  88b6 a20600             	ldx #6
   571  88b9 200089             	jsr beepreg
   572  88bc 6404               	stz d1
   573  88be a20700             	ldx #7
   574  88c1 200089             	jsr beepreg
   575  88c4 e220               	+A8
   576  88c6 a91f               	lda #BEEPVOICE
   577  88c8 8f07fd1b           	sta IO_SND_TRIGGER
   578  88cc c220               	+A16
   579  88ce 201f89             	jsr beepnow			; wait: t5 ms by the clock
   580  88d1 8548               	sta t2
   581                          @w:
   582  88d3 20fa1b             	jsr brkkey			; Ctrl-Z?
   583  88d6 f00d               	beq @nb
   584  88d8 e220               	+A8
   585  88da a91f               	lda #BEEPVOICE
   586  88dc 8f09fd1b           	sta IO_SND_OFF
   587  88e0 c220               	+A16
   588  88e2 4c4f24             	jmp do_break
   589                          @nb:
   590  88e5 201f89             	jsr beepnow
   591  88e8 38                 	sec
   592  88e9 e548               	sbc t2
   593  88eb b004               	bcs +
   594  88ed 18                 	clc
   595  88ee 6960ea             	adc #60000			; (past a minute)
   596  88f1 c554               +	cmp t5
   597  88f3 90de               	bcc @w
   598  88f5 e220               	+A8
   599  88f7 a91f               	lda #BEEPVOICE
   600  88f9 8f09fd1b           	sta IO_SND_OFF
   601  88fd c220               	+A16
   602  88ff 60                 	rts
   603                          
   604                          ; register X of BEEP's voice = d1 (24 bits)
   605                          beepreg:
   606  8900 a504               	lda d1
   607  8902 8f02fd1b           	sta IO_SND_REG
   608  8906 a506               	lda d1+2
   609  8908 29ff00             	and #$00ff
   610  890b 8f04fd1b           	sta IO_SND_REG+2
   611  890f e220               	+A8
   612  8911 8a                 	txa
   613  8912 8f06fd1b           	sta IO_SND_REG_SELECT
   614  8916 a91f               	lda #BEEPVOICE
   615  8918 8f01fd1b           	sta IO_SND_REG_WRITE
   616  891c c220               	+A16
   617  891e 60                 	rts
   618                          
   619                          ; A = the time within the minute, in ms
   620                          beepnow:
   621  891f e220               	+A8
   622  8921 8fb2fc1b           	sta IO_CLOCK_UPDATE
   623  8925 c220               	+A16
   624  8927 afacfc1b           	lda IO_CLOCK_SECOND
   625  892b 29ff00             	and #$00ff
   626  892e aa                 	tax
   627  892f afa8fc1b           	lda IO_CLOCK_MS
   628  8933 e00000             -	cpx #0
   629  8936 f007               	beq +
   630  8938 18                 	clc
   631  8939 69e803             	adc #1000
   632  893c ca                 	dex
   633  893d 80f4               	bra -
   634  893f 60                 +	rts
   635                          
   636                          ; the highest frequency each table can play (28000 / its samples)
   637                          beeplim:
   638  8940 b5016b03d606ac0d...	!word 437,875,1750,3500,7000
   639                          ; one cycle of a sine wave (8 bit signed), as 64 samples, then 32, 16, 8 and 4
   640                          beepsine:
   641                          	; 64 samples
   642  894a 000c1925313c4751...	!byte $00,$0c,$19,$25,$31,$3c,$47,$51,$5a,$62,$6a,$70,$75,$7a,$7d,$7e
   643  895a 7f7e7d7a75706a62...	!byte $7f,$7e,$7d,$7a,$75,$70,$6a,$62,$5a,$51,$47,$3c,$31,$25,$19,$0c
   644  896a 00f4e7dbcfc4b9af...	!byte $00,$f4,$e7,$db,$cf,$c4,$b9,$af,$a6,$9e,$96,$90,$8b,$86,$83,$82
   645  897a 818283868b90969e...	!byte $81,$82,$83,$86,$8b,$90,$96,$9e,$a6,$af,$b9,$c4,$cf,$db,$e7,$f4
   646                          	; 32 samples
   647  898a 001931475a6a757d...	!byte $00,$19,$31,$47,$5a,$6a,$75,$7d,$7f,$7d,$75,$6a,$5a,$47,$31,$19
   648  899a 00e7cfb9a6968b83...	!byte $00,$e7,$cf,$b9,$a6,$96,$8b,$83,$81,$83,$8b,$96,$a6,$b9,$cf,$e7
   649                          	; 16 samples
   650  89aa 00315a757f755a31...	!byte $00,$31,$5a,$75,$7f,$75,$5a,$31,$00,$cf,$a6,$8b,$81,$8b,$a6,$cf
   651                          	; 8 samples
   652  89ba 005a7f5a00a681a6   	!byte $00,$5a,$7f,$5a,$00,$a6,$81,$a6
   653                          	; 4 samples
   654  89c2 007f0081           	!byte $00,$7f,$00,$81
   655                          
   656                          ; a clock byte at A0 -> VA
   657                          tbyte:
   658  89c6 a720               	lda [a0]
   659  89c8 4c5e85             	jmp fu_setb
   660                          ; a 16 bit little endian clock value at A0 -> D1
   661                          tword:
   662  89cb a720               	lda [a0]
   663  89cd 8504               	sta d1
   664  89cf 6406               	stz d1+2
   665  89d1 60                 	rts
   666                          
   667                          fn_tyear:
   668  89d2 afaffc1b           	lda IO_CLOCK_YEAR
   669  89d6 4c6185             	jmp fu_setw
   670                          fn_tms:
   671  89d9 afa8fc1b           	lda IO_CLOCK_MS
   672  89dd 4c6185             	jmp fu_setw
   673                          fn_tmonth:
   674  89e0 afadfc1b           	lda IO_CLOCK_MONTH
   675  89e4 4c5e85             	jmp fu_setb
   676                          fn_tdom:
   677  89e7 afaefc1b           	lda IO_CLOCK_DOM
   678  89eb 4c5e85             	jmp fu_setb
   679                          fn_tdow:
   680  89ee afb1fc1b           	lda IO_CLOCK_DOW
   681  89f2 4c5e85             	jmp fu_setb
   682                          fn_thour:
   683  89f5 afaafc1b           	lda IO_CLOCK_HOUR
   684  89f9 4c5e85             	jmp fu_setb
   685                          fn_tminute:
   686  89fc afabfc1b           	lda IO_CLOCK_MINUTE
   687  8a00 4c5e85             	jmp fu_setb
   688                          fn_tsecond:
   689  8a03 afacfc1b           	lda IO_CLOCK_SECOND
   690  8a07 4c5e85             	jmp fu_setb
   691                          fn_tepoch:
   692  8a0a a20200             	ldx #2				; 8 bytes, little endian: low long -> D1, high -> D0
   693  8a0d bfa0fc1b           -	lda IO_CLOCK_EPOCH,x
   694  8a11 9504               	sta d1,x
   695  8a13 bfa4fc1b           	lda IO_CLOCK_EPOCH+4,x
   696  8a17 9500               	sta d0,x
   697  8a19 ca                 	dex
   698  8a1a ca                 	dex
   699  8a1b 10f0               	bpl -
   700  8a1d 4c5f84             	jmp setint
   701                          
   702                          ; D1.W as D2.W decimal digits (with leading zeros, more digits if it needs them) at A1
   703                          ; (A1 advances). keeps D0-D3/A0
   704                          tdec:
   705  8a20 a504               	lda d1
   706  8a22 8560               	sta rt_x
   707  8a24 a20000             	ldx #0				; digits (pushed on the stack, last first)
   708                          @l:
   709  8a27 6462               	stz rt_x+2
   710  8a29 a90a00             	lda #10
   711  8a2c 8564               	sta rt_y
   712  8a2e da                 	phx
   713  8a2f 206300             	jsr rt_divu16
   714  8a32 fa                 	plx
   715  8a33 a56a               	lda rt_r+2
   716  8a35 093000             	ora #'0'
   717  8a38 48                 	pha
   718  8a39 e8                 	inx
   719  8a3a a568               	lda rt_r
   720  8a3c 8560               	sta rt_x
   721  8a3e d0e7               	bne @l
   722                          @z:
   723  8a40 e408               	cpx d2
   724  8a42 b007               	bcs @c
   725  8a44 a93000             	lda #'0'
   726  8a47 48                 	pha
   727  8a48 e8                 	inx
   728  8a49 80f5               	bra @z
   729                          @c:
   730  8a4b 68                 	pla
   731  8a4c 20538a             	jsr fu_put1
   732  8a4f ca                 	dex
   733  8a50 d0f9               	bne @c
   734  8a52 60                 	rts
   735                          
   736                          ; the byte A at A1, A1 + 1
   737                          fu_put1:
   738  8a53 e220               	+A8
   739  8a55 8724               	sta [a1]
   740  8a57 c220               	+A16
   741  8a59 e624d002e626       	+INC32 a1
   742  8a5f 60                 	rts
   743                          
   744                          ; TIME$: the time in ISO 8601 form, YYYY-MM-DDTHH:MM:SS.mmm (local time)
   745                          fn_time:
   746  8a60 18a5386900018524...	+LEAD D_NUMBUF,a1
   747  8a6f a20000             	ldx #0
   748                          @l:
   749  8a72 da                 	phx
   750  8a73 bdd08a             	lda fu_ttab+3,x			; added to it
   751  8a76 29ff00             	and #$00ff
   752  8a79 8504               	sta d1
   753  8a7b bdce8a             	lda fu_ttab+1,x			; digits
   754  8a7e 29ff00             	and #$00ff
   755  8a81 8508               	sta d2
   756  8a83 bdcd8a             	lda fu_ttab,x			; the clock field
   757  8a86 29ff00             	and #$00ff
   758  8a89 aa                 	tax
   759  8a8a bf00fc1b           	lda IO,x
   760  8a8e a408               	ldy d2
   761  8a90 c00200             	cpy #2
   762  8a93 d003               	bne @w
   763  8a95 29ff00             	and #$00ff			; 2 digits: a byte
   764                          @w:
   765  8a98 18                 	clc
   766  8a99 6504               	adc d1
   767  8a9b 8504               	sta d1
   768  8a9d 20208a             	jsr tdec
   769  8aa0 fa                 	plx
   770  8aa1 bdcf8a             	lda fu_ttab+2,x			; what follows it
   771  8aa4 29ff00             	and #$00ff
   772  8aa7 f009               	beq @e
   773  8aa9 20538a             	jsr fu_put1
   774  8aac e8                 	inx
   775  8aad e8                 	inx
   776  8aae e8                 	inx
   777  8aaf e8                 	inx
   778  8ab0 80c0               	bra @l
   779                          @e:
   780  8ab2 18a5386900018520...	+LEAD D_NUMBUF,a0
   781  8ac1 38                 	sec
   782  8ac2 a524               	lda a1
   783  8ac4 e520               	sbc a0
   784  8ac6 8500               	sta d0
   785  8ac8 6402               	stz d0+2
   786  8aca 4c6a8f             	jmp copystr
   787                          
   788                          fu_ttab:				; clock field, digits, what follows, added to it
   789  8acd af042d00           	!byte IO_CLOCK_YEAR-IO, 4, '-', 0
   790  8ad1 ad022d01           	!byte IO_CLOCK_MONTH-IO, 2, '-', 1
   791  8ad5 ae025400           	!byte IO_CLOCK_DOM-IO, 2, 'T', 0
   792  8ad9 aa023a00           	!byte IO_CLOCK_HOUR-IO, 2, ':', 0
   793  8add ab023a00           	!byte IO_CLOCK_MINUTE-IO, 2, ':', 0
   794  8ae1 ac022e00           	!byte IO_CLOCK_SECOND-IO, 2, '.', 0
   795  8ae5 a8030000           	!byte IO_CLOCK_MS-IO, 3, 0, 0
   796                          
   797                          ; RNDBYTE or RNDBYTE(): a random byte, 0-255
   798                          fn_rndbyte:
   799  8ae9 a92800             	lda #'('
   800  8aec 203285             	jsr fu_take
   801  8aef d008               	bne @g
   802  8af1 a92900850020fe0f   	+EXPECT ')'
   803                          @g:
   804  8af9 e220               	+A8
   805  8afb 8f21fc1b           	sta IO_RANDBYTE
   806  8aff af21fc1b           	lda IO_RANDBYTE
   807  8b03 c220               	+A16
   808  8b05 4c5e85             	jmp fu_setb
   809                          
   810                          ; IRND(limit): a random integer from 0 to limit-1 (limit 1 or more, up to 64 bits)
   811                          fn_irnd:
   812  8b08 203e84             	jsr pnum
   813  8b0b 20fa84             	jsr fu_vaint
   814  8b0e a502               	lda d0+2
   815  8b10 3038               	bmi @fc
   816  8b12 0500               	ora d0
   817  8b14 0504               	ora d1
   818  8b16 0506               	ora d1+2
   819  8b18 f030               	beq @fc
   820  8b1a a5008508a502850a   	+MOV32 d0,d2			; the limit
   821  8b22 a504850ca506850e   	+MOV32 d1,d3
   822  8b2a 20bd86             	jsr fu_rnd8			; 64 random bits, top bit cleared (so it's positive)
   823  8b2d a502               	lda d0+2
   824  8b2f 29ff7f             	and #$7fff
   825  8b32 8502               	sta d0+2
   826  8b34 20867a             	jsr divs64			; the remainder
   827  8b37 a5088500a50a8502   	+MOV32 d2,d0
   828  8b3f a50c8504a50e8506   	+MOV32 d3,d1
   829  8b47 4c5f84             	jmp setint
   830                          @fc:
   831  8b4a 4ce284             	jmp fcerr
   832                          
   833                          ; ROOT(x, n): the nth root of x (an odd root of a negative number is negative)
   834                          fn_root:
   835  8b4d a92800850020fe0f   	+EXPECT '('
   836  8b55 20a683             	jsr evalnum
   837  8b58 20e884             	jsr fu_vaflt
   838  8b5b a08e00b738488888...	+PUSHVA
   839  8b68 a92c00850020fe0f   	+EXPECT ','
   840  8b70 20a683             	jsr evalnum
   841  8b73 a92900850020fe0f   	+EXPECT ')'
   842  8b7b a09000689738c8c8...	+POPVB				; VB = x, VA = n
   843  8b88 20e884             	jsr fu_vaflt
   844                          	; VC = 1/n
   845  8b8b a08400             	ldy #D_VA+4
   846  8b8e 209b84             	jsr fu_yarg
   847  8b91 a96000             	lda #XA
   848  8b94 a25300             	ldx #FP_CLASS-IO
   849  8b97 20b984             	jsr fu_fp
   850  8b9a 4a                 	lsr
   851  8b9b 9003               	bcc +
   852  8b9d 4ce284             	jmp fcerr
   853                          +
   854  8ba0 a92100             	lda #X+1
   855  8ba3 a24000             	ldx #FP_INIT-IO
   856  8ba6 20b984             	jsr fu_fp
   857  8ba9 a92000             	lda #X
   858  8bac a24300             	ldx #FP_DIV-IO
   859  8baf 20b984             	jsr fu_fp
   860  8bb2 a0a400             	ldy #D_VC+4
   861  8bb5 20a084             	jsr fu_accy
   862  8bb8 641c               	stz d7				; negate the result?
   863  8bba a09400             	ldy #D_VB+4
   864  8bbd 208484             	jsr fu_yacc
   865  8bc0 20b384             	jsr fu_class
   866  8bc3 290200             	and #2
   867  8bc6 f049               	beq @pos
   868                          	; x < 0: n has to be an odd integer. FACC = n, FARG = n rounded
   869  8bc8 a08400             	ldy #D_VA+4
   870  8bcb 208484             	jsr fu_yacc
   871  8bce a92700             	lda #X+7
   872  8bd1 a25200             	ldx #FP_FUNC-IO
   873  8bd4 20b984             	jsr fu_fp
   874  8bd7 a20800             	ldx #8
   875  8bda bfe0fc1b           -	lda FPACC,x
   876  8bde 9ff0fc1b           	sta FPARG,x
   877  8be2 ca                 	dex
   878  8be3 ca                 	dex
   879  8be4 10f4               	bpl -
   880  8be6 a08400             	ldy #D_VA+4
   881  8be9 208484             	jsr fu_yacc
   882  8bec a92000             	lda #X
   883  8bef a24f00             	ldx #FP_CMP-IO
   884  8bf2 20b984             	jsr fu_fp
   885  8bf5 4a                 	lsr
   886  8bf6 9035               	bcc @fc				; not an integer
   887  8bf8 20fa84             	jsr fu_vaint
   888  8bfb a504               	lda d1
   889  8bfd 4a                 	lsr
   890  8bfe 902d               	bcc @fc				; even
   891  8c00 a09400             	ldy #D_VB+4
   892  8c03 208484             	jsr fu_yacc
   893  8c06 a92200             	lda #X+2			; |x|
   894  8c09 a25200             	ldx #FP_FUNC-IO
   895  8c0c 20b984             	jsr fu_fp
   896  8c0f e61c               	inc d7
   897                          @pos:
   898  8c11 a0a400             	ldy #D_VC+4
   899  8c14 209b84             	jsr fu_yarg
   900  8c17 a92000             	lda #X
   901  8c1a a24e00             	ldx #FP_POW-IO
   902  8c1d 20b984             	jsr fu_fp
   903  8c20 a51c               	lda d7
   904  8c22 d003               	bne +
   905  8c24 4cab86             	jmp fresult
   906  8c27 a92300             +	lda #X+3			; negate
   907  8c2a 4ca586             	jmp fu_fpfunc
   908                          @fc:
   909  8c2d 4ce284             	jmp fcerr
   910                          
   911                          fn_peek:
   912  8c30 a92800850020fe0f   	+EXPECT '('
   913  8c38 20dd83             	jsr evaladdr
   914  8c3b a92900850020fe0f   	+EXPECT ')'
   915  8c43 a704               	lda [d1]
   916  8c45 4c5e85             	jmp fu_setb
   917                          
   918                          ; FRE(x): BASIC's free memory; FRE(1)-FRE(5): the sprite area and the assets (the
   919                          ; sprite worker's spfre, through sx_fre)
   920                          fn_fre:
   921  8c48 20848c             	jsr pnum0
   922  8c4b a08000b738         	+LDD D_VA
   923  8c50 c90300             	cmp #T_STR
   924  8c53 f029               	beq @b
   925  8c55 18a5386980008520...	+LEAD D_VA,a0
   926  8c64 209278             	jsr toint
   927  8c67 a500               	lda d0
   928  8c69 0502               	ora d0+2
   929  8c6b 0506               	ora d1+2
   930  8c6d d00f               	bne @b
   931  8c6f a504               	lda d1
   932  8c71 f00b               	beq @b
   933  8c73 c90600             	cmp #6
   934  8c76 b006               	bcs @b
   935  8c78 2090ae             	jsr sx_fre
   936  8c7b 4c5f84             	jmp setint
   937                          @b:
   938  8c7e 205b04             	jsr fre
   939  8c81 4c5f84             	jmp setint
   940                          
   941                          ; ( anything ), ignored
   942                          pnum0:
   943  8c84 a92800850020fe0f   	+EXPECT '('
   944  8c8c 20713f             	jsr eval
   945  8c8f a92900850020fe0f   	+EXPECT ')'
   946  8c97 60                 	rts
   947                          
   948                          fn_pos:
   949  8c98 20848c             	jsr pnum0
   950  8c9b af14fc1b           	lda IO_CON_CURSORH		; 0 = the first column, like LOCATE
   951  8c9f 4c5e85             	jmp fu_setb
   952                          
   953                          fn_lomem:
   954  8ca2 a5388504a53a8506   	+MOV32 a6,d1
   955  8caa 4c6585             	jmp fu_setd1
   956                          fn_himem:
   957  8cad a00800b7388504c8...	+LDD32 D_HIMEM,d1
   958  8cba 4c6585             	jmp fu_setd1
   959                          
   960                          ; ---------------------------------------------------------------- CALL
   961                          
   962                          ; CALL address [, A [, X [, Y]]]    (a statement)
   963                          ; CALL(address [, A ...])           (a function: X:A when it returns, X the high word)
   964                          ; JSL to the address in native mode, A/X/Y 16 bits, D = 0, DB = its bank. It returns with RTL
   965                          docall:
   966  8cbd a90000             	lda #0
   967  8cc0 800b               	bra callcore
   968                          fn_call:
   969  8cc2 a92800850020fe0f   	+EXPECT '('
   970  8cca a90100             	lda #1
   971                          callcore:
   972  8ccd 48                 	pha				; the form
   973  8cce 20dd83             	jsr evaladdr
   974  8cd1 d406d404           	+PUSH32 d1			; the address
   975  8cd5 f40000             	pea 0				; the count (in bytes)
   976  8cd8 f40000             	pea 0				; Y
   977  8cdb f40000             	pea 0				; X
   978  8cde f40000             	pea 0				; A: the frame is S+1: A, X, Y, count, address, form
   979                          @l:
   980  8ce1 a92c00             	lda #','
   981  8ce4 203285             	jsr fu_take
   982  8ce7 d020               	bne @e
   983  8ce9 20c883             	jsr evalint
   984  8cec a307               	lda 7,s
   985  8cee c90600             	cmp #6
   986  8cf1 9003               	bcc +
   987  8cf3 4ce284             	jmp fcerr			; more than three
   988  8cf6 3b                 +	tsc
   989  8cf7 18                 	clc
   990  8cf8 6307               	adc 7,s
   991  8cfa aa                 	tax
   992  8cfb a504               	lda d1
   993  8cfd 9f010000           	sta+3 1,x			; bank 0: the frame
   994  8d01 a307               	lda 7,s
   995  8d03 1a                 	inc
   996  8d04 1a                 	inc
   997  8d05 8307               	sta 7,s
   998  8d07 80d8               	bra @l
   999                          @e:
  1000  8d09 a30d               	lda 13,s
  1001  8d0b f008               	beq @go
  1002  8d0d a92900850020fe0f   	+EXPECT ')'
  1003                          @go:
  1004  8d15 d436d434           	+PUSH32 a5			; (the frame is now at S+9)
  1005  8d19 d43ad438           	+PUSH32 a6
  1006  8d1d 4b                 	phk				; the return address (S+12)
  1007  8d1e f4408d             	pea @ret-1
  1008  8d21 e220               	+A8
  1009  8d23 a316               	lda 22,s			; the bank of the routine, for the RTL (S+13)
  1010  8d25 48                 	pha
  1011  8d26 c220               	+A16
  1012  8d28 a315               	lda 21,s			; the address - 1 (S+15)
  1013  8d2a 3a                 	dec
  1014  8d2b 48                 	pha
  1015  8d2c e220               	+A8
  1016  8d2e a319               	lda 25,s			; DB = the routine's bank
  1017  8d30 48                 	pha
  1018  8d31 ab                 	plb
  1019  8d32 c220               	+A16
  1020  8d34 a90000             	lda #0
  1021  8d37 5b                 	tcd
  1022  8d38 a313               	lda 19,s			; Y
  1023  8d3a a8                 	tay
  1024  8d3b a311               	lda 17,s			; X
  1025  8d3d aa                 	tax
  1026  8d3e a30f               	lda 15,s			; A
  1027  8d40 6b                 	rtl				; "JSL" to the routine
  1028                          @ret:
  1029  8d41 c238               	rep #$38			; back: 16 bits, binary
  1030  8d43 4b                 	phk
  1031  8d44 ab                 	plb
  1032  8d45 48                 	pha
  1033  8d46 a90002             	lda #BDP
  1034  8d49 5b                 	tcd
  1035  8d4a 68                 	pla
  1036  8d4b 8504               	sta d1
  1037  8d4d 8606               	stx d1+2
  1038  8d4f 68853868853a       	+POP32 a6
  1039  8d55 688534688536       	+POP32 a5
  1040  8d5b 3b                 	tsc
  1041  8d5c 18                 	clc
  1042  8d5d 690e00             	adc #14
  1043  8d60 1b                 	tcs
  1044  8d61 4c4e85             	jmp fu_set32s
  1045                          
  1046                          ; ---------------------------------------------------------------- string functions
  1047                          
  1048                          fn_len:
  1049  8d64 204b84             	jsr pstrarg
  1050  8d67 a08800b7388504c8...	+LDD32 D_VA+8,d1
  1051  8d74 4c6585             	jmp fu_setd1
  1052                          
  1053                          fn_asc:
  1054  8d77 204b84             	jsr pstrarg
  1055  8d7a a08800b738c8c817...	+TSTD32 D_VA+8
  1056  8d83 d003               	bne +
  1057  8d85 4ce284             	jmp fcerr
  1058  8d88 200c85             +	jsr fu_vastr
  1059  8d8b a720               	lda [a0]
  1060  8d8d 4c5e85             	jmp fu_setb
  1061                          
  1062                          ; VAL(string): the number at the start of it (0 if none)
  1063                          fn_val:
  1064  8d90 204b84             	jsr pstrarg
  1065  8d93 200c85             	jsr fu_vastr
  1066  8d96 4c527e             	jmp strnum
  1067                          
  1068                          fn_chr:
  1069  8d99 203e84             	jsr pnum
  1070  8d9c 20fa84             	jsr fu_vaint
  1071  8d9f 20d284             	jsr fu_u8
  1072  8da2 a504               	lda d1
  1073  8da4 8508               	sta d2
  1074  8da6 a90100             	lda #1
  1075  8da9 4cc491             	jmp fu_fill
  1076                          
  1077                          fn_str:
  1078  8dac 203e84             	jsr pnum
  1079  8daf 20aa7b             	jsr numtext
  1080  8db2 6408               	stz d2				; add a space?
  1081  8db4 a720               	lda [a0]
  1082  8db6 29ff00             	and #$00ff
  1083  8db9 c92d00             	cmp #'-'
  1084  8dbc f002               	beq +
  1085  8dbe e608               	inc d2
  1086  8dc0 a00000             +	ldy #0
  1087  8dc3 b720               -	lda [a0],y
  1088  8dc5 29ff00             	and #$00ff
  1089  8dc8 f003               	beq +
  1090  8dca c8                 	iny
  1091  8dcb 80f6               	bra -
  1092  8dcd 98                 +	tya				; (the digits are copied without the 68000's extra zero)
  1093  8dce 18                 	clc
  1094  8dcf 6508               	adc d2
  1095  8dd1 8500               	sta d0
  1096  8dd3 6402               	stz d0+2
  1097  8dd5 a5208528a522852a   	+MOV32 a0,a2
  1098  8ddd 209a7f             	jsr mkstr
  1099  8de0 a5208524a5228526   	+MOV32 a0,a1
  1100  8de8 a508               	lda d2
  1101  8dea f00e               	beq +
  1102  8dec a92000             	lda #' '
  1103  8def 20538a             	jsr fu_put1
  1104  8df2 a500d002c602c600   	+DEC32 d0
  1105  8dfa a5288520a52a8522   +	+MOV32 a2,a0
  1106  8e02 4c547f             	jmp copyb
  1107                          
  1108                          ; ( string , n ) -> VA = the string, D1 = n (0-65535)
  1109                          strn:
  1110  8e05 a92800850020fe0f   	+EXPECT '('
  1111  8e0d 20b783             	jsr evalstr
  1112  8e10 a08e00b738488888...	+PUSHVA
  1113  8e1d a92c00850020fe0f   	+EXPECT ','
  1114  8e25 20c883             	jsr evalint
  1115  8e28 20d984             	jsr fu_u16
  1116  8e2b d404               	pei (d1)
  1117  8e2d a92900850020fe0f   	+EXPECT ')'
  1118  8e35 fa                 	plx
  1119  8e36 a08000             	ldy #D_VA			; the string back into VA (the 68000 also leaves it in VB)
  1120  8e39 68                 -	pla
  1121  8e3a 9738               	sta [a6],y
  1122  8e3c c8                 	iny
  1123  8e3d c8                 	iny
  1124  8e3e c09000             	cpy #D_VA+16
  1125  8e41 d0f6               	bne -
  1126  8e43 8604               	stx d1
  1127  8e45 6406               	stz d1+2
  1128  8e47 60                 	rts
  1129                          
  1130                          fn_left:
  1131  8e48 20058e             	jsr strn
  1132  8e4b a08800             	ldy #D_VA+8
  1133  8e4e a504               	lda d1
  1134  8e50 d738               	cmp [a6],y
  1135  8e52 b002               	bcs +
  1136  8e54 9738               	sta [a6],y
  1137  8e56 60                 +	rts
  1138                          
  1139                          fn_right:
  1140  8e57 20058e             	jsr strn
  1141  8e5a a08800             	ldy #D_VA+8
  1142  8e5d a504               	lda d1
  1143  8e5f d738               	cmp [a6],y
  1144  8e61 b00d               	bcs +
  1145  8e63 b738               	lda [a6],y
  1146  8e65 38                 	sec
  1147  8e66 e504               	sbc d1
  1148  8e68 48                 	pha
  1149  8e69 a504               	lda d1
  1150  8e6b 9738               	sta [a6],y
  1151  8e6d 68                 	pla
  1152  8e6e 8001               	bra fu_vaadd
  1153  8e70 60                 +	rts
  1154                          
  1155                          ; D_VA+4 (the string pointer) + A
  1156                          fu_vaadd:
  1157  8e71 18                 	clc
  1158  8e72 a08400             	ldy #D_VA+4
  1159  8e75 7738               	adc [a6],y
  1160  8e77 9738               	sta [a6],y
  1161  8e79 c8                 	iny
  1162  8e7a c8                 	iny
  1163  8e7b b738               	lda [a6],y
  1164  8e7d 690000             	adc #0
  1165  8e80 9738               	sta [a6],y
  1166  8e82 60                 	rts
  1167                          
  1168                          ; MID$(string, start [, length])
  1169                          fn_mid:
  1170  8e83 a92800850020fe0f   	+EXPECT '('
  1171  8e8b 20b783             	jsr evalstr
  1172  8e8e a08e00b738488888...	+PUSHVA
  1173  8e9b a92c00850020fe0f   	+EXPECT ','
  1174  8ea3 20c883             	jsr evalint
  1175  8ea6 20d984             	jsr fu_u16
  1176  8ea9 a504               	lda d1
  1177  8eab d003               	bne +
  1178  8ead 4ce284             	jmp fcerr
  1179  8eb0 d404               +	pei (d1)			; start
  1180  8eb2 a9ffff             	lda #65535			; the length if none is given
  1181  8eb5 8504               	sta d1
  1182  8eb7 a92c00             	lda #','
  1183  8eba 203285             	jsr fu_take
  1184  8ebd d006               	bne @nl
  1185  8ebf 20c883             	jsr evalint
  1186  8ec2 20d984             	jsr fu_u16
  1187                          @nl:
  1188  8ec5 d404               	pei (d1)
  1189  8ec7 a92900850020fe0f   	+EXPECT ')'
  1190  8ecf 68                 	pla
  1191  8ed0 8514               	sta d5				; length
  1192  8ed2 68                 	pla
  1193  8ed3 8518               	sta d6				; start
  1194  8ed5 a08000             	ldy #D_VA
  1195  8ed8 68                 -	pla
  1196  8ed9 9738               	sta [a6],y
  1197  8edb c8                 	iny
  1198  8edc c8                 	iny
  1199  8edd c09000             	cpy #D_VA+16
  1200  8ee0 d0f6               	bne -
  1201  8ee2 a08800             	ldy #D_VA+8
  1202  8ee5 a518               	lda d6
  1203  8ee7 3a                 	dec
  1204  8ee8 d738               	cmp [a6],y
  1205  8eea 9006               	bcc @in
  1206  8eec a90000             	lda #0				; past the end
  1207  8eef 9738               	sta [a6],y
  1208  8ef1 60                 	rts
  1209                          @in:
  1210  8ef2 8504               	sta d1
  1211  8ef4 20718e             	jsr fu_vaadd
  1212  8ef7 a08800             	ldy #D_VA+8
  1213  8efa b738               	lda [a6],y
  1214  8efc 38                 	sec
  1215  8efd e504               	sbc d1				; what's left
  1216  8eff c514               	cmp d5
  1217  8f01 9002               	bcc +
  1218  8f03 a514               	lda d5
  1219  8f05 9738               +	sta [a6],y
  1220  8f07 60                 	rts
  1221                          
  1222                          ; D0:D1 as hex digits (at least D2.W of them) -> A0 text, D0 length
  1223                          hextext:
  1224  8f08 a02801             	ldy #D_NUMBUF+40
  1225  8f0b a90000             	lda #0
  1226  8f0e e220               	+A8
  1227  8f10 9738               	sta [a6],y
  1228  8f12 c220               	+A16
  1229  8f14 640c               	stz d3				; digits
  1230                          @l:
  1231  8f16 88                 	dey
  1232  8f17 a504               	lda d1
  1233  8f19 290f00             	and #15
  1234  8f1c aa                 	tax
  1235  8f1d bd5a8f             	lda fu_hexdig,x
  1236  8f20 e220               	+A8
  1237  8f22 9738               	sta [a6],y
  1238  8f24 c220               	+A16
  1239  8f26 e60c               	inc d3
  1240  8f28 a20400             	ldx #4
  1241  8f2b 4602               -	lsr d0+2
  1242  8f2d 6600               	ror d0
  1243  8f2f 6606               	ror d1+2
  1244  8f31 6604               	ror d1
  1245  8f33 ca                 	dex
  1246  8f34 d0f5               	bne -
  1247  8f36 a50c               	lda d3
  1248  8f38 c508               	cmp d2
  1249  8f3a 90da               	bcc @l
  1250  8f3c a500               	lda d0
  1251  8f3e 0502               	ora d0+2
  1252  8f40 0504               	ora d1
  1253  8f42 0506               	ora d1+2
  1254  8f44 d0d0               	bne @l
  1255  8f46 98                 	tya
  1256  8f47 18                 	clc
  1257  8f48 6538               	adc a6
  1258  8f4a 8520               	sta a0
  1259  8f4c a53a               	lda a6+2
  1260  8f4e 690000             	adc #0
  1261  8f51 8522               	sta a0+2
  1262  8f53 a50c               	lda d3
  1263  8f55 8500               	sta d0
  1264  8f57 6402               	stz d0+2
  1265  8f59 60                 	rts
  1266                          fu_hexdig:
  1267  8f5a 3031323334353637...	!tx "0123456789ABCDEF"
  1268                          
  1269                          ; VA = a temporary copy of D0 bytes at A0
  1270                          copystr:
  1271  8f6a a5208528a522852a   	+MOV32 a0,a2
  1272  8f72 209a7f             	jsr mkstr
  1273  8f75 a5208524a5228526   	+MOV32 a0,a1
  1274  8f7d a5288520a52a8522   	+MOV32 a2,a0
  1275  8f85 4c547f             	jmp copyb
  1276                          
  1277                          ; HEX$(n): hex digits without leading zeros. A negative number is shown as its 64 bit
  1278                          ; two's complement (HEX$(-1) = "FFFFFFFFFFFFFFFF")
  1279                          fn_hex:
  1280  8f88 203e84             	jsr pnum
  1281  8f8b 20fa84             	jsr fu_vaint
  1282  8f8e a90100             	lda #1
  1283  8f91 8508               	sta d2
  1284  8f93 20088f             	jsr hextext
  1285  8f96 80d2               	bra copystr
  1286                          
  1287                          ; DEC(hex string): its value. A $, 0x or &H in front or an h after are allowed. Anything
  1288                          ; else that isn't hex gives 0
  1289                          fn_dec:
  1290  8f98 204b84             	jsr pstrarg
  1291  8f9b 200c85             	jsr fu_vastr
  1292  8f9e a500               	lda d0				; (a string is 65535 bytes at most)
  1293  8fa0 c93f00             	cmp #63
  1294  8fa3 9003               	bcc +
  1295  8fa5 a93f00             	lda #63
  1296  8fa8 8540               +	sta t0
  1297  8faa 18a5386940018524...	+LEAD D_SCRATCH,a1
  1298  8fb9 a00000             	ldy #0
  1299  8fbc e220               	+A8
  1300  8fbe c440               -	cpy t0
  1301  8fc0 f007               	beq +
  1302  8fc2 b720               	lda [a0],y
  1303  8fc4 9724               	sta [a1],y
  1304  8fc6 c8                 	iny
  1305  8fc7 80f5               	bra -
  1306  8fc9 a900               +	lda #0
  1307  8fcb 9724               	sta [a1],y
  1308  8fcd c220               	+A16
  1309  8fcf a5248520a5268522   	+MOV32 a1,a0
  1310  8fd7 20ed10             	jsr peeka0
  1311  8fda a500               	lda d0
  1312  8fdc 29ff00             	and #$00ff
  1313  8fdf c92400             	cmp #'$'
  1314  8fe2 f02c               	beq @p1
  1315  8fe4 c92600             	cmp #'&'
  1316  8fe7 f014               	beq @amp
  1317  8fe9 c93000             	cmp #'0'
  1318  8fec d028               	bne @num
  1319  8fee 205690             	jsr fu_dec1
  1320  8ff1 c97800             	cmp #'x'
  1321  8ff4 f014               	beq @p2
  1322  8ff6 c95800             	cmp #'X'
  1323  8ff9 f00f               	beq @p2
  1324  8ffb 8019               	bra @num
  1325                          @amp:
  1326  8ffd 205690             	jsr fu_dec1
  1327  9000 c94800             	cmp #'H'
  1328  9003 f005               	beq @p2
  1329  9005 c96800             	cmp #'h'
  1330  9008 d049               	bne @zero
  1331                          @p2:
  1332  900a e620d002e622       	+INC32 a0
  1333                          @p1:
  1334  9010 e620d002e622       	+INC32 a0
  1335                          @num:
  1336  9016 205a7c             	jsr hexnum
  1337  9019 a508               	lda d2
  1338  901b f036               	beq @zero
  1339  901d a720               	lda [a0]
  1340  901f 29ff00             	and #$00ff
  1341  9022 c96800             	cmp #'h'
  1342  9025 f005               	beq @h
  1343  9027 c94800             	cmp #'H'
  1344  902a d006               	bne @e
  1345                          @h:
  1346  902c e620d002e622       	+INC32 a0
  1347                          @e:
  1348  9032 d402d400           	+PUSH32 d0
  1349  9036 d406d404           	+PUSH32 d1
  1350  903a 20ed10             	jsr peeka0
  1351  903d 688504688506       	+POP32 d1
  1352  9043 688500688502       	+POP32 d0
  1353  9049 a720               	lda [a0]
  1354  904b 29ff00             	and #$00ff
  1355  904e d003               	bne @zero
  1356  9050 4c5f84             	jmp setint
  1357                          @zero:
  1358  9053 4c5985             	jmp fu_zero
  1359                          ; A = the byte at 1(A0)
  1360                          fu_dec1:
  1361  9056 a00100             	ldy #1
  1362  9059 b720               	lda [a0],y
  1363  905b 29ff00             	and #$00ff
  1364  905e 60                 	rts
  1365                          
  1366                          ; INSTR([start,] string, find): where find is in string (1 = the first character), or 0
  1367                          fn_instr:
  1368  905f a92800850020fe0f   	+EXPECT '('
  1369  9067 f40000             	pea 0
  1370  906a f40100             	pea 1				; start
  1371  906d 20713f             	jsr eval
  1372  9070 a08000b738         	+LDD D_VA
  1373  9075 c90300             	cmp #T_STR
  1374  9078 f026               	beq @s
  1375  907a 20fa84             	jsr fu_vaint
  1376  907d a500               	lda d0
  1377  907f 0502               	ora d0+2
  1378  9081 f003               	beq +
  1379  9083 4ce284             	jmp fcerr
  1380                          +
  1381  9086 a504               	lda d1
  1382  9088 0506               	ora d1+2
  1383  908a d003               	bne +
  1384  908c 4ce284             	jmp fcerr
  1385                          +
  1386  908f 68                 	pla
  1387  9090 68                 	pla
  1388  9091 d406d404           	+PUSH32 d1
  1389  9095 a92c00850020fe0f   	+EXPECT ','
  1390  909d 20b783             	jsr evalstr
  1391                          @s:
  1392  90a0 a08e00b738488888...	+PUSHVA
  1393  90ad a92c00850020fe0f   	+EXPECT ','
  1394  90b5 20b783             	jsr evalstr
  1395  90b8 a92900850020fe0f   	+EXPECT ')'
  1396  90c0 a09000689738c8c8...	+POPVB
  1397  90cd 688514688516       	+POP32 d5			; start
  1398  90d3 a09400b7388520c8...	+LDD32 D_VB+4,a0		; string
  1399  90e0 a09800b7388500c8...	+LDD32 D_VB+8,d0
  1400  90ed a08400b7388524c8...	+LDD32 D_VA+4,a1		; find
  1401  90fa a08800b7388504c8...	+LDD32 D_VA+8,d1
  1402  9107 38                 	sec				; last place it could start (0 based)
  1403  9108 a500               	lda d0
  1404  910a e504               	sbc d1
  1405  910c 8508               	sta d2
  1406  910e a502               	lda d0+2
  1407  9110 e506               	sbc d1+2
  1408  9112 850a               	sta d2+2
  1409  9114 9056               	bcc @no
  1410  9116 a514850ca516850e   	+MOV32 d5,d3
  1411  911e a50cd002c60ec60c   	+DEC32 d3			; place (0 based)
  1412                          @l:
  1413  9126 a50ac50ed004a508...	+CMP32 d3,d2
  1414  9130 903a               	bcc @no
  1415  9132 18                 	clc
  1416  9133 a520               	lda a0
  1417  9135 650c               	adc d3
  1418  9137 8528               	sta a2
  1419  9139 a522               	lda a0+2
  1420  913b 650e               	adc d3+2
  1421  913d 852a               	sta a2+2
  1422  913f a00000             	ldy #0
  1423                          @c:
  1424  9142 c404               	cpy d1
  1425  9144 f00d               	beq @yes
  1426  9146 e220               	+A8
  1427  9148 b728               	lda [a2],y
  1428  914a d724               	cmp [a1],y
  1429  914c c220               	+A16
  1430  914e d014               	bne @n
  1431  9150 c8                 	iny
  1432  9151 80ef               	bra @c
  1433                          @yes:
  1434  9153 a50c8504a50e8506   	+MOV32 d3,d1
  1435  915b e604d002e606       	+INC32 d1
  1436  9161 4c6585             	jmp fu_setd1
  1437                          @n:
  1438  9164 e60cd002e60e       	+INC32 d3
  1439  916a 80ba               	bra @l
  1440                          @no:
  1441  916c 4c5985             	jmp fu_zero
  1442                          @fc:
  1443  916f 4ce284             	jmp fcerr
  1444                          
  1445                          ; STRING$(n, character code or string)
  1446                          fn_string:
  1447  9172 a92800850020fe0f   	+EXPECT '('
  1448  917a 20c883             	jsr evalint
  1449  917d 20d984             	jsr fu_u16
  1450  9180 d404               	pei (d1)
  1451  9182 a92c00850020fe0f   	+EXPECT ','
  1452  918a 20713f             	jsr eval
  1453  918d a92900850020fe0f   	+EXPECT ')'
  1454  9195 a08000b738         	+LDD D_VA
  1455  919a c90300             	cmp #T_STR
  1456  919d d01a               	bne @n
  1457  919f a08800b738c8c817...	+TSTD32 D_VA+8
  1458  91a8 d003               	bne +
  1459  91aa 4ce284             	jmp fcerr
  1460  91ad 200c85             +	jsr fu_vastr
  1461  91b0 a720               	lda [a0]
  1462  91b2 29ff00             	and #$00ff
  1463  91b5 8508               	sta d2
  1464  91b7 800a               	bra @m
  1465                          @n:
  1466  91b9 20fa84             	jsr fu_vaint
  1467  91bc 20d284             	jsr fu_u8
  1468  91bf a504               	lda d1
  1469  91c1 8508               	sta d2
  1470                          @m:
  1471  91c3 68                 	pla
  1472                          ; VA = A copies of the byte D2
  1473                          fu_fill:
  1474  91c4 8500               	sta d0
  1475  91c6 6402               	stz d0+2
  1476                          ; VA = D0 copies of the byte D2
  1477                          fillstr:
  1478  91c8 209a7f             	jsr mkstr
  1479  91cb a5000502           	+TST32 d0
  1480  91cf f010               	beq @r
  1481  91d1 a00000             	ldy #0
  1482  91d4 a508               	lda d2
  1483  91d6 e220               	+A8
  1484  91d8 9720               -	sta [a0],y
  1485  91da c8                 	iny
  1486  91db c400               	cpy d0
  1487  91dd d0f9               	bne -
  1488  91df c220               	+A16
  1489                          @r:
  1490  91e1 60                 	rts
  1491                          
  1492                          fn_space:
  1493  91e2 203e84             	jsr pnum
  1494  91e5 20fa84             	jsr fu_vaint
  1495  91e8 20d984             	jsr fu_u16
  1496  91eb a92000             	lda #' '
  1497  91ee 8508               	sta d2
  1498  91f0 a504               	lda d1
  1499  91f2 80d0               	bra fu_fill
  1500                          
  1501                          ; (casestr: D5 = 'a' to make capitals, 'A' for small letters)
  1502                          fn_ucase:
  1503  91f4 a96100             	lda #'a'
  1504  91f7 8003               	bra casestr
  1505                          fn_lcase:
  1506  91f9 a94100             	lda #'A'
  1507                          casestr:
  1508  91fc 48                 	pha
  1509  91fd 204b84             	jsr pstrarg
  1510  9200 68                 	pla
  1511  9201 8514               	sta d5
  1512  9203 200c85             	jsr fu_vastr
  1513  9206 a5208528a522852a   	+MOV32 a0,a2
  1514  920e 209a7f             	jsr mkstr
  1515  9211 a5000502           	+TST32 d0
  1516  9215 f020               	beq @r
  1517  9217 a00000             	ldy #0
  1518                          @l:
  1519  921a b728               	lda [a2],y
  1520  921c 29ff00             	and #$00ff
  1521  921f aa                 	tax
  1522  9220 38                 	sec
  1523  9221 e514               	sbc d5
  1524  9223 c91a00             	cmp #26
  1525  9226 8a                 	txa
  1526  9227 b003               	bcs +
  1527  9229 492000             	eor #$20
  1528  922c e220               +	+A8
  1529  922e 9720               	sta [a0],y
  1530  9230 c220               	+A16
  1531  9232 c8                 	iny
  1532  9233 c400               	cpy d0
  1533  9235 d0e3               	bne @l
  1534                          @r:
  1535  9237 60                 	rts
  1536                          
  1537                          ; INKEY$: the key waiting, or "" if there's none
  1538                          fn_inkey:
  1539  9238 64006402           	+CLR32 d0
  1540  923c e220               	+A8
  1541  923e af00fc1b           	lda IO_KEYQ_SIZE
  1542  9242 c220               	+A16
  1543  9244 29ff00             	and #$00ff
  1544  9247 d003               	bne +
  1545  9249 4c9a7f             	jmp mkstr
  1546  924c af01fc1b           +	lda IO_KEYQ_WAITING
  1547  9250 29ff00             	and #$00ff
  1548  9253 8508               	sta d2
  1549  9255 e220               	+A8
  1550  9257 8f02fc1b           	sta IO_KEYQ_DEQUEUE
  1551  925b c220               	+A16
  1552  925d a90100             	lda #1
  1553  9260 4cc491             	jmp fu_fill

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
    24  9263 009823996599fd9b...	!word st_open,st_close,st_write,st_kill,st_name,st_prefix,st_catalog,st_filer
    25  9273 af9cd09c           	!word st_mkdir,st_rmdir
    26                          
    27                          ; call the MLI: A = the call number, the table at FT -> D0 = the ProDOS error, Z set if
    28                          ; none (A = it too). Keeps the other pseudo registers
    29                          mli:
    30  9277 e220               	+A8
    31  9279 8ff40f00           	sta+3 FTRAMP+4
    32  927d c220               	+A16
    33  927f a92210             	lda #$1022			; JSL $001010
    34  9282 8ff00f00           	sta+3 FTRAMP
    35  9286 a91000             	lda #(MLI_ENTRY >> 8) & $ffff
    36  9289 8ff20f00           	sta+3 FTRAMP+2
    37  928d a9000f             	lda #FT & $ffff
    38  9290 8ff50f00           	sta+3 FTRAMP+5
    39  9294 a9006b             	lda #$6b00 | (FT >> 16)		; the bank, RTL
    40  9297 8ff70f00           	sta+3 FTRAMP+7
    41  929b 22f00f00           	jsl FTRAMP
    42  929f 29ff00             	and #$00ff
    43  92a2 8500               	sta d0
    44  92a4 6402               	stz d0+2
    45  92a6 60                 	rts
    46                          
    47                          ; CLOSE with ref_num 0: every file the MLI has open (a cold start: files left open before
    48                          ; a reset). Keeps all but D0
    49                          mliclose0:
    50  92a7 a90100             	lda #1				; +0 1, +1 ref_num 0
    51  92aa 8f000f00           	sta+3 FT
    52  92ae a9cc00             	lda #$cc
    53  92b1 80c4               	bra mli
    54                          
    55                          ; store A1 as a 3 byte little endian pointer at FT+X (a parameter table field). Keeps all
    56                          ; but A
    57                          put24:
    58  92b3 a524               	lda a1
    59  92b5 9f000f00           	sta+3 FT,x
    60  92b9 a525               	lda a1+1
    61  92bb 9f010f00           	sta+3 FT+1,x
    62  92bf 60                 	rts
    63                          
    64                          ; the ProDOS error D0.B as a BASIC error (doesn't return; ON ERROR can trap it)
    65                          ferr:
    66  92c0 a20000             	ldx #0
    67                          @l:
    68  92c3 bde292             	lda fi_etab,x
    69  92c6 29ff00             	and #$00ff
    70  92c9 f011               	beq @io
    71  92cb c500               	cmp d0
    72  92cd f004               	beq @f
    73  92cf e8                 	inx
    74  92d0 e8                 	inx
    75  92d1 80f0               	bra @l
    76                          @f:
    77  92d3 bde392             	lda fi_etab+1,x
    78  92d6 29ff00             	and #$00ff
    79  92d9 4c691f             	jmp error
    80                          @io:
    81  92dc a924004c691f       	+ERROR E_IO			; $27, $52 and anything else
    82                          fi_etab:
    83  92e2 4320462150234725...	!byte $43,E_BN,$46,E_FNF,$50,E_AO,$47,E_FE,$48,E_DK,$4c,E_IE,$40,E_NM,$4b,E_NM
    84  92f2 42294929282a452a...	!byte $42,E_TF,$49,E_TF,$28,E_DU,$45,E_DU,$2b,E_PD,$4e,E_PD,$44,E_PN,$4d,E_FC
    85  9302 00                 	!byte 0
    86                          
    87                          ; Y = A + D3 (the file's byte in one of the D_F... arrays), A = that byte (Z set if 0)
    88                          fi_at:
    89  9303 18                 	clc
    90  9304 650c               	adc d3
    91  9306 a8                 	tay
    92  9307 b738               	lda [a6],y
    93  9309 29ff00             	and #$00ff
    94  930c 60                 	rts
    95                          
    96                          ; the byte at D_x+D3 (fi_at's Y) = A
    97                          fi_st:
    98  930d e220               	+A8
    99  930f 9738               	sta [a6],y
   100  9311 c220               	+A16
   101  9313 60                 	rts
   102                          
   103                          ; A = the ref_num of file index D3 in the high byte, A in the low (+0 pcount, +1 ref_num)
   104                          fi_pref:
   105  9314 48                 	pha
   106  9315 a9e007             	lda #D_FREF
   107  9318 200393             	jsr fi_at
   108  931b eb                 	xba
   109  931c 0301               	ora 1,s
   110  931e 7a                 	ply
   111  931f 60                 	rts
   112                          
   113                          ; a file number D0:D1 (from evalint) -> D3.L = its index (0-7); Bad file number if it isn't
   114                          ; 1-8. Keeps all but D3
   115                          fnum:
   116  9320 a500               	lda d0
   117  9322 0502               	ora d0+2
   118  9324 0506               	ora d1+2
   119  9326 d00d               	bne fi_bn
   120  9328 a504               	lda d1
   121  932a 3a                 	dec
   122  932b c90800             	cmp #8
   123  932e b005               	bcs fi_bn
   124  9330 850c               	sta d3
   125  9332 640e               	stz d3+2
   126  9334 60                 	rts
   127                          fi_bn:
   128  9335 a920004c691f       	+ERROR E_BN
   129                          
   130                          ; [#]n at A5 -> D3 = the index of file n (not checked for being open)
   131                          fi_hashn:
   132  933b 20ed0f             	jsr peek
   133  933e c92300             	cmp #'#'
   134  9341 d006               	bne @n
   135  9343 e634d002e636       	+INC32 a5
   136                          @n:
   137  9349 20c883             	jsr evalint
   138  934c 80d2               	bra fnum
   139                          
   140                          ; [#]n at A5 -> D3 = the index of file n, which must be open (else Bad file number), and
   141                          ; D2.L = its mode (1 INPUT, 2 OUTPUT)
   142                          fileno:
   143  934e 203b93             	jsr fi_hashn
   144                          	; fall into fmode
   145                          
   146                          ; file index D3 -> D2.L = its mode (1 INPUT, 2 OUTPUT); Bad file number if it isn't open.
   147                          ; Keeps all but D2
   148                          fmode:
   149  9351 a9e007             	lda #D_FREF
   150  9354 200393             	jsr fi_at
   151  9357 f0dc               	beq fi_bn
   152  9359 a9e807             	lda #D_FMODE
   153  935c 200393             	jsr fi_at
   154  935f 290300             	and #3
   155  9362 8508               	sta d2
   156  9364 640a               	stz d2+2
   157  9366 60                 	rts
   158                          
   159                          ; the "#n," of PRINT # and WRITE # at A5: D_FOUT = n (a file open for output, else Bad file
   160                          ; number / Bad file mode). No # there: D_FOUT = 0 (the screen)
   161                          pfile:
   162  9367 a0f807e220a90097...	+CLRDB D_FOUT
   163  9372 20ed0f             	jsr peek
   164  9375 c92300             	cmp #'#'
   165  9378 d023               	bne @r
   166  937a 204e93             	jsr fileno
   167  937d a508               	lda d2
   168  937f c90200             	cmp #2
   169  9382 d01a               	bne fi_bm
   170  9384 a50c               	lda d3
   171  9386 1a                 	inc
   172  9387 a0f807e2209738c2...	+STDB D_FOUT
   173  9390 206f94             	jsr stmtend			; a comma, or nothing (PRINT #1: a new line)
   174  9393 f008               	beq @r
   175  9395 a92c00850020fe0f   	+EXPECT ','
   176                          @r:
   177  939d 60                 	rts
   178                          fi_bm:
   179  939e a922004c691f       	+ERROR E_BM
   180                          
   181                          ; the column the output is at (D_FOUT's file, or the screen's cursor) -> D0.L. Keeps the rest
   182                          outcol:
   183  93a4 a0f807b73829ff00   	+LDDB D_FOUT
   184  93ac f009               	beq @s
   185  93ae 18                 	clc
   186  93af 69ef07             	adc #D_FCOL-1
   187  93b2 a8                 	tay
   188  93b3 b738               	lda [a6],y
   189  93b5 8004               	bra @r
   190                          @s:
   191  93b7 af14fc1b           	lda IO_CON_CURSORH
   192                          @r:
   193  93bb 29ff00             	and #$00ff
   194  93be 8500               	sta d0
   195  93c0 6402               	stz d0+2
   196  93c2 60                 	rts
   197                          
   198                          ; is the word at X (code bank, upper case, zero terminated) next at A5 (after spaces), as a
   199                          ; whole word? If so A5 goes past it and Z is set, else Z is clear. For AS, OUTPUT and
   200                          ; APPEND, which aren't keywords. Keeps D1-D7/A0-A4
   201                          isword:
   202  93c3 da                 	phx
   203  93c4 20ed0f             	jsr peek
   204  93c7 fa                 	plx
   205  93c8 a00000             	ldy #0
   206                          @l:
   207  93cb bd0000             	lda+2 0,x
   208  93ce 29ff00             	and #$00ff
   209  93d1 f00f               	beq @e
   210  93d3 8540               	sta t0
   211  93d5 b734               	lda [a5],y
   212  93d7 29ff00             	and #$00ff
   213  93da c540               	cmp t0
   214  93dc d02b               	bne @no
   215  93de e8                 	inx
   216  93df c8                 	iny
   217  93e0 80e9               	bra @l
   218                          @e:
   219  93e2 b734               	lda [a5],y			; it mustn't go on as a longer name
   220  93e4 29ff00             	and #$00ff
   221  93e7 205210             	jsr cr_islab
   222  93ea 901d               	bcc @no
   223  93ec c92400             	cmp #'$'
   224  93ef f018               	beq @no
   225  93f1 c92500             	cmp #'%'
   226  93f4 f013               	beq @no
   227  93f6 c92600             	cmp #'&'
   228  93f9 f00e               	beq @no
   229  93fb 98                 	tya
   230  93fc 18                 	clc
   231  93fd 6534               	adc a5
   232  93ff 8534               	sta a5
   233  9401 9002               	bcc +
   234  9403 e636               	inc a5+2
   235  9405 a90000             +	lda #0
   236  9408 60                 	rts
   237                          @no:
   238  9409 a90100             	lda #1
   239  940c 60                 	rts
   240                          
   241                          w_as:
   242  940d 415300             	!tx "AS",0
   243                          w_output:
   244  9410 4f555450555400     	!tx "OUTPUT",0
   245                          w_append:
   246  9417 415050454e4400     	!tx "APPEND",0
   247                          
   248                          ; a string expression at A5 -> a counted path (up to 64 characters, else Bad file name) at
   249                          ; A1 (65 bytes). Keeps A1
   250                          getpath:
   251  941e d426d424           	+PUSH32 a1
   252  9422 20b783             	jsr evalstr
   253  9425 688524688526       	+POP32 a1
   254  942b a08800b7388500c8...	+LDD32 D_VA+8, d0
   255  9438 a502               	lda d0+2
   256  943a d02d               	bne @nm
   257  943c a500               	lda d0
   258  943e c94100             	cmp #65
   259  9441 b026               	bcs @nm
   260  9443 a08400b7388520c8...	+LDD32 D_VA+4, a0
   261  9450 a600               	ldx d0
   262  9452 a00000             	ldy #0
   263  9455 e220               	+A8
   264  9457 a500               	lda d0
   265  9459 8724               	sta [a1]
   266  945b 8a                 	txa
   267  945c f008               	beq @r
   268                          @l:
   269  945e b720               	lda [a0],y
   270  9460 c8                 	iny
   271  9461 9724               	sta [a1],y
   272  9463 ca                 	dex
   273  9464 d0f8               	bne @l
   274                          @r:
   275  9466 c220               	+A16
   276  9468 60                 	rts
   277                          @nm:
   278  9469 a928004c691f       	+ERROR E_NM
   279                          
   280                          ; at the end of a statement (nothing, : or ELSE)? Z set if so. D0 = A = the next character
   281                          stmtend:
   282  946f 20ed0f             	jsr peek
   283  9472 f008               	beq @r
   284  9474 c93a00             	cmp #':'
   285  9477 f003               	beq @r
   286  9479 c9a200             	cmp #TK_ELSE
   287                          @r:
   288  947c 60                 	rts
   289                          
   290                          ; MLI call A with a 2 parameter table: +1 the ref_num of file index D3, +2 a 3 byte value
   291                          ; D1 -> D1.L = that value after the call (GET_MARK, SET_MARK, GET_EOF, SET_EOF), D0.B = the
   292                          ; ProDOS error, Z set if none. Keeps all but D0-D1
   293                          fcall2:
   294  947d 48                 	pha
   295  947e a90200             	lda #2
   296  9481 201493             	jsr fi_pref
   297  9484 8f000f00           	sta+3 FT
   298  9488 a504               	lda d1
   299  948a 8f020f00           	sta+3 FT+2
   300  948e a505               	lda d1+1
   301  9490 8f030f00           	sta+3 FT+3
   302  9494 68                 	pla
   303  9495 207792             	jsr mli
   304  9498 af020f00           	lda+3 FT+2
   305  949c 8504               	sta d1
   306  949e af040f00           	lda+3 FT+4
   307  94a2 29ff00             	and #$00ff
   308  94a5 8506               	sta d1+2
   309  94a7 a500               	lda d0
   310  94a9 60                 	rts
   311                          
   312                          ; CREATE the path at A1 (counted) with file type D1.B and storage type D2.B ($01 a file, $0D
   313                          ; a directory), access $C3, dated now -> D0.B = the ProDOS error, Z set if none. Keeps all
   314                          ; but D0
   315                          create:
   316  94aa a90700             	lda #7
   317  94ad 8f000f00           	sta+3 FT
   318  94b1 a20100             	ldx #1
   319  94b4 20b392             	jsr put24
   320  94b7 a504               	lda d1
   321  94b9 eb                 	xba
   322  94ba 2900ff             	and #$ff00
   323  94bd 09c300             	ora #$c3
   324  94c0 8f040f00           	sta+3 FT+4			; +4 access, +5 file_type
   325  94c4 a90000             	lda #0
   326  94c7 8f060f00           	sta+3 FT+6			; aux_type
   327  94cb 8f0a0f00           	sta+3 FT+10
   328  94cf 8f0b0f00           	sta+3 FT+11			; the dates
   329  94d3 a508               	lda d2
   330  94d5 29ff00             	and #$00ff
   331  94d8 8f080f00           	sta+3 FT+8			; storage_type, +9 0
   332  94dc a9c000             	lda #$c0
   333  94df 4c7792             	jmp mli
   334                          
   335                          ; close file index D3 (if it's open) -> D0.B = the ProDOS error, Z set if none. The number
   336                          ; is free afterwards even if the CLOSE failed. Keeps all but D0
   337                          closef:
   338  94e2 6400               	stz d0
   339  94e4 6402               	stz d0+2
   340  94e6 a9e807             	lda #D_FMODE
   341  94e9 200393             	jsr fi_at
   342  94ec a90000             	lda #0
   343  94ef 200d93             	jsr fi_st
   344  94f2 a9e007             	lda #D_FREF
   345  94f5 200393             	jsr fi_at
   346  94f8 f016               	beq @r
   347  94fa 48                 	pha
   348  94fb a90000             	lda #0
   349  94fe 200d93             	jsr fi_st
   350  9501 68                 	pla
   351  9502 eb                 	xba
   352  9503 090100             	ora #1
   353  9506 8f000f00           	sta+3 FT
   354  950a a9cc00             	lda #$cc
   355  950d 207792             	jsr mli
   356                          @r:
   357  9510 a500               	lda d0
   358  9512 60                 	rts
   359                          
   360                          ; close every file (RUN, NEW, CLEAR, END, LOMEM, editing the program); errors are ignored.
   361                          ; Keeps all registers
   362                          closeall:
   363  9513 d402d400           	+PUSH32 d0
   364  9517 d40ed40c           	+PUSH32 d3
   365  951b a0f807e220a90097...	+CLRDB D_FOUT
   366  9526 a90700             	lda #7
   367  9529 850c               	sta d3
   368  952b 640e               	stz d3+2
   369                          @l:
   370  952d 20e294             	jsr closef
   371  9530 c60c               	dec d3
   372  9532 10f9               	bpl @l
   373  9534 68850c68850e       	+POP32 d3
   374  953a 688500688502       	+POP32 d0
   375  9540 60                 	rts
   376                          
   377                          ; write D2.L bytes at A0 to file index D3 (open for output), counting its column (a CR
   378                          ; makes it 0; it stops at 255). ProDOS errors are BASIC errors. Keeps all but D0
   379                          fwrite:
   380  9541 d40ad408           	+PUSH32 d2
   381  9545 d412d410           	+PUSH32 d4
   382  9549 d422d420           	+PUSH32 a0
   383                          @l:
   384  954d a508               	lda d2
   385  954f 050a               	ora d2+2
   386  9551 f07c               	beq @x
   387  9553 a50a               	lda d2+2			; at most 32K at a time
   388  9555 d007               	bne @big
   389  9557 a508               	lda d2
   390  9559 c90180             	cmp #$8001
   391  955c 9003               	bcc @c
   392                          @big:
   393  955e a90080             	lda #$8000
   394                          @c:
   395  9561 8510               	sta d4
   396  9563 8f050f00           	sta+3 FT+5
   397  9567 a90400             	lda #4
   398  956a 201493             	jsr fi_pref
   399  956d 8f000f00           	sta+3 FT
   400  9571 a520               	lda a0
   401  9573 8f020f00           	sta+3 FT+2
   402  9577 a521               	lda a0+1
   403  9579 8f030f00           	sta+3 FT+3
   404  957d a9cb00             	lda #$cb
   405  9580 207792             	jsr mli
   406  9583 f003               	beq @ok
   407  9585 4cc092             	jmp ferr
   408                          @ok:
   409  9588 a9f007             	lda #D_FCOL			; the column
   410  958b 200393             	jsr fi_at
   411  958e 5a                 	phy
   412  958f 8540               	sta t0
   413  9591 a00000             	ldy #0
   414                          @cl:
   415  9594 b720               	lda [a0],y
   416  9596 29ff00             	and #$00ff
   417  9599 c90d00             	cmp #13
   418  959c d004               	bne @cn
   419  959e 6440               	stz t0
   420  95a0 8009               	bra @ce
   421                          @cn:
   422  95a2 a540               	lda t0
   423  95a4 c9ff00             	cmp #$ff
   424  95a7 f002               	beq @ce
   425  95a9 e640               	inc t0
   426                          @ce:
   427  95ab c8                 	iny
   428  95ac c410               	cpy d4
   429  95ae d0e4               	bne @cl
   430  95b0 7a                 	ply
   431  95b1 a540               	lda t0
   432  95b3 200d93             	jsr fi_st
   433  95b6 18                 	clc
   434  95b7 a520               	lda a0
   435  95b9 6510               	adc d4
   436  95bb 8520               	sta a0
   437  95bd 9002               	bcc +
   438  95bf e622               	inc a0+2
   439  95c1 38                 +	sec
   440  95c2 a508               	lda d2
   441  95c4 e510               	sbc d4
   442  95c6 8508               	sta d2
   443  95c8 b083               	bcs @l
   444  95ca c60a               	dec d2+2
   445  95cc 827eff             	brl @l
   446                          @x:
   447  95cf 688520688522       	+POP32 a0
   448  95d5 688510688512       	+POP32 d4
   449  95db 68850868850a       	+POP32 d2
   450  95e1 60                 	rts
   451                          
   452                          ; go back D0.L bytes in file index D3 (INPUT # read further than it used), and forget the
   453                          ; CR at the end of the last line (D_FMODE bit 7) -> D0.B = the ProDOS error, Z set if none.
   454                          ; Keeps all but D0-D1
   455                          fback:
   456  95e2 d402d400           	+PUSH32 d0
   457  95e6 a9cf00             	lda #$cf			; GET_MARK
   458  95e9 207d94             	jsr fcall2
   459  95ec d018               	bne @r
   460  95ee 38                 	sec
   461  95ef a504               	lda d1
   462  95f1 e301               	sbc 1,s
   463  95f3 8504               	sta d1
   464  95f5 a506               	lda d1+2
   465  95f7 e303               	sbc 3,s
   466  95f9 8506               	sta d1+2
   467  95fb a9ce00             	lda #$ce			; SET_MARK
   468  95fe 207d94             	jsr fcall2
   469  9601 d003               	bne @r
   470  9603 200b96             	jsr fi_nocr
   471                          @r:
   472  9606 68                 	pla
   473  9607 68                 	pla
   474  9608 a500               	lda d0
   475  960a 60                 	rts
   476                          
   477                          ; clear D_FMODE bit 7 of file index D3
   478                          fi_nocr:
   479  960b a9e807             	lda #D_FMODE
   480  960e 200393             	jsr fi_at
   481  9611 297f00             	and #$7f
   482  9614 4c0d93             	jmp fi_st
   483                          
   484                          ; read the next line of file index D3 (open for INPUT: NEWLINE stops a READ at a CR) into a
   485                          ; temporary string -> A0 = the text (a zero after it), D1.L = its length, D2.L = how many
   486                          ; bytes ended it (1: a CR or a LF; 0: the end of the file). Carry set (D1 = 0) if the file
   487                          ; was already at its end. A LF right after a CR is skipped (D_FMODE bit 7 says the last line
   488                          ; ended with a CR); if a READ went past a LF, the mark goes back to just after it. Lines
   489                          ; can be up to 65535 characters (else String too long). Keeps D3-D7/A1-A4
   490                          ;   D4 the bytes in the buffer, D5 its size, D6 the bytes read, D7 the request, A4 the buffer
   491                          frdline:
   492  9617 d412d410           	+PUSH32 d4
   493  961b d416d414           	+PUSH32 d5
   494  961f d41ad418           	+PUSH32 d6
   495  9623 d41ed41c           	+PUSH32 d7
   496  9627 d426d424           	+PUSH32 a1
   497  962b d432d430           	+PUSH32 a4
   498  962f a90001             	lda #256
   499  9632 8514               	sta d5
   500  9634 6416               	stz d5+2
   501  9636 1a                 	inc
   502  9637 8500               	sta d0
   503  9639 6402               	stz d0+2
   504  963b 20147f             	jsr talloc
   505  963e a5208530a5228532   	+MOV32 a0, a4
   506  9646 6410               	stz d4
   507  9648 6412               	stz d4+2
   508  964a 641a               	stz d6+2
   509  964c 641e               	stz d7+2
   510                          @rd:
   511  964e a90400             	lda #4
   512  9651 201493             	jsr fi_pref
   513  9654 8f000f00           	sta+3 FT
   514  9658 18                 	clc
   515  9659 a530               	lda a4
   516  965b 6510               	adc d4
   517  965d 8f020f00           	sta+3 FT+2
   518  9661 a532               	lda a4+2
   519  9663 690000             	adc #0
   520  9666 e220               	+A8
   521  9668 8f040f00           	sta+3 FT+4
   522  966c c220               	+A16
   523  966e 38                 	sec
   524  966f a514               	lda d5
   525  9671 e510               	sbc d4
   526  9673 851c               	sta d7				; the request
   527  9675 8f050f00           	sta+3 FT+5
   528  9679 a9ca00             	lda #$ca
   529  967c 207792             	jsr mli
   530  967f f01c               	beq @got
   531  9681 c94c00             	cmp #$4c
   532  9684 f003               	beq @eof
   533  9686 4cc092             	jmp ferr
   534                          @eof:
   535  9689 6408               	stz d2				; the end of the file
   536  968b 640a               	stz d2+2
   537  968d a510               	lda d4
   538  968f f003               	beq +
   539  9691 820c01             	brl @fin
   540  9694 6404               +	stz d1				; nothing at all
   541  9696 6406               	stz d1+2
   542  9698 20c497             	jsr fi_pop
   543  969b 38                 	sec
   544  969c 60                 	rts
   545                          @got:
   546  969d af070f00           	lda+3 FT+7
   547  96a1 8518               	sta d6				; the bytes read
   548  96a3 a9e807             	lda #D_FMODE
   549  96a6 200393             	jsr fi_at
   550  96a9 898000             	bit #$80
   551  96ac f037               	beq @nsk
   552  96ae 200b96             	jsr fi_nocr
   553  96b1 a730               	lda [a4]
   554  96b3 29ff00             	and #$00ff
   555  96b6 c90a00             	cmp #10				; the LF of a CR LF: drop it
   556  96b9 d02a               	bne @nsk
   557  96bb c618               	dec d6
   558  96bd c61c               	dec d7
   559  96bf a5308524a5328526   	+MOV32 a4, a1
   560  96c7 a5308520a5328522   	+MOV32 a4, a0
   561  96cf e620d002e622       	+INC32 a0
   562  96d5 a518               	lda d6
   563  96d7 8500               	sta d0
   564  96d9 6402               	stz d0+2
   565  96db 20547f             	jsr copyb
   566  96de a518               	lda d6
   567  96e0 d003               	bne @nsk
   568  96e2 8269ff             	brl @rd
   569                          @nsk:
   570  96e5 18                 	clc				; a LF in what was read?
   571  96e6 a530               	lda a4
   572  96e8 6510               	adc d4
   573  96ea 8520               	sta a0
   574  96ec a532               	lda a4+2
   575  96ee 690000             	adc #0
   576  96f1 8522               	sta a0+2
   577  96f3 a00000             	ldy #0
   578                          @lf:
   579  96f6 c418               	cpy d6
   580  96f8 b029               	bcs @nolf
   581  96fa b720               	lda [a0],y
   582  96fc 29ff00             	and #$00ff
   583  96ff c90a00             	cmp #10
   584  9702 f003               	beq @islf
   585  9704 c8                 	iny
   586  9705 80ef               	bra @lf
   587                          @islf:
   588  9707 98                 	tya				; the line ends there
   589  9708 18                 	clc
   590  9709 6510               	adc d4
   591  970b 8510               	sta d4
   592  970d 8440               	sty t0
   593  970f a518               	lda d6
   594  9711 38                 	sec
   595  9712 e540               	sbc t0
   596  9714 3a                 	dec				; the bytes read after the LF: go back
   597  9715 f02f               	beq @one
   598  9717 8500               	sta d0
   599  9719 6402               	stz d0+2
   600  971b 20e295             	jsr fback
   601  971e f026               	beq @one
   602  9720 4cc092             	jmp ferr
   603                          @nolf:
   604  9723 a518               	lda d6
   605  9725 f075               	beq @short
   606  9727 a418               	ldy d6
   607  9729 88                 	dey
   608  972a b720               	lda [a0],y
   609  972c 29ff00             	and #$00ff
   610  972f c90d00             	cmp #13
   611  9732 d01b               	bne @nocr
   612  9734 98                 	tya				; a CR (the NEWLINE stop)
   613  9735 18                 	clc
   614  9736 6510               	adc d4
   615  9738 8510               	sta d4
   616  973a a9e807             	lda #D_FMODE
   617  973d 200393             	jsr fi_at
   618  9740 098000             	ora #$80
   619  9743 200d93             	jsr fi_st
   620                          @one:
   621  9746 a90100             	lda #1
   622  9749 8508               	sta d2
   623  974b 640a               	stz d2+2
   624  974d 8051               	bra @fin
   625                          @nocr:
   626  974f a510               	lda d4
   627  9751 18                 	clc
   628  9752 6518               	adc d6
   629  9754 8510               	sta d4
   630  9756 a518               	lda d6
   631  9758 c51c               	cmp d7
   632  975a 9040               	bcc @short			; less than asked for: the end of the file
   633  975c a514               	lda d5				; the buffer is full: twice the size
   634  975e c9ffff             	cmp #$ffff
   635  9761 b05b               	bcs @ls
   636  9763 0a                 	asl
   637  9764 9003               	bcc +
   638  9766 a9ffff             	lda #$ffff
   639  9769 8514               +	sta d5
   640  976b 8500               	sta d0
   641  976d 6402               	stz d0+2
   642  976f e600d002e602       	+INC32 d0
   643  9775 20147f             	jsr talloc
   644  9778 a5208524a5228526   	+MOV32 a0, a1
   645  9780 a5308520a5328522   	+MOV32 a4, a0
   646  9788 a5248530a5268532   	+MOV32 a1, a4
   647  9790 a510               	lda d4
   648  9792 8500               	sta d0
   649  9794 6402               	stz d0+2
   650  9796 20547f             	jsr copyb
   651  9799 82b2fe             	brl @rd
   652                          @short:
   653  979c 6408               	stz d2
   654  979e 640a               	stz d2+2
   655                          @fin:
   656  97a0 a410               	ldy d4
   657  97a2 a90000             	lda #0
   658  97a5 e220               	+A8
   659  97a7 9730               	sta [a4],y
   660  97a9 c220               	+A16
   661  97ab a5308520a5328522   	+MOV32 a4, a0
   662  97b3 a510               	lda d4
   663  97b5 8504               	sta d1
   664  97b7 6406               	stz d1+2
   665  97b9 20c497             	jsr fi_pop
   666  97bc 18                 	clc
   667  97bd 60                 	rts
   668                          @ls:
   669  97be a90c004c691f       	+ERROR E_LS
   670                          
   671                          ; frdline's end: pull what it kept (the return address is under them)
   672                          fi_pop:
   673  97c4 fa                 	plx				; (this routine's return address)
   674  97c5 688530688532       	+POP32 a4
   675  97cb 688524688526       	+POP32 a1
   676  97d1 68851c68851e       	+POP32 d7
   677  97d7 68851868851a       	+POP32 d6
   678  97dd 688514688516       	+POP32 d5
   679  97e3 688510688512       	+POP32 d4
   680  97e9 da                 	phx
   681  97ea 60                 	rts
   682                          
   683                          ; S -> A1 (bank 0): the space a statement just took on the stack (tsc, sbc, tcs)
   684                          fi_sa1:
   685  97eb 3b                 	tsc
   686  97ec 1a                 	inc
   687  97ed 1a                 	inc
   688  97ee 1a                 	inc				; (above this call's return address)
   689  97ef 8524               	sta a1
   690  97f1 6426               	stz a1+2
   691  97f3 60                 	rts
   692                          
   693                          fi_sn:
   694  97f4 a900004c691f       	+ERROR E_SN
   695                          fi_ao:
   696  97fa a923004c691f       	+ERROR E_AO
   697                          
   698                          ; OPEN path$ FOR INPUT|OUTPUT|APPEND AS [#]n
   699                          ;   INPUT: the file must be there. OUTPUT: made if it isn't (TXT), emptied if it is.
   700                          ;   APPEND: made if it isn't, written at its end
   701                          st_open:
   702  9800 3b                 	tsc				; 66 bytes: the path
   703  9801 38                 	sec
   704  9802 e94200             	sbc #66
   705  9805 1b                 	tcs
   706  9806 20eb97             	jsr fi_sa1
   707  9809 201e94             	jsr getpath
   708  980c a98100850020fe0f   	+EXPECT TK_FOR
   709  9814 a90100             	lda #1				; the mode: 1 INPUT, 2 OUTPUT, 3 APPEND
   710  9817 8510               	sta d4
   711  9819 6412               	stz d4+2
   712  981b 20ed0f             	jsr peek
   713  981e c98400             	cmp #TK_INPUT
   714  9821 d008               	bne @o
   715  9823 e634d002e636       	+INC32 a5
   716  9829 8014               	bra @as
   717                          @o:
   718  982b e610               	inc d4
   719  982d a21094             	ldx #w_output
   720  9830 20c393             	jsr isword
   721  9833 f00a               	beq @as
   722  9835 e610               	inc d4
   723  9837 a21794             	ldx #w_append
   724  983a 20c393             	jsr isword
   725  983d d0b5               	bne fi_sn
   726                          @as:
   727  983f a20d94             	ldx #w_as
   728  9842 20c393             	jsr isword
   729  9845 d0ad               	bne fi_sn
   730  9847 d410               	pei (d4)
   731  9849 203b93             	jsr fi_hashn
   732  984c 68                 	pla
   733  984d 8510               	sta d4
   734  984f a9e007             	lda #D_FREF
   735  9852 200393             	jsr fi_at
   736  9855 d0a3               	bne fi_ao
   737  9857 20eb97             	jsr fi_sa1
   738  985a a510               	lda d4
   739  985c c90100             	cmp #1
   740  985f f017               	beq @open
   741  9861 a90400             	lda #$04			; OUTPUT, APPEND: make it if it isn't there (TXT)
   742  9864 8504               	sta d1
   743  9866 a90100             	lda #$01
   744  9869 8508               	sta d2
   745  986b 20aa94             	jsr create
   746  986e f008               	beq @open
   747  9870 c94700             	cmp #$47			; (it's there already)
   748  9873 f003               	beq @open
   749  9875 4cc092             	jmp ferr
   750                          @open:
   751  9878 a90300             	lda #3
   752  987b 8f000f00           	sta+3 FT
   753  987f a20100             	ldx #1
   754  9882 20b392             	jsr put24			; +1 the path
   755  9885 a90000             	lda #0
   756  9888 8f030f00           	sta+3 FT+3
   757  988c a50c               	lda d3				; +4 the I/O buffer
   758  988e 0a                 	asl
   759  988f 0a                 	asl
   760  9890 698017             	adc #(MLI_FBUFS >> 8) & $ffff
   761  9893 8f050f00           	sta+3 FT+5
   762  9897 a9c800             	lda #$c8
   763  989a 207792             	jsr mli
   764  989d f003               	beq +
   765  989f 4cc092             	jmp ferr
   766  98a2 af070f00           +	lda+3 FT+7			; +7 the ref_num
   767  98a6 29ff00             	and #$00ff
   768  98a9 8514               	sta d5
   769  98ab a9e007             	lda #D_FREF
   770  98ae 200393             	jsr fi_at
   771  98b1 a514               	lda d5
   772  98b3 200d93             	jsr fi_st
   773  98b6 a9f007             	lda #D_FCOL
   774  98b9 200393             	jsr fi_at
   775  98bc a90000             	lda #0
   776  98bf 200d93             	jsr fi_st
   777  98c2 a9e807             	lda #D_FMODE
   778  98c5 200393             	jsr fi_at
   779  98c8 a510               	lda d4
   780  98ca c90100             	cmp #1
   781  98cd f026               	beq @in
   782  98cf a90200             	lda #2
   783  98d2 200d93             	jsr fi_st
   784  98d5 6404               	stz d1
   785  98d7 6406               	stz d1+2
   786  98d9 a9d000             	lda #$d0			; OUTPUT: SET_EOF 0
   787  98dc a610               	ldx d4
   788  98de e00200             	cpx #2
   789  98e1 f00b               	beq @set
   790  98e3 a9d100             	lda #$d1			; APPEND: GET_EOF, then SET_MARK there
   791  98e6 207d94             	jsr fcall2
   792  98e9 d02d               	bne @cerr
   793  98eb a9ce00             	lda #$ce
   794                          @set:
   795  98ee 207d94             	jsr fcall2
   796  98f1 d025               	bne @cerr
   797  98f3 801c               	bra @done
   798                          @in:
   799  98f5 200d93             	jsr fi_st			; INPUT: NEWLINE on, at a CR
   800  98f8 a90300             	lda #3
   801  98fb 201493             	jsr fi_pref
   802  98fe 8f000f00           	sta+3 FT
   803  9902 a9ff0d             	lda #$0dff
   804  9905 8f020f00           	sta+3 FT+2
   805  9909 a9c900             	lda #$c9
   806  990c 207792             	jsr mli
   807  990f d007               	bne @cerr
   808                          @done:
   809  9911 3b                 	tsc
   810  9912 18                 	clc
   811  9913 694200             	adc #66
   812  9916 1b                 	tcs
   813  9917 60                 	rts
   814                          @cerr:
   815  9918 d400               	pei (d0)			; close it again
   816  991a 20e294             	jsr closef
   817  991d 68                 	pla
   818  991e 8500               	sta d0
   819  9920 4cc092             	jmp ferr
   820                          
   821                          ; CLOSE [[#]n [, [#]n ...]]: no numbers, every file. Closing a number that isn't open is
   822                          ; nothing
   823                          st_close:
   824  9923 206f94             	jsr stmtend
   825  9926 f01b               	beq @all
   826                          @l:
   827  9928 203b93             	jsr fi_hashn
   828  992b 20e294             	jsr closef
   829  992e f003               	beq +
   830  9930 4cc092             	jmp ferr
   831  9933 20ed0f             +	jsr peek
   832  9936 c92c00             	cmp #','
   833  9939 d029               	bne @r
   834  993b e634d002e636       	+INC32 a5
   835  9941 80e5               	bra @l
   836                          @all:
   837  9943 6410               	stz d4				; the first error
   838  9945 a90700             	lda #7
   839  9948 850c               	sta d3
   840  994a 640e               	stz d3+2
   841                          @a:
   842  994c 20e294             	jsr closef
   843  994f f006               	beq @an
   844  9951 a610               	ldx d4
   845  9953 d002               	bne @an
   846  9955 8510               	sta d4
   847                          @an:
   848  9957 c60c               	dec d3
   849  9959 10f1               	bpl @a
   850  995b a510               	lda d4
   851  995d f005               	beq @r
   852  995f 8500               	sta d0
   853  9961 4cc092             	jmp ferr
   854                          @r:
   855  9964 60                 	rts
   856                          
   857                          ; WRITE [#n,] items: strings in quotes, numbers without spaces, commas between them, then
   858                          ; a CR (to file n, or the screen)
   859                          st_write:
   860  9965 206793             	jsr pfile
   861                          @l:
   862  9968 206f94             	jsr stmtend
   863  996b f059               	beq @end
   864  996d 20b732             	jsr evalp
   865  9970 a08000b738         	+LDD D_VA
   866  9975 c90300             	cmp #T_STR
   867  9978 d02b               	bne @num
   868  997a a92200             	lda #'"'
   869  997d 203b0e             	jsr cr_putca
   870  9980 a08400b7388520c8...	+LDD32 D_VA+4, a0
   871  998d a08800b7388504c8...	+LDD32 D_VA+8, d1
   872  999a 20ca0e             	jsr putn
   873  999d a92200             	lda #'"'
   874  99a0 203b0e             	jsr cr_putca
   875  99a3 8006               	bra @sep
   876                          @num:
   877  99a5 20aa7b             	jsr numtext
   878  99a8 207f0e             	jsr puts
   879                          @sep:
   880  99ab 20ed0f             	jsr peek
   881  99ae c92c00             	cmp #','
   882  99b1 f005               	beq @c
   883  99b3 c93b00             	cmp #';'
   884  99b6 d00e               	bne @end
   885                          @c:
   886  99b8 e634d002e636       	+INC32 a5
   887  99be a92c00             	lda #','
   888  99c1 203b0e             	jsr cr_putca
   889  99c4 80a2               	bra @l
   890                          @end:
   891  99c6 20330e             	jsr crlf
   892  99c9 a0f807e220a90097...	+CLRDB D_FOUT
   893  99d4 60                 	rts
   894                          
   895                          ; [#]n of INPUT #/LINE INPUT # -> D3: a file open for INPUT (else Bad file mode), then the
   896                          ; comma
   897                          fi_infile:
   898  99d5 204e93             	jsr fileno
   899  99d8 a508               	lda d2
   900  99da c90100             	cmp #1
   901  99dd f003               	beq +
   902  99df 4c9e93             	jmp fi_bm
   903  99e2 a92c00850020fe0f   +	+EXPECT ','
   904  99ea 60                 	rts
   905                          
   906                          fi_ie:
   907  99eb a927004c691f       	+ERROR E_IE
   908                          
   909                          ; INPUT #n, var [, var ...]: fields as INPUT reads them (a quoted string, or text up to a
   910                          ; comma), from as many lines as it takes: a field that ends a line without a comma after
   911                          ; it makes the next one start on a new line, and empty lines are skipped there. An empty
   912                          ; field is "" or 0; one that isn't a number for a numeric variable is a Type mismatch.
   913                          ; What's left of the last line is read by the next INPUT # (the file goes back to it)
   914                          ;   on the stack: 1,s where it is in the line (0: no line yet), 5,s the line's end,
   915                          ;   9,s the bytes that ended it, 13,s the index
   916                          st_finput:
   917  99f1 20d599             	jsr fi_infile
   918  99f4 d40e               	pei (d3+2)
   919  99f6 d40c               	pei (d3)
   920  99f8 a20600             	ldx #6
   921  99fb f40000             -	pea 0
   922  99fe ca                 	dex
   923  99ff d0fa               	bne -
   924                          @var:
   925  9a01 20d93c             	jsr target			; -> A1, D7
   926  9a04 a301               	lda 1,s
   927  9a06 0303               	ora 3,s
   928  9a08 f01d               	beq @rl
   929  9a0a 20db9a             	jsr fi_posa0
   930  9a0d 20ed10             	jsr peeka0
   931  9a10 d04b               	bne @fld
   932  9a12 20db9a             	jsr fi_posa0			; the end of the line: after a comma, an empty field
   933  9a15 a520d002c622c620   	+DEC32 a0
   934  9a1d a72029ff00         	+GETC a0
   935  9a22 c92c00             	cmp #','
   936  9a25 f036               	beq @fld
   937                          @rl:
   938  9a27 a30d               	lda 13,s
   939  9a29 850c               	sta d3
   940  9a2b a30f               	lda 15,s
   941  9a2d 850e               	sta d3+2
   942  9a2f 201796             	jsr frdline			; (keeps A1, D7)
   943  9a32 b0b7               	bcs fi_ie
   944  9a34 a520               	lda a0
   945  9a36 8301               	sta 1,s
   946  9a38 a522               	lda a0+2
   947  9a3a 8303               	sta 3,s
   948  9a3c 18a52065048520a5...	+ADD32 d1, a0
   949  9a49 a520               	lda a0
   950  9a4b 8305               	sta 5,s
   951  9a4d a522               	lda a0+2
   952  9a4f 8307               	sta 7,s
   953  9a51 a508               	lda d2
   954  9a53 8309               	sta 9,s
   955  9a55 20db9a             	jsr fi_posa0
   956  9a58 20ed10             	jsr peeka0
   957  9a5b f0ca               	beq @rl				; an empty line
   958                          @fld:
   959  9a5d 20db9a             	jsr fi_posa0
   960  9a60 208a34             	jsr field			; -> A0, D1, A3 after it
   961  9a63 a52c               	lda a3
   962  9a65 8301               	sta 1,s
   963  9a67 a52e               	lda a3+2
   964  9a69 8303               	sta 3,s
   965  9a6b a51c               	lda d7
   966  9a6d c90400             	cmp #K_STR
   967  9a70 f00f               	beq @val
   968  9a72 a504               	lda d1
   969  9a74 0506               	ora d1+2
   970  9a76 d009               	bne @val
   971  9a78 6400               	stz d0				; an empty field: 0
   972  9a7a 6402               	stz d0+2
   973  9a7c 205f84             	jsr setint
   974  9a7f 8005               	bra @set
   975                          @val:
   976  9a81 203534             	jsr io_val
   977  9a84 d04f               	bne @tm
   978                          @set:
   979  9a86 20743e             	jsr assign
   980  9a89 20ed0f             	jsr peek
   981  9a8c c92c00             	cmp #','
   982  9a8f d009               	bne @done
   983  9a91 e634d002e636       	+INC32 a5
   984  9a97 8267ff             	brl @var
   985                          @done:
   986  9a9a a301               	lda 1,s				; anything left on the line? the file goes back to it
   987  9a9c 0303               	ora 3,s
   988  9a9e f02e               	beq @x
   989  9aa0 20db9a             	jsr fi_posa0
   990  9aa3 20ed10             	jsr peeka0
   991  9aa6 f026               	beq @x
   992  9aa8 38                 	sec
   993  9aa9 a305               	lda 5,s
   994  9aab e301               	sbc 1,s
   995  9aad 8500               	sta d0
   996  9aaf a307               	lda 7,s
   997  9ab1 e303               	sbc 3,s
   998  9ab3 8502               	sta d0+2
   999  9ab5 18                 	clc
  1000  9ab6 a500               	lda d0
  1001  9ab8 6309               	adc 9,s
  1002  9aba 8500               	sta d0
  1003  9abc 9002               	bcc +
  1004  9abe e602               	inc d0+2
  1005  9ac0 a30d               +	lda 13,s
  1006  9ac2 850c               	sta d3
  1007  9ac4 640e               	stz d3+2
  1008  9ac6 20e295             	jsr fback
  1009  9ac9 f003               	beq @x
  1010  9acb 4cc092             	jmp ferr
  1011                          @x:
  1012  9ace 3b                 	tsc
  1013  9acf 18                 	clc
  1014  9ad0 691000             	adc #16
  1015  9ad3 1b                 	tcs
  1016  9ad4 60                 	rts
  1017                          @tm:
  1018  9ad5 a903004c691f       	+ERROR E_TM
  1019                          
  1020                          ; A0 = st_finput's position in the line (3,s after this call's return address)
  1021                          fi_posa0:
  1022  9adb a303               	lda 3,s
  1023  9add 8520               	sta a0
  1024  9adf a305               	lda 5,s
  1025  9ae1 8522               	sta a0+2
  1026  9ae3 60                 	rts
  1027                          
  1028                          ; LINE INPUT #n, var$: the next line, as it is
  1029                          st_flinput:
  1030  9ae4 20d599             	jsr fi_infile
  1031  9ae7 d40c               	pei (d3)
  1032  9ae9 20d93c             	jsr target
  1033  9aec 68                 	pla
  1034  9aed 850c               	sta d3
  1035  9aef 640e               	stz d3+2
  1036  9af1 a51c               	lda d7
  1037  9af3 c90400             	cmp #K_STR
  1038  9af6 d00e               	bne @tm
  1039  9af8 201796             	jsr frdline			; (keeps A1, D7)
  1040  9afb 9003               	bcc +
  1041  9afd 4ceb99             	jmp fi_ie
  1042                          +
  1043  9b00 206534             	jsr io_vstr
  1044  9b03 4c743e             	jmp assign
  1045                          @tm:
  1046  9b06 a903004c691f       	+ERROR E_TM
  1047                          
  1048                          ; ( [#]n ) -> D3 = the index of open file n, D2 = its mode
  1049                          fparen:
  1050  9b0c a92800850020fe0f   	+EXPECT '('
  1051  9b14 204e93             	jsr fileno
  1052  9b17 a92900850020fe0f   	+EXPECT ')'
  1053  9b1f 60                 	rts
  1054                          
  1055                          fi_ferr:
  1056  9b20 4cc092             	jmp ferr
  1057                          
  1058                          ; EOF(n): -1 if file n is at its end (nothing more to read), else 0
  1059                          fn_eof:
  1060  9b23 200c9b             	jsr fparen
  1061  9b26 a9d100             	lda #$d1			; GET_EOF
  1062  9b29 207d94             	jsr fcall2
  1063  9b2c d0f2               	bne fi_ferr
  1064  9b2e a5048510a5068512   	+MOV32 d1, d4
  1065  9b36 a9cf00             	lda #$cf			; GET_MARK
  1066  9b39 207d94             	jsr fcall2
  1067  9b3c d0e2               	bne fi_ferr
  1068  9b3e a506c512d004a504...	+CMP32 d4, d1
  1069  9b48 b075               	bcs @yes
  1070  9b4a a9e807             	lda #D_FMODE			; one byte left after a line that ended with a CR: the
  1071  9b4d 200393             	jsr fi_at			; end, if it's the LF of a CR LF
  1072  9b50 298000             	and #$80
  1073  9b53 f065               	beq @no
  1074  9b55 a5048514a5068516   	+MOV32 d1, d5
  1075  9b5d e604d002e606       	+INC32 d1
  1076  9b63 a506c512d004a504...	+CMP32 d4, d1
  1077  9b6d d04b               	bne @no
  1078  9b6f a90400             	lda #4				; READ it (into FBYTE)
  1079  9b72 201493             	jsr fi_pref
  1080  9b75 8f000f00           	sta+3 FT
  1081  9b79 a9e00f             	lda #FBYTE & $ffff
  1082  9b7c 8f020f00           	sta+3 FT+2
  1083  9b80 a90000             	lda #FBYTE >> 16
  1084  9b83 8f040f00           	sta+3 FT+4
  1085  9b87 a90100             	lda #1
  1086  9b8a 8f050f00           	sta+3 FT+5
  1087  9b8e a9ca00             	lda #$ca
  1088  9b91 207792             	jsr mli
  1089  9b94 d08a               	bne fi_ferr
  1090  9b96 afe00f00           	lda+3 FBYTE
  1091  9b9a 29ff00             	and #$00ff
  1092  9b9d c90a00             	cmp #10
  1093  9ba0 d005               	bne @back
  1094  9ba2 200b96             	jsr fi_nocr
  1095  9ba5 8018               	bra @yes
  1096                          @back:
  1097  9ba7 a5148504a5168506   	+MOV32 d5, d1			; not a LF: back to it
  1098  9baf a9ce00             	lda #$ce
  1099  9bb2 207d94             	jsr fcall2
  1100  9bb5 f003               	beq +
  1101  9bb7 4cc092             	jmp ferr
  1102                          +
  1103                          @no:
  1104  9bba a90000             	lda #0
  1105  9bbd 8003               	bra @set
  1106                          @yes:
  1107  9bbf a9ffff             	lda #$ffff
  1108                          @set:
  1109  9bc2 8500               	sta d0
  1110  9bc4 8502               	sta d0+2
  1111  9bc6 8504               	sta d1
  1112  9bc8 8506               	sta d1+2
  1113  9bca 4c5f84             	jmp setint
  1114                          
  1115                          ; LOF(n): the length of file n in bytes
  1116                          fn_lof:
  1117  9bcd 200c9b             	jsr fparen
  1118  9bd0 a9d100             	lda #$d1			; GET_EOF
  1119  9bd3 207d94             	jsr fcall2
  1120  9bd6 f003               	beq +
  1121  9bd8 4cc092             	jmp ferr
  1122  9bdb 6400               +	stz d0
  1123  9bdd 6402               	stz d0+2
  1124  9bdf 4c5f84             	jmp setint
  1125                          
  1126                          ; MLI call D4 with a path from A5 and a 1 parameter table: +1 the path (KILL, PREFIX)
  1127                          pathop:
  1128  9be2 3b                 	tsc				; 66 bytes: the path
  1129  9be3 38                 	sec
  1130  9be4 e94200             	sbc #66
  1131  9be7 1b                 	tcs
  1132  9be8 20eb97             	jsr fi_sa1
  1133  9beb d410               	pei (d4)
  1134  9bed 201e94             	jsr getpath
  1135  9bf0 68                 	pla
  1136  9bf1 8510               	sta d4
  1137  9bf3 204a9c             	jsr fi_call1x
  1138                          	; fall into fi_drop
  1139                          
  1140                          ; a statement's end: drop the 66 bytes it took on the stack (reached with a branch)
  1141                          fi_drop:
  1142  9bf6 3b                 	tsc
  1143  9bf7 18                 	clc
  1144  9bf8 694200             	adc #66
  1145  9bfb 1b                 	tcs
  1146  9bfc 60                 	rts
  1147                          
  1148                          ; KILL path$: delete a file (or an empty directory)
  1149                          st_kill:
  1150  9bfd a9c100             	lda #$c1			; DESTROY
  1151  9c00 8510               	sta d4
  1152  9c02 80de               	bra pathop
  1153                          
  1154                          ; PREFIX [path$]: set the prefix (a full path, or partial: from the prefix). Alone: print it
  1155                          st_prefix:
  1156  9c04 206f94             	jsr stmtend
  1157  9c07 f007               	beq @show
  1158  9c09 a9c600             	lda #$c6			; SET_PREFIX
  1159  9c0c 8510               	sta d4
  1160  9c0e 80d2               	bra pathop
  1161                          @show:
  1162  9c10 3b                 	tsc				; 66 bytes: the prefix
  1163  9c11 38                 	sec
  1164  9c12 e94200             	sbc #66
  1165  9c15 1b                 	tcs
  1166  9c16 20eb97             	jsr fi_sa1
  1167  9c19 a90000             	lda #0
  1168  9c1c e220               	+A8
  1169  9c1e 8724               	sta [a1]
  1170  9c20 c220               	+A16
  1171  9c22 a9c700             	lda #$c7			; GET_PREFIX
  1172  9c25 8510               	sta d4
  1173  9c27 204a9c             	jsr fi_call1x
  1174  9c2a a724               	lda [a1]
  1175  9c2c 29ff00             	and #$00ff
  1176  9c2f 8504               	sta d1
  1177  9c31 6406               	stz d1+2
  1178  9c33 a5248520a5268522   	+MOV32 a1, a0
  1179  9c3b e620d002e622       	+INC32 a0
  1180  9c41 20ca0e             	jsr putn
  1181  9c44 20330e             	jsr crlf
  1182  9c47 4cf69b             	jmp fi_drop
  1183                          
  1184                          ; the 1 parameter table with A1, MLI call D4 (errors: ferr)
  1185                          fi_call1x:
  1186  9c4a a90100             	lda #1
  1187  9c4d 8f000f00           	sta+3 FT
  1188  9c51 a20100             	ldx #1
  1189  9c54 20b392             	jsr put24
  1190  9c57 a510               	lda d4
  1191  9c59 207792             	jsr mli
  1192  9c5c f003               	beq +
  1193  9c5e 4cc092             	jmp ferr
  1194  9c61 60                 +	rts
  1195                          
  1196                          ; NAME old$ AS new$: rename a file or directory (in the same directory)
  1197                          st_name:
  1198  9c62 3b                 	tsc				; 132 bytes: the old path, the new one (+66)
  1199  9c63 38                 	sec
  1200  9c64 e98400             	sbc #132
  1201  9c67 1b                 	tcs
  1202  9c68 20eb97             	jsr fi_sa1
  1203  9c6b 201e94             	jsr getpath
  1204  9c6e a20d94             	ldx #w_as
  1205  9c71 20c393             	jsr isword
  1206  9c74 f003               	beq +
  1207  9c76 4cf497             	jmp fi_sn
  1208                          +
  1209  9c79 20eb97             	jsr fi_sa1
  1210  9c7c a524               	lda a1
  1211  9c7e 18                 	clc
  1212  9c7f 694200             	adc #66
  1213  9c82 8524               	sta a1
  1214  9c84 201e94             	jsr getpath
  1215  9c87 a90200             	lda #2
  1216  9c8a 8f000f00           	sta+3 FT
  1217  9c8e a20400             	ldx #4
  1218  9c91 20b392             	jsr put24			; +4 the new path
  1219  9c94 20eb97             	jsr fi_sa1
  1220  9c97 a20100             	ldx #1
  1221  9c9a 20b392             	jsr put24			; +1 the old one
  1222  9c9d a9c200             	lda #$c2			; RENAME
  1223  9ca0 207792             	jsr mli
  1224  9ca3 f003               	beq +
  1225  9ca5 4cc092             	jmp ferr
  1226  9ca8 3b                 +	tsc
  1227  9ca9 18                 	clc
  1228  9caa 698400             	adc #132
  1229  9cad 1b                 	tcs
  1230  9cae 60                 	rts
  1231                          
  1232                          ; MKDIR path$: make a directory
  1233                          st_mkdir:
  1234  9caf 3b                 	tsc				; 66 bytes: the path
  1235  9cb0 38                 	sec
  1236  9cb1 e94200             	sbc #66
  1237  9cb4 1b                 	tcs
  1238  9cb5 20eb97             	jsr fi_sa1
  1239  9cb8 201e94             	jsr getpath
  1240  9cbb a90f00             	lda #$0f			; DIR
  1241  9cbe 8504               	sta d1
  1242  9cc0 a90d00             	lda #$0d
  1243  9cc3 8508               	sta d2
  1244  9cc5 20aa94             	jsr create
  1245  9cc8 d003               	bne +
  1246  9cca 4cf69b             	jmp fi_drop
  1247  9ccd 4cc092             +	jmp ferr
  1248                          
  1249                          ; RMDIR path$: delete an empty directory (Path not found if it isn't a directory)
  1250                          st_rmdir:
  1251  9cd0 3b                 	tsc				; 66 bytes: the path
  1252  9cd1 38                 	sec
  1253  9cd2 e94200             	sbc #66
  1254  9cd5 1b                 	tcs
  1255  9cd6 20eb97             	jsr fi_sa1
  1256  9cd9 201e94             	jsr getpath
  1257  9cdc a90a00             	lda #$0a
  1258  9cdf 8f000f00           	sta+3 FT
  1259  9ce3 a20100             	ldx #1
  1260  9ce6 20b392             	jsr put24
  1261  9ce9 a9c400             	lda #$c4			; GET_FILE_INFO
  1262  9cec 207792             	jsr mli
  1263  9cef f003               	beq +
  1264  9cf1 4cc092             	jmp ferr
  1265  9cf4 af080f00           +	lda+3 FT+8			; the storage type
  1266  9cf8 29ff00             	and #$00ff
  1267  9cfb c90d00             	cmp #$0d
  1268  9cfe d00b               	bne @pn
  1269  9d00 a9c100             	lda #$c1			; DESTROY
  1270  9d03 8510               	sta d4
  1271  9d05 204a9c             	jsr fi_call1x
  1272  9d08 4cf69b             	jmp fi_drop
  1273                          @pn:
  1274  9d0b a92c004c691f       	+ERROR E_PN
  1275                          
  1276                          ; CATALOG [path$]: as the filer's C command (the prefix's directory if no path)
  1277                          st_catalog:
  1278  9d11 3b                 	tsc				; 66 bytes: the path
  1279  9d12 38                 	sec
  1280  9d13 e94200             	sbc #66
  1281  9d16 1b                 	tcs
  1282  9d17 6424               	stz a1
  1283  9d19 6426               	stz a1+2
  1284  9d1b 206f94             	jsr stmtend
  1285  9d1e f006               	beq @p
  1286  9d20 20eb97             	jsr fi_sa1
  1287  9d23 201e94             	jsr getpath
  1288                          @p:
  1289  9d26 20460e             	jsr col0
  1290  9d29 a524               	lda a1
  1291  9d2b a626               	ldx a1+2
  1292  9d2d 22201000           	jsl MLI_CATALOG
  1293  9d31 29ff00             	and #$00ff
  1294  9d34 8500               	sta d0
  1295  9d36 6402               	stz d0+2
  1296  9d38 d003               	bne +
  1297  9d3a 4cf69b             	jmp fi_drop
  1298  9d3d 4cc092             +	jmp ferr
  1299                          
  1300                          ; FILER: the ROM filer's command line; back here when it quits
  1301                          st_filer:
  1302  9d40 20460e             	jsr col0
  1303  9d43 22181000           	jsl MLI_FILER
  1304  9d47 60                 	rts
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
  1315  9d48 3b                 	tsc				; 132 bytes: SAVETEMP's path, then the path
  1316  9d49 38                 	sec
  1317  9d4a e98400             	sbc #132
  1318  9d4d 1b                 	tcs
  1319  9d4e 20eb97             	jsr fi_sa1
  1320  9d51 20089f             	jsr sv_a1p
  1321  9d54 201e94             	jsr getpath
  1322  9d57 20eb97             	jsr fi_sa1			; a final / is allowed
  1323  9d5a 20089f             	jsr sv_a1p
  1324  9d5d a724               	lda [a1]
  1325  9d5f 29ff00             	and #$00ff
  1326  9d62 c90200             	cmp #2
  1327  9d65 9014               	bcc +
  1328  9d67 a8                 	tay
  1329  9d68 b724               	lda [a1],y
  1330  9d6a 29ff00             	and #$00ff
  1331  9d6d c92f00             	cmp #'/'
  1332  9d70 d009               	bne +
  1333  9d72 e220               	+A8
  1334  9d74 a724               	lda [a1]
  1335  9d76 3a                 	dec
  1336  9d77 8724               	sta [a1]
  1337  9d79 c220               	+A16
  1338  9d7b 203b6f             +	jsr pklen			; D3 = the lines' length, D4 the pack's
  1339  9d7e 203aa5             	jsr lsroom
  1340  9d81 a01c00b7388524c8...	+LDD32 D_STRTOP,a1		; the pack goes in the free memory
  1341  9d8e 207c6f             	jsr packto
  1342  9d91 a9fc00851ca90000...	+LDI32 $fc,d7			; BAS
  1343                          	; fall into savecommon
  1344                          
  1345                          ; (SAVE, SAVETEXT, in their 132 byte frame: SAVETEMP's path, then the path) write the D4
  1346                          ; bytes at D_STRTOP as the file, type D7: through SAVETEMP in the same directory, which
  1347                          ; is then renamed to the name (a file there before is replaced; a directory: File
  1348                          ; already exists)
  1349                          savecommon:
  1350  9d9b a90a00             	lda #$0a			; GET_FILE_INFO: not a directory
  1351  9d9e 8f000f00           	sta+3 FT
  1352  9da2 20eb97             	jsr fi_sa1
  1353  9da5 20089f             	jsr sv_a1p
  1354  9da8 a20100             	ldx #1
  1355  9dab 20b392             	jsr put24
  1356  9dae a9c400             	lda #$c4
  1357  9db1 207792             	jsr mli
  1358  9db4 f008               	beq @gi
  1359  9db6 c94600             	cmp #$46			; (not there is fine)
  1360  9db9 f01e               	beq @tp
  1361  9dbb 4cc092             	jmp ferr
  1362                          @gi:
  1363  9dbe af080f00           	lda+3 FT+8
  1364  9dc2 29ff00             	and #$00ff
  1365  9dc5 c90d00             	cmp #$0d
  1366  9dc8 f005               	beq @fe
  1367  9dca c90f00             	cmp #$0f
  1368  9dcd d00a               	bne @tp
  1369                          @fe:
  1370  9dcf a94700             	lda #$47			; a directory: File already exists
  1371  9dd2 8500               	sta d0
  1372  9dd4 6402               	stz d0+2
  1373  9dd6 4cc092             	jmp ferr
  1374                          @tp:
  1375  9dd9 20eb97             	jsr fi_sa1			; SAVETEMP's path: the path's directory (up to its
  1376  9ddc a524               	lda a1				; last /), then the name
  1377  9dde 18                 	clc
  1378  9ddf 694200             	adc #66
  1379  9de2 8520               	sta a0
  1380  9de4 6422               	stz a0+2
  1381  9de6 a720               	lda [a0]
  1382  9de8 29ff00             	and #$00ff
  1383  9deb a8                 	tay
  1384                          @ld:
  1385  9dec c00000             	cpy #0
  1386  9def f00d               	beq @ld2
  1387  9df1 b720               	lda [a0],y
  1388  9df3 29ff00             	and #$00ff
  1389  9df6 c92f00             	cmp #'/'
  1390  9df9 f003               	beq @ld2
  1391  9dfb 88                 	dey
  1392  9dfc 80ee               	bra @ld
  1393                          @ld2:
  1394  9dfe 8404               	sty d1
  1395  9e00 98                 	tya
  1396  9e01 18                 	clc
  1397  9e02 690800             	adc #8
  1398  9e05 c94100             	cmp #65
  1399  9e08 900a               	bcc +
  1400  9e0a a94000             	lda #$40			; too long: Bad file name
  1401  9e0d 8500               	sta d0
  1402  9e0f 6402               	stz d0+2
  1403  9e11 4cc092             	jmp ferr
  1404  9e14 8508               +	sta d2
  1405  9e16 a00000             	ldy #0
  1406                          @c0:
  1407  9e19 c404               	cpy d1
  1408  9e1b f00b               	beq @c1
  1409  9e1d c8                 	iny
  1410  9e1e e220               	+A8
  1411  9e20 b720               	lda [a0],y
  1412  9e22 9724               	sta [a1],y
  1413  9e24 c220               	+A16
  1414  9e26 80f1               	bra @c0
  1415                          @c1:
  1416  9e28 a20000             	ldx #0
  1417                          @c2:
  1418  9e2b e00800             	cpx #8
  1419  9e2e f00d               	beq @c3
  1420  9e30 c8                 	iny
  1421  9e31 e220               	+A8
  1422  9e33 bd119f             	lda savetemp,x
  1423  9e36 9724               	sta [a1],y
  1424  9e38 c220               	+A16
  1425  9e3a e8                 	inx
  1426  9e3b 80ee               	bra @c2
  1427                          @c3:
  1428  9e3d e220               	+A8
  1429  9e3f a508               	lda d2
  1430  9e41 8724               	sta [a1]
  1431  9e43 c220               	+A16
  1432  9e45 a90100             	lda #1				; DESTROY one left behind (not there is fine)
  1433  9e48 8f000f00           	sta+3 FT
  1434  9e4c a20100             	ldx #1
  1435  9e4f 20b392             	jsr put24
  1436  9e52 a9c100             	lda #$c1
  1437  9e55 207792             	jsr mli
  1438  9e58 f008               	beq +
  1439  9e5a c94600             	cmp #$46
  1440  9e5d f003               	beq +
  1441  9e5f 4cc092             	jmp ferr
  1442  9e62 20eb97             +	jsr fi_sa1
  1443  9e65 a51c               	lda d7				; the file type
  1444  9e67 8504               	sta d1
  1445  9e69 6406               	stz d1+2
  1446  9e6b a901008508a90000...	+LDI32 1,d2
  1447  9e75 20aa94             	jsr create
  1448  9e78 f003               	beq +
  1449  9e7a 4cc092             	jmp ferr
  1450  9e7d 20eb97             +	jsr fi_sa1
  1451  9e80 2074a5             	jsr lsopen
  1452  9e83 d060               	bne @fail
  1453  9e85 a01c00b7388528c8...	+LDD32 D_STRTOP,a2
  1454  9e92 a9cb01             	lda #$1cb			; WRITE (and CLOSE), errors back here
  1455  9e95 20a8a5             	jsr lsxfer
  1456  9e98 d04b               	bne @fail
  1457  9e9a a90100             	lda #1				; DESTROY the old file (not there is fine)
  1458  9e9d 8f000f00           	sta+3 FT
  1459  9ea1 20eb97             	jsr fi_sa1
  1460  9ea4 20089f             	jsr sv_a1p
  1461  9ea7 a20100             	ldx #1
  1462  9eaa 20b392             	jsr put24
  1463  9ead a9c100             	lda #$c1
  1464  9eb0 207792             	jsr mli
  1465  9eb3 f005               	beq +
  1466  9eb5 c94600             	cmp #$46
  1467  9eb8 d02b               	bne @fail
  1468  9eba a90200             +	lda #2				; RENAME SAVETEMP to the name (if that fails, the
  1469  9ebd 8f000f00           	sta+3 FT			; program is in SAVETEMP)
  1470  9ec1 20eb97             	jsr fi_sa1
  1471  9ec4 a20100             	ldx #1
  1472  9ec7 20b392             	jsr put24
  1473  9eca 20089f             	jsr sv_a1p
  1474  9ecd a20400             	ldx #4
  1475  9ed0 20b392             	jsr put24
  1476  9ed3 a9c200             	lda #$c2
  1477  9ed6 207792             	jsr mli
  1478  9ed9 f003               	beq +
  1479  9edb 4cc092             	jmp ferr
  1480  9ede 3b                 +	tsc
  1481  9edf 18                 	clc
  1482  9ee0 698400             	adc #132
  1483  9ee3 1b                 	tcs
  1484  9ee4 60                 	rts
  1485                          @fail:
  1486  9ee5 20eb97             	jsr fi_sa1			; DESTROY SAVETEMP, then the error
  1487  9ee8 d402d400           	+PUSH32 d0
  1488  9eec a90100             	lda #1
  1489  9eef 8f000f00           	sta+3 FT
  1490  9ef3 a20100             	ldx #1
  1491  9ef6 20b392             	jsr put24
  1492  9ef9 a9c100             	lda #$c1
  1493  9efc 207792             	jsr mli
  1494  9eff 688500688502       	+POP32 d0
  1495  9f05 4cc092             	jmp ferr
  1496                          
  1497                          ; A1 += 66: from SAVETEMP's path to the path (st_save's stack frame)
  1498                          sv_a1p:
  1499  9f08 a524               	lda a1
  1500  9f0a 18                 	clc
  1501  9f0b 694200             	adc #66
  1502  9f0e 8524               	sta a1
  1503  9f10 60                 	rts
  1504                          savetemp:
  1505  9f11 5341564554454d50   	!tx "SAVETEMP"
  1506                          
  1507                          ; SAVETEXT path$: the program as a text file (TXT): as LIST shows it, each line ending
  1508                          ; with a return. Saved as SAVE does (through SAVETEMP)
  1509                          st_savetext:
  1510  9f19 3b                 	tsc				; (the same frame as SAVE's)
  1511  9f1a 38                 	sec
  1512  9f1b e98400             	sbc #132
  1513  9f1e 1b                 	tcs
  1514  9f1f 20eb97             	jsr fi_sa1
  1515  9f22 20089f             	jsr sv_a1p
  1516  9f25 201e94             	jsr getpath
  1517  9f28 20eb97             	jsr fi_sa1			; a final / is allowed
  1518  9f2b 20089f             	jsr sv_a1p
  1519  9f2e a724               	lda [a1]
  1520  9f30 29ff00             	and #$00ff
  1521  9f33 c90200             	cmp #2
  1522  9f36 9014               	bcc +
  1523  9f38 a8                 	tay
  1524  9f39 b724               	lda [a1],y
  1525  9f3b 29ff00             	and #$00ff
  1526  9f3e c92f00             	cmp #'/'
  1527  9f41 d009               	bne +
  1528  9f43 e220               	+A8
  1529  9f45 a724               	lda [a1]
  1530  9f47 3a                 	dec
  1531  9f48 8724               	sta [a1]
  1532  9f4a c220               	+A16
  1533  9f4c 20f66a             +	jsr mltlen			; D4 = the listing's length, with its zero
  1534  9f4f 203aa5             	jsr lsroom
  1535  9f52 a01c00b7388524c8...	+LDD32 D_STRTOP,a1		; the listing goes in the free memory
  1536  9f5f 201a6b             	jsr mlistto
  1537  9f62 a510d002c612c610   	+DEC32 d4			; (not the zero)
  1538  9f6a a01c00b7388520c8...	+LDD32 D_STRTOP,a0		; line feeds become returns
  1539  9f77 a5108540a5128542   	+MOV32 d4,t0
  1540  9f7f a5400542           -	+TST32 t0
  1541  9f83 f022               	beq +
  1542  9f85 a720               	lda [a0]
  1543  9f87 29ff00             	and #$00ff
  1544  9f8a c90a00             	cmp #10
  1545  9f8d d008               	bne ++
  1546  9f8f e220               	+A8
  1547  9f91 a90d               	lda #13
  1548  9f93 8720               	sta [a0]
  1549  9f95 c220               	+A16
  1550  9f97 e620d002e622       ++	+INC32 a0
  1551  9f9d a540d002c642c640   	+DEC32 t0
  1552  9fa5 80d8               	bra -
  1553  9fa7 a90400851ca90000...+	+LDI32 $04,d7			; TXT
  1554  9fb1 4c9b9d             	jmp savecommon
  1555                          
  1556                          ; LOADTEXT path$: replace the program with a text file (TXT; SAVETEXT's, or any): it's
  1557                          ; taken in a line at a time as INGEST does (numbered lines go in, blank lines are skipped;
  1558                          ; lines end with a return, a line feed or both). The variables are cleared and the files
  1559                          ; closed; a running program stops. Lines can be up to LTMAX characters (else Line too
  1560                          ; long). A file that isn't TXT: Bad file mode
  1561                          st_loadtext:
  1562  9fb4 3b                 	tsc				; 68 bytes: the path, then (67,s) the last line ended
  1563  9fb5 38                 	sec				; with a return
  1564  9fb6 e94400             	sbc #68
  1565  9fb9 1b                 	tcs
  1566  9fba 20eb97             	jsr fi_sa1
  1567  9fbd 201e94             	jsr getpath
  1568  9fc0 a90a00             	lda #$0a			; GET_FILE_INFO: is it a text file?
  1569  9fc3 8f000f00           	sta+3 FT
  1570  9fc7 a20100             	ldx #1
  1571  9fca 20b392             	jsr put24
  1572  9fcd a9c400             	lda #$c4
  1573  9fd0 207792             	jsr mli
  1574  9fd3 f003               	beq +
  1575  9fd5 4cc092             	jmp ferr
  1576  9fd8 af050f00           +	lda+3 FT+5
  1577  9fdc 29ff00             	and #$00ff
  1578  9fdf c90400             	cmp #$04
  1579  9fe2 d00c               	bne @bm
  1580  9fe4 af080f00           	lda+3 FT+8
  1581  9fe8 29ff00             	and #$00ff
  1582  9feb c90d00             	cmp #$0d
  1583  9fee 9006               	bcc +
  1584                          @bm:
  1585  9ff0 a922004c691f       	+ERROR E_BM
  1586  9ff6 20eb97             +	jsr fi_sa1
  1587  9ff9 2074a5             	jsr lsopen
  1588  9ffc f003               	beq +
  1589  9ffe 4cc092             	jmp ferr
  1590  a001 a514               +	lda d5
  1591  a003 a0f907e2209738c2...	+STDB D_LSREF			; (an error now closes it: lsabort)
  1592  a00c a90300             	lda #3				; NEWLINE: a READ stops at $08-$0F (CR, LF ... tab)
  1593  a00f 8f000f00           	sta+3 FT
  1594  a013 e220               	+A8
  1595  a015 a514               	lda d5
  1596  a017 8f010f00           	sta+3 FT+1
  1597  a01b a9f8               	lda #$f8
  1598  a01d 8f020f00           	sta+3 FT+2
  1599  a021 a908               	lda #$08
  1600  a023 8f030f00           	sta+3 FT+3
  1601  a027 c220               	+A16
  1602  a029 a9c900             	lda #$c9
  1603  a02c 207792             	jsr mli
  1604  a02f f003               	beq +
  1605  a031 4cc092             	jmp ferr
  1606  a034 20ec0c             +	jsr do_new			; the old program goes
  1607  a037 a0d807a900009738...	+CLRD32 D_INGN
  1608  a043 a0dc07a900009738...	+CLRD32 D_INGL
  1609  a04f a90000             	lda #0
  1610  a052 8343               	sta 67,s
  1611                          @line:
  1612  a054 640c               	stz d3				; a line into MLI_LTBUF: its length
  1613                          @rd:
  1614  a056 a9ff07             	lda #LTMAX
  1615  a059 38                 	sec
  1616  a05a e50c               	sbc d3
  1617  a05c d006               	bne +
  1618  a05e a914004c691f       	+ERROR E_LL			; full, and no end yet
  1619  a064 8508               +	sta d2
  1620  a066 a90400             	lda #4				; READ (ingline changes D5: the ref is in D_LSREF)
  1621  a069 8f000f00           	sta+3 FT
  1622  a06d a0f907b73829ff00   	+LDDB D_LSREF
  1623  a075 e220               	+A8
  1624  a077 8f010f00           	sta+3 FT+1
  1625  a07b a917               	lda #MLI_LTBUF >> 16
  1626  a07d 8f040f00           	sta+3 FT+4
  1627  a081 c220               	+A16
  1628  a083 a900a8             	lda #MLI_LTBUF & $ffff
  1629  a086 18                 	clc
  1630  a087 650c               	adc d3
  1631  a089 8f020f00           	sta+3 FT+2
  1632  a08d a508               	lda d2
  1633  a08f 8f050f00           	sta+3 FT+5
  1634  a093 a9ca00             	lda #$ca
  1635  a096 207792             	jsr mli
  1636  a099 f00e               	beq @got
  1637  a09b c94c00             	cmp #$4c
  1638  a09e f003               	beq +
  1639  a0a0 4cc092             	jmp ferr
  1640  a0a3 a50c               +	lda d3
  1641  a0a5 f05f               	beq @eof			; the end, after a whole line
  1642  a0a7 8036               	bra @end			; the last line, without an end
  1643                          @got:
  1644  a0a9 af070f00           	lda+3 FT+7
  1645  a0ad 18                 	clc
  1646  a0ae 650c               	adc d3
  1647  a0b0 850c               	sta d3
  1648  a0b2 aa                 	tax
  1649  a0b3 ca                 	dex
  1650  a0b4 bf00a817           	lda+3 MLI_LTBUF,x		; what it stopped at
  1651  a0b8 29ff00             	and #$00ff
  1652  a0bb c90d00             	cmp #13
  1653  a0be f016               	beq @cr
  1654  a0c0 c90a00             	cmp #10
  1655  a0c3 d091               	bne @rd				; a tab or the like (or the end of the file): read on
  1656  a0c5 c60c               	dec d3				; a line feed: right after a return it ends nothing
  1657  a0c7 a343               	lda 67,s
  1658  a0c9 f014               	beq @end
  1659  a0cb a90000             	lda #0
  1660  a0ce 8343               	sta 67,s
  1661  a0d0 a50c               	lda d3
  1662  a0d2 f080               	beq @line
  1663  a0d4 8009               	bra @end
  1664                          @cr:
  1665  a0d6 c60c               	dec d3
  1666  a0d8 a90100             	lda #1
  1667  a0db 8343               	sta 67,s
  1668  a0dd 8005               	bra @end1
  1669                          @end:
  1670  a0df a90000             	lda #0
  1671  a0e2 8343               	sta 67,s
  1672                          @end1:
  1673  a0e4 a60c               	ldx d3
  1674  a0e6 e220               	+A8
  1675  a0e8 a900               	lda #0
  1676  a0ea 9f00a817           	sta+3 MLI_LTBUF,x
  1677  a0ee c220               	+A16
  1678  a0f0 a0dc07             	ldy #D_INGL
  1679  a0f3 20046e             	jsr pk_incd
  1680  a0f6 a900a88528a91700...	+LDI32 MLI_LTBUF,a2
  1681  a100 208e6c             	jsr ingline
  1682  a103 824eff             	brl @line
  1683                          @eof:
  1684  a106 a0f907b73829ff00   	+LDDB D_LSREF
  1685  a10e 8514               	sta d5
  1686  a110 6416               	stz d5+2
  1687  a112 a90000             	lda #0
  1688  a115 a0f907e2209738c2...	+STDB D_LSREF
  1689  a11e 204ca6             	jsr lsclose
  1690  a121 f003               	beq +
  1691  a123 4cc092             	jmp ferr
  1692  a126 20136e             +	jsr pk_clr
  1693  a129 3b                 	tsc
  1694  a12a 18                 	clc
  1695  a12b 694400             	adc #68
  1696  a12e 1b                 	tcs
  1697  a12f 4c9104             	jmp ready
  1698                          
  1699                          ; EDIT: the program in the screen editor (docs/editor.md), as LIST shows it; when the
  1700                          ; editor ends, the text becomes the program, a line at a time as INGEST takes it (a line
  1701                          ; that has an error: the error is shown, and the next line goes on). The variables are
  1702                          ; cleared and the files closed; a running program stops. The text is in the free memory
  1703                          ; while it's edited (the editor can use all of it), and at the top of memory while it's
  1704                          ; taken in (MEMTOP is lowered below it, so the new program can't reach it)
  1705                          st_edit:
  1706  a132 af281000           	lda+3 EDVEC			; is there an editor? (JML to "IMLEDITR" at +8)
  1707  a136 29ff00             	and #$00ff
  1708  a139 c95c00             	cmp #$5c
  1709  a13c d068               	bne @du
  1710  a13e af291000           	lda+3 EDVEC+1
  1711  a142 8520               	sta a0
  1712  a144 af2b1000           	lda+3 EDVEC+3
  1713  a148 29ff00             	and #$00ff
  1714  a14b 8522               	sta a0+2
  1715  a14d a00800             	ldy #8
  1716  a150 a20000             	ldx #0
  1717  a153 e220               	+A8
  1718  a155 b720               -	lda [a0],y
  1719  a157 dd0ba3             	cmp edsig,x
  1720  a15a d048               	bne @du8
  1721  a15c c8                 	iny
  1722  a15d e8                 	inx
  1723  a15e e00800             	cpx #8
  1724  a161 90f2               	bcc -
  1725  a163 c220               	+A16
  1726  a165 200c0d             	jsr clear_all
  1727  a168 20f66a             	jsr mltlen			; D4 = the listing's length, with its zero
  1728  a16b a01c00b7388524c8...	+LDD32 D_STRTOP,a1		; the free memory: the editor's buffer
  1729  a178 a00c00b7388514c8...	+LDD32 D_MEMTOP,d5
  1730  a185 38a514e5248514a5...	+SUB32 a1,d5			; its size
  1731  a192 a516c512d004a514...	+CMP32 d4,d5
  1732  a19c b00e               	bcs +
  1733  a19e a901004c691f       	+ERROR E_OM
  1734                          @du8:
  1735  a1a4 c220               	+A16
  1736                          @du:
  1737  a1a6 a92a004c691f       	+ERROR E_DU
  1738  a1ac d426d424           +	+PUSH32 a1
  1739  a1b0 201a6b             	jsr mlistto
  1740  a1b3 688520688522       	+POP32 a0
  1741  a1b9 d422d420           	+PUSH32 a0
  1742  a1bd a720               -	lda [a0]			; line feeds become returns
  1743  a1bf 29ff00             	and #$00ff
  1744  a1c2 f015               	beq +
  1745  a1c4 c90a00             	cmp #10
  1746  a1c7 d008               	bne ++
  1747  a1c9 e220               	+A8
  1748  a1cb a90d               	lda #13
  1749  a1cd 8720               	sta [a0]
  1750  a1cf c220               	+A16
  1751  a1d1 e620d002e622       ++	+INC32 a0
  1752  a1d7 80e4               	bra -
  1753  a1d9 68852868852a       +	+POP32 a2			; the table (at FT): the buffer, its size, the length
  1754  a1df a528               	lda a2
  1755  a1e1 8f000f00           	sta+3 FT
  1756  a1e5 e220               	+A8
  1757  a1e7 a52a               	lda a2+2
  1758  a1e9 8f020f00           	sta+3 FT+2
  1759  a1ed c220               	+A16
  1760  a1ef a514               	lda d5
  1761  a1f1 8f030f00           	sta+3 FT+3
  1762  a1f5 e220               	+A8
  1763  a1f7 a516               	lda d5+2
  1764  a1f9 8f050f00           	sta+3 FT+5
  1765  a1fd c220               	+A16
  1766  a1ff d42ad428           	+PUSH32 a2
  1767  a203 22281000           	jsl EDVEC
  1768  a207 000f00             	!24 FT
  1769  a20a af060f00           	lda+3 FT+6			; the length
  1770  a20e 8510               	sta d4
  1771  a210 af080f00           	lda+3 FT+8
  1772  a214 29ff00             	and #$00ff
  1773  a217 8512               	sta d4+2
  1774  a219 68852868852a       	+POP32 a2			; the text
  1775  a21f 20ec0c             	jsr do_new
  1776  a222 a00c00b738852cc8...	+LDD32 D_MEMTOP,a3		; the text (and its zero) to the top of memory
  1777  a22f 38a52ce510852ca5...	+SUB32 d4,a3
  1778  a23c a52cd002c62ec62c   	+DEC32 a3
  1779  a244 a52c               	lda a3
  1780  a246 29feff             	and #$fffe
  1781  a249 852c               	sta a3
  1782  a24b a52c8524a52e8526   	+MOV32 a3,a1
  1783  a253 a5108504a5128506   	+MOV32 d4,d1
  1784  a25b e604d002e606       	+INC32 d1
  1785  a261 a526c52ad004a524...	+CMP32 a2,a1
  1786  a26b f002               	beq @dn
  1787  a26d b024               	bcs @up
  1788                          @dn:
  1789  a26f e220               	+A8
  1790  a271 a728               	lda [a2]
  1791  a273 8724               	sta [a1]
  1792  a275 c220               	+A16
  1793  a277 e628d002e62a       	+INC32 a2
  1794  a27d e624d002e626       	+INC32 a1
  1795  a283 a504d002c606c604   	+DEC32 d1
  1796  a28b a5040506           	+TST32 d1
  1797  a28f d0de               	bne @dn
  1798  a291 8040               	bra @moved
  1799                          @up:
  1800  a293 18a52865048528a5...	+ADD32 d1,a2
  1801  a2a0 18a52465048524a5...	+ADD32 d1,a1
  1802  a2ad a528d002c62ac628   -	+DEC32 a2
  1803  a2b5 a524d002c626c624   	+DEC32 a1
  1804  a2bd e220               	+A8
  1805  a2bf a728               	lda [a2]
  1806  a2c1 8724               	sta [a1]
  1807  a2c3 c220               	+A16
  1808  a2c5 a504d002c606c604   	+DEC32 d1
  1809  a2cd a5040506           	+TST32 d1
  1810  a2d1 d0da               	bne -
  1811                          @moved:
  1812  a2d3 a0fa07a52c9738c8...	+STD32 a3,D_EDP
  1813  a2e0 a00c00a52c9738c8...	+STD32 a3,D_MEMTOP		; (the variables and temporaries stay under it)
  1814  a2ed 200c0d             	jsr clear_all
  1815  a2f0 a0d807a900009738...	+CLRD32 D_INGN
  1816  a2fc a0dc07a900009738...	+CLRD32 D_INGL
  1817  a308 4c13a3             	jmp edline
  1818                          edsig:
  1819  a30b 494d4c4544495452   	!tx "IMLEDITR"
  1820                          
  1821                          ; take in the edited text's lines from D_EDP (an error comes back here, at ederr)
  1822                          edline:
  1823  a313 a0fa07b7388528c8...	+LDD32 D_EDP,a2
  1824  a320 a728               	lda [a2]
  1825  a322 29ff00             	and #$00ff
  1826  a325 f00e               	beq @done
  1827  a327 a0dc07             	ldy #D_INGL
  1828  a32a 20046e             	jsr pk_incd
  1829  a32d 208e6c             	jsr ingline			; -> A2 at the line's end
  1830  a330 2072a3             	jsr edeol
  1831  a333 80de               	bra edline
  1832                          @done:
  1833  a335 a0fa07a900009738...	+CLRD32 D_EDP			; memory as it was
  1834  a341 204aa3             	jsr edmemtop
  1835  a344 20136e             	jsr pk_clr
  1836  a347 4c9104             	jmp ready
  1837                          
  1838                          ; D_MEMTOP from HIMEM again (HIMEM+1, even)
  1839                          edmemtop:
  1840  a34a a00800b7388500c8...	+LDD32 D_HIMEM,d0
  1841  a357 e600d002e602       	+INC32 d0
  1842  a35d a500               	lda d0
  1843  a35f 29feff             	and #$fffe
  1844  a362 8500               	sta d0
  1845  a364 a00c00a5009738c8...	+STD32 d0,D_MEMTOP
  1846  a371 60                 	rts
  1847                          
  1848                          ; past the line's end at A2 (a return, a line feed, or both) -> D_EDP
  1849                          edeol:
  1850  a372 a728               	lda [a2]
  1851  a374 29ff00             	and #$00ff
  1852  a377 f01b               	beq @s
  1853  a379 e628d002e62a       	+INC32 a2
  1854  a37f c90d00             	cmp #13
  1855  a382 d010               	bne @s
  1856  a384 a728               	lda [a2]
  1857  a386 29ff00             	and #$00ff
  1858  a389 c90a00             	cmp #10
  1859  a38c d006               	bne @s
  1860  a38e e628d002e62a       	+INC32 a2
  1861                          @s:
  1862  a394 a0fa07a5289738c8...	+STD32 a2,D_EDP
  1863  a3a1 60                 	rts
  1864                          
  1865                          ; an error (A) in the line of the edited text at D_EDP: shown with the line's number in
  1866                          ; the text, and on to the next line
  1867                          ederr:
  1868  a3a2 851c               	sta d7
  1869  a3a4 207d05             	jsr toplevel
  1870  a3a7 20460e             	jsr col0
  1871  a3aa a93f00             	lda #'?'
  1872  a3ad 20f51b             	jsr tk_putc
  1873  a3b0 a51c               	lda d7
  1874  a3b2 a21221             	ldx #errmsgs
  1875  a3b5 20c413             	jsr tk_putn
  1876  a3b8 20500e             	jsr pstr
  1877  a3bb 206572726f722069...	!tx " error in line ",0
  1878  a3cb 64006402           	+CLR32 d0
  1879  a3cf a0dc07b7388504c8...	+LDD32 D_INGL,d1
  1880  a3dc 20290f             	jsr pint
  1881  a3df 20500e             	jsr pstr
  1882  a3e2 206f662074686520...	!tx " of the text",0
  1883  a3ef 20330e             	jsr crlf
  1884  a3f2 a0fa07b7388528c8...	+LDD32 D_EDP,a2			; the rest of the line
  1885  a3ff a728               -	lda [a2]
  1886  a401 29ff00             	and #$00ff
  1887  a404 f012               	beq +
  1888  a406 c90d00             	cmp #13
  1889  a409 f00d               	beq +
  1890  a40b c90a00             	cmp #10
  1891  a40e f008               	beq +
  1892  a410 e628d002e62a       	+INC32 a2
  1893  a416 80e7               	bra -
  1894  a418 2072a3             +	jsr edeol
  1895  a41b 4c13a3             	jmp edline
  1896                          
  1897                          ; an error stopped LOADTEXT while it had its file open: close it
  1898                          lsabort:
  1899  a41e a0f907b73829ff00   	+LDDB D_LSREF
  1900  a426 f013               	beq +
  1901  a428 8514               	sta d5
  1902  a42a 6416               	stz d5+2
  1903  a42c a90000             	lda #0
  1904  a42f a0f907e2209738c2...	+STDB D_LSREF
  1905  a438 204ca6             	jsr lsclose
  1906  a43b 60                 +	rts
  1907                          
  1908                          ; LOAD path$: replace the program with a BAS file SAVE made (as UNPACK: the variables are
  1909                          ; cleared and the files closed; a running program stops). A file of another type is a Bad
  1910                          ; file mode
  1911                          st_load:
  1912  a43c 3b                 	tsc				; 66 bytes: the path
  1913  a43d 38                 	sec
  1914  a43e e94200             	sbc #66
  1915  a441 1b                 	tcs
  1916  a442 20eb97             	jsr fi_sa1
  1917  a445 201e94             	jsr getpath
  1918  a448 a90a00             	lda #$0a			; GET_FILE_INFO: is it a BAS file?
  1919  a44b 8f000f00           	sta+3 FT
  1920  a44f a20100             	ldx #1
  1921  a452 20b392             	jsr put24
  1922  a455 a9c400             	lda #$c4
  1923  a458 207792             	jsr mli
  1924  a45b f003               	beq +
  1925  a45d 4cc092             	jmp ferr
  1926  a460 af050f00           +	lda+3 FT+5
  1927  a464 29ff00             	and #$00ff
  1928  a467 c9fc00             	cmp #$fc
  1929  a46a f006               	beq +
  1930  a46c a922004c691f       	+ERROR E_BM
  1931  a472 20eb97             +	jsr fi_sa1
  1932  a475 2074a5             	jsr lsopen
  1933  a478 f003               	beq +
  1934  a47a 4cc092             	jmp ferr
  1935  a47d a90200             +	lda #2				; GET_EOF: its length -> D4
  1936  a480 8f000f00           	sta+3 FT
  1937  a484 a514               	lda d5
  1938  a486 e220               	+A8
  1939  a488 8f010f00           	sta+3 FT+1
  1940  a48c c220               	+A16
  1941  a48e a9d100             	lda #$d1
  1942  a491 207792             	jsr mli
  1943  a494 f003               	beq +
  1944  a496 828800             	brl @ce
  1945  a499 af020f00           +	lda+3 FT+2
  1946  a49d 8510               	sta d4
  1947  a49f af040f00           	lda+3 FT+4
  1948  a4a3 29ff00             	and #$00ff
  1949  a4a6 8512               	sta d4+2
  1950  a4a8 a02000b7388540c8...	+LDD32 D_TMPPTR,t0		; room for it in the free memory?
  1951  a4b5 a01c00b7388544c8...	+LDD32 D_STRTOP,t1
  1952  a4c2 38a540e5448540a5...	+SUB32 t1,t0
  1953  a4cf a542c512d004a540...	+CMP32 d4,t0
  1954  a4d9 9056               	bcc @om
  1955  a4db a01c00b7388528c8...	+LDD32 D_STRTOP,a2
  1956  a4e8 a9ca00             	lda #$ca			; READ
  1957  a4eb 20a8a5             	jsr lsxfer
  1958  a4ee f003               	beq +
  1959  a4f0 4cc092             	jmp ferr
  1960  a4f3 a01c00b7388528c8...+	+LDD32 D_STRTOP,a2
  1961  a500 a528851ca52a851e   	+MOV32 a2,d7
  1962  a508 18a51c6510851ca5...	+ADD32 d4,d7			; (the pack can't go past what was read)
  1963  a515 3b                 	tsc
  1964  a516 18                 	clc
  1965  a517 694200             	adc #66
  1966  a51a 1b                 	tcs
  1967  a51b 202370             	jsr unpackfrom
  1968  a51e 4c9104             	jmp ready
  1969                          @ce:
  1970  a521 d402d400           	+PUSH32 d0			; an error with the file open: close it first
  1971  a525 204ca6             	jsr lsclose
  1972  a528 688500688502       	+POP32 d0
  1973  a52e 4cc092             	jmp ferr
  1974                          @om:
  1975  a531 204ca6             	jsr lsclose
  1976  a534 a901004c691f       	+ERROR E_OM
  1977                          
  1978                          ; is there room for D4.L bytes in the free memory (from D_STRTOP up to the temporary
  1979                          ; strings)? Out of memory if not
  1980                          lsroom:
  1981  a53a a02000b7388540c8...	+LDD32 D_TMPPTR,t0
  1982  a547 a01c00b7388544c8...	+LDD32 D_STRTOP,t1
  1983  a554 38a540e5448540a5...	+SUB32 t1,t0
  1984  a561 a542c512d004a540...	+CMP32 d4,t0
  1985  a56b b006               	bcs +
  1986  a56d a901004c691f       	+ERROR E_OM
  1987  a573 60                 +	rts
  1988                          
  1989                          ; OPEN the counted path at A1 with the LOAD/SAVE I/O buffer -> D5 = the ref_num, D0 = the
  1990                          ; error (Z set if none)
  1991                          lsopen:
  1992  a574 a90300             	lda #3
  1993  a577 8f000f00           	sta+3 FT
  1994  a57b a20100             	ldx #1
  1995  a57e 20b392             	jsr put24
  1996  a581 a900a48524a91700...	+LDI32 MLI_LSBUF,a1
  1997  a58b a20400             	ldx #4
  1998  a58e 20b392             	jsr put24
  1999  a591 a9c800             	lda #$c8
  2000  a594 207792             	jsr mli
  2001  a597 d00e               	bne +
  2002  a599 af070f00           	lda+3 FT+7
  2003  a59d 29ff00             	and #$00ff
  2004  a5a0 8514               	sta d5
  2005  a5a2 6416               	stz d5+2
  2006  a5a4 a90000             	lda #0
  2007  a5a7 60                 +	rts
  2008                          
  2009                          ; READ (A = $CA) or WRITE ($CB) D4.L bytes at A2 with ref_num D5, 32K at a time, then CLOSE
  2010                          ; -> D0 = the CLOSE's error, Z set if none. Another ProDOS error (or a READ that comes up
  2011                          ; short) closes the file and is a BASIC error, or with bit 8 of A set, comes back in D0 (Z
  2012                          ; clear). Keeps D4/D5/A2
  2013                          lsxfer:
  2014  a5a8 8518               	sta d6
  2015  a5aa d412d410           	+PUSH32 d4
  2016  a5ae a528852ca52a852e   	+MOV32 a2,a3
  2017                          @l:
  2018  a5b6 a5100512           	+TST32 d4
  2019  a5ba d003               	bne +
  2020  a5bc 828700             	brl @c
  2021  a5bf a512               +	lda d4+2
  2022  a5c1 d007               	bne @big
  2023  a5c3 a510               	lda d4
  2024  a5c5 c90080             	cmp #$8000
  2025  a5c8 9003               	bcc @n
  2026                          @big:
  2027  a5ca a90080             	lda #$8000
  2028                          @n:
  2029  a5cd 8508               	sta d2				; this piece
  2030  a5cf a90400             	lda #4
  2031  a5d2 8f000f00           	sta+3 FT
  2032  a5d6 a514               	lda d5
  2033  a5d8 e220               	+A8
  2034  a5da 8f010f00           	sta+3 FT+1
  2035  a5de c220               	+A16
  2036  a5e0 a52c8524a52e8526   	+MOV32 a3,a1
  2037  a5e8 a20200             	ldx #2
  2038  a5eb 20b392             	jsr put24
  2039  a5ee a508               	lda d2
  2040  a5f0 8f050f00           	sta+3 FT+5
  2041  a5f4 a518               	lda d6
  2042  a5f6 207792             	jsr mli
  2043  a5f9 d02b               	bne @e
  2044  a5fb af070f00           	lda+3 FT+7
  2045  a5ff f01e               	beq @eof
  2046  a601 8508               	sta d2
  2047  a603 18                 	clc
  2048  a604 652c               	adc a3
  2049  a606 852c               	sta a3
  2050  a608 a52e               	lda a3+2
  2051  a60a 690000             	adc #0
  2052  a60d 852e               	sta a3+2
  2053  a60f 38                 	sec
  2054  a610 a510               	lda d4
  2055  a612 e508               	sbc d2
  2056  a614 8510               	sta d4
  2057  a616 a512               	lda d4+2
  2058  a618 e90000             	sbc #0
  2059  a61b 8512               	sta d4+2
  2060  a61d 8097               	bra @l
  2061                          @eof:
  2062  a61f a94c00             	lda #$4c			; (shorter than it said)
  2063  a622 8500               	sta d0
  2064  a624 6402               	stz d0+2
  2065                          @e:
  2066  a626 d402d400           	+PUSH32 d0
  2067  a62a 204ca6             	jsr lsclose
  2068  a62d 688500688502       	+POP32 d0
  2069  a633 a518               	lda d6
  2070  a635 290001             	and #$0100
  2071  a638 d003               	bne +
  2072  a63a 4cc092             	jmp ferr
  2073  a63d 688510688512       +	+POP32 d4
  2074  a643 a500               	lda d0
  2075  a645 60                 	rts
  2076                          @c:
  2077  a646 688510688512       	+POP32 d4
  2078                          	; fall into lsclose
  2079                          
  2080                          ; CLOSE ref_num D5 -> D0 = the error, Z set if none
  2081                          lsclose:
  2082  a64c a90100             	lda #1
  2083  a64f 8f000f00           	sta+3 FT
  2084  a653 a514               	lda d5
  2085  a655 e220               	+A8
  2086  a657 8f010f00           	sta+3 FT+1
  2087  a65b c220               	+A16
  2088  a65d a9cc00             	lda #$cc
  2089  a660 4c7792             	jmp mli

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
    11  a663 203d46             	jsr textback			; (in a graphics mode the text wouldn't show)
    12  a666 207fa9             	jsr pgstart
    13  a669 20ed0f             	jsr peek
    14  a66c f00f               	beq @manual
    15  a66e a500               	lda d0
    16  a670 29ff00             	and #$00ff
    17  a673 c93a00             	cmp #':'
    18  a676 f005               	beq @manual
    19  a678 c9a200             	cmp #TK_ELSE
    20  a67b d03c               	bne @topic
    21                          @manual:
    22  a67d 2058ab             	jsr sx_hman			; A2 = the manual (b816man.bin), Z set if it isn't there
    23  a680 d02c               	bne +
    24  a682 20500e             	jsr pstr
    25  a685 546865206d616e75...	!tx "The manual isn't loaded (b816man.bin).",13,0
    26  a6ad 60                 	rts
    27  a6ae a5288520a52a8522   +	+MOV32 a2, a0
    28  a6b6 4c88a9             	jmp pager
    29                          @topic:
    30                          	; the topic: a keyword (a token) or a word
    31  a6b9 18a5386980018524...	+LEAD D_WORD, a1
    32  a6c8 a500               	lda d0
    33  a6ca 29ff00             	and #$00ff
    34  a6cd c98000             	cmp #$80
    35  a6d0 9032               	bcc @word
    36  a6d2 e634d002e636       	+INC32 a5
    37  a6d8 c9ff00             	cmp #TK_EXT
    38  a6db d012               	bne @tk
    39  a6dd a73429ff00         	+GETC a5
    40  a6e2 8500               	sta d0
    41  a6e4 e634d002e636       	+INC32 a5
    42  a6ea 205fa9             	jsr kwname2
    43  a6ed 8003               	bra @cp
    44                          @tk:
    45  a6ef 2054a9             	jsr kwname
    46                          @cp:
    47  a6f2 a00000             	ldy #0
    48  a6f5 e220               	+A8
    49                          @cpl:
    50  a6f7 b720               	lda [a0],y
    51  a6f9 9724               	sta [a1],y
    52  a6fb f003               	beq @cpe
    53  a6fd c8                 	iny
    54  a6fe 80f7               	bra @cpl
    55                          @cpe:
    56  a700 c220               	+A16
    57  a702 8062               	bra @find
    58                          @word:
    59  a704 a73429ff00         	+GETC a5
    60  a709 8500               	sta d0
    61  a70b c92400             	cmp #'$'
    62  a70e f014               	beq @wc
    63  a710 c92500             	cmp #'%'
    64  a713 f00f               	beq @wc
    65  a715 c92600             	cmp #'&'
    66  a718 f00a               	beq @wc
    67  a71a 204d10             	jsr islabel
    68  a71d b03f               	bcs @we
    69  a71f a500               	lda d0
    70  a721 29ff00             	and #$00ff
    71                          @wc:
    72  a724 c96100             	cmp #'a'
    73  a727 9008               	bcc @wu
    74  a729 c97b00             	cmp #'z'+1
    75  a72c b003               	bcs @wu
    76  a72e e91f00             	sbc #$20-1			; (carry clear)
    77                          @wu:
    78  a731 e220               	+A8
    79  a733 8724               	sta [a1]
    80  a735 c220               	+A16
    81  a737 e624d002e626       	+INC32 a1
    82  a73d e634d002e636       	+INC32 a5
    83  a743 18a53869a8018520...	+LEAD D_WORD+40, a0
    84  a752 a526c522d004a524...	+CMP32 a0, a1
    85  a75c 90a6               	bcc @word
    86                          @we:
    87  a75e e220               	+A8
    88  a760 a900               	lda #0
    89  a762 8724               	sta [a1]
    90  a764 c220               	+A16
    91                          @find:
    92  a766 a5348520a5368522   	+MOV32 a5, a0			; whatever else is on the statement (HELP FNX: FN)
    93  a76e 205e10             	jsr skipstmt
    94  a771 a5208534a5228536   	+MOV32 a0, a5
    95  a779 18a5386980018520...	+LEAD D_WORD, a0
    96  a788 a72029ff00         	+GETC a0
    97  a78d f064               	beq @none
    98  a78f a9efa88524a91d00...	+LEAC hp_kws, a1
    99  a799 2041a9             	jsr strsame
   100  a79c d003               	bne +
   101  a79e 82af00             	brl @list
   102                          +
   103                          	; the help table: names, an empty name, the text
   104  a7a1 206dab             	jsr sx_htab			; A2 = the help table (b816man.bin)
   105                          @l:
   106  a7a4 2008a9             	jsr hp_seg
   107  a7a7 2002a9             	jsr hp_a2b
   108  a7aa f047               	beq @none			; the end of the table
   109  a7ac 640c               	stz d3				; matched
   110                          @n:
   111  a7ae 2002a9             	jsr hp_a2b
   112  a7b1 f026               	beq @ne
   113  a7b3 18a5386980018520...	+LEAD D_WORD, a0
   114  a7c2 a5288524a52a8526   	+MOV32 a2, a1
   115  a7ca 2041a9             	jsr strsame
   116  a7cd d005               	bne @ns
   117  a7cf a90100             	lda #1
   118  a7d2 850c               	sta d3
   119                          @ns:
   120  a7d4 2028a9             	jsr hp_skip
   121  a7d7 80d5               	bra @n
   122                          @ne:
   123  a7d9 e628d002e62a       	+INC32 a2			; the text
   124  a7df a50c               	lda d3
   125  a7e1 d005               	bne @show
   126  a7e3 2028a9             	jsr hp_skip
   127  a7e6 80bc               	bra @l
   128                          @show:
   129  a7e8 a5288520a52a8522   	+MOV32 a2, a0
   130  a7f0 4c88a9             	jmp pager
   131                          @none:
   132  a7f3 20500e             	jsr pstr
   133  a7f6 4e6f2068656c7020...	!tx "No help for ",0
   134  a803 18a5386980018520...	+LEAD D_WORD, a0
   135  a812 207f0e             	jsr puts
   136  a815 20500e             	jsr pstr
   137  a818 2e2048454c50204b...	!tx ". HELP KEYWORDS lists what there is, HELP the manual.",13,0
   138  a84f 60                 	rts
   139                          @list:
   140                          	; HELP KEYWORDS: every name in the help table, in columns
   141  a850 20500e             	jsr pstr
   142  a853 48454c5020697320...	!tx "HELP is there for these (HELP name):",13,0
   143  a879 20f8a8             	jsr hp_row			; (a row, for the pager)
   144  a87c 1001               	bpl +
   145  a87e 60                 	rts
   146  a87f 206dab             +	jsr sx_htab			; A2 = the help table (b816man.bin)
   147  a882 6410               	stz d4				; column
   148  a884 a24200             	ldx #66				; the last column a name can start in
   149  a887 2036a9             	jsr hp_vm9
   150  a88a f003               	beq +
   151  a88c a21a00             	ldx #26
   152  a88f 861c               +	stx d7
   153                          @ll:
   154  a891 2008a9             	jsr hp_seg
   155  a894 2002a9             	jsr hp_a2b
   156  a897 f053               	beq @le
   157                          @ln:
   158  a899 2002a9             	jsr hp_a2b
   159  a89c f043               	beq @lt
   160  a89e a5288520a52a8522   	+MOV32 a2, a0
   161  a8a6 a51c               	lda d7				; a new row?
   162  a8a8 c510               	cmp d4
   163  a8aa b00b               	bcs @lp
   164  a8ac 20330e             	jsr crlf
   165  a8af 20f8a8             	jsr hp_row			; a pause when the screen is full
   166  a8b2 1001               	bpl +
   167  a8b4 60                 	rts				; (the reader stopped it)
   168  a8b5 6410               +	stz d4
   169                          @lp:
   170  a8b7 207f0e             	jsr puts
   171                          @lsk:
   172  a8ba e610               	inc d4
   173  a8bc 2002a9             	jsr hp_a2b
   174  a8bf 08                 	php
   175  a8c0 e628d002e62a       	+INC32 a2
   176  a8c6 28                 	plp
   177  a8c7 d0f1               	bne @lsk
   178                          @lpad:
   179  a8c9 a510               	lda d4				; to the next 13 column stop
   180                          @lm:
   181  a8cb c90d00             	cmp #13
   182  a8ce 9005               	bcc @lr
   183  a8d0 e90d00             	sbc #13
   184  a8d3 80f6               	bra @lm
   185                          @lr:
   186  a8d5 c90000             	cmp #0
   187  a8d8 f0bf               	beq @ln
   188  a8da 20380e             	jsr space
   189  a8dd e610               	inc d4
   190  a8df 80e8               	bra @lpad
   191                          @lt:
   192  a8e1 e628d002e62a       	+INC32 a2			; skip the text
   193  a8e7 2028a9             	jsr hp_skip
   194  a8ea 80a5               	bra @ll
   195                          @le:
   196  a8ec 4c330e             	jmp crlf
   197                          
   198                          hp_kws:
   199  a8ef 4b4559574f524453...	!tx "KEYWORDS",0
   200                          
   201                          ; one more row printed (pgrows): N set if the reader wants to stop
   202                          hp_row:
   203  a8f8 a90100             	lda #1
   204  a8fb 8500               	sta d0
   205  a8fd 6402               	stz d0+2
   206  a8ff 4c77aa             	jmp pgrows
   207                          
   208                          ; A = the byte at A2 (Z set if it's 0)
   209                          hp_a2b:
   210  a902 a728               	lda [a2]
   211  a904 29ff00             	and #$00ff
   212  a907 60                 	rts
   213                          
   214                          ; the help text is in segments (b816gen.py): at the start of a table entry or a manual
   215                          ; line, $01 and a 3 byte address say it goes on there. Moves A2 there if so. Changes A, Y
   216                          hp_seg:
   217  a908 a728               	lda [a2]
   218  a90a 29ff00             	and #$00ff
   219  a90d c90100             	cmp #1
   220  a910 d015               	bne @r
   221  a912 a00300             	ldy #3
   222  a915 b728               	lda [a2],y
   223  a917 29ff00             	and #$00ff
   224  a91a 48                 	pha
   225  a91b a00100             	ldy #1
   226  a91e b728               	lda [a2],y
   227  a920 8528               	sta a2
   228  a922 68                 	pla
   229  a923 852a               	sta a2+2
   230  a925 80e1               	bra hp_seg
   231                          @r:
   232  a927 60                 	rts
   233                          
   234                          ; move A2 past the zero that ends the string at A2
   235                          hp_skip:
   236  a928 a728               	lda [a2]
   237  a92a e628d002e62a       	+INC32 a2
   238  a930 29ff00             	and #$00ff
   239  a933 d0f3               	bne hp_skip
   240  a935 60                 	rts
   241                          
   242                          ; Z set if IO_VIDMODE is 9 (80 columns)
   243                          hp_vm9:
   244  a936 e220               	+A8
   245  a938 af20fc1b           	lda IO_VIDMODE
   246  a93c c909               	cmp #9
   247  a93e c220               	+A16
   248  a940 60                 	rts
   249                          
   250                          ; are the zero terminated strings at A0 and A1 the same? Z set if so. keeps A2
   251                          ; (A0 and A1 are kept too)
   252                          strsame:
   253  a941 a00000             	ldy #0
   254  a944 e220               	+A8
   255                          @l:
   256  a946 b720               	lda [a0],y
   257  a948 d724               	cmp [a1],y
   258  a94a d005               	bne @r
   259  a94c c8                 	iny
   260  a94d c900               	cmp #0
   261  a94f d0f5               	bne @l
   262                          @r:
   263  a951 c220               	+A16
   264  a953 60                 	rts
   265                          
   266                          ; the name of token D0 -> A0
   267                          kwname:
   268  a954 a500               	lda d0
   269  a956 297f00             	and #$7f
   270  a959 aa                 	tax
   271  a95a a00017             	ldy #kwtab
   272  a95d 800a               	bra hp_kwn
   273                          ; the name of two byte token D0 (the TX_ number) -> A0
   274                          kwname2:
   275  a95f a500               	lda d0
   276  a961 29ff00             	and #$ff
   277  a964 3a                 	dec
   278  a965 aa                 	tax
   279  a966 a0dc13             	ldy #kwtab2
   280                          ; A0 = the address of string X (from 0) of the table at Y (in the code bank)
   281                          hp_kwn:
   282  a969 ca                 	dex
   283  a96a 300b               	bmi @d
   284                          @s:
   285  a96c b90000             	lda+2 0,y
   286  a96f c8                 	iny
   287  a970 29ff00             	and #$00ff
   288  a973 d0f7               	bne @s
   289  a975 80f2               	bra hp_kwn
   290                          @d:
   291  a977 8420               	sty a0
   292  a979 a91d00             	lda #CB >> 16
   293  a97c 8522               	sta a0+2
   294  a97e 60                 	rts
   295                          
   296                          ; the pager: start counting rows (D_PGROW) for a new piece of text
   297                          pgstart:
   298  a97f a90000             	lda #0
   299  a982 a064079738         	+STD D_PGROW
   300  a987 60                 	rts
   301                          
   302                          ; print the text at A0 (lines end with 10, the text with 0), word wrapped to the screen
   303                          ; width (a long line's next lines keep its indent), stopping every screenful for a key:
   304                          ; space goes on, anything else stops
   305                          pager:
   306  a988 a5208528a522852a   	+MOV32 a0, a2
   307  a990 a24f00             	ldx #79				; the width we fill (one less than the screen's)
   308  a993 2036a9             	jsr hp_vm9
   309  a996 f003               	beq +
   310  a998 a22700             	ldx #39
   311  a99b 8614               +	stx d5
   312                          @line:
   313  a99d 2008a9             	jsr hp_seg
   314  a9a0 2002a9             	jsr hp_a2b
   315  a9a3 d001               	bne +
   316  a9a5 60                 	rts
   317                          +
   318                          	; the indent
   319  a9a6 6410               	stz d4
   320                          @in:
   321  a9a8 2002a9             	jsr hp_a2b
   322  a9ab c92000             	cmp #' '
   323  a9ae d00a               	bne @ie
   324  a9b0 e628d002e62a       	+INC32 a2
   325  a9b6 e610               	inc d4
   326  a9b8 80ee               	bra @in
   327                          @ie:
   328  a9ba a514               	lda d5
   329  a9bc 4a                 	lsr
   330  a9bd c510               	cmp d4				; at most half the width
   331  a9bf b002               	bcs @is
   332  a9c1 8510               	sta d4
   333                          @is:
   334  a9c3 a510               	lda d4
   335  a9c5 850c               	sta d3				; column
   336  a9c7 205daa             	jsr @indent
   337                          @w:
   338                          	; spaces before the next word
   339  a9ca 6404               	stz d1
   340                          @sp:
   341  a9cc 2002a9             	jsr hp_a2b
   342  a9cf c92000             	cmp #' '
   343  a9d2 d00a               	bne @wl
   344  a9d4 e628d002e62a       	+INC32 a2
   345  a9da e604               	inc d1
   346  a9dc 80ee               	bra @sp
   347                          @wl:
   348                          	; the word's length
   349  a9de a00000             	ldy #0
   350                          @wlc:
   351  a9e1 b728               	lda [a2],y
   352  a9e3 29ff00             	and #$00ff
   353  a9e6 f00d               	beq @wle
   354  a9e8 c90a00             	cmp #10
   355  a9eb f008               	beq @wle
   356  a9ed c92000             	cmp #' '
   357  a9f0 f003               	beq @wle
   358  a9f2 c8                 	iny
   359  a9f3 80ec               	bra @wlc
   360                          @wle:
   361  a9f5 8408               	sty d2
   362  a9f7 98                 	tya
   363  a9f8 f04c               	beq @eol			; the end of the line
   364  a9fa 18                 	clc
   365  a9fb 650c               	adc d3
   366  a9fd 6504               	adc d1
   367  a9ff c514               	cmp d5
   368  aa01 f016               	beq @fit
   369  aa03 9014               	bcc @fit
   370  aa05 a50c               	lda d3				; doesn't fit: on the next line (unless it's the first word)
   371  aa07 c510               	cmp d4
   372  aa09 f00e               	beq @fit
   373  aa0b 206daa             	jsr @nl
   374  aa0e 304c               	bmi @stop
   375  aa10 a510               	lda d4
   376  aa12 850c               	sta d3
   377  aa14 205daa             	jsr @indent
   378  aa17 6404               	stz d1
   379                          @fit:
   380  aa19 a50c               	lda d3
   381  aa1b 18                 	clc
   382  aa1c 6504               	adc d1
   383  aa1e 850c               	sta d3
   384                          @fs:
   385  aa20 a504               	lda d1
   386  aa22 f007               	beq @fw
   387  aa24 c604               	dec d1
   388  aa26 20380e             	jsr space
   389  aa29 80f5               	bra @fs
   390                          @fw:
   391  aa2b a50c               	lda d3
   392  aa2d 18                 	clc
   393  aa2e 6508               	adc d2
   394  aa30 850c               	sta d3
   395                          @fc:
   396  aa32 2002a9             	jsr hp_a2b
   397  aa35 8500               	sta d0
   398  aa37 e628d002e62a       	+INC32 a2
   399  aa3d 20960d             	jsr putc
   400  aa40 c608               	dec d2
   401  aa42 d0ee               	bne @fc
   402  aa44 8084               	bra @w
   403                          @eol:
   404  aa46 2002a9             	jsr hp_a2b
   405  aa49 c90a00             	cmp #10
   406  aa4c d006               	bne @el
   407  aa4e e628d002e62a       	+INC32 a2
   408                          @el:
   409  aa54 206daa             	jsr @nl
   410  aa57 3003               	bmi @stop
   411  aa59 8241ff             	brl @line
   412                          @stop:
   413  aa5c 60                 	rts
   414                          ; the indent: D4 spaces
   415                          @indent:
   416  aa5d a510               	lda d4
   417  aa5f 8500               	sta d0
   418                          @ii:
   419  aa61 a500               	lda d0
   420  aa63 f007               	beq @ir
   421  aa65 c600               	dec d0
   422  aa67 20380e             	jsr space
   423  aa6a 80f5               	bra @ii
   424                          @ir:
   425  aa6c 60                 	rts
   426                          ; a new line, and a pause when the screen is full. N set if the reader wants to stop
   427                          @nl:
   428  aa6d 20330e             	jsr crlf
   429  aa70 a90100             	lda #1
   430  aa73 8500               	sta d0
   431  aa75 6402               	stz d0+2
   432                          	; (falls into pgrows)
   433                          
   434                          ; D0 more rows have been printed: pause if that fills the screen. N set (D0 = -1) if
   435                          ; the reader wants to stop. keeps D1-D7/A0-A6
   436                          pgrows:
   437  aa77 a06407b738         	+LDD D_PGROW
   438  aa7c 18                 	clc
   439  aa7d 6500               	adc d0
   440  aa7f 9738               	sta [a6],y
   441  aa81 a22100             	ldx #33				; rows before a pause
   442  aa84 2036a9             	jsr hp_vm9
   443  aa87 f003               	beq +
   444  aa89 a21000             	ldx #16
   445  aa8c a06407b738         +	+LDD D_PGROW			; (doesn't change X)
   446  aa91 8600               	stx d0
   447  aa93 c500               	cmp d0
   448  aa95 9047               	bcc pg_ok
   449  aa97 a90000             	lda #0
   450  aa9a 9738               	sta [a6],y
   451                          ; "-- press space for more --": N set (D0 = -1) if a key other than space was pressed
   452                          pgpause:
   453  aa9c d422d420           	+PUSH32 a0
   454  aaa0 a9eeaa8520a91d00...	+LEAC pg_more, a0
   455  aaaa 207f0e             	jsr puts
   456  aaad 202f0f             	jsr getkey
   457  aab0 d400               	pei (d0)
   458  aab2 a9eeaa8520a91d00...	+LEAC pg_more, a0		; rub the prompt out
   459                          @rub:
   460  aabc a72029ff00         	+GETC a0
   461  aac1 f00b               	beq @rd
   462  aac3 20500e             	jsr pstr
   463  aac6 08200800           	!tx 8," ",8,0
   464  aaca e620               	inc a0
   465  aacc 80ee               	bra @rub
   466                          @rd:
   467  aace fa                 	plx
   468  aacf 688520688522       	+POP32 a0
   469  aad5 8a                 	txa
   470  aad6 29ff00             	and #$00ff
   471  aad9 c92000             	cmp #' '
   472  aadc d008               	bne pg_no
   473                          pg_ok:
   474  aade 6400               	stz d0
   475  aae0 6402               	stz d0+2
   476  aae2 a90000             	lda #0
   477  aae5 60                 	rts
   478                          pg_no:
   479  aae6 a9ffff             	lda #$ffff
   480  aae9 8500               	sta d0
   481  aaeb 8502               	sta d0+2
   482  aaed 60                 	rts
   483                          pg_more:
   484  aaee 2d2d207072657373...	!tx "-- press space for more --",0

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
    21                          SW_SL1		= SW+76
    22                          SW_SL2		= SW+80
    23                          SW_SL3		= SW+84
    24                          SW_SSAVE	= SW+88
    25                          SW_FRE		= SW+92
    26                          
    27                          ; is the worker there ("IMLSPRWK" at +8)? Z set if so
    28                          sx_there:
    29  ab09 af08401e           	lda+3 SW+8
    30  ab0d c9494d             	cmp #$4d49
    31  ab10 d019               	bne @r
    32  ab12 af0a401e           	lda+3 SW+10
    33  ab16 c94c53             	cmp #$534c
    34  ab19 d010               	bne @r
    35  ab1b af0c401e           	lda+3 SW+12
    36  ab1f c95052             	cmp #$5250
    37  ab22 d007               	bne @r
    38  ab24 af0e401e           	lda+3 SW+14
    39  ab28 c9574b             	cmp #$4b57
    40                          @r:
    41  ab2b 60                 	rts
    42                          
    43                          ; HELP's text (b816man.bin, made by b816gen.py): its header at HELPHDR is "IMLHELPD", the
    44                          ; manual's address, the table's address
    45                          HELPHDR		= $1f4000
    46                          ; is it there? Z clear if so
    47                          sx_hthere:
    48  ab2c af00401f           	lda+3 HELPHDR
    49  ab30 c9494d             	cmp #$4d49
    50  ab33 d01f               	bne @no
    51  ab35 af02401f           	lda+3 HELPHDR+2
    52  ab39 c94c48             	cmp #$484c
    53  ab3c d016               	bne @no
    54  ab3e af04401f           	lda+3 HELPHDR+4
    55  ab42 c9454c             	cmp #$4c45
    56  ab45 d00d               	bne @no
    57  ab47 af06401f           	lda+3 HELPHDR+6
    58  ab4b c95044             	cmp #$4450
    59  ab4e d004               	bne @no
    60  ab50 a90100             	lda #1
    61  ab53 60                 	rts
    62                          @no:
    63  ab54 a90000             	lda #0
    64  ab57 60                 	rts
    65                          ; A2 = the manual, Z set if it isn't there
    66                          sx_hman:
    67  ab58 202cab             	jsr sx_hthere
    68  ab5b f00f               	beq @r
    69  ab5d af08401f           	lda+3 HELPHDR+8
    70  ab61 8528               	sta a2
    71  ab63 af0a401f           	lda+3 HELPHDR+10
    72  ab67 852a               	sta a2+2
    73  ab69 a90100             	lda #1
    74                          @r:
    75  ab6c 60                 	rts
    76                          ; A2 = HELP's table; without b816man.bin, an empty one
    77                          sx_htab:
    78  ab6d 202cab             	jsr sx_hthere
    79  ab70 f00d               	beq @e
    80  ab72 af0c401f           	lda+3 HELPHDR+12
    81  ab76 8528               	sta a2
    82  ab78 af0e401f           	lda+3 HELPHDR+14
    83  ab7c 852a               	sta a2+2
    84  ab7e 60                 	rts
    85                          @e:
    86  ab7f a98aab             	lda #@z
    87  ab82 8528               	sta a2
    88  ab84 a91d00             	lda #$1d
    89  ab87 852a               	sta a2+2
    90  ab89 60                 	rts
    91                          @z:
    92  ab8a 00                 	!byte 0
    93                          
    94                          ; the worker must be there (else Illegal function call)
    95                          sx_need:
    96  ab8b 2009ab             	jsr sx_there
    97  ab8e f006               	beq +
    98  ab90 a906004c691f       	+ERROR E_FC
    99  ab96 60                 +	rts
   100                          
   101                          ; a sprite statement: A = d0 = its TX number
   102                          sx_stmt:
   103  ab97 208bab             	jsr sx_need
   104  ab9a a500               	lda d0
   105  ab9c 29ff00             	and #$00ff
   106  ab9f c92c00             	cmp #TX_LOADSHAPES
   107  aba2 d003               	bne +
   108  aba4 4c30ac             	jmp sx_load
   109  aba7 c92d00             +	cmp #TX_SAVESHAPES
   110  abaa d003               	bne +
   111  abac 4cd4ac             	jmp sx_save
   112  abaf c93900             +	cmp #TX_LOADTILES
   113  abb2 f005               	beq +
   114  abb4 c93e00             	cmp #TX_LOADMAP
   115  abb7 d003               	bne ++
   116  abb9 4cf4ac             +	jmp sx_tload
   117  abbc c93f00             ++	cmp #TX_SAVEMAP
   118  abbf d003               	bne +
   119  abc1 4ca7ad             	jmp sx_tsave
   120  abc4 c94700             +	cmp #TX_LOADSOUND
   121  abc7 d003               	bne +
   122  abc9 4cc7ad             	jmp sx_sload
   123  abcc c94800             +	cmp #TX_SAVESOUND
   124  abcf d003               	bne +
   125  abd1 4c70ae             	jmp sx_ssave
   126  abd4 2214401e           +	jsl SW_STMT
   127  abd8 60                 	rts
   128                          
   129                          ; a sprite function: A = its TX number
   130                          sx_fn:
   131  abd9 48                 	pha
   132  abda 208bab             	jsr sx_need
   133  abdd 68                 	pla
   134  abde 2218401e           	jsl SW_FN
   135  abe2 60                 	rts
   136                          
   137                          ; RUN, NEW, CLEAR: the sprites hidden and off. Keeps the pseudo registers
   138                          sx_clear:
   139  abe3 2009ab             	jsr sx_there
   140  abe6 d005               	bne +
   141  abe8 221c401e           	jsl SW_CLEAR
   142  abec 60                 	rts
   143  abed e220               +	+A8
   144  abef a900               	lda #0
   145  abf1 8f7efc1b           	sta IO_SPRON
   146  abf5 8f84fc1b           	sta IO_LAYER
   147  abf9 8f85fc1b           	sta IO_LAYER+1
   148  abfd 8f86fc1b           	sta IO_LAYER+2
   149  ac01 8f87fc1b           	sta IO_LAYER+3
   150  ac05 c220               	+A16
   151  ac07 60                 	rts
   152                          
   153                          ; a cold start: the sprite area empty, the sound off
   154                          sx_cold:
   155  ac08 e220               	+A8
   156  ac0a a900               	lda #0
   157  ac0c 8f11fd1b           	sta IO_SND_ON
   158  ac10 c220               	+A16
   159  ac12 2009ab             	jsr sx_there
   160  ac15 d0cc               	bne sx_clear
   161  ac17 2220401e           	jsl SW_COLD
   162  ac1b 60                 	rts
   163                          
   164                          ; HIMEM, LOMEM: may the block be D0..D1? (?Protected memory if not). Keeps the pseudo
   165                          ; registers
   166                          sx_block:
   167  ac1c 2009ab             	jsr sx_there
   168  ac1f d004               	bne +
   169  ac21 2224401e           	jsl SW_BLOCK
   170  ac25 60                 +	rts
   171                          
   172                          ; after ?Protected memory: what was in the way
   173                          sx_pmshow:
   174  ac26 2009ab             	jsr sx_there
   175  ac29 d004               	bne +
   176  ac2b 2228401e           	jsl SW_PMSHOW
   177  ac2f 60                 +	rts
   178                          
   179                          ; LOADSHAPES path$ [, address [, first]] (as st_load: 66 bytes for the path)
   180                          sx_load:
   181  ac30 3b                 	tsc
   182  ac31 38                 	sec
   183  ac32 e94200             	sbc #66
   184  ac35 1b                 	tcs
   185  ac36 20eb97             	jsr fi_sa1
   186  ac39 201e94             	jsr getpath
   187  ac3c 222c401e           	jsl SW_LOAD1			; the rest of the arguments
   188  ac40 a90a00             	lda #$0a			; GET_FILE_INFO: is it a BIN file?
   189  ac43 8f000f00           	sta+3 FT
   190  ac47 20eb97             	jsr fi_sa1
   191  ac4a a20100             	ldx #1
   192  ac4d 20b392             	jsr put24
   193  ac50 a9c400             	lda #$c4
   194  ac53 207792             	jsr mli
   195  ac56 f003               	beq +
   196  ac58 4cc092             	jmp ferr
   197  ac5b af050f00           +	lda+3 FT+5
   198  ac5f 29ff00             	and #$00ff
   199  ac62 c90600             	cmp #$06
   200  ac65 f006               	beq +
   201  ac67 a922004c691f       	+ERROR E_BM
   202  ac6d 20eb97             +	jsr fi_sa1
   203  ac70 2074a5             	jsr lsopen
   204  ac73 f003               	beq +
   205  ac75 4cc092             	jmp ferr
   206  ac78 a514               +	lda d5
   207  ac7a a0f907e2209738c2...	+STDB D_LSREF			; (an error now closes it)
   208  ac83 a90200             	lda #2				; GET_EOF: its length -> D4
   209  ac86 8f000f00           	sta+3 FT
   210  ac8a a514               	lda d5
   211  ac8c e220               	+A8
   212  ac8e 8f010f00           	sta+3 FT+1
   213  ac92 c220               	+A16
   214  ac94 a9d100             	lda #$d1
   215  ac97 207792             	jsr mli
   216  ac9a f003               	beq +
   217  ac9c 4cc092             	jmp ferr
   218  ac9f af020f00           +	lda+3 FT+2
   219  aca3 8510               	sta d4
   220  aca5 af040f00           	lda+3 FT+4
   221  aca9 29ff00             	and #$00ff
   222  acac 8512               	sta d4+2
   223  acae 2230401e           	jsl SW_LOAD2			; -> A2 = where it goes
   224  acb2 a90000             	lda #0
   225  acb5 a0f907e2209738c2...	+STDB D_LSREF			; (lsxfer closes it)
   226  acbe a9ca00             	lda #$ca			; READ
   227  acc1 20a8a5             	jsr lsxfer
   228  acc4 f003               	beq +
   229  acc6 4cc092             	jmp ferr
   230  acc9 2234401e           +	jsl SW_LOAD3			; check it, make the shapes
   231  accd 3b                 	tsc
   232  acce 18                 	clc
   233  accf 694200             	adc #66
   234  acd2 1b                 	tcs
   235  acd3 60                 	rts
   236                          
   237                          ; SAVESHAPES path$ [, first [, count]] (as st_save: 132 bytes, SAVETEMP's path, the path)
   238                          sx_save:
   239  acd4 3b                 	tsc
   240  acd5 38                 	sec
   241  acd6 e98400             	sbc #132
   242  acd9 1b                 	tcs
   243  acda 20eb97             	jsr fi_sa1
   244  acdd 20089f             	jsr sv_a1p
   245  ace0 201e94             	jsr getpath
   246  ace3 2238401e           	jsl SW_SAVE			; the table at D_STRTOP, D4 long
   247  ace7 a90600851ca90000...	+LDI32 $06,d7			; BIN
   248  acf1 4c9b9d             	jmp savecommon
   249                          
   250                          ; LOADTILES path$ [, first] / LOADMAP path$ [, address]: A = the TX number (as st_load:
   251                          ; 66 bytes for the path). The file is read to the free memory, and the worker takes it
   252                          ; from there
   253                          sx_tload:
   254  acf4 48                 	pha
   255  acf5 3b                 	tsc
   256  acf6 38                 	sec
   257  acf7 e94200             	sbc #66
   258  acfa 1b                 	tcs
   259  acfb 20eb97             	jsr fi_sa1
   260  acfe 201e94             	jsr getpath
   261  ad01 a343               	lda 67,s
   262  ad03 2240401e           	jsl SW_TL1			; the rest of the arguments
   263  ad07 a90a00             	lda #$0a			; GET_FILE_INFO: is it a BIN file?
   264  ad0a 8f000f00           	sta+3 FT
   265  ad0e 20eb97             	jsr fi_sa1
   266  ad11 a20100             	ldx #1
   267  ad14 20b392             	jsr put24
   268  ad17 a9c400             	lda #$c4
   269  ad1a 207792             	jsr mli
   270  ad1d f003               	beq +
   271  ad1f 4cc092             	jmp ferr
   272  ad22 af050f00           +	lda+3 FT+5
   273  ad26 29ff00             	and #$00ff
   274  ad29 c90600             	cmp #$06
   275  ad2c f006               	beq +
   276  ad2e a922004c691f       	+ERROR E_BM
   277  ad34 20eb97             +	jsr fi_sa1
   278  ad37 2074a5             	jsr lsopen
   279  ad3a f003               	beq +
   280  ad3c 4cc092             	jmp ferr
   281  ad3f a514               +	lda d5
   282  ad41 a0f907e2209738c2...	+STDB D_LSREF			; (an error now closes it)
   283  ad4a a90200             	lda #2				; GET_EOF: its length -> D4
   284  ad4d 8f000f00           	sta+3 FT
   285  ad51 a514               	lda d5
   286  ad53 e220               	+A8
   287  ad55 8f010f00           	sta+3 FT+1
   288  ad59 c220               	+A16
   289  ad5b a9d100             	lda #$d1
   290  ad5e 207792             	jsr mli
   291  ad61 f003               	beq +
   292  ad63 4cc092             	jmp ferr
   293  ad66 af020f00           +	lda+3 FT+2
   294  ad6a 8510               	sta d4
   295  ad6c af040f00           	lda+3 FT+4
   296  ad70 29ff00             	and #$00ff
   297  ad73 8512               	sta d4+2
   298  ad75 203aa5             	jsr lsroom
   299  ad78 a01c00b7388528c8...	+LDD32 D_STRTOP,a2
   300  ad85 a90000             	lda #0
   301  ad88 a0f907e2209738c2...	+STDB D_LSREF			; (lsxfer closes it)
   302  ad91 a9ca00             	lda #$ca			; READ
   303  ad94 20a8a5             	jsr lsxfer
   304  ad97 f003               	beq +
   305  ad99 4cc092             	jmp ferr
   306  ad9c 2244401e           +	jsl SW_TL2			; the tiles / the map from it
   307  ada0 3b                 	tsc
   308  ada1 18                 	clc
   309  ada2 694400             	adc #68
   310  ada5 1b                 	tcs
   311  ada6 60                 	rts
   312                          
   313                          ; SAVEMAP path$ (as st_save: 132 bytes, SAVETEMP's path, the path)
   314                          sx_tsave:
   315  ada7 3b                 	tsc
   316  ada8 38                 	sec
   317  ada9 e98400             	sbc #132
   318  adac 1b                 	tcs
   319  adad 20eb97             	jsr fi_sa1
   320  adb0 20089f             	jsr sv_a1p
   321  adb3 201e94             	jsr getpath
   322  adb6 2248401e           	jsl SW_TSAVE			; the map file at D_STRTOP, D4 long
   323  adba a90600851ca90000...	+LDI32 $06,d7			; BIN
   324  adc4 4c9b9d             	jmp savecommon
   325                          
   326                          ; LOADSOUND path$, n [, address] (as st_load: 66 bytes for the path). An SND ($D8) or BIN
   327                          ; file, read where the worker says
   328                          sx_sload:
   329  adc7 3b                 	tsc
   330  adc8 38                 	sec
   331  adc9 e94200             	sbc #66
   332  adcc 1b                 	tcs
   333  adcd 20eb97             	jsr fi_sa1
   334  add0 201e94             	jsr getpath
   335  add3 224c401e           	jsl SW_SL1			; the rest of the arguments
   336  add7 a90a00             	lda #$0a			; GET_FILE_INFO: SND or BIN?
   337  adda 8f000f00           	sta+3 FT
   338  adde 20eb97             	jsr fi_sa1
   339  ade1 a20100             	ldx #1
   340  ade4 20b392             	jsr put24
   341  ade7 a9c400             	lda #$c4
   342  adea 207792             	jsr mli
   343  aded f003               	beq +
   344  adef 4cc092             	jmp ferr
   345  adf2 af050f00           +	lda+3 FT+5
   346  adf6 29ff00             	and #$00ff
   347  adf9 c9d800             	cmp #$d8
   348  adfc f00b               	beq +
   349  adfe c90600             	cmp #$06
   350  ae01 f006               	beq +
   351  ae03 a922004c691f       	+ERROR E_BM
   352  ae09 20eb97             +	jsr fi_sa1
   353  ae0c 2074a5             	jsr lsopen
   354  ae0f f003               	beq +
   355  ae11 4cc092             	jmp ferr
   356  ae14 a514               +	lda d5
   357  ae16 a0f907e2209738c2...	+STDB D_LSREF			; (an error now closes it)
   358  ae1f a90200             	lda #2				; GET_EOF: its length -> D4
   359  ae22 8f000f00           	sta+3 FT
   360  ae26 a514               	lda d5
   361  ae28 e220               	+A8
   362  ae2a 8f010f00           	sta+3 FT+1
   363  ae2e c220               	+A16
   364  ae30 a9d100             	lda #$d1
   365  ae33 207792             	jsr mli
   366  ae36 f003               	beq +
   367  ae38 4cc092             	jmp ferr
   368  ae3b af020f00           +	lda+3 FT+2
   369  ae3f 8510               	sta d4
   370  ae41 af040f00           	lda+3 FT+4
   371  ae45 29ff00             	and #$00ff
   372  ae48 8512               	sta d4+2
   373  ae4a 2250401e           	jsl SW_SL2			; -> A2 = where it goes
   374  ae4e a90000             	lda #0
   375  ae51 a0f907e2209738c2...	+STDB D_LSREF			; (lsxfer closes it)
   376  ae5a a9ca00             	lda #$ca			; READ
   377  ae5d 20a8a5             	jsr lsxfer
   378  ae60 f003               	beq +
   379  ae62 4cc092             	jmp ferr
   380  ae65 2254401e           +	jsl SW_SL3			; the sound from it
   381  ae69 3b                 	tsc
   382  ae6a 18                 	clc
   383  ae6b 694200             	adc #66
   384  ae6e 1b                 	tcs
   385  ae6f 60                 	rts
   386                          
   387                          ; SAVESOUND path$, n (as st_save: 132 bytes, SAVETEMP's path, the path)
   388                          sx_ssave:
   389  ae70 3b                 	tsc
   390  ae71 38                 	sec
   391  ae72 e98400             	sbc #132
   392  ae75 1b                 	tcs
   393  ae76 20eb97             	jsr fi_sa1
   394  ae79 20089f             	jsr sv_a1p
   395  ae7c 201e94             	jsr getpath
   396  ae7f 2258401e           	jsl SW_SSAVE			; the file at D_STRTOP, D4 long
   397  ae83 a9d800851ca90000...	+LDI32 $d8,d7			; SND
   398  ae8d 4c9b9d             	jmp savecommon
   399                          
   400                          ; FRE(D1), D1 = 1-5 -> D0:D1 (0 without the worker)
   401                          sx_fre:
   402  ae90 2009ab             	jsr sx_there
   403  ae93 d005               	bne +
   404  ae95 225c401e           	jsl SW_FRE
   405  ae99 60                 	rts
   406  ae9a 64006402           +	+CLR32 d0
   407  ae9e 64046406           	+CLR32 d1
   408  aea2 60                 	rts
   409                          
   410                          ; ---- the sound's hooks (docs/basic-sound.md). They keep the pseudo registers, and work
   411                          ; without the worker
   412                          
   413                          ; every voice stops
   414                          sx_sndoff:
   415  aea3 e220               	+A8
   416  aea5 a900               	lda #0
   417  aea7 8f12fd1b           	sta IO_SND_ALLOFF
   418  aeab c220               	+A16
   419  aead 60                 	rts
   420                          
   421                          ; a program stopped (END, its end, an error): every voice stops, and an ON SOUND handler
   422                          ; that was running is over
   423                          sx_halt:
   424  aeae 20a3ae             	jsr sx_sndoff
   425  aeb1 a07307e220a90097...	+CLRDB D_SNDIN
   426  aebc 60                 	rts
   427                          
   428                          ; RUN, NEW, CLEAR: every voice stops, ON SOUND off
   429                          sx_sndclear:
   430  aebd 20aeae             	jsr sx_halt
   431  aec0 a07207e220a90097...	+CLRDB D_SNDF
   432  aecb a9ffff             	lda #$ffff
   433  aece a070079738         	+STD D_SNDV
   434                          	; fall into sx_mask0
   435                          ; no end of sound events (the voices' mask bits clear, the waiting ones taken)
   436                          sx_mask0:
   437  aed3 a90000             	lda #0
   438  aed6 8003               	bra sx_mask
   439                          ; every voice's end an event
   440                          sx_mask1:
   441  aed8 a9ffff             	lda #$ffff
   442                          sx_mask:
   443  aedb e220               	+A8
   444  aedd 8f1cfd1b           	sta IO_SND_IMASK
   445  aee1 8f1dfd1b           	sta IO_SND_IMASK+1
   446  aee5 8f1efd1b           	sta IO_SND_IMASK+2
   447  aee9 8f1ffd1b           	sta IO_SND_IMASK+3
   448  aeed a22800             	ldx #40				; (at most 32 waiting)
   449  aef0 af1afd1b           -	lda IO_SND_STROBE
   450  aef4 1009               	bpl +
   451  aef6 a900               	lda #0
   452  aef8 8f1afd1b           	sta IO_SND_STROBE
   453  aefc ca                 	dex
   454  aefd d0f1               	bne -
   455  aeff c220               +	+A16
   456  af01 60                 	rts
   457                          
   458                          ; between statements, with ON SOUND set: a voice ended by itself? Then GOSUB the handler
   459                          ; (unless one is running), returning to this statement (A5). Only in a program
   460                          sx_poll:
   461  af02 a07307b73829ff00   	+LDDB D_SNDIN
   462  af0a d060               	bne @r
   463  af0c e220               	+A8
   464  af0e af1afd1b           	lda IO_SND_STROBE
   465  af12 c220               	+A16
   466  af14 298000             	and #$0080
   467  af17 f053               	beq @r
   468  af19 a02800b7388520c8...	+LDD32 D_CURLIN,a0
   469  af26 20111a             	jsr tk_lnum
   470  af29 f041               	beq @r
   471  af2b e220               	+A8
   472  af2d af1bfd1b           	lda IO_SND_SOURCE
   473  af31 c220               	+A16
   474  af33 29ff00             	and #$00ff
   475  af36 a070079738         	+STD D_SNDV
   476  af3b e220               	+A8
   477  af3d a900               	lda #0
   478  af3f 8f1afd1b           	sta IO_SND_STROBE		; (taken: the next waiting one shows)
   479  af43 c220               	+A16
   480  af45 a9ff00             	lda #$ff
   481  af48 a07307e2209738c2...	+STDB D_SNDIN
   482  af51 202129             	jsr gosubframe
   483  af54 a00200             	ldy #FR_KIND			; (RETURN goes back to newstmt, not after_stmt)
   484  af57 a90100             	lda #1
   485  af5a 9720               	sta [a0],y
   486  af5c a06c07b7388500c8...	+LDD32 D_SNDLINE,d0
   487  af69 4c541f             	jmp goline
   488                          @r:
   489  af6c 60                 	rts
   490                          
   491                          ; ON SOUND GOSUB line (0: off). A5 is at SOUND's TK_EXT
   492                          sx_onsound:
   493  af6d 18a5346902008534...	+ADDI32 2,a5
   494  af7c 20ed0f             	jsr peek
   495  af7f a500               	lda d0
   496  af81 29ff00             	and #$00ff
   497  af84 c98c00             	cmp #TK_GOSUB
   498  af87 d039               	bne @sn
   499  af89 e634d002e636       	+INC32 a5
   500  af8f 202e06             	jsr jumpline
   501  af92 a5000502           	+TST32 d0
   502  af96 f01c               	beq @off
   503  af98 a06c07a5009738c8...	+STD32 d0,D_SNDLINE
   504  afa5 a9ff00             	lda #$ff
   505  afa8 a07207e2209738c2...	+STDB D_SNDF
   506  afb1 4cd8ae             	jmp sx_mask1
   507                          @off:
   508  afb4 a07207e220a90097...	+CLRDB D_SNDF
   509  afbf 4cd3ae             	jmp sx_mask0
   510                          @sn:
   511  afc2 a900004c691f       	+ERROR E_SN
   512                          
   513                          ; the worker's calls into this bank
   514                          fx_error = error
   515                          fx_break = do_break
   516                          fx_gargs:
   517  afc8 208845             	jsr gargs
   518  afcb 6b                 	rtl
   519                          fx_gsetup:
   520  afcc 208b46             	jsr gsetup
   521  afcf 6b                 	rtl
   522                          fx_peek:
   523  afd0 20ed0f             	jsr peek
   524  afd3 6b                 	rtl
   525                          fx_evalint:
   526  afd4 20c883             	jsr evalint
   527  afd7 6b                 	rtl
   528                          fx_evaladdr:
   529  afd8 20dd83             	jsr evaladdr
   530  afdb 6b                 	rtl
   531                          fx_evalstr:
   532  afdc 20b783             	jsr evalstr
   533  afdf 6b                 	rtl
   534                          fx_expect:
   535  afe0 20fe0f             	jsr expect
   536  afe3 6b                 	rtl
   537                          fx_setint:
   538  afe4 205f84             	jsr setint
   539  afe7 6b                 	rtl
   540                          fx_stmtend:
   541  afe8 206f94             	jsr stmtend
   542  afeb 6b                 	rtl
   543                          fx_puts:
   544  afec 207f0e             	jsr puts
   545  afef 6b                 	rtl
   546                          fx_putc:
   547  aff0 20960d             	jsr putc
   548  aff3 6b                 	rtl
   549                          fx_lsroom:
   550  aff4 203aa5             	jsr lsroom
   551  aff7 6b                 	rtl
   552                          fx_pint:
   553  aff8 20290f             	jsr pint
   554  affb 6b                 	rtl

; ******** Source: b816.a
    36                          	; the sprites' glue (the sprites are in bank $1E: b816spr.a)
    37                          
    38                          codeend
    39                          !if codeend > $10000 {
    40                          	!error "the code doesn't fit in bank $1D"
    41                          }
