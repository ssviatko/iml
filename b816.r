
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
    64                          MLI_EMAGIC = $1284	; "EDBF" while FILER runs: the filer's E edits in BASIC's
    65                          MLI_EBUF = $1288	; free memory, here,
    66                          MLI_ESIZE = $128c	; this long
    67                          MLI_CATALOG = $1020	; print a catalog: A0 = counted path (0 = the prefix)
    68                          EDVEC = $1028	; the screen editor (docs/editor.md): JMP abs.l, A6 = its table
    69                          MLI_FBUFS = $178000	; the I/O buffers of files #1-#8, 1024 bytes each
    70                          MLI_LSBUF = $17a400	; the I/O buffer of LOAD and SAVE
    71                          MLI_LTBUF = $17a800	; LOADTEXT: a line of the file (2048 bytes)
    72                          LTMAX = 2047	; (the longest line LOADTEXT takes)
    73                          BASTOP = MLI_FBUFS	; BASIC's memory (blocks, packs, listings) ends here: the
    74                          					; file, filer and LOAD/SAVE buffers are above it
    75                          
    76                          FP_INIT = IO+$40	; FP commands: bit 6 = 0 FACC / 1 FARG, $20 = 80 bit
    77                          FP_MUL = IO+$42
    78                          FP_DIV = IO+$43
    79                          FP_ADD = IO+$44
    80                          FP_SUB = IO+$45
    81                          FP_LN = IO+$46
    82                          FP_ILOAD = IO+$47
    83                          FP_EXP = IO+$49
    84                          FP_SIN = IO+$4a
    85                          FP_COS = IO+$4b
    86                          FP_TAN = IO+$4c
    87                          FP_ATN = IO+$4d
    88                          FP_POW = IO+$4e
    89                          FP_CMP = IO+$4f
    90                          FP_FROMA = IO+$50
    91                          FP_TOA = IO+$51
    92                          FP_FUNC = IO+$52	; low bits: 0 log10 1 sqrt 2 abs 3 neg 4 floor 5 ceil 6 trunc 7 round 8 asin 9 acos
    93                          FP_CLASS = IO+$53	; FPCOND: 1 zero, 2 negative, $10 NaN, $20 infinite
    94                          FP_ISAVEC = IO+$54	; to FPINT, FPCOND $20 if out of range
    95                          FP_TOAF = IO+$55	; fixed point text, low bits = decimals
    96                          FP_TOAE = IO+$56	; exponent text
    97                          FPCOND = $1bfcbf
    98                          FPASCII = $1bfcc0
    99                          FPINT = $1bfcd8
   100                          FPACC = $1bfce0
   101                          FPARG = $1bfcf0
   102                          X = $20	; extended (80 bit) operation on FACC
   103                          XA = $60	; extended operation on FARG
   104                          
   105                          BRKKEY = 26	; Ctrl-Z stops a program (Ctrl-C belongs to tconsole)
   106                          DEF_LOMEM = $10000
   107                          DEF_HIMEM = $16ffff
   108                          RAMTOP = $180000	; video memory starts here
   109                          X1CEND = $200000	; the end of memory (UNPACK can read the ROM too)
   110                          
   111                          ; ---------------------------------------------------------------- internal variables (at LOMEM, A6)
   112                          
   113                          D_MAGIC = 0
   114                          D_LOMEM = 4	; where this block was set up (checked by the warm start)
   115                          D_HIMEM = 8	; HIMEM as given (last usable byte)
   116                          D_MEMTOP = 12	; HIMEM+1, even: the variable table grows down from here
   117                          D_PRGEND = 16	; the zero word that ends the program
   118                          D_VARBOT = 20	; bottom of the variable table
   119                          D_STRBOT = 24	; string heap: start
   120                          D_STRTOP = 28	; string heap: next free byte
   121                          D_TMPPTR = 32	; temporary strings: grow down from VARBOT, reset every statement
   122                          D_GARBAGE = 36	; bytes of dead strings in the heap
   123                          D_CURLIN = 40	; line being run (D_DIRBUF for a direct command)
   124                          D_STMT = 44	; start of the statement being run
   125                          D_CSP = 48	; control stack pointer (grows down)
   126                          D_DATLIN = 52	; READ position: line,
   127                          D_DATPTR = 56	; and text pointer
   128                          D_CONTLIN = 60	; CONT: line,
   129                          D_CONTPTR = 64	; and text pointer (0 = can't continue)
   130                          D_GCROOT = 68	; garbage collection: one more string pointer to update
   131                          D_FORVAR = 72	; FOR: variable address
   132                          D_INSAVE = 76	; INPUT: start of the statement, to redo it
   133                          D_SWDEFP = 80	; SWITCH: DEFAULT text pointer (0 = none),
   134                          D_SWDEFL = 84	; and line
   135                          D_SLIF = 88	; .b running the THEN part of a one line IF
   136                          D_TRACE = 89	; .b TRON
   137                          D_DATIN = 90	; .b READ: 0 = find a DATA statement, 1 = at its first item, 2 = after an item
   138                          D_FORKIND = 92	; .w FOR: variable kind
   139                          D_NAMELEN = 94	; .w name just parsed
   140                          D_NAME = 96	; 32 bytes
   141                          D_VA = 128	; value accumulator (16 bytes)
   142                          D_VB = 144	; left operand
   143                          D_VC = 160	; scratch value
   144                          D_VZERO = 176	; 16 zero bytes: the value of a missing array element
   145                          D_SWVAL = 192	; SWITCH value
   146                          D_FORLIM = 208	; FOR limit
   147                          D_FORSTEP = 224	; FOR step
   148                          D_WORK = 240	; 8 bytes
   149                          D_NUMBUF = 256	; 64 bytes: number to text
   150                          D_SCRATCH = 320	; 64 bytes: text to number
   151                          D_WORD = 384	; 64 bytes: keyword being crunched
   152                          D_GARG = 448	; 8 longs: graphics statement arguments
   153                          D_GCNT = 480	; .w how many
   154                          D_GRCOLOR = 482	; .w GRCOLOR
   155                          D_GW = 484	; .w screen width in pixels
   156                          D_GH = 486	; .w height
   157                          D_GROW = 488	; .w bytes per row
   158                          D_GDEEP = 490	; .b 1 = 4096 colors (2 bytes per pixel)
   159                          D_SPRAREA = 492	; the sprite area: its start,
   160                          D_SPRLEN = 496	; and length
   161                          D_PMLO = 500	; ?Protected memory: what's in the way, from,
   162                          D_PMHI = 504	; to,
   163                          D_PMWHAT = 508	; and its name
   164                          D_INBUF = 512	; 256 bytes: input line
   165                          D_ONERR = 1800	; ON ERROR GOTO line
   166                          D_ERRLIN = 1804	; the line (pointer) of the last trapped error
   167                          D_ERRSTMT = 1808	; and its statement
   168                          D_FNFRAME = 1812	; the innermost FN call's parameters (0 = none)
   169                          D_UFMT = 1816	; PRINT USING: the format,
   170                          D_UFLEN = 1820	; its length,
   171                          D_UPOS = 1824	; where we are in it
   172                          D_ERRNUM = 1828	; ERR
   173                          D_ERRLINE = 1832	; ERL
   174                          D_ERRCODE = 1836	; .w the error (our number)
   175                          D_ONERRF = 1838	; .b ON ERROR is set
   176                          D_INERR = 1839	; .b running an error handler
   177                          D_UNL = 1840	; .b PRINT USING: no new line at the end
   178                          D_UTYPE = 1841	; .b field: 1 number, 2 !, 3 \ \, 4 &
   179                          D_UBEF = 1842	; .w positions before the point
   180                          D_UDIG = 1844	; .w # positions before the point
   181                          D_UDEC = 1846	; .w digits after the point
   182                          D_UPT = 1848	; .b there is a point
   183                          D_UCOMMA = 1849	; .b commas
   184                          D_UPLUS = 1850	; .b leading +
   185                          D_UTRAIL = 1851	; .b trailing sign: 1 -, 2 +
   186                          D_USTAR = 1852	; .b ** fill
   187                          D_UDOLLAR = 1853	; .b $
   188                          D_UEXP = 1854	; .b ^^^^
   189                          D_UWID = 1856	; .w \ \ width
   190                          D_RNEW = 1860	; RENUM: new first number,
   191                          D_RFROM = 1864	; from this old line,
   192                          D_RSTEP = 1868	; step
   193                          D_LBLCNT = 1872	; .w labels in the cache
   194                          D_LBLOK = 1874	; .b 0 = no cache, 1 = all labels in it, 2 = too many for it
   195                          D_STMTSP = 1876	; the stack pointer each statement starts with
   196                          D_TMPBASE = 1880	; temporary strings start here (0 = at VARBOT)
   197                          D_GCFLOOR = 1884	; garbage collection leaves the heap below this alone (0 = none)
   198                          D_CALLFR = 1888	; the innermost multi-line FN/PROC call's frame (0 = none)
   199                          D_PGROW = 1892	; .w HELP's pager: rows since the last pause
   200                          D_GRAD = 1894	; .b drawing a gradient: pset works out each pixel's color
   201                          D_GDX = 1896	; gradient: the change along x (fixed point, 4096 = 1)
   202                          D_GDY = 1898	; .w and along y
   203                          D_GMIN = 1924	; the value at the start color (64 bits)
   204                          D_GRANGE = 1932	; from there to the end color (64 bits)
   205                          D_ECX = 1940	; big ellipses: the middle x (a float, 10 bytes),
   206                          D_ECY = 1952	; the middle y,
   207                          D_EA = 1964	; half the width,
   208                          D_EB = 1976	; half the height,
   209                          D_ET = 1988	; and a scratch value
   210                          D_OUTPTR = 2000	; when not 0, putc writes here instead (MLIST)
   211                          D_INGP = 2004	; INGEST: where it is in the text,
   212                          D_INGN = 2008	; lines taken in,
   213                          D_INGL = 2012	; and the text line it's on
   214                          D_FREF = 2016	; 8 bytes: files #1-#8: the ProDOS ref_num (0 = not open)
   215                          D_FMODE = 2024	; 8 bytes: 0 closed, 1 INPUT, 2 OUTPUT or APPEND; bit 7 (INPUT):
   216                          					; the last line ended with a CR (a LF next is skipped)
   217                          D_FCOL = 2032	; 8 bytes: the column PRINT # is at in each file (stops at 255)
   218                          D_FOUT = 2040	; .b putc writes to this file (1-8; PRINT #, WRITE #), 0 = screen
   219                          D_LSREF = 2041	; .b LOADTEXT's file (its ref_num) while it reads it, else 0
   220                          D_EDP = 2042	; EDIT: where it is in the edited text (0 = not taking it in)
   221                          D_PMSND = 2046	; .w ?Protected memory by a sound: its number
   222                          D_SNDLINE = 1900	; ON SOUND GOSUB: the line,
   223                          D_SNDV = 1904	; .w the voice whose end called it (-1: none yet; VOICEEND),
   224                          D_SNDF = 1906	; .b ON SOUND is set,
   225                          D_SNDIN = 1907	; .b its handler is running (no other event until it RETURNs)
   226                          D_GSHIFT = 1908	; .w shift that brings the range under 65536
   227                          D_GRNG16 = 1910	; .w the range shifted
   228                          D_GC1 = 1912	; 3 bytes: the start color's red, green, blue
   229                          D_GDR = 1916	; .w end - start: red
   230                          D_GDG = 1918	; .w green
   231                          D_GDB = 1920	; .w blue
   232                          D_NODITHER = 1922	; .b DITHER 0 (zero, the start: gradients are dithered)
   233                          D_CRUNCH = 768	; 512 bytes: crunched program line
   234                          D_DIRBUF = 1280	; a direct command as a line: length, $ffff, text, then a zero word
   235                          D_CSTBOT = 2048	; control stack
   236                          D_CSTTOP = 10240
   237                          D_LBLTAB = 10240	; label cache: LBLMAX entries of LB_SIZE
   238                          D_SIZE = 16384	; the program starts here
   239                          
   240                          ; label cache entries (built when a label is first looked up, dropped when the program
   241                          ; or the variables are cleared)
   242                          LB_NAME = 0	; the name, in the program text (after the *)
   243                          LB_LINE = 4	; the line it starts
   244                          LB_HASH = 8	; .w
   245                          LB_LEN = 10	; .w
   246                          LB_SIZE = 12
   247                          LBLMAX = (D_SIZE-D_LBLTAB)/LB_SIZE
   248                          
   249                          MAXLINE = 500	; crunched line length limit
   250                          
   251                          ; an FN call's parameters, on the stack: entries are laid out like variables
   252                          FN_PREV = 0	; the call outside this one
   253                          FN_CNT = 4	; .w parameters
   254                          FN_KIND = 6	; .w the function's kind
   255                          FN_CALLER = 8	; the caller's text pointer
   256                          FN_EXPR = 12	; the definition's expression
   257                          FN_ENT = 16
   258                          FN_ESIZE = 56	; size.l, kind.b, namelen.b, name (32), data (16)
   259                          FN_MAX = 8
   260                          FN_SIZE = FN_ENT+FN_MAX*FN_ESIZE
   261                          
   262                          ; a program line: length.w (whole line, even), number.l, the crunched text, a zero
   263                          LNUM = 2	; offset of the line number
   264                          LH = 6	; offset of the text
   265                          DIRECT = $ffffffff	; the line number of a direct command
   266                          
   267                          ; values: a 16 byte block. +0 type.w, +4 data: int64 (hi.l, lo.l), 80 bit float (Intel
   268                          ; byte order, 10 bytes), or string (pointer.l, length.l)
   269                          T_INT = 1
   270                          T_FLT = 2
   271                          T_STR = 3
   272                          
   273                          ; variable kinds (the suffix): %, &, none, $. Bit 7 set = array
   274                          K_INT = 1	; 32 bit integer (4 bytes)
   275                          K_LONG = 2	; 64 bit integer (8 bytes)
   276                          K_FLT = 3	; 80 bit float (10 bytes)
   277                          K_STR = 4	; string descriptor: pointer.l, length.l (8 bytes)
   278                          
   279                          ; variable table entry: size.l, kind.b, namelen.b, name (padded to even), data
   280                          ; array data: ndims.w, count.l * ndims, elements
   281                          ; string heap block: owner.l (the descriptor), length.l, the characters (padded to even)
   282                          
   283                          ; control stack frames
   284                          FRAME = 52
   285                          F_FOR = 1
   286                          F_GOSUB = 2
   287                          F_WHILE = 3
   288                          F_REPEAT = 4
   289                          F_CALL = 5	; a multi-line FN/PROC is running (RETURN, NEXT, FOR stop here)
   290                          FR_TYPE = 0	; .w
   291                          FR_KIND = 2	; .w FOR: variable kind
   292                          FR_VAR = 4	; FOR: variable address
   293                          FR_LINE = 8
   294                          FR_TEXT = 12
   295                          FR_LIMIT = 16	; FOR: limit value (16)
   296                          FR_STEP = 32	; FOR: step value (16)
   297                          FR_SLIF = 48	; .b
   298                          
   299                          ; operators for binop
   300                          OP_ADD = 1
   301                          OP_SUB = 2
   302                          OP_MUL = 3
   303                          OP_DIV = 4
   304                          OP_IDIV = 5
   305                          OP_MOD = 6
   306                          OP_POW = 7
   307                          OP_AND = 8
   308                          OP_OR = 9
   309                          OP_XOR = 10
   310                          OP_REL = 16	; relational: OP_REL + mask of 1 = equal, 2 = less, 4 = greater
   311                          OP_EQ = OP_REL+1
   312                          OP_LT = OP_REL+2
   313                          OP_LE = OP_REL+3
   314                          OP_GT = OP_REL+4
   315                          OP_GE = OP_REL+5
   316                          OP_NE = OP_REL+6
   317                          
   318                          ; error numbers (index into errmsgs)
   319                          E_SN = 0	; syntax
   320                          E_OM = 1	; out of memory
   321                          E_US = 2	; undefined statement (line)
   322                          E_TM = 3	; type mismatch
   323                          E_OV = 4	; overflow
   324                          E_DZ = 5	; division by zero
   325                          E_FC = 6	; illegal function call
   326                          E_NF = 7	; NEXT without FOR
   327                          E_RG = 8	; RETURN without GOSUB
   328                          E_OD = 9	; out of data
   329                          E_BS = 10	; bad subscript
   330                          E_DD = 11	; redimensioned array
   331                          E_LS = 12	; string too long
   332                          E_CN = 13	; can't continue
   333                          E_ST = 14	; formula too complex
   334                          E_WW = 15	; WEND without WHILE
   335                          E_UR = 16	; UNTIL without REPEAT
   336                          E_WH = 17	; WHILE without WEND
   337                          E_IF = 18	; IF without ENDIF
   338                          E_SW = 19	; SWITCH without ENDSWITCH
   339                          E_LL = 20	; line too long
   340                          E_UF = 21	; undefined function
   341                          E_RW = 22	; RESUME without error
   342                          E_UP = 23	; unprintable error (ERROR n with a number BASIC doesn't use)
   343                          E_ID = 24	; illegal direct
   344                          E_UL = 25	; undefined label
   345                          E_AN = 26	; array not dimensioned
   346                          E_DF = 27	; DEF without END FN/END PROC
   347                          E_EF = 28	; END FN without RETURN
   348                          E_EP = 29	; END PROC without PROC
   349                          E_NP = 30	; not a packed program (or a damaged one)
   350                          E_PV = 31	; packed by a different version of BASIC
   351                          E_BN = 32	; bad file number (not 1-8, or not open)
   352                          E_FNF = 33	; file not found
   353                          E_BM = 34	; bad file mode (INPUT # from an output file, ...)
   354                          E_AO = 35	; file already open
   355                          E_IO = 36	; device I/O error (and any other ProDOS error)
   356                          E_FE = 37	; file already exists
   357                          E_DK = 38	; disk full
   358                          E_IE = 39	; input past end
   359                          E_NM = 40	; bad file name
   360                          E_TF = 41	; too many files
   361                          E_DU = 42	; device unavailable
   362                          E_PD = 43	; permission denied
   363                          E_PN = 44	; path not found
   364                          E_PM = 45	; protected memory (D_PMWHAT, D_PMLO, D_PMHI say what)
   365                          E_LAST = 45	; the last error number
   366                          
   367                          ; ---------------------------------------------------------------- tokens
   368                          
   369                          TK_END = $80	; statements, in the order of stmttab
   370                          TK_FOR = $81
   371                          TK_NEXT = $82
   372                          TK_DATA = $83
   373                          TK_INPUT = $84
   374                          TK_DIM = $85
   375                          TK_READ = $86
   376                          TK_LET = $87
   377                          TK_GOTO = $88
   378                          TK_RUN = $89
   379                          TK_IF = $8a
   380                          TK_RESTORE = $8b
   381                          TK_GOSUB = $8c
   382                          TK_RETURN = $8d
   383                          TK_REM = $8e
   384                          TK_STOP = $8f
   385                          TK_ON = $90
   386                          TK_POKE = $91
   387                          TK_PRINT = $92
   388                          TK_CONT = $93
   389                          TK_LIST = $94
   390                          TK_CLEAR = $95
   391                          TK_NEW = $96
   392                          TK_CLS = $97
   393                          TK_LOCATE = $98
   394                          TK_COLOR = $99
   395                          TK_WHILE = $9a
   396                          TK_WEND = $9b
   397                          TK_REPEAT = $9c
   398                          TK_UNTIL = $9d
   399                          TK_SWITCH = $9e
   400                          TK_CASE = $9f
   401                          TK_DEFAULT = $a0
   402                          TK_ENDSWITCH = $a1
   403                          TK_ELSE = $a2
   404                          TK_ENDIF = $a3
   405                          TK_CALL = $a4
   406                          TK_MONITOR = $a5
   407                          TK_BYE = $a6
   408                          TK_DELETE = $a7
   409                          TK_RANDOMIZE = $a8
   410                          TK_TRON = $a9
   411                          TK_TROFF = $aa
   412                          TK_LINE = $ab
   413                          TK_APOS = $ac	; ' (a REM)
   414                          TK_LOMEM = $ad
   415                          TK_HIMEM = $ae
   416                          TK_GR = $af
   417                          TK_TEXT = $b0
   418                          TK_GRCLS = $b1
   419                          TK_PLOT = $b2
   420                          TK_GRCOLOR = $b3
   421                          TK_RECTANGLE = $b4
   422                          TK_CIRCLE = $b5
   423                          TK_FILLRECT = $b6
   424                          TK_FILLCIRCLE = $b7
   425                          TK_DEF = $b8
   426                          TK_SWAP = $b9
   427                          TK_RENUM = $ba
   428                          TK_RESUME = $bb
   429                          TK_ERROR = $bc
   430                          TK_ELSEIF = $bd
   431                          TK_LABELS = $be
   432                          TK_ARRAYS = $bf
   433                          TK_PROC = $c0
   434                          TK_LASTST = $c0	; last statement token
   435                          TK_THEN = $c1	; other keywords
   436                          TK_TO = $c2
   437                          TK_STEP = $c3
   438                          TK_AND = $c4
   439                          TK_OR = $c5
   440                          TK_XOR = $c6
   441                          TK_NOT = $c7
   442                          TK_MOD = $c8
   443                          TK_TAB = $c9
   444                          TK_SPC = $ca
   445                          TK_USING = $cb
   446                          TK_FN = $cc
   447                          TK_FIRSTFN = $cd	; functions, in the order of fntab
   448                          TK_EXT = $ff	; a two byte token: $ff, then TX_... (1-32, so it never
   449                          					; looks like another token, a quote, a colon or an end of line)
   450                          TX_TIMEGET = 1	; the statement
   451                          TX_FIRSTFN = 2	; then functions, in the order of fntab2
   452                          TX_LASTFN = 11
   453                          TX_HELP = 12	; a statement
   454                          TX_PACK = 13	; a statement
   455                          TX_UNPACK = 14	; a statement
   456                          TX_GRADRECT = 15	; a statement
   457                          TX_GRADCIRCLE = 16	; a statement
   458                          TX_DITHER = 17	; a statement
   459                          TX_DRAWTEXT = 18	; a statement
   460                          TX_TEXTWIDTH = 19	; a function
   461                          TX_MLIST = 20	; a statement
   462                          TX_INGEST = 21	; a statement
   463                          TX_OPEN = 22	; statements: files (OPEN ... RMDIR, in the order of fsttab)
   464                          TX_CLOSE = 23
   465                          TX_WRITE = 24
   466                          TX_KILL = 25
   467                          TX_NAME = 26
   468                          TX_PREFIX = 27
   469                          TX_CATALOG = 28
   470                          TX_FILER = 29
   471                          TX_MKDIR = 30
   472                          TX_RMDIR = 31
   473                          TX_SLEEP = 32	; a statement (32: a space, never a quote, colon or token)
   474                          ; the sprites: 33, then 35-54 (34 is a quote: never used, a dummy in kwtab2). Up to 57:
   475                          ; never a quote, a colon, a zero or a token, so the scanners that step over a line byte by
   476                          ; byte (skipstmt and the rest) aren't fooled
   477                          TX_SPRITES = 33	; a statement
   478                          TX_SPRITE = 35	; statements, in the order of sprstab
   479                          TX_LOADSHAPES = 44
   480                          TX_SAVESHAPES = 45
   481                          TX_FRAME = 49
   482                          TX_SHAPESIZE = 50	; functions, in the order of sprftab
   483                          TX_TICKS = 54
   484                          ; the tiles: 55-57, then 59 up (58 is a colon: a dummy in kwtab2). Codes from 59 to 127
   485                          ; are as safe as 35-57: the byte by byte scanners only look for a zero, a quote, a colon
   486                          ; and tokens ($80 up), and look for * and digits only where a statement or a jump target
   487                          ; starts, never right after $FF
   488                          TX_TILES = 55	; statements, in sprstab too
   489                          TX_LOADTILES = 57
   490                          TX_LOADMAP = 62
   491                          TX_SAVEMAP = 63
   492                          TX_TILE = 64	; a statement, and a function: TILE(x, y)
   493                          TX_TILEKEY = 68	; a statement
   494                          TX_TILEAT = 69	; a function
   495                          ; the sound: statements 70-91 (SOUND only in ON SOUND GOSUB), functions 92-97. SOUNDRATE
   496                          ; and VOICEREG are functions too (sprftab at their codes)
   497                          TX_SOUNDS = 70
   498                          TX_LOADSOUND = 71
   499                          TX_SAVESOUND = 72
   500                          TX_SOUNDRATE = 75
   501                          TX_VOICEREG = 86
   502                          TX_SOUND = 91
   503                          TX_SNDLAST = 97	; the last sound token
   504                          TX_TYPE = 98	; a statement (the last two byte token)
   505                          
   506                          ; PACK/UNPACK: a packed program starts with "IMLBPROG", then this (change it whenever
   507                          ; keywords are renumbered, so a pack from an older BASIC isn't misread), the length of
   508                          ; the lines and their checksum, then the lines as they are stored
   509                          PACKVER = 4	; (2: the sprite keywords, 3: the tiles, 4: the sound. Older packs unpack)
   510                          PK_HDR = 20	; header size
   511                          TK_MID = TK_FIRSTFN+27
   512                          TK_ERR = TK_FIRSTFN+38	; (ON ERR GOTO: ON ERROR GOTO, as Applesoft's ONERR)
   513                          TK_EOF = $f7
   514                          TK_LOF = $f8
   515                          TK_SAVE = $f9	; statements after the functions (newstmt checks for them)
   516                          TK_LOAD = $fa
   517                          TK_SAVETEXT = $fb
   518                          TK_LOADTEXT = $fc
   519                          TK_EDIT = $fd
   520                          TK_BEEP = $fe
   521                          TK_LASTFN = $f8
   522                          
   523                          ; the sprites (from the sprites section)
   524                          SPR_AREA = $170000	; the default sprite area
   525                          SPR_LEN = $8000
   526                          SPMAGIC = $53485055	; "SHPU" (SHPS before the tiles, SHPT before the sound: an
   527                          SH_START = 4
   528                          SH_LEN = 8
   529                          SH_FLOOR = 12
   530                          SH_FREE = 16
   531                          SH_RAISE = 20	; .l the floor raised by things at an address (0: not)
   532                          SH_OFREE = 24	; .l SHAPECLEAR: where the used part started before
   533                          SH_TAB = 32
   534                          SH_REC = 34
   535                          SH_DIR = 1168
   536                          SH_LAY = 3216	; the tile layer's parameter block (24 bytes, little endian)
   537                          SH_TCNT = 3240	; .l how many tiles the tile set has (0: no tile set)
   538                          SH_MSZ = 3244	; .l the tile size LOADMAP's file gave (for SAVEMAP), or 0
   539                          SH_SDIR = 3248	; .l the sound directory (0: none yet)
   540                          SH_SIZE = 3252
   541                          NSND = 256	; sounds 0-255: their directory entries (BASIC's byte order)
   542                          SD_ADDR = 0	; .l the first sample (0: no sound)
   543                          SD_LEN = 4	; .l how many samples
   544                          SD_LS = 8	; .l the loop's first sample
   545                          SD_LE = 12	; .l the sample after the loop (0: no loop)
   546                          SD_RATE = 16	; .w samples a second
   547                          SD_AREA = 18	; .b 1: its memory is in the area (it may be reused)
   548                          SD_SIZE = 20
   549                          NSPR = 63
   550                          SR_SIZE = 18
   551                          SPRMAXF = 2+64*(14+2048)	; the biggest sprite table file
   552                          SPRMINF = 2+14+128	; the smallest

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
    35  0192 20b092             	jsr mliclose0			; (files left open before a reset)
    36  0195 20ec0c             	jsr do_new
    37  0198 20bbad             	jsr sx_cold			; (the sprite area empty)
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
    59  01e2 20fda4             	jsr edmemtop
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
   378  0536 4c8a1c             	jmp newstmt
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
   454  0627 a900004c721f       	+ERROR E_SN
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
   498  069b a919004c721f       	+ERROR E_UL
   499                          @sn:
   500  06a1 a900004c721f       	+ERROR E_SN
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
   810  094c 20803a             	jsr vardata			; A1 = ndims.w, counts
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
   835  09a8 20d879             	jsr mul32lo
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
   856  09f7 bda03a             	lda ksize,x
   857  09fa 29ff00             	and #$ff
   858  09fd 8504               	sta d1
   859  09ff 6406               	stz d1+2
   860  0a01 a5188500a51a8502   	+MOV32 d6, d0
   861  0a09 20d879             	jsr mul32lo
   862  0a0c d402d400           	+PUSH32 d0			; (vardata changes D0)
   863  0a10 a51c8520a51e8522   	+MOV32 d7, a0
   864  0a18 20803a             	jsr vardata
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
   889  0a61 20ff1b             	jsr brkkey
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
   948  0b2a 20ff1b             	jsr brkkey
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
  1091  0c71 a901004c721f       	+ERROR E_OM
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
  1167  0d0c 2096ad             	jsr sx_clear			; (the sprites hidden and off)
  1168  0d0f 2070b0             	jsr sx_sndclear			; (the voices stopped, ON SOUND off)
  1169  0d12 201c95             	jsr closeall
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
  1239  0deb 204a95             	jsr fwrite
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
  1358  0ee9 204a95             	jsr fwrite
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
  1378  0f29 20377b             	jsr itoa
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
  1480  1013 a900004c721f       +	+ERROR E_SN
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
    37  113c a914004c721f       +	+ERROR E_LL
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
   287  1350 a20517             	ldx #kwtab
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
   352  13b6 a20517             	ldx #kwtab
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
   395  16ff 5459504500         	!tx "TYPE",0
   396  1704 00                 	!byte 0
   397                          
   398                          ; the keywords in token order (from $80). A word is a keyword only if it matches exactly
   399                          kwtab:
   400  1705 454e4400464f5200...	!tx "END",0,"FOR",0,"NEXT",0,"DATA",0,"INPUT",0,"DIM",0,"READ",0,"LET",0
   401  172a 474f544f0052554e...	!tx "GOTO",0,"RUN",0,"IF",0,"RESTORE",0,"GOSUB",0,"RETURN",0,"REM",0,"STOP",0
   402  1754 4f4e00504f4b4500...	!tx "ON",0,"POKE",0,"PRINT",0,"CONT",0,"LIST",0,"CLEAR",0,"NEW",0,"CLS",0
   403  177a 4c4f434154450043...	!tx "LOCATE",0,"COLOR",0,"WHILE",0,"WEND",0,"REPEAT",0,"UNTIL",0,"SWITCH",0,"CASE",0
   404  17ab 44454641554c5400...	!tx "DEFAULT",0,"ENDSWITCH",0,"ELSE",0,"ENDIF",0,"CALL",0,"MONITOR",0,"BYE",0,"DELETE",0
   405  17e0 52414e444f4d495a...	!tx "RANDOMIZE",0,"TRON",0,"TROFF",0,"LINE",0,"'",0,"LOMEM",0,"HIMEM",0
   406  1808 4752005445585400...	!tx "GR",0,"TEXT",0,"GRCLS",0,"PLOT",0,"GRCOLOR",0,"RECTANGLE",0,"CIRCLE",0
   407  1834 46494c4c52454354...	!tx "FILLRECTANGLE",0,"FILLCIRCLE",0
   408  184d 4445460053574150...	!tx "DEF",0,"SWAP",0,"RENUM",0,"RESUME",0,"ERROR",0,"ELSEIF",0,"LABELS",0,"ARRAYS",0,"PROC",0
   409                          	; $c1
   410  1883 5448454e00544f00...	!tx "THEN",0,"TO",0,"STEP",0,"AND",0,"OR",0,"XOR",0,"NOT",0,"MOD",0,"TAB",0,"SPC",0
   411  18ab 5553494e4700464e...	!tx "USING",0,"FN",0
   412                          	; $cd: functions
   413  18b4 53474e00494e5400...	!tx "SGN",0,"INT",0,"FIX",0,"ABS",0,"SQR",0,"RND",0,"LOG",0,"LN",0
   414  18d3 4c4f473130004558...	!tx "LOG10",0,"EXP",0,"SIN",0,"COS",0,"TAN",0,"ATN",0,"ASN",0,"ACS",0
   415  18f5 504900524f4f5400...	!tx "PI",0,"ROOT",0,"PEEK",0,"FRE",0,"LEN",0,"ASC",0,"VAL",0,"CHR$",0
   416  1917 53545224004c4546...	!tx "STR$",0,"LEFT$",0,"RIGHT$",0,"MID$",0,"HEX$",0,"DEC",0,"INSTR",0
   417  193d 535452494e472400...	!tx "STRING$",0,"SPACE$",0,"UCASE$",0,"LCASE$",0,"INKEY$",0,"POS",0,"CINT",0
   418  196a 4552520045524c00...	!tx "ERR",0,"ERL",0,"RNDBYTE",0,"IRND",0,"EOF",0,"LOF",0,"SAVE",0,"LOAD",0,"SAVETEXT",0,"LOADTEXT",0,"EDIT",0,"BEEP",0
   419  19ad 00                 	!byte 0
   420                          
   421                          ; ---------------------------------------------------------------- LIST, DELETE
   422                          
   423                          ; parse a line range at A5: [n][-[m]] -> D6 = from, D7 = to. D5 = 1 if anything was given
   424                          range:
   425  19ae 6418641a           	+CLR32 d6
   426  19b2 a9feff851ca9ffff...	+LDI32 DIRECT-1,d7
   427  19bc 64146416           	+CLR32 d5
   428  19c0 20ed0f             	jsr peek
   429  19c3 203310             	jsr isdigit
   430  19c6 b01b               	bcs @dash
   431  19c8 20b505             	jsr linenum
   432  19cb a5008518a502851a   	+MOV32 d0,d6
   433  19d3 a500851ca502851e   	+MOV32 d0,d7
   434  19db a90100             	lda #1
   435  19de 8514               	sta d5
   436  19e0 20ed0f             	jsr peek
   437                          @dash:
   438  19e3 a500               	lda d0
   439  19e5 29ff00             	and #$00ff
   440  19e8 c92d00             	cmp #'-'
   441  19eb d028               	bne @r
   442  19ed e634d002e636       	+INC32 a5
   443  19f3 a90100             	lda #1
   444  19f6 8514               	sta d5
   445  19f8 a9feff851ca9ffff...	+LDI32 DIRECT-1,d7
   446  1a02 20ed0f             	jsr peek
   447  1a05 203310             	jsr isdigit
   448  1a08 b00b               	bcs @r
   449  1a0a 20b505             	jsr linenum
   450  1a0d a500851ca502851e   	+MOV32 d0,d7
   451                          @r:
   452  1a15 60                 	rts
   453                          
   454                          ; d0:d1 = 0:the number of line A0. Z set if it's DIRECT (a direct command)
   455                          tk_lnum:
   456  1a16 6400               	stz d0
   457  1a18 6402               	stz d0+2
   458  1a1a a00200             	ldy #LNUM
   459  1a1d b720               	lda [a0],y
   460  1a1f 8504               	sta d1
   461  1a21 c8                 	iny
   462  1a22 c8                 	iny
   463  1a23 b720               	lda [a0],y
   464  1a25 8506               	sta d1+2
   465  1a27 2504               	and d1
   466  1a29 c9ffff             	cmp #$ffff
   467  1a2c 60                 	rts
   468                          
   469                          ; A0 = the next line (A0 + its length). A = the next line's length, Z set if it's the end
   470                          tk_nxl:
   471  1a2d 18                 	clc
   472  1a2e a720               	lda [a0]
   473  1a30 6520               	adc a0
   474  1a32 8520               	sta a0
   475  1a34 a522               	lda a0+2
   476  1a36 690000             	adc #0
   477  1a39 8522               	sta a0+2
   478  1a3b a720               	lda [a0]
   479  1a3d 60                 	rts
   480                          
   481                          st_list:
   482  1a3e 20ae19             	jsr range
   483  1a41 a5188500a51a8502   	+MOV32 d6,d0
   484  1a49 203e0b             	jsr findline
   485  1a4c 2032ab             	jsr pgstart
   486                          @l:
   487  1a4f a720               	lda [a0]
   488  1a51 f054               	beq @done
   489  1a53 20161a             	jsr tk_lnum
   490  1a56 a51ec506d004a51c...	+CMP32 d1,d7			; past the end of the range?
   491  1a60 9045               	bcc @done
   492  1a62 207b1b             	jsr listline
   493  1a65 20aa1a             	jsr linelen			; the rows it took (a long line wraps)
   494  1a68 a25000             	ldx #80
   495  1a6b af20fc1b           	lda IO_VIDMODE
   496  1a6f 29ff00             	and #$00ff
   497  1a72 c90900             	cmp #9
   498  1a75 f003               	beq +
   499  1a77 a22800             	ldx #40
   500  1a7a 8640               +	stx t0
   501  1a7c a20100             	ldx #1
   502  1a7f a500               	lda d0
   503  1a81 c540               -	cmp t0
   504  1a83 9005               	bcc +
   505  1a85 e540               	sbc t0
   506  1a87 e8                 	inx
   507  1a88 80f7               	bra -
   508  1a8a 8600               +	stx d0
   509  1a8c 6402               	stz d0+2
   510  1a8e d422d420           	+PUSH32 a0
   511  1a92 202aac             	jsr pgrows			; a full screen: wait for space
   512  1a95 688520688522       	+POP32 a0
   513  1a9b a500               	lda d0				; (-1: stop)
   514  1a9d 3008               	bmi @done
   515  1a9f 202d1a             	jsr tk_nxl
   516  1aa2 20ff1b             	jsr brkkey
   517  1aa5 f0a8               	beq @l
   518                          @done:
   519  1aa7 4c9104             	jmp ready
   520                          
   521                          ; how many characters LIST prints for line A0 -> D0. keeps everything else
   522                          linelen:
   523  1aaa d406d404           	+PUSH32 d1
   524  1aae d40ad408           	+PUSH32 d2
   525  1ab2 d40ed40c           	+PUSH32 d3
   526  1ab6 d422d420           	+PUSH32 a0
   527  1aba d42ad428           	+PUSH32 a2
   528  1abe a5208528a522852a   	+MOV32 a0,a2
   529  1ac6 20161a             	jsr tk_lnum
   530  1ac9 20377b             	jsr itoa			; the number
   531  1acc a90100             	lda #1				; and the space after it
   532  1acf 850c               	sta d3
   533  1ad1 a00000             	ldy #0
   534                          @n:
   535  1ad4 b720               	lda [a0],y
   536  1ad6 29ff00             	and #$00ff
   537  1ad9 f005               	beq @t
   538  1adb e60c               	inc d3
   539  1add c8                 	iny
   540  1ade 80f4               	bra @n
   541                          @t:
   542  1ae0 a90600             	lda #LH
   543  1ae3 8544               	sta t1
   544  1ae5 6408               	stz d2				; in quotes
   545  1ae7 6404               	stz d1				; the last keyword
   546                          @l:
   547  1ae9 a444               	ldy t1
   548  1aeb b728               	lda [a2],y
   549  1aed 29ff00             	and #$00ff
   550  1af0 f064               	beq @e
   551  1af2 e644               	inc t1
   552  1af4 c92200             	cmp #'"'
   553  1af7 d009               	bne @q
   554  1af9 48                 	pha
   555  1afa a508               	lda d2
   556  1afc 49ff00             	eor #$00ff
   557  1aff 8508               	sta d2
   558  1b01 68                 	pla
   559                          @q:
   560  1b02 a608               	ldx d2
   561  1b04 d04c               	bne @one
   562  1b06 c98000             	cmp #$80
   563  1b09 9047               	bcc @one
   564  1b0b c9ff00             	cmp #TK_EXT
   565  1b0e d00f               	bne @kw
   566  1b10 a444               	ldy t1
   567  1b12 b728               	lda [a2],y
   568  1b14 e644               	inc t1
   569  1b16 29ff00             	and #$00ff
   570  1b19 3a                 	dec
   571  1b1a a2dc13             	ldx #kwtab2
   572  1b1d 8008               	bra @kn
   573                          @kw:
   574  1b1f 8504               	sta d1
   575  1b21 297f00             	and #$007f
   576  1b24 a20517             	ldx #kwtab
   577                          @kn:
   578  1b27 20a113             	jsr tk_nth
   579                          @kl:
   580  1b2a bd0000             	lda+2 0,x
   581  1b2d e8                 	inx
   582  1b2e 29ff00             	and #$00ff
   583  1b31 f004               	beq @kd
   584  1b33 e60c               	inc d3
   585  1b35 80f3               	bra @kl
   586                          @kd:
   587  1b37 a504               	lda d1
   588  1b39 c98e00             	cmp #TK_REM
   589  1b3c f005               	beq @raw
   590  1b3e c9ac00             	cmp #TK_APOS
   591  1b41 d0a6               	bne @l
   592                          @raw:
   593  1b43 a444               	ldy t1
   594  1b45 b728               	lda [a2],y
   595  1b47 29ff00             	and #$00ff
   596  1b4a f00a               	beq @e
   597  1b4c e644               	inc t1
   598  1b4e e60c               	inc d3
   599  1b50 80f1               	bra @raw
   600                          @one:
   601  1b52 e60c               	inc d3
   602  1b54 8093               	bra @l
   603                          @e:
   604  1b56 a50c               	lda d3
   605  1b58 8500               	sta d0
   606  1b5a 6402               	stz d0+2
   607  1b5c 68852868852a       	+POP32 a2
   608  1b62 688520688522       	+POP32 a0
   609  1b68 68850c68850e       	+POP32 d3
   610  1b6e 68850868850a       	+POP32 d2
   611  1b74 688504688506       	+POP32 d1
   612  1b7a 60                 	rts
   613                          
   614                          ; print line A0 (number, a space, the text). keeps A0
   615                          listline:
   616  1b7b d422d420           	+PUSH32 a0
   617  1b7f d426d424           	+PUSH32 a1
   618  1b83 18                 	clc
   619  1b84 a520               	lda a0
   620  1b86 690600             	adc #LH
   621  1b89 8524               	sta a1
   622  1b8b a522               	lda a0+2
   623  1b8d 690000             	adc #0
   624  1b90 8526               	sta a1+2
   625  1b92 20161a             	jsr tk_lnum
   626  1b95 20290f             	jsr pint
   627  1b98 20380e             	jsr space
   628  1b9b 6404               	stz d1				; in quotes
   629                          @l:
   630  1b9d 202511             	jsr tk_g1
   631  1ba0 f048               	beq @e
   632  1ba2 c92200             	cmp #'"'
   633  1ba5 d009               	bne @t
   634  1ba7 48                 	pha
   635  1ba8 a504               	lda d1
   636  1baa 49ff00             	eor #$00ff
   637  1bad 8504               	sta d1
   638  1baf 68                 	pla
   639                          @t:
   640  1bb0 a604               	ldx d1
   641  1bb2 d027               	bne @c
   642  1bb4 c98000             	cmp #$80
   643  1bb7 9022               	bcc @c
   644  1bb9 c9ff00             	cmp #TK_EXT
   645  1bbc d00a               	bne @k
   646  1bbe 202511             	jsr tk_g1
   647  1bc1 8500               	sta d0
   648  1bc3 20bb13             	jsr putkwx
   649  1bc6 80d5               	bra @l
   650                          @k:
   651  1bc8 8500               	sta d0
   652  1bca 20b113             	jsr putkw
   653  1bcd a500               	lda d0
   654  1bcf c98e00             	cmp #TK_REM
   655  1bd2 f00c               	beq @raw
   656  1bd4 c9ac00             	cmp #TK_APOS
   657  1bd7 f007               	beq @raw
   658  1bd9 80c2               	bra @l
   659                          @c:
   660  1bdb 20fa1b             	jsr tk_putc
   661  1bde 80bd               	bra @l
   662                          @raw:
   663  1be0 202511             	jsr tk_g1
   664  1be3 f005               	beq @e
   665  1be5 20fa1b             	jsr tk_putc
   666  1be8 80f6               	bra @raw
   667                          @e:
   668  1bea 20330e             	jsr crlf
   669  1bed 688524688526       	+POP32 a1
   670  1bf3 688520688522       	+POP32 a0
   671  1bf9 60                 	rts
   672                          
   673                          ; print the byte in A (d0 = it)
   674                          tk_putc:
   675  1bfa 8500               	sta d0
   676  1bfc 4c960d             	jmp putc
   677                          
   678                          ; Ctrl-Z (the break key) waiting? Z clear (and the key taken) if so
   679                          brkkey:
   680  1bff af00fc1b           	lda IO_KEYQ_SIZE
   681  1c03 29ff00             	and #$00ff
   682  1c06 f015               	beq @r
   683  1c08 e220               	+A8
   684  1c0a a91a               	lda #BRKKEY
   685  1c0c 8f04fc1b           	sta IO_KEYQ_FIND		; anywhere in the queue
   686  1c10 c220               	+A16
   687  1c12 6402               	stz d0+2
   688  1c14 af05fc1b           	lda IO_KEYQ_FOUND
   689  1c18 29ff00             	and #$00ff
   690  1c1b 8500               	sta d0
   691                          @r:
   692  1c1d 60                 	rts
   693                          
   694                          st_delete:
   695  1c1e 20ae19             	jsr range
   696  1c21 a5140516           	+TST32 d5
   697  1c25 f05d               	beq @sn
   698                          @l:
   699  1c27 a5188500a51a8502   	+MOV32 d6,d0
   700  1c2f 203e0b             	jsr findline
   701  1c32 a720               	lda [a0]
   702  1c34 f03c               	beq @done
   703  1c36 20161a             	jsr tk_lnum
   704  1c39 a51ec506d004a51c...	+CMP32 d1,d7
   705  1c43 902d               	bcc @done
   706  1c45 a5048518a506851a   	+MOV32 d1,d6			; delete this one
   707  1c4d d41ad418           	+PUSH32 d6
   708  1c51 d41ed41c           	+PUSH32 d7
   709  1c55 a504851ca506851e   	+MOV32 d1,d7
   710  1c5d 6418641a           	+CLR32 d6
   711  1c61 20710b             	jsr edit_line
   712  1c64 68851c68851e       	+POP32 d7
   713  1c6a 68851868851a       	+POP32 d6
   714  1c70 80b5               	bra @l
   715                          @done:
   716  1c72 200c0d             	jsr clear_all
   717  1c75 a04000a900009738...	+CLRD32 D_CONTPTR
   718  1c81 4c9104             	jmp ready
   719                          @sn:
   720  1c84 a900004c721f       	+ERROR E_SN
   721                          
   722                          ; ---------------------------------------------------------------- running
   723                          
   724                          ; start the statement at A5 (or the ':' or end of line before it)
   725                          newstmt:
   726  1c8a a05407             	ldy #D_STMTSP			; (STACKTOP, or the base of an FN/PROC call)
   727  1c8d b738               	lda [a6],y
   728  1c8f 1b                 	tcs
   729  1c90 20ff1b             	jsr brkkey			; Ctrl-Z? (even behind keys typed ahead)
   730  1c93 f003               	beq @nb
   731  1c95 4c5824             	jmp do_break
   732                          @nb:
   733  1c98 a07207b73829ff00   	+LDDB D_SNDF			; ON SOUND: a voice that ended calls its handler
   734  1ca0 f003               	beq @nsd
   735  1ca2 20b5b0             	jsr sx_poll
   736                          @nsd:
   737  1ca5 a01400b7388500c8...	+LDD32 D_VARBOT,d0		; temporaries start again (below the caller's, in a call)
   738  1cb2 a05807b7388504c8...	+LDD32 D_TMPBASE,d1
   739  1cbf 0504               	ora d1
   740  1cc1 f014               	beq @tb
   741  1cc3 a506c502d004a504...	+CMP32 d0,d1
   742  1ccd b008               	bcs @tb
   743  1ccf a5048500a5068502   	+MOV32 d1,d0
   744                          @tb:
   745  1cd7 a02000a5009738c8...	+STD32 d0,D_TMPPTR
   746                          	; low on space and some of the heap is dead: compact it now, while no temporary
   747                          	; string can be pointing into it
   748  1ce4 a02400b738c8c817...	+TSTD32 D_GARBAGE
   749  1ced f023               	beq @s
   750  1cef a01c00             	ldy #D_STRTOP
   751  1cf2 38                 	sec
   752  1cf3 a500               	lda d0
   753  1cf5 f738               	sbc [a6],y
   754  1cf7 8500               	sta d0
   755  1cf9 c8                 	iny
   756  1cfa c8                 	iny
   757  1cfb a502               	lda d0+2
   758  1cfd f738               	sbc [a6],y
   759  1cff 8502               	sta d0+2
   760  1d01 a502c90200d005a5...	+CMPI32 $22000,d0
   761  1d0d b003               	bcs @s
   762  1d0f 203c82             	jsr gc
   763                          @s:
   764  1d12 200211             	jsr tk_get5
   765  1d15 d003               	bne +
   766  1d17 4cd51e             	jmp nextline
   767  1d1a c92000             +	cmp #' '
   768  1d1d f0f3               	beq @s
   769  1d1f c93a00             	cmp #':'
   770  1d22 f0ee               	beq @s
   771  1d24 a02c00             	ldy #D_STMT
   772  1d27 a534               	lda a5
   773  1d29 38                 	sec
   774  1d2a e90100             	sbc #1
   775  1d2d 9738               	sta [a6],y
   776  1d2f c8                 	iny
   777  1d30 c8                 	iny
   778  1d31 a536               	lda a5+2
   779  1d33 e90000             	sbc #0
   780  1d36 9738               	sta [a6],y
   781  1d38 a500               	lda d0
   782  1d3a c98000             	cmp #$80
   783  1d3d b003               	bcs +
   784  1d3f 4cf81d             	jmp ns_let
   785  1d42 c9e800             +	cmp #TK_MID
   786  1d45 d006               	bne @nm
   787  1d47 206f5b             	jsr st_midset
   788  1d4a 828e00             	brl after_stmt
   789                          @nm:
   790  1d4d c9f900             	cmp #TK_SAVE
   791  1d50 d006               	bne @nl
   792  1d52 20fb9e             	jsr st_save
   793  1d55 828300             	brl after_stmt
   794                          @nl:
   795  1d58 c9fa00             	cmp #TK_LOAD
   796  1d5b d006               	bne @nt
   797  1d5d 20efa5             	jsr st_load
   798  1d60 827800             	brl after_stmt
   799                          @nt:
   800  1d63 c9fb00             	cmp #TK_SAVETEXT
   801  1d66 d006               	bne @nu
   802  1d68 20cca0             	jsr st_savetext
   803  1d6b 826d00             	brl after_stmt
   804                          @nu:
   805  1d6e c9fc00             	cmp #TK_LOADTEXT
   806  1d71 d006               	bne @nk
   807  1d73 2067a1             	jsr st_loadtext
   808  1d76 826200             	brl after_stmt
   809                          @nk:
   810  1d79 c9fd00             	cmp #TK_EDIT
   811  1d7c d003               	bne @nb2
   812  1d7e 4ce5a2             	jmp st_edit			; (it ends at ready)
   813                          @nb2:
   814  1d81 c9fe00             	cmp #TK_BEEP
   815  1d84 d006               	bne @ne
   816  1d86 207f87             	jsr st_beep
   817  1d89 824f00             	brl after_stmt
   818                          @ne:
   819  1d8c c9ff00             	cmp #TK_EXT
   820  1d8f d03d               	bne @nx
   821  1d91 200211             	jsr tk_get5			; a two byte token: TIMEGET, HELP... are statements
   822  1d94 c91600             	cmp #TX_OPEN			; the file statements: from a table
   823  1d97 900f               	bcc @xs
   824  1d99 c92000             	cmp #TX_RMDIR+1
   825  1d9c b00a               	bcs @xs				; (SLEEP: from the table)
   826  1d9e e91500             	sbc #TX_OPEN-1			; (carry clear)
   827  1da1 0a                 	asl
   828  1da2 aa                 	tax
   829  1da3 fc6c92             	jsr (fsttab,x)
   830  1da6 8033               	bra after_stmt
   831                          @xs:
   832  1da8 c92100             	cmp #TX_SPRITES			; the sprites: b816sx.a
   833  1dab 900a               	bcc @xs0
   834  1dad c96200             	cmp #TX_SNDLAST+1
   835  1db0 b005               	bcs @xs0
   836  1db2 204aad             	jsr sx_stmt
   837  1db5 8024               	bra after_stmt
   838                          @xs0:
   839  1db7 a20000             	ldx #0
   840                          @xl:
   841  1dba bd211e             	lda tk_xst,x
   842  1dbd f033               	beq ns_sn
   843  1dbf c500               	cmp d0
   844  1dc1 f006               	beq @xf
   845  1dc3 e8                 	inx
   846  1dc4 e8                 	inx
   847  1dc5 e8                 	inx
   848  1dc6 e8                 	inx
   849  1dc7 80f1               	bra @xl
   850                          @xf:
   851  1dc9 fc231e             	jsr (tk_xst+2,x)
   852  1dcc 800d               	bra after_stmt
   853                          @nx:
   854  1dce c9c100             	cmp #TK_LASTST+1
   855  1dd1 b01f               	bcs ns_sn
   856  1dd3 297f00             	and #$007f
   857  1dd6 0a                 	asl
   858  1dd7 aa                 	tax
   859  1dd8 fc531e             	jsr (stmttab,x)
   860                          after_stmt:
   861  1ddb 20ed0f             	jsr peek
   862  1dde f00f               	beq @ns
   863  1de0 a500               	lda d0
   864  1de2 29ff00             	and #$00ff
   865  1de5 c93a00             	cmp #':'
   866  1de8 f005               	beq @ns
   867  1dea c9a200             	cmp #TK_ELSE
   868  1ded d003               	bne ns_sn
   869                          @ns:
   870  1def 4c8a1c             	jmp newstmt
   871                          ns_sn:
   872  1df2 a900004c721f       	+ERROR E_SN
   873                          ns_let:
   874  1df8 a500               	lda d0
   875  1dfa c92a00             	cmp #'*'			; *label: nothing to do
   876  1dfd d010               	bne @nl
   877                          @lb:
   878  1dff 201011             	jsr tk_peek5
   879  1e02 204d10             	jsr islabel
   880  1e05 b0d4               	bcs after_stmt
   881  1e07 e634d002e636       	+INC32 a5
   882  1e0d 80f0               	bra @lb
   883                          @nl:
   884  1e0f a534d002c636c634   	+DEC32 a5
   885  1e17 201910             	jsr isalpha
   886  1e1a b0d6               	bcs ns_sn
   887  1e1c 209f31             	jsr st_let
   888  1e1f 80ba               	bra after_stmt
   889                          
   890                          ; the two byte statements: TX_ number, routine
   891                          tk_xst:
   892  1e21 0c0016a80d00106f...	!word TX_HELP,st_help,TX_PACK,st_pack,TX_UNPACK,st_unpack
   893  1e2d 0f005b4e1000614e...	!word TX_GRADRECT,st_gradrect,TX_GRADCIRCLE,st_gradcircle,TX_DITHER,st_dither
   894  1e39 120034761400c96a...	!word TX_DRAWTEXT,st_drawtext,TX_MLIST,st_mlist,TX_INGEST,st_ingest
   895  1e45 01001e8720002787...	!word TX_TIMEGET,st_timeget,TX_SLEEP,st_sleep,TX_TYPE,st_type,0
   896                          
   897                          stmttab:
   898  1e53 8226652ea52f5027...	!word st_end,st_for,st_next,st_data,st_input,st_dim,st_read,st_let
   899  1e63 1129d728a42a9b36...	!word st_goto,st_run,st_if,st_restore,st_gosub,st_return,st_rem,st_stop
   900  1e73 de29b228bf31f026...	!word st_on,st_poke,st_print,st_cont,st_list,st_clear,st_new,st_cls
   901  1e83 e8275a28382cb52c...	!word st_locate,st_color,st_while,st_wend,st_repeat,st_until,st_switch,st_case
   902  1e93 3d2e372c4d2b372c...	!word st_case,st_endsw,st_else,st_endif,st_call,st_monitor,st_monitor,st_delete
   903  1ea3 9e27852792273635...	!word st_randomize,st_tron,st_troff,st_line,st_rem,st_lomem,st_himem
   904  1eb1 5c467846fe46804a...	!word st_gr,st_text,st_grcls,st_plot,st_grcolor,st_rect,st_circle,st_fillrect,st_fillcircle
   905  1ec3 9a53ba5a17646f5d...	!word st_def,st_swap,st_renum,st_resume,st_error,st_elseif,st_labels,st_arrays,st_proc
   906                          
   907                          ; the end of a line: go on to the next one
   908                          nextline:
   909  1ed5 a02800b7388520c8...	+LDD32 D_CURLIN,a0
   910  1ee2 20161a             	jsr tk_lnum
   911  1ee5 f022               	beq @direct
   912  1ee7 202d1a             	jsr tk_nxl
   913  1eea f006               	beq @end
   914  1eec 200c1f             	jsr enterline
   915  1eef 4c8a1c             	jmp newstmt
   916                          @end:
   917  1ef2 a06007b738c8c817...	+TSTD32 D_CALLFR		; the end of the program in an FN/PROC body
   918  1efb f006               	beq @pend
   919  1efd a91b004c721f       	+ERROR E_DF
   920                          @pend:
   921  1f03 201c95             	jsr closeall			; the program ended: as END
   922  1f06 2061b0             	jsr sx_halt
   923                          @direct:
   924  1f09 4c9104             	jmp ready
   925                          
   926                          ; make A0 the current line, A5 its start
   927                          enterline:
   928  1f0c a02800a5209738c8...	+STD32 a0,D_CURLIN
   929  1f19 18                 	clc
   930  1f1a a520               	lda a0
   931  1f1c 690600             	adc #LH
   932  1f1f 8534               	sta a5
   933  1f21 a522               	lda a0+2
   934  1f23 690000             	adc #0
   935  1f26 8536               	sta a5+2
   936  1f28 a05800e220a90097...	+CLRDB D_SLIF
   937  1f33 a05900b73829ff00   	+LDDB D_TRACE
   938  1f3b f01f               	beq @r
   939  1f3d a95b00             	lda #'['
   940  1f40 20fa1b             	jsr tk_putc
   941  1f43 20161a             	jsr tk_lnum
   942  1f46 20290f             	jsr pint
   943  1f49 a95d00             	lda #']'
   944  1f4c 20fa1b             	jsr tk_putc
   945  1f4f a02800b7388520c8...	+LDD32 D_CURLIN,a0
   946                          @r:
   947  1f5c 60                 	rts
   948                          
   949                          ; go to line D0
   950                          goline:
   951  1f5d 203e0b             	jsr findline
   952  1f60 a5040506           	+TST32 d1
   953  1f64 f006               	beq @us
   954  1f66 200c1f             	jsr enterline
   955  1f69 4c8a1c             	jmp newstmt
   956                          @us:
   957  1f6c a902004c721f       	+ERROR E_US
   958                          
   959                          ; ---------------------------------------------------------------- errors and break
   960                          
   961                          ; error A (16 bits)
   962                          error:
   963  1f72 a2ffdf             	ldx #STACKTOP
   964  1f75 9a                 	txs
   965  1f76 48                 	pha
   966  1f77 20d1a5             	jsr lsabort			; (LOADTEXT's file, if it was reading one)
   967  1f7a a0fa07b738c8c817...	+TSTD32 D_EDP
   968  1f83 f004               	beq +
   969  1f85 68                 	pla
   970  1f86 4c55a5             	jmp ederr			; EDIT taking in its text: on to the next line
   971  1f89 68                 +	pla
   972  1f8a 48                 	pha				; the error
   973  1f8b a06007b738c8c817...	+TSTD32 D_CALLFR		; inside an FN/PROC body: not trapped
   974  1f94 48                 	pha
   975  1f95 207d05             	jsr toplevel
   976  1f98 68                 	pla
   977  1f99 8508               	sta d2
   978  1f9b 68                 	pla
   979  1f9c 8500               	sta d0
   980  1f9e 6402               	stz d0+2
   981  1fa0 c91700             	cmp #E_UP
   982  1fa3 f013               	beq @num
   983  1fa5 aa                 	tax
   984  1fa6 bd2a24             	lda gwnum,x
   985  1fa9 29ff00             	and #$00ff
   986  1fac a02407             	ldy #D_ERRNUM
   987  1faf 9738               	sta [a6],y
   988  1fb1 c8                 	iny
   989  1fb2 c8                 	iny
   990  1fb3 a90000             	lda #0
   991  1fb6 9738               	sta [a6],y
   992                          @num:
   993  1fb8 a500               	lda d0
   994  1fba a02c079738         	+STD D_ERRCODE
   995  1fbf a02800b7388520c8...	+LDD32 D_CURLIN,a0
   996  1fcc 20161a             	jsr tk_lnum
   997  1fcf 08                 	php
   998  1fd0 a02807a5049738c8...	+STD32 d1,D_ERRLINE
   999  1fdd 28                 	plp
  1000  1fde d00e               	bne @p
  1001  1fe0 a02807a900009738...	+CLRD32 D_ERRLINE
  1002  1fec 806f               	bra @show			; direct commands aren't trapped
  1003                          @p:
  1004  1fee a508               	lda d2
  1005  1ff0 d06b               	bne @show
  1006  1ff2 a02e07b73829ff00   	+LDDB D_ONERRF
  1007  1ffa f061               	beq @show
  1008  1ffc a02f07b73829ff00   	+LDDB D_INERR
  1009  2004 d057               	bne @show			; an error in the handler stops the program
  1010  2006 a00c07a5209738c8...	+STD32 a0,D_ERRLIN
  1011  2013 a02c00b7388540c8...	+LDD32 D_STMT,t0
  1012  2020 a01007a5409738c8...	+STD32 t0,D_ERRSTMT
  1013  202d a500               	lda d0
  1014  202f 851c               	sta d7
  1015  2031 a00807b7388500c8...	+LDD32 D_ONERR,d0
  1016  203e 203e0b             	jsr findline
  1017  2041 a5040506           	+TST32 d1
  1018  2045 f012               	beq @nh
  1019  2047 a9ff00             	lda #$ff
  1020  204a a02f07e2209738c2...	+STDB D_INERR
  1021  2053 200c1f             	jsr enterline
  1022  2056 4c8a1c             	jmp newstmt
  1023                          @nh:
  1024  2059 a51c               	lda d7
  1025  205b 8500               	sta d0
  1026                          @show:
  1027  205d a02f07e220a90097...	+CLRDB D_INERR
  1028  2068 a02807b738c8c817...	+TSTD32 D_ERRLINE		; a program stopped: its voices too
  1029  2071 f003               	beq +
  1030  2073 2061b0             	jsr sx_halt
  1031                          +
  1032  2076 a02c07b738         	+LDD D_ERRCODE			; (d0 was changed by tk_lnum)
  1033  207b 48                 	pha
  1034  207c 204646             	jsr textback
  1035  207f 20460e             	jsr col0
  1036  2082 a93f00             	lda #'?'
  1037  2085 20fa1b             	jsr tk_putc
  1038  2088 68                 	pla
  1039  2089 a21b21             	ldx #errmsgs
  1040  208c 20c413             	jsr tk_putn
  1041  208f a02c07b738         	+LDD D_ERRCODE
  1042  2094 c91700             	cmp #E_UP
  1043  2097 d017               	bne @e
  1044  2099 64006402           	+CLR32 d0
  1045  209d a02407b7388504c8...	+LDD32 D_ERRNUM,d1
  1046  20aa 20380e             	jsr space
  1047  20ad 20290f             	jsr pint
  1048                          @e:
  1049  20b0 20500e             	jsr pstr
  1050  20b3 206572726f7200     	!tx " error",0
  1051  20ba 20fd20             	jsr inline
  1052  20bd a02c07b738         	+LDD D_ERRCODE
  1053  20c2 c92d00             	cmp #E_PM
  1054  20c5 d008               	bne tk_stop2
  1055  20c7 20d9ad             	jsr sx_pmshow			; (what was in the way)
  1056  20ca 8003               	bra tk_stop2
  1057                          ; " in <line>", a new line, no CONT, the control stack empty, and back to Ready
  1058                          tk_stop:
  1059  20cc 20fd20             	jsr inline
  1060                          tk_stop2:
  1061  20cf 20330e             	jsr crlf
  1062  20d2 a04000a900009738...	+CLRD32 D_CONTPTR
  1063  20de 18a5386900288540...	+LEAD D_CSTTOP,t0
  1064  20ed a03000a5409738c8...	+STD32 t0,D_CSP
  1065  20fa 4c9104             	jmp ready
  1066                          
  1067                          ; print " in <line>" unless it was a direct command
  1068                          inline:
  1069  20fd a02800b7388520c8...	+LDD32 D_CURLIN,a0
  1070  210a 20161a             	jsr tk_lnum
  1071  210d f00b               	beq @r
  1072  210f 20500e             	jsr pstr
  1073  2112 20696e2000         	!tx " in ",0
  1074  2117 4c290f             	jmp pint
  1075                          @r:
  1076  211a 60                 	rts
  1077                          
  1078                          errmsgs:
  1079  211b 53796e746178004f...	!tx "Syntax",0,"Out of memory",0,"Undefined line",0,"Type mismatch",0
  1080  214d 4f766572666c6f77...	!tx "Overflow",0,"Division by zero",0,"Illegal function call",0
  1081  217d 4e45585420776974...	!tx "NEXT without FOR",0,"RETURN without GOSUB",0,"Out of DATA",0
  1082  21af 4261642073756273...	!tx "Bad subscript",0,"Redimensioned array",0,"String too long",0
  1083  21e1 43616e277420636f...	!tx "Can't continue",0,"Formula too complex",0,"WEND without WHILE",0
  1084  2217 554e54494c207769...	!tx "UNTIL without REPEAT",0,"WHILE without WEND",0,"IF without ENDIF",0
  1085  2250 5357495443482077...	!tx "SWITCH without ENDSWITCH",0,"Line too long",0,"Undefined function",0
  1086  228a 524553554d452077...	!tx "RESUME without",0,"Unprintable",0,"Illegal direct",0,"Undefined label",0,"Array not dimensioned",0
  1087  22da 4445462077697468...	!tx "DEF without END",0,"END FN without RETURN",0,"END PROC without PROC",0
  1088  2316 4e6f742061207061...	!tx "Not a packed program",0,"Packed by another BASIC version",0
  1089  234b 4261642066696c65...	!tx "Bad file number",0,"File not found",0,"Bad file mode",0,"File already open",0
  1090  238a 4465766963652049...	!tx "Device I/O error",0,"File already exists",0,"Disk full",0,"Input past end",0
  1091  23c8 4261642066696c65...	!tx "Bad file name",0,"Too many files",0,"Device unavailable",0,"Permission denied",0
  1092  240a 50617468206e6f74...	!tx "Path not found",0,"Protected memory",0
  1093                          
  1094                          ; the error numbers ERR gives (the GW-BASIC numbers where there is one), by error
  1095                          gwnum:
  1096  242a 0207080d060b0501...	!byte 2,7,8,13,6,11,5,1,3,4,9,10,15,17,16,30,31,29,32,33,23,18,20,0,12,8,35,36,37,38
  1097  2448 2728               	!byte 39,40
  1098  244a 34353637393a3d3e...	!byte 52,53,54,55,57,58,61,62,64,67,68,70,76,41
  1099                          
  1100                          ; Ctrl-Z: stop, remembering where for CONT
  1101                          do_break:
  1102  2458 2056b0             	jsr sx_sndoff			; (the voices stopped)
  1103  245b 204646             	jsr textback
  1104  245e 20460e             	jsr col0
  1105  2461 a06007b738c8c817...	+TSTD32 D_CALLFR
  1106  246a f009               	beq @top
  1107  246c 207d05             	jsr toplevel			; stopped inside an FN/PROC: no CONT
  1108  246f 20b924             	jsr tk_break
  1109  2472 4ccc20             	jmp tk_stop
  1110                          @top:
  1111  2475 a04000a5349738c8...	+STD32 a5,D_CONTPTR
  1112  2482 a02800b7388520c8...	+LDD32 D_CURLIN,a0
  1113  248f a03c00a5209738c8...	+STD32 a0,D_CONTLIN
  1114  249c 20161a             	jsr tk_lnum
  1115  249f d00c               	bne @p
  1116  24a1 a04000a900009738...	+CLRD32 D_CONTPTR		; can't continue a direct command
  1117                          @p:
  1118  24ad 20b924             	jsr tk_break
  1119  24b0 20fd20             	jsr inline
  1120  24b3 20330e             	jsr crlf
  1121  24b6 4c9104             	jmp ready
  1122                          
  1123                          tk_break:
  1124  24b9 20500e             	jsr pstr
  1125  24bc 427265616b00       	!tx "Break",0
  1126  24c2 60                 	rts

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
    12  24c3 20ed0f             	jsr peek
    13  24c6 a500               	lda d0
    14  24c8 29ff00             	and #$00ff
    15  24cb 60                 	rts
    16                          
    17                          ; A = the byte at A0, A0 + 1, Z set if it's 0
    18                          fl_getb:
    19  24cc a720               	lda [a0]
    20  24ce e620d002e622       	+INC32 a0
    21  24d4 29ff00             	and #$00ff
    22  24d7 60                 	rts
    23                          
    24                          ; A0 to the next token outside strings: A = it, carry clear. carry set at the end of the
    25                          ; line, or at REM or '
    26                          fl_tok:
    27  24d8 20cc24             	jsr fl_getb
    28  24db f01d               	beq @no
    29  24dd c92200             	cmp #34
    30  24e0 d00c               	bne @t
    31                          @q:
    32  24e2 20cc24             	jsr fl_getb
    33  24e5 f013               	beq @no
    34  24e7 c92200             	cmp #34
    35  24ea d0f6               	bne @q
    36  24ec 80ea               	bra fl_tok
    37                          @t:
    38  24ee c98e00             	cmp #TK_REM
    39  24f1 f007               	beq @no
    40  24f3 c9ac00             	cmp #TK_APOS
    41  24f6 f002               	beq @no
    42  24f8 18                 	clc
    43  24f9 60                 	rts
    44                          @no:
    45  24fa 38                 	sec
    46  24fb 60                 	rts
    47                          
    48                          ; t0 = the long at [A0],Y
    49                          fl_ld0:
    50  24fc b720               	lda [a0],y
    51  24fe 8540               	sta t0
    52  2500 c8                 	iny
    53  2501 c8                 	iny
    54  2502 b720               	lda [a0],y
    55  2504 8542               	sta t0+2
    56  2506 60                 	rts
    57                          
    58                          ; the long at [A0],Y = t0
    59                          fl_st0:
    60  2507 a540               	lda t0
    61  2509 9720               	sta [a0],y
    62  250b c8                 	iny
    63  250c c8                 	iny
    64  250d a542               	lda t0+2
    65  250f 9720               	sta [a0],y
    66  2511 60                 	rts
    67                          
    68                          ; the long at [A2],Y to the pseudo register at X (a direct page address). Y + 4
    69                          fl_ldl:
    70  2512 b728               	lda [a2],y
    71  2514 9500               	sta 0,x
    72  2516 c8                 	iny
    73  2517 c8                 	iny
    74  2518 b728               	lda [a2],y
    75  251a 9502               	sta 2,x
    76  251c c8                 	iny
    77  251d c8                 	iny
    78  251e 60                 	rts
    79                          
    80                          ; copy 16 bytes (fl_cpv) or A words (fl_cpn) in the block: from D_x (X) to D_y (Y)
    81                          fl_cpv:
    82  251f a90800             	lda #8
    83                          fl_cpn:
    84  2522 8540               	sta t0
    85                          @l:
    86  2524 5a                 	phy
    87  2525 9b                 	txy
    88  2526 b738               	lda [a6],y
    89  2528 7a                 	ply
    90  2529 9738               	sta [a6],y
    91  252b e8                 	inx
    92  252c e8                 	inx
    93  252d c8                 	iny
    94  252e c8                 	iny
    95  252f c640               	dec t0
    96  2531 d0f1               	bne @l
    97  2533 60                 	rts
    98                          
    99                          ; A = the type of the innermost multi-line FN/PROC call (FN_TYPE), 0 if none. -> A0 frame
   100                          fl_calltype:
   101  2534 a06007b7388520c8...	+LDD32 D_CALLFR, a0
   102  2541 0520               	ora a0
   103  2543 f005               	beq @r
   104  2545 a0d001             	ldy #FN_TYPE
   105  2548 b720               	lda [a0],y
   106                          @r:
   107  254a 60                 	rts
   108                          
   109                          ; A0 = D_CSP, A1 = the top of the control stack
   110                          fl_csp:
   111  254b a03000b7388520c8...	+LDD32 D_CSP, a0
   112  2558 18a5386900288524...	+LEAD D_CSTTOP, a1
   113  2567 60                 	rts
   114                          
   115                          ; A = the type of the frame on top of the control stack (A0), 0 (Z set) if it's empty
   116                          fl_toptype:
   117  2568 204b25             	jsr fl_csp
   118                          ; A = the type of the frame at A0, 0 (Z set) if A0 is at the top (A1)
   119                          fl_type:
   120  256b a522c526d004a520...	+CMP32 a1, a0
   121  2575 b003               	bcs @e
   122  2577 a720               	lda [a0]			; FR_TYPE
   123  2579 60                 	rts
   124                          @e:
   125  257a a90000             	lda #0
   126  257d 60                 	rts
   127                          
   128                          ; A0 to the next frame
   129                          fl_skip:
   130  257e 18a5206934008520...	+ADDI32 FRAME, a0
   131  258d 60                 	rts
   132                          
   133                          ; drop the frame at A0 and everything above it: D_CSP = A0 + FRAME
   134                          fl_pop:
   135  258e 207e25             	jsr fl_skip
   136  2591 a03000a5209738c8...	+STD32 a0, D_CSP
   137  259e 60                 	rts
   138                          
   139                          ; the frame at A0 -> D_CURLIN, A5, D_SLIF
   140                          fl_resume:
   141  259f a00800             	ldy #FR_LINE
   142  25a2 20fc24             	jsr fl_ld0
   143  25a5 a02800a5409738c8...	+STD32 t0, D_CURLIN
   144  25b2 a00c00             	ldy #FR_TEXT
   145  25b5 b720               	lda [a0],y
   146  25b7 8534               	sta a5
   147  25b9 c8                 	iny
   148  25ba c8                 	iny
   149  25bb b720               	lda [a0],y
   150  25bd 8536               	sta a5+2
   151  25bf a03000             	ldy #FR_SLIF
   152  25c2 b720               	lda [a0],y
   153  25c4 a05800e2209738c2...	+STDB D_SLIF
   154  25cd 60                 	rts
   155                          
   156                          ; push a frame of type A that comes back to A5 in this line -> A0
   157                          fl_pushf:
   158  25ce 48                 	pha
   159  25cf 203929             	jsr pushframe
   160  25d2 68                 	pla
   161  25d3 8720               	sta [a0]			; FR_TYPE
   162  25d5 a02800b7388540c8...	+LDD32 D_CURLIN, t0
   163  25e2 a00800             	ldy #FR_LINE
   164  25e5 200725             	jsr fl_st0
   165  25e8 a5348540a5368542   	+MOV32 a5, t0
   166  25f0 a00c00             	ldy #FR_TEXT
   167  25f3 200725             	jsr fl_st0
   168  25f6 a05800b73829ff00   	+LDDB D_SLIF
   169  25fe a03000             	ldy #FR_SLIF
   170  2601 e220               	+A8
   171  2603 9720               	sta [a0],y
   172  2605 c220               	+A16
   173  2607 60                 	rts
   174                          
   175                          ; Z set if FR_VAR of the frame at A0 is D7
   176                          fl_isvar:
   177  2608 a00400             	ldy #FR_VAR
   178  260b b720               	lda [a0],y
   179  260d c51c               	cmp d7
   180  260f d006               	bne @r
   181  2611 c8                 	iny
   182  2612 c8                 	iny
   183  2613 b720               	lda [a0],y
   184  2615 c51e               	cmp d7+2
   185                          @r:
   186  2617 60                 	rts
   187                          
   188                          ; start scanning statements: A0 = A5, A1 = D_CURLIN, D5 = 0 (nesting), past this statement
   189                          fl_scan0:
   190  2618 a5348520a5368522   	+MOV32 a5, a0
   191  2620 a02800b7388524c8...	+LDD32 D_CURLIN, a1
   192  262d 6414               	stz d5
   193  262f 6416               	stz d5+2
   194  2631 4c5e10             	jmp skipstmt
   195                          
   196                          ; the next statement (nextstmt), then its first byte (peeka0): A = it, carry clear.
   197                          ; carry set at the end of the program
   198                          fl_nextpk:
   199  2634 20b010             	jsr nextstmt
   200  2637 300a               	bmi @e
   201  2639 20ed10             	jsr peeka0
   202  263c a500               	lda d0
   203  263e 29ff00             	and #$00ff
   204  2641 18                 	clc
   205  2642 60                 	rts
   206                          @e:
   207  2643 38                 	sec
   208  2644 60                 	rts
   209                          
   210                          ; carry on at A0 + 1 in line A1 (past the keyword found): after_stmt
   211                          fl_past:
   212  2645 e620d002e622       	+INC32 a0
   213  264b 205126             	jsr fl_go
   214  264e 4cdb1d             	jmp after_stmt
   215                          
   216                          ; A5 = A0, D_CURLIN = A1, not in a one line IF
   217                          fl_go:
   218  2651 a5208534a5228536   	+MOV32 a0, a5
   219  2659 a02800a5249738c8...	+STD32 a1, D_CURLIN
   220  2666 a05800e220a90097...	+CLRDB D_SLIF
   221  2671 60                 	rts
   222                          
   223                          ; RUN: clear everything, no CONT
   224                          fl_clr:
   225  2672 200c0d             	jsr clear_all
   226  2675 a04000a900009738...	+CLRD32 D_CONTPTR
   227  2681 60                 	rts
   228                          
   229                          ; ---------------------------------------------------------------- simple statements
   230                          
   231                          st_end:
   232  2682 20c324             	jsr fl_peek
   233  2685 c9c000             	cmp #TK_PROC
   234  2688 f01a               	beq @proc
   235  268a c9cc00             	cmp #TK_FN
   236  268d f029               	beq @fn
   237  268f a04000a900009738...	+CLRD32 D_CONTPTR
   238  269b 201c95             	jsr closeall
   239  269e 2061b0             	jsr sx_halt			; (the voices stopped)
   240  26a1 4c9104             	jmp ready
   241                          @proc:
   242  26a4 e634d002e636       	+INC32 a5
   243  26aa 203425             	jsr fl_calltype
   244  26ad c90200             	cmp #2
   245  26b0 f00c               	beq endcall
   246  26b2 a91d004c721f       	+ERROR E_EP
   247                          @fn:
   248  26b8 a91c004c721f       	+ERROR E_EF			; an FN has to end with RETURN value
   249                          
   250                          ; the end of a multi-line FN/PROC: drop its control stack, back to ucall
   251                          endcall:
   252  26be 204b25             	jsr fl_csp
   253                          @l:
   254  26c1 206b25             	jsr fl_type
   255  26c4 f017               	beq @r
   256  26c6 c90500             	cmp #F_CALL
   257  26c9 08                 	php
   258  26ca 207e25             	jsr fl_skip
   259  26cd 28                 	plp
   260  26ce d0f1               	bne @l
   261  26d0 a03000a5209738c8...	+STD32 a0, D_CSP
   262                          @r:
   263  26dd a05407             	ldy #D_STMTSP
   264  26e0 b738               	lda [a6],y
   265  26e2 1b                 	tcs
   266  26e3 60                 	rts
   267                          
   268                          st_stop:
   269  26e4 4c5824             	jmp do_break
   270                          
   271                          st_new:
   272  26e7 20ec0c             	jsr do_new
   273  26ea 4c9104             	jmp ready
   274                          
   275                          st_clear:
   276  26ed 4c0c0d             	jmp clear_all
   277                          
   278                          st_cont:
   279  26f0 a04000b7388540c8...	+LDD32 D_CONTPTR, t0
   280  26fd 0540               	ora t0
   281  26ff f03c               	beq @cn
   282  2701 a5408534a5428536   	+MOV32 t0, a5
   283  2709 a04000a900009738...	+CLRD32 D_CONTPTR
   284  2715 a03c00b7388540c8...	+LDD32 D_CONTLIN, t0
   285  2722 a02800a5409738c8...	+STD32 t0, D_CURLIN
   286  272f a05800e220a90097...	+CLRDB D_SLIF
   287  273a 4c8a1c             	jmp newstmt
   288                          @cn:
   289  273d a90d004c721f       	+ERROR E_CN
   290                          
   291                          st_rem:
   292  2743 a5348520a5368522   	+MOV32 a5, a0
   293  274b 20a010             	jsr skipeol
   294  274e 800b               	bra fl_seta5
   295                          
   296                          st_data:
   297  2750 a5348520a5368522   	+MOV32 a5, a0
   298  2758 205e10             	jsr skipstmt
   299                          fl_seta5:
   300  275b a5208534a5228536   	+MOV32 a0, a5
   301  2763 60                 	rts
   302                          
   303                          st_monitor:
   304  2764 2056b0             	jsr sx_sndoff			; (the voices stopped)
   305  2767 e220               	+A8
   306  2769 a900               	lda #0
   307  276b 8f7efc1b           	sta IO_SPRON			; (the sprites off)
   308  276f 8f84fc1b           	sta IO_LAYER			; (and the tile layer)
   309  2773 8f85fc1b           	sta IO_LAYER+1
   310  2777 8f86fc1b           	sta IO_LAYER+2
   311  277b 8f87fc1b           	sta IO_LAYER+3
   312  277f c220               	+A16
   313  2781 5c03001c           	jml $1c0003
   314                          
   315                          st_tron:
   316  2785 a9ff00             	lda #$ff
   317  2788 a05900e2209738c2...	+STDB D_TRACE
   318  2791 60                 	rts
   319                          st_troff:
   320  2792 a05900e220a90097...	+CLRDB D_TRACE
   321  279d 60                 	rts
   322                          
   323                          st_randomize:
   324  279e 20c324             	jsr fl_peek			; the random numbers come from the machine: nothing to seed
   325  27a1 f008               	beq @r
   326  27a3 c93a00             	cmp #':'
   327  27a6 f003               	beq @r
   328  27a8 4c7a3f             	jmp eval
   329                          @r:
   330  27ab 60                 	rts
   331                          
   332                          st_cls:
   333  27ac e220               	+A8
   334  27ae a920               	lda #' '
   335  27b0 8f12fc1b           	sta IO_CON_CHAROUT
   336  27b4 a500               	lda d0
   337  27b6 8f10fc1b           	sta IO_CON_CLS
   338  27ba a900               	lda #0
   339  27bc 8f14fc1b           	sta IO_CON_CURSORH
   340  27c0 8f15fc1b           	sta IO_CON_CURSORV
   341  27c4 c220               	+A16
   342  27c6 60                 	rts
   343                          
   344                          ; D0 = 1, D1 = 2: gargs
   345                          fl_g12:
   346  27c7 a90100             	lda #1
   347  27ca 8500               	sta d0
   348  27cc 6402               	stz d0+2
   349  27ce 1a                 	inc
   350  27cf 8504               	sta d1
   351  27d1 6406               	stz d1+2
   352  27d3 4c9145             	jmp gargs
   353                          
   354                          ; D1 must be below 16
   355                          fl_lt16:
   356  27d6 a506               	lda d1+2
   357  27d8 d008               	bne fl_fc
   358  27da a504               	lda d1
   359  27dc c91000             	cmp #16
   360  27df b001               	bcs fl_fc
   361  27e1 60                 	rts
   362                          
   363                          fl_fc:
   364  27e2 a906004c721f       	+ERROR E_FC
   365                          
   366                          ; LOCATE(column, row) or LOCATE(row): move the text cursor (0 based)
   367                          st_locate:
   368  27e8 20c727             	jsr fl_g12
   369  27eb a0c001b738850cc8...	+LDD32 D_GARG, d3		; column
   370  27f8 a0c401b7388508c8...	+LDD32 D_GARG+4, d2		; row
   371  2805 a0e001b738         	+LDD D_GCNT
   372  280a c90100             	cmp #1
   373  280d d00c               	bne @chk
   374  280f a50c8508a50e850a   	+MOV32 d3, d2			; just a row: column 0
   375  2817 640c640e           	+CLR32 d3
   376                          @chk:
   377  281b a25000             	ldx #80
   378  281e a02200             	ldy #34
   379  2821 e220               	+A8
   380  2823 af20fc1b           	lda IO_VIDMODE
   381  2827 c909               	cmp #9
   382  2829 c220               	+A16
   383  282b f006               	beq @s
   384  282d a22800             	ldx #40
   385  2830 a01100             	ldy #17
   386                          @s:
   387  2833 8640               	stx t0
   388  2835 8444               	sty t1
   389  2837 a50e               	lda d3+2
   390  2839 050a               	ora d2+2
   391  283b d0a5               	bne fl_fc
   392  283d a50c               	lda d3
   393  283f c540               	cmp t0
   394  2841 b09f               	bcs fl_fc
   395  2843 a508               	lda d2
   396  2845 c544               	cmp t1
   397  2847 b099               	bcs fl_fc
   398  2849 e220               	+A8
   399  284b a50c               	lda d3
   400  284d 8f14fc1b           	sta IO_CON_CURSORH
   401  2851 a508               	lda d2
   402  2853 8f15fc1b           	sta IO_CON_CURSORV
   403  2857 c220               	+A16
   404  2859 60                 	rts
   405                          
   406                          ; COLOR(foreground [, background]): text colors, 0-15
   407                          st_color:
   408  285a 20c727             	jsr fl_g12
   409  285d a0c001b7388504c8...	+LDD32 D_GARG, d1
   410  286a 20d627             	jsr fl_lt16
   411  286d e220               	+A8
   412  286f af11fc1b           	lda IO_CON_COLOR
   413  2873 c220               	+A16
   414  2875 29f000             	and #$f0
   415  2878 0504               	ora d1
   416  287a 8508               	sta d2
   417  287c a0e001b738         	+LDD D_GCNT
   418  2881 c90200             	cmp #2
   419  2884 d021               	bne @set
   420  2886 a0c401b7388504c8...	+LDD32 D_GARG+4, d1
   421  2893 20d627             	jsr fl_lt16
   422  2896 a504               	lda d1
   423  2898 0a                 	asl
   424  2899 0a                 	asl
   425  289a 0a                 	asl
   426  289b 0a                 	asl
   427  289c 8540               	sta t0
   428  289e a508               	lda d2
   429  28a0 290f00             	and #$0f
   430  28a3 0540               	ora t0
   431  28a5 8508               	sta d2
   432                          @set:
   433  28a7 e220               	+A8
   434  28a9 a508               	lda d2
   435  28ab 8f11fc1b           	sta IO_CON_COLOR
   436  28af c220               	+A16
   437  28b1 60                 	rts
   438                          
   439                          ; POKE address, byte
   440                          st_poke:
   441  28b2 20e683             	jsr evaladdr
   442  28b5 d406d404           	+PUSH32 d1
   443  28b9 a92c00850020fe0f   	+EXPECT ','
   444  28c1 20f083             	jsr evalbyte
   445  28c4 688520688522       	+POP32 a0
   446  28ca e220               	+A8
   447  28cc a504               	lda d1
   448  28ce 8720               	sta [a0]
   449  28d0 c220               	+A16
   450  28d2 60                 	rts
   451                          
   452                          ; CALL address [, D0 [, D1 ...]]
   453                          st_call:
   454  28d3 20c68c             	jsr docall
   455  28d6 60                 	rts
   456                          
   457                          ; ---------------------------------------------------------------- RUN, GOTO, GOSUB, ON
   458                          
   459                          st_run:
   460  28d7 20c324             	jsr fl_peek
   461  28da 204110             	jsr isjump
   462  28dd b013               	bcs @top
   463  28df 202e06             	jsr jumpline
   464  28e2 d402d400           	+PUSH32 d0
   465  28e6 207226             	jsr fl_clr
   466  28e9 688500688502       	+POP32 d0
   467  28ef 4c5d1f             	jmp goline
   468                          @top:
   469  28f2 207226             	jsr fl_clr
   470  28f5 18a5386900408520...	+LEAD D_SIZE, a0
   471  2904 a720               	lda [a0]
   472  2906 f006               	beq @r
   473  2908 200c1f             	jsr enterline
   474  290b 4c8a1c             	jmp newstmt
   475                          @r:
   476  290e 4c9104             	jmp ready
   477                          
   478                          st_goto:
   479  2911 202e06             	jsr jumpline
   480  2914 4c5d1f             	jmp goline
   481                          
   482                          st_gosub:
   483  2917 202e06             	jsr jumpline
   484  291a d402d400           	+PUSH32 d0
   485  291e 202a29             	jsr gosubframe
   486  2921 688500688502       	+POP32 d0
   487  2927 4c5d1f             	jmp goline
   488                          
   489                          ; push a GOSUB frame returning to A5
   490                          gosubframe:
   491  292a a90200             	lda #F_GOSUB
   492  292d 20ce25             	jsr fl_pushf
   493  2930 a00200             	ldy #FR_KIND			; (1: ON SOUND's)
   494  2933 a90000             	lda #0
   495  2936 9720               	sta [a0],y
   496  2938 60                 	rts
   497                          
   498                          ; make room for a frame on the control stack -> A0
   499                          pushframe:
   500  2939 a03000b7388520c8...	+LDD32 D_CSP, a0
   501  2946 38a520e934008520...	+SUBI32 FRAME, a0
   502  2955 18a5386900088524...	+LEAD D_CSTBOT, a1
   503  2964 a522c526d004a520...	+CMP32 a1, a0
   504  296e 900e               	bcc @om
   505  2970 a03000a5209738c8...	+STD32 a0, D_CSP
   506  297d 60                 	rts
   507                          @om:
   508  297e a901004c721f       	+ERROR E_OM
   509                          
   510                          st_return:
   511  2984 20c324             	jsr fl_peek			; RETURN value: the end of an FN
   512  2987 f018               	beq @g
   513  2989 c93a00             	cmp #':'
   514  298c f013               	beq @g
   515  298e c9a200             	cmp #TK_ELSE
   516  2991 f00e               	beq @g
   517  2993 203425             	jsr fl_calltype
   518  2996 c90100             	cmp #1
   519  2999 d03d               	bne @rg
   520  299b 207a3f             	jsr eval
   521  299e 4cbe26             	jmp endcall
   522                          @g:
   523  29a1 204b25             	jsr fl_csp
   524                          @l:
   525  29a4 206b25             	jsr fl_type
   526  29a7 f02f               	beq @rg
   527  29a9 c90200             	cmp #F_GOSUB
   528  29ac f00a               	beq @f
   529  29ae c90500             	cmp #F_CALL
   530  29b1 f025               	beq @rg
   531  29b3 207e25             	jsr fl_skip
   532  29b6 80ec               	bra @l
   533                          @f:
   534  29b8 209f25             	jsr fl_resume
   535  29bb a00200             	ldy #FR_KIND
   536  29be b720               	lda [a0],y
   537  29c0 48                 	pha
   538  29c1 208e25             	jsr fl_pop
   539  29c4 68                 	pla
   540  29c5 d003               	bne +
   541  29c7 4cdb1d             	jmp after_stmt
   542  29ca a07307e220a90097...+	+CLRDB D_SNDIN			; the end of ON SOUND's handler: back to the statement it
   543  29d5 4c8a1c             	jmp newstmt			; came before
   544                          @rg:
   545  29d8 a908004c721f       	+ERROR E_RG
   546                          
   547                          ; ON expr GOTO/GOSUB line, line, ...
   548                          st_on:
   549  29de 20c324             	jsr fl_peek
   550  29e1 c9ff00             	cmp #TK_EXT			; ON SOUND GOSUB
   551  29e4 d013               	bne @ns
   552  29e6 a00100             	ldy #1
   553  29e9 b734               	lda [a5],y
   554  29eb 29ff00             	and #$00ff
   555  29ee c95b00             	cmp #TX_SOUND
   556  29f1 d003               	bne +
   557  29f3 4c20b1             	jmp sx_onsound
   558  29f6 a9ff00             +	lda #TK_EXT
   559                          @ns:
   560  29f9 c9bc00             	cmp #TK_ERROR
   561  29fc f01e               	beq @oe
   562  29fe c9f300             	cmp #TK_ERR			; ON ERR GOTO line: the same as ON ERROR GOTO (ON (ERR)
   563  2a01 d01c               	bne @ne				; GOTO ... is the computed GOTO)
   564  2a03 d436d434           	+PUSH32 a5
   565  2a07 e634d002e636       	+INC32 a5
   566  2a0d 20c324             	jsr fl_peek
   567  2a10 aa                 	tax
   568  2a11 688534688536       	+POP32 a5
   569  2a17 e08800             	cpx #TK_GOTO
   570  2a1a d003               	bne @ne
   571                          @oe:
   572  2a1c 4cef5c             	jmp st_onerror
   573                          @ne:
   574  2a1f 20d183             	jsr evalint
   575  2a22 a504851ca506851e   	+MOV32 d1, d7			; the choice (only the low long matters if the high is 0)
   576  2a2a a5000502           	+TST32 d0
   577  2a2e f004               	beq @k
   578  2a30 641c641e           	+CLR32 d7			; way out of range: nothing chosen
   579                          @k:
   580  2a34 20c324             	jsr fl_peek
   581  2a37 8518               	sta d6
   582  2a39 c98800             	cmp #TK_GOTO
   583  2a3c f00b               	beq @ok
   584  2a3e c98c00             	cmp #TK_GOSUB
   585  2a41 f006               	beq @ok
   586  2a43 a900004c721f       	+ERROR E_SN
   587                          @ok:
   588  2a49 e634d002e636       	+INC32 a5
   589  2a4f 64146416           	+CLR32 d5			; the line chosen, if any
   590  2a53 6410               	stz d4				; found one
   591                          @l:
   592  2a55 202e06             	jsr jumpline
   593  2a58 a51cd002c61ec61c   	+DEC32 d7
   594  2a60 a51c051e           	+TST32 d7
   595  2a64 d00a               	bne @n
   596  2a66 a5008514a5028516   	+MOV32 d0, d5
   597  2a6e e610               	inc d4
   598                          @n:
   599  2a70 20c324             	jsr fl_peek
   600  2a73 c92c00             	cmp #','
   601  2a76 d008               	bne @e
   602  2a78 e634d002e636       	+INC32 a5
   603  2a7e 80d5               	bra @l
   604                          @e:
   605  2a80 a510               	lda d4
   606  2a82 f01f               	beq @r
   607  2a84 a518               	lda d6
   608  2a86 c98c00             	cmp #TK_GOSUB
   609  2a89 d00d               	bne @g
   610  2a8b d416d414           	+PUSH32 d5
   611  2a8f 202a29             	jsr gosubframe
   612  2a92 688514688516       	+POP32 d5
   613                          @g:
   614  2a98 a5148500a5168502   	+MOV32 d5, d0
   615  2aa0 4c5d1f             	jmp goline
   616                          @r:
   617  2aa3 60                 	rts
   618                          
   619                          ; ---------------------------------------------------------------- IF, ELSE, ENDIF
   620                          
   621                          ; IF cond THEN stmts [ELSE stmts]      on one line
   622                          ; IF cond THEN line [ELSE line]
   623                          ; IF cond GOTO line [ELSE ...]
   624                          ; IF cond THEN                         with nothing after THEN: a block, up to ENDIF,
   625                          ;   ... [ELSE ...] ENDIF               with an optional ELSE on a line of its own
   626                          st_if:
   627  2aa4 200884             	jsr evaltruth
   628  2aa7 a500               	lda d0
   629  2aa9 0502               	ora d0+2
   630  2aab 851c               	sta d7				; not 0 if true
   631  2aad 20c324             	jsr fl_peek
   632  2ab0 c98800             	cmp #TK_GOTO
   633  2ab3 f038               	beq @goto
   634  2ab5 c9c100             	cmp #TK_THEN
   635  2ab8 f006               	beq @then
   636  2aba a900004c721f       	+ERROR E_SN
   637                          @then:
   638  2ac0 e634d002e636       	+INC32 a5
   639  2ac6 20c324             	jsr fl_peek
   640  2ac9 f032               	beq @block
   641  2acb c98e00             	cmp #TK_REM
   642  2ace f02d               	beq @block
   643  2ad0 c9ac00             	cmp #TK_APOS
   644  2ad3 f028               	beq @block
   645  2ad5 a51c               	lda d7
   646  2ad7 f03d               	beq @false
   647  2ad9 204110             	jsr isjump
   648  2adc 9019               	bcc @jl
   649  2ade a9ff00             	lda #$ff			; THEN statements
   650  2ae1 a05800e2209738c2...	+STDB D_SLIF
   651  2aea 4c8a1c             	jmp newstmt
   652                          @goto:
   653  2aed e634d002e636       	+INC32 a5
   654  2af3 a51c               	lda d7
   655  2af5 f01f               	beq @false
   656                          @jl:
   657  2af7 202e06             	jsr jumpline
   658  2afa 4c5d1f             	jmp goline
   659                          @block:
   660  2afd a51c               	lda d7
   661  2aff f00e               	beq @bfalse
   662  2b01 a5348520a5368522   	+MOV32 a5, a0			; true: on to the next line
   663  2b09 20a010             	jsr skipeol
   664  2b0c 4c5b27             	jmp fl_seta5
   665                          @bfalse:
   666  2b0f 6418               	stz d6				; find ELSE or ENDIF
   667  2b11 641a               	stz d6+2
   668  2b13 4c6c2b             	jmp skipblock
   669                          @false:
   670                          	; find this IF's ELSE on the same line (IFs nested on the line have their own ELSEs)
   671  2b16 a5348520a5368522   	+MOV32 a5, a0
   672  2b1e 6404               	stz d1
   673                          @fl:
   674  2b20 20d824             	jsr fl_tok
   675  2b23 b025               	bcs @none
   676  2b25 c98a00             	cmp #TK_IF
   677  2b28 d004               	bne @fe
   678  2b2a e604               	inc d1
   679  2b2c 80f2               	bra @fl
   680                          @fe:
   681  2b2e c9a200             	cmp #TK_ELSE
   682  2b31 d0ed               	bne @fl
   683  2b33 c604               	dec d1
   684  2b35 10e9               	bpl @fl
   685  2b37 a5208534a5228536   	+MOV32 a0, a5			; after the ELSE
   686  2b3f 20c324             	jsr fl_peek
   687  2b42 204110             	jsr isjump
   688  2b45 90b0               	bcc @jl
   689  2b47 4c8a1c             	jmp newstmt
   690                          @none:
   691  2b4a 4cd51e             	jmp nextline
   692                          
   693                          ; ELSE reached by running: the end of a THEN part
   694                          st_else:
   695  2b4d a05800b73829ff00   	+LDDB D_SLIF
   696  2b55 f00e               	beq @block
   697  2b57 a05800e220a90097...	+CLRDB D_SLIF
   698  2b62 4cd51e             	jmp nextline
   699                          @block:
   700  2b65 a90100             	lda #1				; find ENDIF
   701  2b68 8518               	sta d6
   702  2b6a 641a               	stz d6+2
   703                          	; fall into skipblock
   704                          
   705                          ; skip the rest of an IF block from A5: D6 = 0 to stop after ELSE or ENDIF, 1 for ENDIF only
   706                          skipblock:
   707  2b6c 201826             	jsr fl_scan0
   708                          @l:
   709  2b6f 203426             	jsr fl_nextpk
   710  2b72 b078               	bcs @if
   711  2b74 c98a00             	cmp #TK_IF
   712  2b77 f04d               	beq @nif
   713  2b79 c9a300             	cmp #TK_ENDIF
   714  2b7c f054               	beq @end
   715  2b7e c9a200             	cmp #TK_ELSE
   716  2b81 f05d               	beq @else
   717  2b83 c9bd00             	cmp #TK_ELSEIF
   718  2b86 f005               	beq @elseif
   719                          @sk:
   720  2b88 205e10             	jsr skipstmt
   721  2b8b 80e2               	bra @l
   722                          @elseif:
   723  2b8d a514               	lda d5
   724  2b8f 0518               	ora d6
   725  2b91 d045               	bne @sk1
   726                          	; test it: true runs this part, false keeps looking
   727  2b93 20f22b             	jsr fl_past1
   728  2b96 200884             	jsr evaltruth
   729  2b99 a500               	lda d0
   730  2b9b 0502               	ora d0+2
   731  2b9d 851c               	sta d7
   732  2b9f 20c324             	jsr fl_peek
   733  2ba2 c9c100             	cmp #TK_THEN
   734  2ba5 d006               	bne @et
   735  2ba7 e634d002e636       	+INC32 a5
   736                          @et:
   737  2bad a05800e220a90097...	+CLRDB D_SLIF
   738  2bb8 a51c               	lda d7
   739  2bba f003               	beq @ef
   740  2bbc 4c8a1c             	jmp newstmt
   741                          @ef:
   742  2bbf 6418               	stz d6
   743  2bc1 201826             	jsr fl_scan0			; (A0 = A5, A1 = the line, D5 = 0, skipstmt)
   744  2bc4 80a9               	bra @l
   745                          @nif:
   746  2bc6 20fb2b             	jsr isblockif
   747  2bc9 d002               	bne @nb
   748  2bcb e614               	inc d5
   749                          @nb:
   750  2bcd 20a010             	jsr skipeol
   751  2bd0 809d               	bra @l
   752                          @end:
   753  2bd2 c614               	dec d5
   754  2bd4 1002               	bpl @sk1
   755  2bd6 800e               	bra @fd				; found: carry on after ENDIF
   756                          @sk1:
   757  2bd8 e620d002e622       	+INC32 a0
   758  2bde 80a8               	bra @sk
   759                          @else:
   760  2be0 a514               	lda d5
   761  2be2 0518               	ora d6
   762  2be4 d0f2               	bne @sk1
   763                          @fd:
   764  2be6 20f22b             	jsr fl_past1
   765  2be9 4c8a1c             	jmp newstmt
   766                          @if:
   767  2bec a912004c721f       	+ERROR E_IF
   768                          
   769                          ; A5 = A0 + 1, D_CURLIN = A1, not in a one line IF
   770                          fl_past1:
   771  2bf2 e620d002e622       	+INC32 a0
   772  2bf8 4c5126             	jmp fl_go
   773                          
   774                          ; is the IF at A0 the start of a block (nothing after its THEN)? Z set if so. keeps A0
   775                          isblockif:
   776  2bfb a5208528a522852a   	+MOV32 a0, a2
   777                          @l:
   778  2c03 20d824             	jsr fl_tok
   779  2c06 b019               	bcs @no
   780  2c08 c9c100             	cmp #TK_THEN
   781  2c0b d0f6               	bne @l
   782                          @s:
   783  2c0d 20cc24             	jsr fl_getb
   784  2c10 f014               	beq @yes
   785  2c12 c92000             	cmp #' '
   786  2c15 f0f6               	beq @s
   787  2c17 c98e00             	cmp #TK_REM
   788  2c1a f00a               	beq @yes
   789  2c1c c9ac00             	cmp #TK_APOS
   790  2c1f f005               	beq @yes
   791                          @no:
   792  2c21 a20100             	ldx #1
   793  2c24 8003               	bra @r
   794                          @yes:
   795  2c26 a20000             	ldx #0
   796                          @r:
   797  2c29 a5288520a52a8522   	+MOV32 a2, a0
   798  2c31 6402               	stz d0+2
   799  2c33 8600               	stx d0
   800  2c35 8a                 	txa
   801  2c36 60                 	rts
   802                          
   803                          st_endif:
   804                          st_endsw:
   805  2c37 60                 	rts
   806                          
   807                          ; ---------------------------------------------------------------- WHILE, REPEAT
   808                          
   809                          st_while:
   810  2c38 200884             	jsr evaltruth
   811  2c3b a500               	lda d0
   812  2c3d 0502               	ora d0+2
   813  2c3f f01f               	beq @skip
   814                          	; true: push a frame that comes back to this WHILE, unless it's already there
   815  2c41 20902c             	jsr fl_topwh
   816  2c44 f019               	beq @r
   817  2c46 a90300             	lda #F_WHILE
   818  2c49 20ce25             	jsr fl_pushf
   819  2c4c a02c00b7388540c8...	+LDD32 D_STMT, t0
   820  2c59 a00c00             	ldy #FR_TEXT
   821  2c5c 4c0725             	jmp fl_st0
   822                          @r:
   823  2c5f 60                 	rts
   824                          @skip:
   825                          	; false: drop this WHILE's frame if it's on top, then go past the matching WEND
   826  2c60 20902c             	jsr fl_topwh
   827  2c63 d003               	bne @s
   828  2c65 208e25             	jsr fl_pop
   829                          @s:
   830  2c68 201826             	jsr fl_scan0
   831                          @l:
   832  2c6b 203426             	jsr fl_nextpk
   833  2c6e b01a               	bcs @wh
   834  2c70 c99a00             	cmp #TK_WHILE
   835  2c73 d004               	bne @w
   836  2c75 e614               	inc d5
   837  2c77 800c               	bra @n
   838                          @w:
   839  2c79 c99b00             	cmp #TK_WEND
   840  2c7c d007               	bne @n
   841  2c7e c614               	dec d5
   842  2c80 1003               	bpl @n
   843  2c82 4c4526             	jmp fl_past
   844                          @n:
   845  2c85 205e10             	jsr skipstmt
   846  2c88 80e1               	bra @l
   847                          @wh:
   848  2c8a a911004c721f       	+ERROR E_WH
   849                          
   850                          ; Z set if the frame on top of the control stack (A0) is this WHILE's (FR_TEXT = D_STMT)
   851                          fl_topwh:
   852  2c90 206825             	jsr fl_toptype
   853  2c93 c90300             	cmp #F_WHILE
   854  2c96 d01c               	bne @r
   855  2c98 a02c00b7388540c8...	+LDD32 D_STMT, t0
   856  2ca5 a00c00             	ldy #FR_TEXT
   857  2ca8 b720               	lda [a0],y
   858  2caa c540               	cmp t0
   859  2cac d006               	bne @r
   860  2cae c8                 	iny
   861  2caf c8                 	iny
   862  2cb0 b720               	lda [a0],y
   863  2cb2 c542               	cmp t0+2
   864                          @r:
   865  2cb4 60                 	rts
   866                          
   867                          ; WEND: back to the WHILE, which tests again
   868                          st_wend:
   869  2cb5 206825             	jsr fl_toptype
   870  2cb8 c90300             	cmp #F_WHILE
   871  2cbb d006               	bne @ww
   872  2cbd 209f25             	jsr fl_resume
   873  2cc0 4c8a1c             	jmp newstmt
   874                          @ww:
   875  2cc3 a90f004c721f       	+ERROR E_WW
   876                          
   877                          st_repeat:
   878  2cc9 a90400             	lda #F_REPEAT
   879  2ccc 4cce25             	jmp fl_pushf
   880                          
   881                          st_until:
   882  2ccf 206825             	jsr fl_toptype
   883  2cd2 c90400             	cmp #F_REPEAT
   884  2cd5 d01f               	bne @ur
   885  2cd7 200884             	jsr evaltruth
   886  2cda a03000b7388520c8...	+LDD32 D_CSP, a0
   887  2ce7 a500               	lda d0
   888  2ce9 0502               	ora d0+2
   889  2ceb f003               	beq @again
   890  2ced 4c8e25             	jmp fl_pop
   891                          @again:
   892  2cf0 209f25             	jsr fl_resume
   893  2cf3 4c8a1c             	jmp newstmt
   894                          @ur:
   895  2cf6 a910004c721f       	+ERROR E_UR
   896                          
   897                          ; ---------------------------------------------------------------- SWITCH
   898                          
   899                          ; SWITCH expr
   900                          ; CASE value [, value ...]     (statements for the case; the next CASE/DEFAULT ends them)
   901                          ; DEFAULT                      (statements when no CASE matches)
   902                          ; ENDSWITCH
   903                          st_switch:
   904  2cfc 207a3f             	jsr eval
   905  2cff a28000             	ldx #D_VA
   906  2d02 a0c000             	ldy #D_SWVAL
   907  2d05 201f25             	jsr fl_cpv
   908  2d08 a05000a900009738...	+CLRD32 D_SWDEFP
   909  2d14 201826             	jsr fl_scan0
   910                          @l:
   911  2d17 203426             	jsr fl_nextpk
   912  2d1a 9006               	bcc @c
   913  2d1c a913004c721f       	+ERROR E_SW
   914                          @c:
   915  2d22 c99e00             	cmp #TK_SWITCH
   916  2d25 f018               	beq @nest
   917  2d27 c9a100             	cmp #TK_ENDSWITCH
   918  2d2a f017               	beq @endsw
   919  2d2c a614               	ldx d5
   920  2d2e d00a               	bne @n
   921  2d30 c9a000             	cmp #TK_DEFAULT
   922  2d33 f04c               	beq @def
   923  2d35 c99f00             	cmp #TK_CASE
   924  2d38 f07c               	beq @case
   925                          @n:
   926  2d3a 205e10             	jsr skipstmt
   927  2d3d 80d8               	bra @l
   928                          @nest:
   929  2d3f e614               	inc d5
   930  2d41 80f7               	bra @n
   931                          @endsw:
   932  2d43 c614               	dec d5
   933  2d45 1032               	bpl @n1
   934                          	; no CASE matched
   935  2d47 a05000b7388540c8...	+LDD32 D_SWDEFP, t0
   936  2d54 0540               	ora t0
   937  2d56 f01b               	beq @past
   938  2d58 a5408520a5428522   	+MOV32 t0, a0
   939  2d60 a05400b7388524c8...	+LDD32 D_SWDEFL, a1
   940  2d6d 205126             	jsr fl_go
   941  2d70 4c8a1c             	jmp newstmt
   942                          @past:
   943  2d73 20f22b             	jsr fl_past1
   944  2d76 4c8a1c             	jmp newstmt
   945                          @n1:
   946  2d79 e620d002e622       	+INC32 a0
   947  2d7f 80b9               	bra @n
   948                          @def:
   949  2d81 a05000b738c8c817...	+TSTD32 D_SWDEFP
   950  2d8a d0ed               	bne @n1
   951  2d8c a5208540a5228542   	+MOV32 a0, t0
   952  2d94 e640d002e642       	+INC32 t0
   953  2d9a a05000a5409738c8...	+STD32 t0, D_SWDEFP
   954  2da7 a05400a5249738c8...	+STD32 a1, D_SWDEFL
   955  2db4 80c3               	bra @n1
   956                          @case:
   957  2db6 a5208534a5228536   	+MOV32 a0, a5
   958  2dbe e634d002e636       	+INC32 a5
   959  2dc4 a02800a5249738c8...	+STD32 a1, D_CURLIN		; for errors in the values
   960                          @cl:
   961  2dd1 207a3f             	jsr eval
   962  2dd4 a2c000             	ldx #D_SWVAL
   963  2dd7 a09000             	ldy #D_VB
   964  2dda 201f25             	jsr fl_cpv
   965  2ddd a91100             	lda #OP_EQ
   966  2de0 8500               	sta d0
   967  2de2 6402               	stz d0+2
   968  2de4 206a43             	jsr binop
   969  2de7 a08800b738c8c817...	+TSTD32 D_VA+8
   970  2df0 d02a               	bne @match
   971  2df2 20c324             	jsr fl_peek
   972  2df5 c92c00             	cmp #','
   973  2df8 d008               	bne @cn
   974  2dfa e634d002e636       	+INC32 a5
   975  2e00 80cf               	bra @cl
   976                          @cn:
   977  2e02 a5348520a5368522   	+MOV32 a5, a0
   978  2e0a a02800b7388524c8...	+LDD32 D_CURLIN, a1
   979  2e17 6414               	stz d5
   980  2e19 821eff             	brl @n
   981                          @match:
   982  2e1c a5348520a5368522   	+MOV32 a5, a0
   983  2e24 205e10             	jsr skipstmt			; past the rest of the values
   984  2e27 a5208534a5228536   	+MOV32 a0, a5
   985  2e2f a05800e220a90097...	+CLRDB D_SLIF
   986  2e3a 4c8a1c             	jmp newstmt
   987                          
   988                          ; CASE or DEFAULT reached by running: the end of a case. Go past ENDSWITCH
   989                          st_case:
   990  2e3d 201826             	jsr fl_scan0
   991                          @l:
   992  2e40 203426             	jsr fl_nextpk
   993  2e43 b01a               	bcs @sw
   994  2e45 c99e00             	cmp #TK_SWITCH
   995  2e48 d004               	bne @e
   996  2e4a e614               	inc d5
   997  2e4c 800c               	bra @n
   998                          @e:
   999  2e4e c9a100             	cmp #TK_ENDSWITCH
  1000  2e51 d007               	bne @n
  1001  2e53 c614               	dec d5
  1002  2e55 1003               	bpl @n
  1003  2e57 4c4526             	jmp fl_past
  1004                          @n:
  1005  2e5a 205e10             	jsr skipstmt
  1006  2e5d 80e1               	bra @l
  1007                          @sw:
  1008  2e5f a913004c721f       	+ERROR E_SW
  1009                          
  1010                          ; ---------------------------------------------------------------- FOR, NEXT
  1011                          
  1012                          st_for:
  1013  2e65 20f538             	jsr getname
  1014  2e68 a73429ff00         	+GETC a5
  1015  2e6d c92800             	cmp #'('
  1016  2e70 f04e               	beq @sn
  1017  2e72 a51c               	lda d7
  1018  2e74 c90400             	cmp #K_STR
  1019  2e77 d006               	bne @nt
  1020  2e79 a903004c721f       	+ERROR E_TM
  1021                          @nt:
  1022  2e7f 20a53a             	jsr scalar			; -> A1
  1023  2e82 a04800a5249738c8...	+STD32 a1, D_FORVAR
  1024  2e8f a51c               	lda d7
  1025  2e91 a05c009738         	+STD D_FORKIND
  1026  2e96 a93d00850020fe0f   	+EXPECT '='
  1027  2e9e 20af83             	jsr evalnum
  1028  2ea1 a04800b7388524c8...	+LDD32 D_FORVAR, a1
  1029  2eae a05c00b738         	+LDD D_FORKIND
  1030  2eb3 851c               	sta d7
  1031  2eb5 207d3e             	jsr assign
  1032  2eb8 20c324             	jsr fl_peek
  1033  2ebb c9c200             	cmp #TK_TO
  1034  2ebe f006               	beq @to
  1035                          @sn:
  1036  2ec0 a900004c721f       	+ERROR E_SN
  1037                          @to:
  1038  2ec6 e634d002e636       	+INC32 a5
  1039  2ecc 20af83             	jsr evalnum
  1040  2ecf 20862f             	jsr forconv
  1041  2ed2 a28000             	ldx #D_VA
  1042  2ed5 a0d000             	ldy #D_FORLIM
  1043  2ed8 201f25             	jsr fl_cpv
  1044  2edb 20c324             	jsr fl_peek
  1045  2ede c9c300             	cmp #TK_STEP
  1046  2ee1 d00b               	bne @one
  1047  2ee3 e634d002e636       	+INC32 a5
  1048  2ee9 20af83             	jsr evalnum
  1049  2eec 8028               	bra @st
  1050                          @one:
  1051  2eee a90100             	lda #T_INT
  1052  2ef1 a080009738         	+STD D_VA
  1053  2ef6 a08400a900009738...	+CLRD32 D_VA+4
  1054  2f02 a08800a900009738...	+CLRD32 D_VA+8
  1055  2f0e a90100             	lda #1
  1056  2f11 a088009738         	+STD D_VA+8
  1057                          @st:
  1058  2f16 20862f             	jsr forconv
  1059  2f19 a28000             	ldx #D_VA
  1060  2f1c a0e000             	ldy #D_FORSTEP
  1061  2f1f 201f25             	jsr fl_cpv
  1062                          	; a FOR for the same variable that's still on the stack goes, with everything above it
  1063  2f22 204b25             	jsr fl_csp
  1064  2f25 a04800b738851cc8...	+LDD32 D_FORVAR, d7
  1065                          @fl:
  1066  2f32 206b25             	jsr fl_type
  1067  2f35 f019               	beq @push
  1068  2f37 c90500             	cmp #F_CALL
  1069  2f3a f014               	beq @push
  1070  2f3c c90100             	cmp #F_FOR
  1071  2f3f d00a               	bne @fn
  1072  2f41 200826             	jsr fl_isvar
  1073  2f44 d005               	bne @fn
  1074  2f46 208e25             	jsr fl_pop
  1075  2f49 8005               	bra @push
  1076                          @fn:
  1077  2f4b 207e25             	jsr fl_skip
  1078  2f4e 80e2               	bra @fl
  1079                          @push:
  1080  2f50 a90100             	lda #F_FOR
  1081  2f53 20ce25             	jsr fl_pushf
  1082  2f56 a05c00b738         	+LDD D_FORKIND
  1083  2f5b a00200             	ldy #FR_KIND
  1084  2f5e 9720               	sta [a0],y
  1085  2f60 a04800b7388540c8...	+LDD32 D_FORVAR, t0
  1086  2f6d a00400             	ldy #FR_VAR
  1087  2f70 200725             	jsr fl_st0
  1088  2f73 38                 	sec				; limit and step (they're next to each other)
  1089  2f74 a520               	lda a0
  1090  2f76 e538               	sbc a6
  1091  2f78 18                 	clc
  1092  2f79 691000             	adc #FR_LIMIT
  1093  2f7c a8                 	tay
  1094  2f7d a2d000             	ldx #D_FORLIM
  1095  2f80 a91000             	lda #16
  1096  2f83 4c2225             	jmp fl_cpn
  1097                          
  1098                          ; the FOR limit or step in VA to the type of the loop variable
  1099                          forconv:
  1100  2f86 18a5386980008520...	+LEAD D_VA, a0
  1101  2f95 a05c00b738         	+LDD D_FORKIND
  1102  2f9a c90300             	cmp #K_FLT
  1103  2f9d d003               	bne @i
  1104  2f9f 4cf378             	jmp toflt
  1105                          @i:
  1106  2fa2 4c9b78             	jmp toint
  1107                          
  1108                          st_next:
  1109  2fa5 641c641e           	+CLR32 d7			; variable address, 0 = any
  1110  2fa9 20c324             	jsr fl_peek
  1111  2fac 201910             	jsr isalpha
  1112  2faf b017               	bcs @find
  1113  2fb1 20f538             	jsr getname
  1114  2fb4 20d239             	jsr findvar
  1115  2fb7 a5200522           	+TST32 a0
  1116  2fbb f034               	beq @nf
  1117  2fbd 20803a             	jsr vardata
  1118  2fc0 a524851ca526851e   	+MOV32 a1, d7
  1119                          @find:
  1120  2fc8 204b25             	jsr fl_csp
  1121                          @l:
  1122  2fcb 206b25             	jsr fl_type
  1123  2fce f021               	beq @nf
  1124  2fd0 c90100             	cmp #F_FOR
  1125  2fd3 d00b               	bne @skip
  1126  2fd5 a51c051e           	+TST32 d7
  1127  2fd9 f01c               	beq @found
  1128  2fdb 200826             	jsr fl_isvar
  1129  2fde f017               	beq @found
  1130                          @skip:
  1131  2fe0 a720               	lda [a0]
  1132  2fe2 c90200             	cmp #F_GOSUB
  1133  2fe5 f00a               	beq @nf
  1134  2fe7 c90500             	cmp #F_CALL
  1135  2fea f005               	beq @nf
  1136  2fec 207e25             	jsr fl_skip
  1137  2fef 80da               	bra @l
  1138                          @nf:
  1139  2ff1 a907004c721f       	+ERROR E_NF
  1140                          @found:
  1141  2ff7 a03000a5209738c8...	+STD32 a0, D_CSP
  1142  3004 a5208528a522852a   	+MOV32 a0, a2			; the frame
  1143  300c a00400             	ldy #FR_VAR
  1144  300f a22400             	ldx #a1
  1145  3012 201225             	jsr fl_ldl
  1146  3015 a00200             	ldy #FR_KIND
  1147  3018 b728               	lda [a2],y
  1148  301a c90300             	cmp #K_FLT
  1149  301d d003               	bne @int
  1150  301f 4caa30             	jmp @flt
  1151                          @int:
  1152                          	; integer: var += step, compare with the limit
  1153  3022 c90100             	cmp #K_INT
  1154  3025 d010               	bne @long
  1155  3027 a724               	lda [a1]
  1156  3029 8504               	sta d1
  1157  302b a00200             	ldy #2
  1158  302e b724               	lda [a1],y
  1159  3030 8506               	sta d1+2
  1160  3032 207831             	jsr fl_sx
  1161  3035 800f               	bra @ia
  1162                          @long:
  1163  3037 a00000             	ldy #0
  1164  303a a20000             	ldx #d0
  1165  303d 208531             	jsr fl_lda1
  1166  3040 a20400             	ldx #d1
  1167  3043 208531             	jsr fl_lda1
  1168                          @ia:
  1169  3046 18                 	clc
  1170  3047 a02800             	ldy #FR_STEP+8
  1171  304a a504               	lda d1
  1172  304c 7728               	adc [a2],y
  1173  304e 8504               	sta d1
  1174  3050 c8                 	iny
  1175  3051 c8                 	iny
  1176  3052 a506               	lda d1+2
  1177  3054 7728               	adc [a2],y
  1178  3056 8506               	sta d1+2
  1179  3058 a02400             	ldy #FR_STEP+4
  1180  305b a500               	lda d0
  1181  305d 7728               	adc [a2],y
  1182  305f 8500               	sta d0
  1183  3061 c8                 	iny
  1184  3062 c8                 	iny
  1185  3063 a502               	lda d0+2
  1186  3065 7728               	adc [a2],y
  1187  3067 8502               	sta d0+2
  1188  3069 a00200             	ldy #FR_KIND
  1189  306c b728               	lda [a2],y
  1190  306e c90100             	cmp #K_INT
  1191  3071 d010               	bne @sl
  1192  3073 a504               	lda d1
  1193  3075 8724               	sta [a1]
  1194  3077 a00200             	ldy #2
  1195  307a a506               	lda d1+2
  1196  307c 9724               	sta [a1],y
  1197  307e 207831             	jsr fl_sx			; compare the 32 bit value, sign extended
  1198  3081 800f               	bra @ic
  1199                          @sl:
  1200  3083 a00000             	ldy #0
  1201  3086 a20000             	ldx #d0
  1202  3089 209231             	jsr fl_sta1
  1203  308c a20400             	ldx #d1
  1204  308f 209231             	jsr fl_sta1
  1205                          @ic:
  1206  3092 a01400             	ldy #FR_LIMIT+4
  1207  3095 a20800             	ldx #d2
  1208  3098 201225             	jsr fl_ldl
  1209  309b a20c00             	ldx #d3
  1210  309e 201225             	jsr fl_ldl
  1211  30a1 203679             	jsr cmp64			; D4 = 1 equal, 2 less, 4 greater (var vs limit)
  1212  30a4 a02600             	ldy #FR_STEP+6			; the sign of the step
  1213  30a7 829700             	brl @test
  1214                          @flt:
  1215  30aa a5248520a5268522   	+MOV32 a1, a0
  1216  30b2 a9e0fc852ca91b00...	+LDI32 FPACC, a3
  1217  30bc 20cb77             	jsr fcopy
  1218  30bf a5288520a52a8522   	+MOV32 a2, a0
  1219  30c7 18a5206924008520...	+ADDI32 FR_STEP+4, a0
  1220  30d6 a9f0fc852ca91b00...	+LDI32 FPARG, a3
  1221  30e0 20cb77             	jsr fcopy
  1222  30e3 e220               	+A8
  1223  30e5 a920               	lda #X
  1224  30e7 8f44fc1b           	sta FP_ADD
  1225  30eb c220               	+A16
  1226  30ed 203d78             	jsr fcheck
  1227  30f0 a9e0fc8520a91b00...	+LDI32 FPACC, a0
  1228  30fa a524852ca526852e   	+MOV32 a1, a3
  1229  3102 20cb77             	jsr fcopy
  1230  3105 a5288520a52a8522   	+MOV32 a2, a0
  1231  310d 18a5206914008520...	+ADDI32 FR_LIMIT+4, a0
  1232  311c a9f0fc852ca91b00...	+LDI32 FPARG, a3
  1233  3126 20cb77             	jsr fcopy
  1234  3129 e220               	+A8
  1235  312b a920               	lda #X
  1236  312d 8f4ffc1b           	sta FP_CMP
  1237  3131 afbffc1b           	lda FPCOND
  1238  3135 c220               	+A16
  1239  3137 29ff00             	and #$00ff
  1240  313a 8510               	sta d4
  1241  313c 6412               	stz d4+2
  1242  313e a02c00             	ldy #FR_STEP+12			; the sign of the step (the byte at +13)
  1243                          @test:
  1244  3141 b728               	lda [a2],y
  1245  3143 3007               	bmi @neg
  1246  3145 a510               	lda d4
  1247  3147 290300             	and #3				; step >= 0: go on while var <= limit
  1248  314a 8005               	bra @t
  1249                          @neg:
  1250  314c a510               	lda d4
  1251  314e 290500             	and #5				; step < 0: go on while var >= limit
  1252                          @t:
  1253  3151 aa                 	tax
  1254  3152 a5288520a52a8522   	+MOV32 a2, a0
  1255  315a 8a                 	txa
  1256  315b f006               	beq @done
  1257  315d 209f25             	jsr fl_resume
  1258  3160 4c8a1c             	jmp newstmt
  1259                          @done:
  1260  3163 208e25             	jsr fl_pop
  1261  3166 20c324             	jsr fl_peek
  1262  3169 c92c00             	cmp #','
  1263  316c d009               	bne @r
  1264  316e e634d002e636       	+INC32 a5
  1265  3174 4ca52f             	jmp st_next
  1266                          @r:
  1267  3177 60                 	rts
  1268                          
  1269                          ; D0 = the sign of D1, extended
  1270                          fl_sx:
  1271  3178 a20000             	ldx #0
  1272  317b a506               	lda d1+2
  1273  317d 1001               	bpl @p
  1274  317f ca                 	dex
  1275                          @p:
  1276  3180 8600               	stx d0
  1277  3182 8602               	stx d0+2
  1278  3184 60                 	rts
  1279                          
  1280                          ; the long at [A1],Y to the pseudo register at X (fl_lda1), or back (fl_sta1). Y + 4
  1281                          fl_lda1:
  1282  3185 b724               	lda [a1],y
  1283  3187 9500               	sta 0,x
  1284  3189 c8                 	iny
  1285  318a c8                 	iny
  1286  318b b724               	lda [a1],y
  1287  318d 9502               	sta 2,x
  1288  318f c8                 	iny
  1289  3190 c8                 	iny
  1290  3191 60                 	rts
  1291                          fl_sta1:
  1292  3192 b500               	lda 0,x
  1293  3194 9724               	sta [a1],y
  1294  3196 c8                 	iny
  1295  3197 c8                 	iny
  1296  3198 b502               	lda 2,x
  1297  319a 9724               	sta [a1],y
  1298  319c c8                 	iny
  1299  319d c8                 	iny
  1300  319e 60                 	rts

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
    11  319f 20e23c             	jsr target			; -> A1, D7
    12  31a2 d426d424           	+PUSH32 a1
    13  31a6 d41c               	pei (d7)
    14  31a8 a93d00850020fe0f   	+EXPECT '='
    15  31b0 207a3f             	jsr eval
    16  31b3 68                 	pla
    17  31b4 851c               	sta d7
    18  31b6 688524688526       	+POP32 a1
    19  31bc 4c7d3e             	jmp assign
    20                          
    21                          ; PRINT [#n,] items: to file n if there's a #n (D_FOUT, for putc), else to the screen
    22                          st_print:
    23  31bf 207093             	jsr pfile
    24  31c2 202633             	jsr io_peek
    25  31c5 c9cb00             	cmp #TK_USING
    26  31c8 d005               	bne @p
    27  31ca 202a5e             	jsr st_using
    28  31cd 800f               	bra @r
    29                          @p:
    30  31cf 641c               	stz d7				; 1: the last item was ; or , (no new line)
    31  31d1 641e               	stz d7+2
    32  31d3 8015               	bra @l
    33                          @end:
    34  31d5 a51c051e           	+TST32 d7
    35  31d9 d003               	bne @r
    36  31db 20330e             	jsr crlf
    37                          @r:
    38  31de a0f807e220a90097...	+CLRDB D_FOUT			; output back on the screen
    39  31e9 60                 	rts
    40                          @l:
    41  31ea 202633             	jsr io_peek
    42  31ed f0e6               	beq @end
    43  31ef c93a00             	cmp #':'
    44  31f2 f0e1               	beq @end
    45  31f4 c9a200             	cmp #TK_ELSE
    46  31f7 f0dc               	beq @end
    47  31f9 a20100             	ldx #1
    48  31fc 861c               	stx d7
    49  31fe 641e               	stz d7+2
    50  3200 c93b00             	cmp #';'
    51  3203 d008               	bne @c
    52  3205 e634d002e636       	+INC32 a5
    53  320b 80dd               	bra @l
    54                          @c:
    55  320d c92c00             	cmp #','
    56  3210 d04a               	bne @t
    57  3212 e634d002e636       	+INC32 a5
    58  3218 a0f807b73829ff00   	+LDDB D_FOUT
    59  3220 d019               	bne @fz
    60                          @z:
    61  3222 20380e             	jsr space			; to the next 14 column zone
    62  3225 af14fc1b           	lda IO_CON_CURSORH
    63  3229 29ff00             	and #$00ff
    64                          @m:
    65  322c c90e00             	cmp #14
    66  322f 9005               	bcc @mz
    67  3231 e90e00             	sbc #14
    68  3234 80f6               	bra @m
    69                          @mz:
    70  3236 aa                 	tax
    71  3237 d0e9               	bne @z
    72  3239 80af               	bra @l
    73                          @fz:
    74  323b 20ad93             	jsr outcol			; a file: 14 - column MOD 14 spaces
    75  323e a500               	lda d0
    76                          @fm:
    77  3240 c90e00             	cmp #14
    78  3243 9005               	bcc @fmz
    79  3245 e90e00             	sbc #14
    80  3248 80f6               	bra @fm
    81                          @fmz:
    82  324a 49ffff             	eor #$ffff
    83  324d 38                 	sec
    84  324e 690e00             	adc #14
    85  3251 8504               	sta d1
    86                          @fzl:
    87  3253 20380e             	jsr space
    88  3256 c604               	dec d1
    89  3258 d0f9               	bne @fzl
    90  325a 808e               	bra @l
    91                          @t:
    92  325c c9c900             	cmp #TK_TAB
    93  325f d017               	bne @s
    94  3261 e634d002e636       	+INC32 a5
    95  3267 20b832             	jsr parenbytep			; TAB(0) is the first column
    96                          @tl:
    97  326a 20ad93             	jsr outcol
    98  326d a500               	lda d0
    99  326f c504               	cmp d1
   100  3271 b021               	bcs @gl
   101  3273 20380e             	jsr space
   102  3276 80f2               	bra @tl
   103                          @s:
   104  3278 c9ca00             	cmp #TK_SPC
   105  327b d01a               	bne @e
   106  327d e634d002e636       	+INC32 a5
   107  3283 20b832             	jsr parenbytep
   108                          @sl:
   109  3286 a504               	lda d1
   110  3288 29ff00             	and #$00ff
   111  328b f007               	beq @gl
   112  328d 20380e             	jsr space
   113  3290 c604               	dec d1
   114  3292 80f2               	bra @sl
   115                          @gl:
   116  3294 8253ff             	brl @l
   117                          @e:
   118  3297 20c032             	jsr evalp
   119  329a 20e932             	jsr printva
   120  329d 641c               	stz d7
   121  329f 641e               	stz d7+2
   122  32a1 8246ff             	brl @l
   123                          
   124                          ; ( byte expression ) -> D1
   125                          parenbyte:
   126  32a4 a92800850020fe0f   	+EXPECT '('
   127  32ac 20f083             	jsr evalbyte
   128  32af a92900850020fe0f   	+EXPECT ')'
   129  32b7 60                 	rts
   130                          
   131                          ; parenbyte while printing to a file: as evalp
   132                          parenbytep:
   133  32b8 20d132             	jsr io_fsave
   134  32bb 20a432             	jsr parenbyte
   135  32be 8006               	bra io_frest
   136                          
   137                          ; eval while printing (PRINT, WRITE): the expression could call a function that prints
   138                          ; (to the screen or another file), so D_FOUT is 0 while it runs and put back after it
   139                          evalp:
   140  32c0 20d132             	jsr io_fsave
   141  32c3 207a3f             	jsr eval
   142                          	; fall into io_frest
   143                          
   144                          ; (branch here) D_FOUT = what io_fsave kept on the stack, then return
   145                          io_frest:
   146  32c6 68                 	pla
   147  32c7 a0f807e2209738c2...	+STDB D_FOUT
   148  32d0 60                 	rts
   149                          
   150                          ; D_FOUT on the stack (under the return address: the caller pulls it with io_frest), then 0
   151                          io_fsave:
   152  32d1 a0f807b73829ff00   	+LDDB D_FOUT
   153  32d9 aa                 	tax
   154  32da 68                 	pla
   155  32db da                 	phx
   156  32dc 48                 	pha
   157  32dd a0f807e220a90097...	+CLRDB D_FOUT
   158  32e8 60                 	rts
   159                          
   160                          ; print VA: strings as they are, numbers with a space (or -) in front and a space after
   161                          printva:
   162  32e9 a08000b738         	+LDD D_VA
   163  32ee c90300             	cmp #T_STR
   164  32f1 d01d               	bne @n
   165  32f3 a08400b7388520c8...	+LDD32 D_VA+4, a0
   166  3300 a08800b7388504c8...	+LDD32 D_VA+8, d1
   167  330d 4cca0e             	jmp putn
   168                          @n:
   169  3310 20b37b             	jsr numtext			; -> A0
   170  3313 a720               	lda [a0]
   171  3315 29ff00             	and #$00ff
   172  3318 c92d00             	cmp #'-'
   173  331b f003               	beq @p
   174  331d 20380e             	jsr space
   175                          @p:
   176  3320 207f0e             	jsr puts
   177  3323 4c380e             	jmp space
   178                          
   179                          ; peek, -> A = the character (high byte 0), Z set at the end of the line
   180                          io_peek:
   181  3326 20ed0f             	jsr peek
   182  3329 a500               	lda d0
   183  332b 29ff00             	and #$00ff
   184  332e 60                 	rts
   185                          
   186                          ; peeka0 (skip spaces at A0) for the text at A3: A0 = A3 first
   187                          io_pka3:
   188  332f a52c8520a52e8522   	+MOV32 a3, a0
   189                          ; skip spaces at A0 -> A = the next byte (high byte 0), Z set if it's 0. keeps all but A0
   190                          io_pka0:
   191  3337 a720               	lda [a0]
   192  3339 29ff00             	and #$00ff
   193  333c c92000             	cmp #' '
   194  333f d008               	bne @r
   195  3341 e620d002e622       	+INC32 a0
   196  3347 80ee               	bra io_pka0
   197                          @r:
   198  3349 29ff00             	and #$00ff			; Z
   199  334c 60                 	rts
   200                          
   201                          ; ---------------------------------------------------------------- INPUT, LINE INPUT
   202                          
   203                          ; an optional "prompt" followed by ; or , : print it. carry set if it ended with a comma
   204                          io_prompt:
   205  334d 202633             	jsr io_peek
   206  3350 c92200             	cmp #'"'
   207  3353 d01e               	bne @n
   208  3355 207a3f             	jsr eval			; the prompt
   209  3358 20e932             	jsr printva
   210  335b 202633             	jsr io_peek
   211  335e c92c00             	cmp #','
   212  3361 d008               	bne @s
   213  3363 e634d002e636       	+INC32 a5
   214  3369 38                 	sec
   215  336a 60                 	rts
   216                          @s:
   217  336b a93b00850020fe0f   	+EXPECT ';'
   218                          @n:
   219  3373 18                 	clc
   220  3374 60                 	rts
   221                          
   222                          ; Ctrl-Z in INPUT / LINE INPUT
   223                          io_brk:
   224  3375 a02c00b7388534c8...	+LDD32 D_STMT, a5
   225  3382 4c5824             	jmp do_break
   226                          
   227                          st_input:
   228  3385 202633             	jsr io_peek
   229  3388 c92300             	cmp #'#'
   230  338b d003               	bne @nf
   231  338d 4cfa99             	jmp st_finput
   232                          @nf:
   233  3390 a04c00a5349738c8...	+STD32 a5, D_INSAVE
   234                          @again:
   235  339d 204d33             	jsr io_prompt
   236  33a0 b006               	bcs @read
   237  33a2 20500e             	jsr pstr
   238  33a5 3f2000             	!tx "? ",0
   239                          @read:
   240  33a8 d436d434           	+PUSH32 a5
   241  33ac 204c0f             	jsr inputline
   242  33af a500               	lda d0
   243  33b1 30c2               	bmi io_brk
   244  33b3 688534688536       	+POP32 a5
   245  33b9 a520852ca522852e   	+MOV32 a0, a3			; the typed line
   246                          @var:
   247  33c1 d42ed42c           	+PUSH32 a3
   248  33c5 20e23c             	jsr target			; -> A1, D7
   249  33c8 68852c68852e       	+POP32 a3
   250  33ce a52c8520a52e8522   	+MOV32 a3, a0
   251  33d6 209334             	jsr field			; -> A0 = text, D1 = length, A3 after the field (keeps A1, D7)
   252  33d9 203e34             	jsr io_val
   253  33dc d03b               	bne @redo
   254  33de d42ed42c           	+PUSH32 a3
   255  33e2 207d3e             	jsr assign
   256  33e5 68852c68852e       	+POP32 a3
   257  33eb 202633             	jsr io_peek
   258  33ee c92c00             	cmp #','
   259  33f1 d00d               	bne @done
   260  33f3 e634d002e636       	+INC32 a5
   261  33f9 202f33             	jsr io_pka3
   262  33fc f01b               	beq @redo			; not enough typed
   263  33fe 80c1               	bra @var
   264                          @done:
   265  3400 202f33             	jsr io_pka3
   266  3403 f013               	beq @r
   267  3405 20500e             	jsr pstr
   268  3408 3f45787472612069...	!tx "?Extra ignored",13,0
   269                          @r:
   270  3418 60                 	rts
   271                          @redo:
   272  3419 20500e             	jsr pstr
   273  341c 3f5265646f206672...	!tx "?Redo from start",13,0
   274  342e a04c00b7388534c8...	+LDD32 D_INSAVE, a5
   275  343b 825fff             	brl @again
   276                          
   277                          ; the text at A0 (length D1) into VA for a variable of kind D7: a string as it is, or a
   278                          ; number (strnum). Z set if fine, clear if the text isn't a number. keeps A1, A3, D7
   279                          io_val:
   280  343e a51c               	lda d7
   281  3440 c90400             	cmp #K_STR
   282  3443 f029               	beq io_vstr
   283  3445 a5048500a5068502   	+MOV32 d1, d0
   284  344d d426d424           	+PUSH32 a1
   285  3451 d42ed42c           	+PUSH32 a3
   286  3455 d41c               	pei (d7)
   287  3457 205b7e             	jsr strnum
   288  345a 68                 	pla
   289  345b 851c               	sta d7
   290  345d 68852c68852e       	+POP32 a3
   291  3463 688524688526       	+POP32 a1
   292  3469 a5000502           	+TST32 d0
   293  346d 60                 	rts
   294                          ; VA = the string at A0, length D1. Z set
   295                          io_vstr:
   296  346e a08400             	ldy #D_VA+4
   297  3471 a520               	lda a0
   298  3473 9738               	sta [a6],y
   299  3475 c8                 	iny
   300  3476 c8                 	iny
   301  3477 a522               	lda a0+2
   302  3479 9738               	sta [a6],y
   303  347b c8                 	iny
   304  347c c8                 	iny
   305  347d a504               	lda d1
   306  347f 9738               	sta [a6],y
   307  3481 c8                 	iny
   308  3482 c8                 	iny
   309  3483 a506               	lda d1+2
   310  3485 9738               	sta [a6],y
   311  3487 a90300             	lda #T_STR
   312  348a a080009738         	+STD D_VA
   313  348f a90000             	lda #0
   314  3492 60                 	rts
   315                          
   316                          ; the next field of an INPUT line at A0: a quoted string, or text up to a comma (spaces
   317                          ; around it removed). -> A0 = start, D1 = length, A3 = after it (and after its comma)
   318                          field:
   319  3493 203733             	jsr io_pka0
   320  3496 c92200             	cmp #'"'
   321  3499 d00e               	bne @u
   322  349b e620d002e622       	+INC32 a0
   323  34a1 20d034             	jsr io_scanq
   324  34a4 203733             	jsr io_pka0
   325  34a7 8006               	bra @comma
   326                          @u:
   327  34a9 a92c00             	lda #','
   328  34ac 20ff34             	jsr io_scanu
   329                          @comma:
   330  34af a720               	lda [a0]
   331  34b1 29ff00             	and #$00ff
   332  34b4 c92c00             	cmp #','
   333  34b7 d006               	bne @r
   334  34b9 e620d002e622       	+INC32 a0
   335                          @r:
   336  34bf a520852ca522852e   	+MOV32 a0, a3
   337  34c7 a5288520a52a8522   	+MOV32 a2, a0
   338  34cf 60                 	rts
   339                          
   340                          ; A0 just after an opening quote: A2 = A0, D1 = the length up to the closing quote (or the
   341                          ; end of the line), A0 after the closing quote (or at the zero)
   342                          io_scanq:
   343  34d0 a5208528a522852a   	+MOV32 a0, a2
   344  34d8 a00000             	ldy #0
   345                          @l:
   346  34db b728               	lda [a2],y
   347  34dd 29ff00             	and #$00ff
   348  34e0 f00a               	beq @e
   349  34e2 c8                 	iny
   350  34e3 c92200             	cmp #'"'
   351  34e6 d0f3               	bne @l
   352  34e8 98                 	tya
   353  34e9 3a                 	dec
   354  34ea 8001               	bra @s
   355                          @e:
   356  34ec 98                 	tya
   357                          @s:
   358  34ed 8504               	sta d1
   359  34ef 6406               	stz d1+2
   360                          ; A0 = A2 + Y
   361                          io_a0y:
   362  34f1 98                 	tya
   363  34f2 18                 	clc
   364  34f3 6528               	adc a2
   365  34f5 8520               	sta a0
   366  34f7 a52a               	lda a2+2
   367  34f9 690000             	adc #0
   368  34fc 8522               	sta a0+2
   369  34fe 60                 	rts
   370                          
   371                          ; text at A0 up to a zero, a comma or the character A: A2 = A0, A0 at the end, D1 = the
   372                          ; length without the spaces at the end
   373                          io_scanu:
   374  34ff 8580               	sta io_stop
   375  3501 a5208528a522852a   	+MOV32 a0, a2
   376  3509 a00000             	ldy #0
   377                          @l:
   378  350c b728               	lda [a2],y
   379  350e 29ff00             	and #$00ff
   380  3511 f00c               	beq @e
   381  3513 c92c00             	cmp #','
   382  3516 f007               	beq @e
   383  3518 c580               	cmp io_stop
   384  351a f003               	beq @e
   385  351c c8                 	iny
   386  351d 80ed               	bra @l
   387                          @e:
   388  351f 20f134             	jsr io_a0y
   389                          @t:
   390  3522 98                 	tya				; trim spaces off the end
   391  3523 f00c               	beq @z
   392  3525 88                 	dey
   393  3526 b728               	lda [a2],y
   394  3528 29ff00             	and #$00ff
   395  352b c92000             	cmp #' '
   396  352e f0f2               	beq @t
   397  3530 c8                 	iny
   398                          @z:
   399  3531 8404               	sty d1
   400  3533 6406               	stz d1+2
   401  3535 60                 	rts
   402                          
   403                          ; LINE INPUT ["prompt";] string variable: the whole line
   404                          st_line:
   405  3536 202633             	jsr io_peek
   406  3539 c98400             	cmp #TK_INPUT
   407  353c f003               	beq @i
   408  353e 4c8c4a             	jmp st_gline
   409                          @i:
   410  3541 e634d002e636       	+INC32 a5
   411  3547 202633             	jsr io_peek
   412  354a c92300             	cmp #'#'
   413  354d d003               	bne @nf
   414  354f 4ced9a             	jmp st_flinput
   415                          @nf:
   416  3552 204d33             	jsr io_prompt
   417  3555 20e23c             	jsr target
   418  3558 a51c               	lda d7
   419  355a c90400             	cmp #K_STR
   420  355d d03c               	bne @tm
   421  355f d426d424           	+PUSH32 a1
   422  3563 d436d434           	+PUSH32 a5
   423  3567 204c0f             	jsr inputline
   424  356a a500               	lda d0
   425  356c 1003               	bpl @ok
   426  356e 4c7533             	jmp io_brk
   427                          @ok:
   428  3571 688534688536       	+POP32 a5
   429  3577 688524688526       	+POP32 a1
   430  357d a00000             	ldy #0
   431                          @len:
   432  3580 b720               	lda [a0],y
   433  3582 29ff00             	and #$00ff
   434  3585 f003               	beq @le
   435  3587 c8                 	iny
   436  3588 80f6               	bra @len
   437                          @le:
   438  358a 8404               	sty d1
   439  358c 6406               	stz d1+2
   440  358e 206e34             	jsr io_vstr
   441  3591 a90400             	lda #K_STR
   442  3594 851c               	sta d7
   443  3596 641e               	stz d7+2
   444  3598 4c7d3e             	jmp assign
   445                          @tm:
   446  359b a903004c721f       	+ERROR E_TM
   447                          
   448                          ; ---------------------------------------------------------------- READ, DATA, RESTORE
   449                          
   450                          st_read:
   451                          @l:
   452  35a1 20e23c             	jsr target			; -> A1, D7
   453  35a4 d426d424           	+PUSH32 a1
   454  35a8 d41c               	pei (d7)
   455  35aa 20ef35             	jsr dataitem			; -> A0, D1
   456  35ad 68                 	pla
   457  35ae 851c               	sta d7
   458  35b0 688524688526       	+POP32 a1
   459  35b6 203e34             	jsr io_val
   460  35b9 d014               	bne @sn
   461  35bb 207d3e             	jsr assign
   462  35be 202633             	jsr io_peek
   463  35c1 c92c00             	cmp #','
   464  35c4 d008               	bne @r
   465  35c6 e634d002e636       	+INC32 a5
   466  35cc 80d3               	bra @l
   467                          @r:
   468  35ce 60                 	rts
   469                          @sn:
   470  35cf a03400b7388540c8...	+LDD32 D_DATLIN, t0		; the error is in the DATA line
   471  35dc a02800a5409738c8...	+STD32 t0, D_CURLIN
   472  35e9 a900004c721f       	+ERROR E_SN
   473                          
   474                          ; the next DATA item -> A0 = text, D1 = length
   475                          dataitem:
   476  35ef a03800b7388520c8...	+LDD32 D_DATPTR, a0
   477  35fc a03400b7388524c8...	+LDD32 D_DATLIN, a1
   478  3609 a05a00b73829ff00   	+LDDB D_DATIN
   479  3611 f015               	beq @search
   480  3613 c90100             	cmp #1
   481  3616 f035               	beq @item
   482  3618 203733             	jsr io_pka0			; after an item: a comma, or the end of the statement
   483  361b c92c00             	cmp #','
   484  361e d008               	bne @search
   485  3620 e620d002e622       	+INC32 a0
   486  3626 8025               	bra @item
   487                          @search:
   488  3628 a724               	lda [a1]			; no program at all
   489  362a f069               	beq @od
   490                          @sl:
   491  362c 203733             	jsr io_pka0
   492  362f f00d               	beq @next
   493  3631 c93a00             	cmp #':'
   494  3634 f008               	beq @next
   495  3636 c98300             	cmp #TK_DATA
   496  3639 f00c               	beq @found
   497  363b 205e10             	jsr skipstmt
   498                          @next:
   499  363e 20b010             	jsr nextstmt
   500  3641 a500               	lda d0
   501  3643 3050               	bmi @od
   502  3645 80e5               	bra @sl
   503                          @found:
   504  3647 e620d002e622       	+INC32 a0
   505                          @item:
   506  364d 203733             	jsr io_pka0
   507  3650 c92200             	cmp #'"'
   508  3653 d00b               	bne @u
   509  3655 e620d002e622       	+INC32 a0
   510  365b 20d034             	jsr io_scanq
   511  365e 8006               	bra @save
   512                          @u:
   513  3660 a93a00             	lda #':'
   514  3663 20ff34             	jsr io_scanu
   515                          @save:
   516  3666 a03800a5209738c8...	+STD32 a0, D_DATPTR
   517  3673 a03400a5249738c8...	+STD32 a1, D_DATLIN
   518  3680 a90200             	lda #2
   519  3683 a05a00e2209738c2...	+STDB D_DATIN
   520  368c a5288520a52a8522   	+MOV32 a2, a0
   521  3694 60                 	rts
   522                          @od:
   523  3695 a909004c721f       	+ERROR E_OD
   524                          
   525                          ; RESTORE [line]
   526                          st_restore:
   527  369b 20ed0f             	jsr peek
   528  369e 204110             	jsr isjump
   529  36a1 b00f               	bcs @top
   530  36a3 202e06             	jsr jumpline
   531  36a6 203e0b             	jsr findline
   532  36a9 a5040506           	+TST32 d1
   533  36ad f015               	beq @us
   534  36af 4c6f0d             	jmp restore_at
   535                          @top:
   536  36b2 18a5386900408520...	+LEAD D_SIZE, a0
   537  36c1 4c6f0d             	jmp restore_at
   538                          @us:
   539  36c4 a902004c721f       	+ERROR E_US
   540                          
   541                          ; ---------------------------------------------------------------- DIM
   542                          
   543                          ; the SUBBLK bytes on the stack (as the caller sees them at S+1) are at A2 (bank 0)
   544                          st_dim:
   545  36ca 20f538             	jsr getname
   546  36cd a734               	lda [a5]
   547  36cf 29ff00             	and #$00ff
   548  36d2 c92800             	cmp #'('
   549  36d5 d054               	bne @sn
   550  36d7 3b                 	tsc
   551  36d8 38                 	sec
   552  36d9 e94800             	sbc #SUBBLK
   553  36dc 1b                 	tcs
   554  36dd 20ff3b             	jsr subscripts			; -> D6 = number of dimensions, the largest indexes at S+1
   555  36e0 203737             	jsr io_sub
   556  36e3 a618               	ldx d6
   557  36e5 a00000             	ldy #0
   558                          @c:
   559  36e8 18                 	clc				; counts are one more than the largest index
   560  36e9 b728               	lda [a2],y
   561  36eb 690100             	adc #1
   562  36ee 9728               	sta [a2],y
   563  36f0 c8                 	iny
   564  36f1 c8                 	iny
   565  36f2 b728               	lda [a2],y
   566  36f4 690000             	adc #0
   567  36f7 9728               	sta [a2],y
   568  36f9 c8                 	iny
   569  36fa c8                 	iny
   570  36fb ca                 	dex
   571  36fc d0ea               	bne @c
   572  36fe a51c               	lda d7
   573  3700 098000             	ora #$80
   574  3703 851c               	sta d7
   575  3705 20d239             	jsr findvar
   576  3708 a5200522           	+TST32 a0
   577  370c d023               	bne @dd
   578  370e 203737             	jsr io_sub
   579  3711 20be3d             	jsr makearray
   580  3714 3b                 	tsc
   581  3715 18                 	clc
   582  3716 694800             	adc #SUBBLK
   583  3719 1b                 	tcs
   584  371a 202633             	jsr io_peek
   585  371d c92c00             	cmp #','
   586  3720 d008               	bne @r
   587  3722 e634d002e636       	+INC32 a5
   588  3728 80a0               	bra st_dim
   589                          @r:
   590  372a 60                 	rts
   591                          @sn:
   592  372b a900004c721f       	+ERROR E_SN
   593                          @dd:
   594  3731 a90b004c721f       	+ERROR E_DD
   595                          
   596                          ; A2 = the caller's S+1 (S+3 here)
   597                          io_sub:
   598  3737 3b                 	tsc
   599  3738 1a                 	inc
   600  3739 1a                 	inc
   601  373a 1a                 	inc
   602  373b 8528               	sta a2
   603  373d 642a               	stz a2+2
   604  373f 60                 	rts
   605                          
   606                          ; ---------------------------------------------------------------- LOMEM, HIMEM
   607                          
   608                          ; HIMEM address: the last byte the variables can use. Clears the variables
   609                          st_himem:
   610  3740 20e683             	jsr evaladdr
   611  3743 a5048500a5068502   	+MOV32 d1, d0
   612  374b a502c91700d005a5...	+CMPI32 BASTOP, d0		; (below the file buffers)
   613  3757 b06d               	bcs io_fc
   614  3759 a01000b7388508c8...	+LDD32 D_PRGEND, d2
   615  3766 18a5086900048508...	+ADDI32 1024, d2
   616  3775 a502c50ad004a500...	+CMP32 d2, d0
   617  377f 9045               	bcc io_fc
   618  3781 a5008504a5028506   	+MOV32 d0, d1			; not over the sprite area or shapes in use
   619  3789 a5388500a53a8502   	+MOV32 a6, d0
   620  3791 20cfad             	jsr sx_block
   621  3794 a5048500a5068502   	+MOV32 d1, d0
   622  379c a00800a5009738c8...	+STD32 d0, D_HIMEM
   623  37a9 e600d002e602       	+INC32 d0
   624  37af a500               	lda d0
   625  37b1 29feff             	and #$fffe
   626  37b4 8500               	sta d0
   627  37b6 a00c00a5009738c8...	+STD32 d0, D_MEMTOP
   628  37c3 4c0c0d             	jmp clear_all
   629                          io_fc:
   630  37c6 a906004c721f       	+ERROR E_FC
   631                          
   632                          ; LOMEM address: use the BASIC buffer there, or start a new empty one there
   633                          st_lomem:
   634  37cc 20e683             	jsr evaladdr
   635  37cf a5048500a5068502   	+MOV32 d1, d0
   636  37d7 a500               	lda d0
   637  37d9 4a                 	lsr
   638  37da b0ea               	bcs io_fc
   639  37dc a502c90100d005a5...	+CMPI32 DEF_LOMEM, d0
   640  37e8 90dc               	bcc io_fc
   641  37ea 201c95             	jsr closeall			; (the files belong to this block)
   642  37ed d43ad438           	+PUSH32 a6
   643  37f1 a5008538a502853a   	+MOV32 d0, a6
   644  37f9 208102             	jsr checkblock
   645  37fc d003               	bne +
   646  37fe 82a500             	brl @use
   647                          +	; nothing there: a new buffer, up to the same HIMEM (or the default HIMEM if the
   648                          	; current one is below the new buffer)
   649  3801 a301               	lda 1,s
   650  3803 8520               	sta a0
   651  3805 a303               	lda 3,s
   652  3807 8522               	sta a0+2
   653  3809 a00800             	ldy #D_HIMEM
   654  380c b720               	lda [a0],y
   655  380e 8500               	sta d0
   656  3810 c8                 	iny
   657  3811 c8                 	iny
   658  3812 b720               	lda [a0],y
   659  3814 8502               	sta d0+2
   660  3816 a502c91700d005a5...	+CMPI32 BASTOP, d0
   661  3822 900a               	bcc @hb
   662  3824 a9ffff8500a91600...	+LDI32 DEF_HIMEM, d0
   663                          @hb:
   664  382e a5388504a53a8506   	+MOV32 a6, d1
   665  3836 18a5046900448504...	+ADDI32 D_SIZE+1024, d1
   666  3845 a502c506d004a500...	+CMP32 d1, d0
   667  384f b01f               	bcs @hm
   668  3851 a9ffff8500a91600...	+LDI32 DEF_HIMEM, d0
   669  385b a502c506d004a500...	+CMP32 d1, d0
   670  3865 b009               	bcs @hm
   671  3867 68853868853a       	+POP32 a6
   672  386d 8256ff             	brl io_fc
   673                          @hm:
   674  3870 a5008504a5028506   	+MOV32 d0, d1			; not over the sprite area or shapes in use (an
   675  3878 a5388500a53a8502   	+MOV32 a6, d0			; error goes back to the old block)
   676  3880 a301               	lda 1,s
   677  3882 8538               	sta a6
   678  3884 a303               	lda 3,s
   679  3886 853a               	sta a6+2
   680  3888 20cfad             	jsr sx_block
   681  388b a5008538a502853a   	+MOV32 d0, a6
   682  3893 a5048500a5068502   	+MOV32 d1, d0
   683  389b 207d03             	jsr setup
   684  389e 20ec0c             	jsr do_new
   685  38a1 68                 	pla
   686  38a2 68                 	pla
   687  38a3 4c9104             	jmp ready
   688                          @use:
   689  38a6 68                 	pla
   690  38a7 68                 	pla
   691  38a8 a538               	lda a6
   692  38aa 8f001000           	sta+3 BPTR
   693  38ae a53a               	lda a6+2
   694  38b0 8f021000           	sta+3 BPTR+2
   695  38b4 206d03             	jsr nofiles			; (closed with the old block: none of its files are open)
   696  38b7 a05207e220a90097...	+CLRDB D_LBLOK
   697  38c2 20dc02             	jsr checkprog
   698  38c5 f003               	beq @ok
   699  38c7 200c0d             	jsr clear_all
   700                          @ok:
   701  38ca a04000a900009738...	+CLRD32 D_CONTPTR
   702  38d6 18a5386900288520...	+LEAD D_CSTTOP, a0
   703  38e5 a03000a5209738c8...	+STD32 a0, D_CSP
   704  38f2 4c9104             	jmp ready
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
    13  38f5 20ed0f             	jsr peek
    14  38f8 a500               	lda d0
    15  38fa 29ff00             	and #$00ff
    16  38fd 207939             	jsr xp_alpha
    17  3900 b071               	bcs @sn
    18  3902 a06000             	ldy #D_NAME
    19                          @l:
    20  3905 a734               	lda [a5]
    21  3907 29ff00             	and #$00ff
    22  390a 207939             	jsr xp_alpha
    23  390d 9005               	bcc @c
    24  390f 208639             	jsr xp_digit
    25  3912 b01c               	bcs @sfx
    26                          @c:
    27  3914 c96100             	cmp #'a'			; (crunch made it upper case already, apart from DATA/INPUT text)
    28  3917 9003               	bcc @u
    29  3919 e92000             	sbc #$20
    30                          @u:
    31  391c e634d002e636       	+INC32 a5
    32  3922 c08000             	cpy #D_NAME+32
    33  3925 b04c               	bcs @sn
    34  3927 e220               	+A8
    35  3929 9738               	sta [a6],y
    36  392b c220               	+A16
    37  392d c8                 	iny
    38  392e 80d5               	bra @l
    39                          @sfx:
    40  3930 aa                 	tax				; the character after the name
    41  3931 98                 	tya
    42  3932 38                 	sec
    43  3933 e96000             	sbc #D_NAME
    44  3936 a05e009738         	+STD D_NAMELEN
    45  393b 8a                 	txa
    46  393c a20300             	ldx #K_FLT
    47  393f c92400             	cmp #'$'
    48  3942 d005               	bne @i
    49  3944 a20400             	ldx #K_STR
    50  3947 801f               	bra @t
    51                          @i:
    52  3949 c92500             	cmp #'%'
    53  394c d005               	bne @lg
    54  394e a20100             	ldx #K_INT
    55  3951 8015               	bra @t
    56                          @lg:
    57  3953 c92600             	cmp #'&'
    58  3956 d016               	bne @r
    59  3958 a00100             	ldy #1
    60  395b b734               	lda [a5],y
    61  395d 29ff00             	and #$00ff
    62  3960 c94800             	cmp #'H'			; &H after a name starts a number, not a suffix
    63  3963 f009               	beq @r
    64  3965 a20200             	ldx #K_LONG
    65                          @t:
    66  3968 e634d002e636       	+INC32 a5
    67                          @r:
    68  396e 861c               	stx d7
    69  3970 641e               	stz d7+2
    70  3972 60                 	rts
    71                          @sn:
    72  3973 a900004c721f       	+ERROR E_SN
    73                          
    74                          ; A = a character (high byte 0): carry clear if it's a letter. keeps A, X and Y
    75                          xp_alpha:
    76  3979 48                 	pha
    77  397a 29dfff             	and #$ffdf
    78  397d 38                 	sec
    79  397e e94100             	sbc #'A'
    80  3981 c91a00             	cmp #26
    81  3984 68                 	pla
    82  3985 60                 	rts
    83                          
    84                          ; A = a character (high byte 0): carry clear if it's a digit. keeps A, X and Y
    85                          xp_digit:
    86  3986 48                 	pha
    87  3987 38                 	sec
    88  3988 e93000             	sbc #'0'
    89  398b c90a00             	cmp #10
    90  398e 68                 	pla
    91  398f 60                 	rts
    92                          
    93                          ; xp_key = D7.b | D_NAMELEN.b << 8, t0 = A6+D_NAME-6 (so [t0],y lines up with [entry],y)
    94                          ; -> X = the name length
    95                          xp_mkkey:
    96  3990 a05e00b738         	+LDD D_NAMELEN
    97  3995 aa                 	tax
    98  3996 eb                 	xba
    99  3997 8580               	sta xp_key
   100  3999 a51c               	lda d7
   101  399b 29ff00             	and #$00ff
   102  399e 0580               	ora xp_key
   103  39a0 8580               	sta xp_key
   104  39a2 18a538695a008540...	+LEAD D_NAME-6, t0
   105  39b1 60                 	rts
   106                          
   107                          ; the entry at A0: Z set if it's D7/D_NAME (xp_mkkey made the key)
   108                          xp_match:
   109  39b2 a00400             	ldy #4
   110  39b5 b720               	lda [a0],y
   111  39b7 c580               	cmp xp_key
   112  39b9 d016               	bne @r
   113  39bb eb                 	xba
   114  39bc 29ff00             	and #$00ff
   115  39bf aa                 	tax
   116  39c0 a00600             	ldy #6
   117  39c3 e220               	+A8
   118                          @c:
   119  39c5 b720               	lda [a0],y
   120  39c7 d740               	cmp [t0],y
   121  39c9 d004               	bne @x
   122  39cb c8                 	iny
   123  39cc ca                 	dex
   124  39cd d0f6               	bne @c
   125                          @x:
   126  39cf c220               	+A16
   127                          @r:
   128  39d1 60                 	rts
   129                          
   130                          ; find the variable D_NAME of kind D7 (bit 7 = array) -> A0 entry, or 0 (Z set if 0).
   131                          ; keeps D7
   132                          findvar:
   133  39d2 209039             	jsr xp_mkkey
   134  39d5 a01407b738c8c817...	+TSTD32 D_FNFRAME
   135  39de f059               	beq @vars
   136  39e0 a51c               	lda d7
   137  39e2 29ff00             	and #$00ff
   138  39e5 c94000             	cmp #$40
   139  39e8 b04f               	bcs @vars
   140  39ea a01407b7388528c8...	+LDD32 D_FNFRAME, a2
   141                          @fr:
   142  39f7 a00400             	ldy #FN_CNT
   143  39fa b728               	lda [a2],y
   144  39fc 8582               	sta xp_cnt
   145  39fe 18                 	clc
   146  39ff a528               	lda a2
   147  3a01 691000             	adc #FN_ENT
   148  3a04 8520               	sta a0
   149  3a06 a52a               	lda a2+2
   150  3a08 690000             	adc #0
   151  3a0b 8522               	sta a0+2
   152                          @fl:
   153  3a0d a582               	lda xp_cnt
   154  3a0f f018               	beq @fn
   155  3a11 c682               	dec xp_cnt
   156  3a13 20b239             	jsr xp_match
   157  3a16 f063               	beq @ok				; a parameter: A0 is laid out like a variable
   158  3a18 18a5206938008520...	+ADDI32 FN_ESIZE, a0
   159  3a27 80e4               	bra @fl
   160                          @fn:
   161  3a29 a00200             	ldy #FN_PREV+2			; the next call out
   162  3a2c b728               	lda [a2],y
   163  3a2e aa                 	tax
   164  3a2f a728               	lda [a2]
   165  3a31 8528               	sta a2
   166  3a33 862a               	stx a2+2
   167  3a35 052a               	ora a2+2
   168  3a37 d0be               	bne @fr
   169                          @vars:
   170  3a39 a01400b7388520c8...	+LDD32 D_VARBOT, a0
   171  3a46 a00c00b7388528c8...	+LDD32 D_MEMTOP, a2
   172                          @l:
   173  3a53 a522c52ad004a520...	+CMP32 a2, a0
   174  3a5d b018               	bcs @nf
   175  3a5f 20b239             	jsr xp_match
   176  3a62 f017               	beq @ok
   177  3a64 18                 	clc
   178  3a65 a520               	lda a0
   179  3a67 6720               	adc [a0]
   180  3a69 aa                 	tax
   181  3a6a a00200             	ldy #2
   182  3a6d a522               	lda a0+2
   183  3a6f 7720               	adc [a0],y
   184  3a71 8522               	sta a0+2
   185  3a73 8620               	stx a0
   186  3a75 80dc               	bra @l
   187                          @nf:
   188  3a77 64206422           	+CLR32 a0
   189                          @ok:
   190  3a7b a5200522           	+TST32 a0
   191  3a7f 60                 	rts
   192                          
   193                          ; A0 = a variable entry -> A1 = its data (D0 = the name length rounded up to even)
   194                          vardata:
   195  3a80 a00500             	ldy #5
   196  3a83 b720               	lda [a0],y
   197  3a85 29ff00             	and #$00ff
   198  3a88 1a                 	inc
   199  3a89 29feff             	and #$fffe
   200  3a8c 8500               	sta d0
   201  3a8e 6402               	stz d0+2
   202  3a90 18                 	clc
   203  3a91 690600             	adc #6
   204  3a94 6520               	adc a0				; (no carry out of the add above)
   205  3a96 8524               	sta a1
   206  3a98 a522               	lda a0+2
   207  3a9a 690000             	adc #0
   208  3a9d 8526               	sta a1+2
   209  3a9f 60                 	rts
   210                          
   211                          ; sizes of the kinds
   212                          ksize:
   213  3aa0 0004080a08         	!byte 0,4,8,10,8
   214                          
   215                          ; the scalar D_NAME of kind D7: find it or make it -> A1 data. keeps D7
   216                          scalar:
   217  3aa5 20d239             	jsr findvar
   218  3aa8 f003               	beq @new
   219  3aaa 4c803a             	jmp vardata
   220                          @new:
   221  3aad a51c               	lda d7
   222  3aaf 29ff00             	and #$00ff
   223  3ab2 aa                 	tax
   224  3ab3 bda03a             	lda ksize,x
   225  3ab6 29ff00             	and #$00ff
   226  3ab9 8518               	sta d6
   227  3abb 641a               	stz d6+2
   228                          	; fall into newvar
   229                          
   230                          ; make a variable D_NAME of kind D7 with D6 bytes of data (even) -> A0 entry, A1 data
   231                          ; (zeroed). Only done when no temporary strings are in use. keeps D7
   232                          newvar:
   233  3abd a05e00b738         	+LDD D_NAMELEN
   234  3ac2 1a                 	inc
   235  3ac3 29feff             	and #$fffe
   236  3ac6 18                 	clc
   237  3ac7 690600             	adc #6
   238  3aca 8500               	sta d0
   239  3acc 6402               	stz d0+2
   240  3ace 18a50065188500a5...	+ADD32 d6, d0			; entry size
   241  3adb 20bf3b             	jsr @room
   242  3ade 9037               	bcc @ok
   243  3ae0 a02400b738c8c817...	+TSTD32 D_GARBAGE
   244  3ae9 f026               	beq @om
   245  3aeb d402d400           	+PUSH32 d0
   246  3aef d41ad418           	+PUSH32 d6
   247  3af3 d41ed41c           	+PUSH32 d7
   248  3af7 203c82             	jsr gc
   249  3afa 68851c68851e       	+POP32 d7
   250  3b00 68851868851a       	+POP32 d6
   251  3b06 688500688502       	+POP32 d0
   252  3b0c 20bf3b             	jsr @room
   253  3b0f 9006               	bcc @ok
   254                          @om:
   255  3b11 a901004c721f       	+ERROR E_OM
   256                          @ok:
   257                          	; the new entry goes below any temporary strings still in use (an FN body making a
   258                          	; variable while the caller is half way through an expression); its size then covers
   259                          	; them too, so the table can still be walked
   260  3b17 a02000b7388520c8...	+LDD32 D_TMPPTR, a0
   261  3b24 38a520e5008520a5...	+SUB32 d0, a0
   262  3b31 a01400b7388504c8...	+LDD32 D_VARBOT, d1
   263  3b3e 38a504e5208504a5...	+SUB32 a0, d1
   264  3b4b a01400a5209738c8...	+STD32 a0, D_VARBOT
   265  3b58 a02000a5209738c8...	+STD32 a0, D_TMPPTR
   266  3b65 a504               	lda d1
   267  3b67 8720               	sta [a0]
   268  3b69 a00200             	ldy #2
   269  3b6c a506               	lda d1+2
   270  3b6e 9720               	sta [a0],y
   271  3b70 209039             	jsr xp_mkkey			; -> X = the name length
   272  3b73 a00400             	ldy #4
   273  3b76 a580               	lda xp_key
   274  3b78 9720               	sta [a0],y			; kind, name length
   275  3b7a a00600             	ldy #6
   276  3b7d e220               	+A8
   277                          @n:
   278  3b7f b740               	lda [t0],y
   279  3b81 9720               	sta [a0],y
   280  3b83 c8                 	iny
   281  3b84 ca                 	dex
   282  3b85 d0f8               	bne @n
   283  3b87 c220               	+A16
   284  3b89 20803a             	jsr vardata
   285  3b8c a5248540a5268542   	+MOV32 a1, t0
   286  3b94 a5188544a51a8546   	+MOV32 d6, t1			; bytes to clear
   287  3b9c a00000             	ldy #0
   288                          @z:
   289  3b9f a90000             	lda #0
   290  3ba2 a646               	ldx t1+2
   291  3ba4 f00c               	beq @lo
   292                          @zk:					; 64K at a time
   293  3ba6 9740               	sta [t0],y
   294  3ba8 c8                 	iny
   295  3ba9 c8                 	iny
   296  3baa d0fa               	bne @zk
   297  3bac e642               	inc t0+2
   298  3bae c646               	dec t1+2
   299  3bb0 80ed               	bra @z
   300                          @lo:
   301  3bb2 a644               	ldx t1
   302  3bb4 f008               	beq @r
   303                          @zl:
   304  3bb6 9740               	sta [t0],y
   305  3bb8 c8                 	iny
   306  3bb9 c8                 	iny
   307  3bba ca                 	dex
   308  3bbb ca                 	dex
   309  3bbc d0f8               	bne @zl
   310                          @r:
   311  3bbe 60                 	rts
   312                          @room:					; carry set if D0 bytes don't fit below the variables
   313  3bbf a02000b7388504c8...	+LDD32 D_TMPPTR, d1
   314  3bcc a01c00             	ldy #D_STRTOP
   315  3bcf 38                 	sec
   316  3bd0 a504               	lda d1
   317  3bd2 f738               	sbc [a6],y
   318  3bd4 8504               	sta d1
   319  3bd6 c8                 	iny
   320  3bd7 c8                 	iny
   321  3bd8 a506               	lda d1+2
   322  3bda f738               	sbc [a6],y
   323  3bdc 8506               	sta d1+2
   324  3bde 38a504e900018504...	+SUBI32 256, d1
   325  3bed 900e               	bcc @no
   326  3bef a506c502d004a504...	+CMP32 d0, d1
   327  3bf9 9002               	bcc @no
   328  3bfb 18                 	clc
   329  3bfc 60                 	rts
   330                          @no:
   331  3bfd 38                 	sec
   332  3bfe 60                 	rts
   333                          
   334                          ; subscripts in parentheses at A5, for the array D_NAME of kind D7. The caller makes
   335                          ; SUBBLK bytes on the stack: the values go there (up to 8, longs, at S+1 for the caller).
   336                          ; D6 = how many. Keeps the name and D7 (expressions in the subscripts can use other
   337                          ; variables). Block: +0 the values, +32 name length, +34 kind, +36 name, +68 count
   338                          SUBBLK		= 72
   339                          subscripts:
   340  3bff a05e00b738         	+LDD D_NAMELEN
   341  3c04 8323               	sta 3+32,s
   342  3c06 a51c               	lda d7
   343  3c08 8325               	sta 3+34,s
   344  3c0a 20ad3c             	jsr xp_blk
   345  3c0d a02400             	ldy #36
   346                          @sv:
   347  3c10 b744               	lda [t1],y
   348  3c12 9740               	sta [t0],y
   349  3c14 c8                 	iny
   350  3c15 c8                 	iny
   351  3c16 c04400             	cpy #68
   352  3c19 d0f5               	bne @sv
   353  3c1b a90000             	lda #0
   354  3c1e 8347               	sta 3+68,s
   355  3c20 e634d002e636       	+INC32 a5			; the (
   356                          @l:
   357  3c26 207a3f             	jsr eval
   358  3c29 18a5386980008520...	+LEAD D_VA, a0
   359  3c38 209b78             	jsr toint
   360  3c3b a5000502           	+TST32 d0
   361  3c3f d00e               	bne @bs
   362  3c41 a506               	lda d1+2
   363  3c43 c90001             	cmp #$0100
   364  3c46 b007               	bcs @bs
   365  3c48 a347               	lda 3+68,s
   366  3c4a c90800             	cmp #8
   367  3c4d 9006               	bcc @k
   368                          @bs:
   369  3c4f a90a004c721f       	+ERROR E_BS
   370                          @k:
   371  3c55 20ad3c             	jsr xp_blk
   372  3c58 a347               	lda 3+68,s
   373  3c5a 0a                 	asl
   374  3c5b 0a                 	asl
   375  3c5c a8                 	tay
   376  3c5d a504               	lda d1
   377  3c5f 9740               	sta [t0],y
   378  3c61 c8                 	iny
   379  3c62 c8                 	iny
   380  3c63 a506               	lda d1+2
   381  3c65 9740               	sta [t0],y
   382  3c67 a347               	lda 3+68,s
   383  3c69 1a                 	inc
   384  3c6a 8347               	sta 3+68,s
   385  3c6c 20ed0f             	jsr peek
   386  3c6f e634d002e636       	+INC32 a5
   387  3c75 a500               	lda d0
   388  3c77 29ff00             	and #$00ff
   389  3c7a c92c00             	cmp #','
   390  3c7d f0a7               	beq @l
   391  3c7f c92900             	cmp #')'
   392  3c82 d023               	bne @sn
   393  3c84 a323               	lda 3+32,s
   394  3c86 a05e009738         	+STD D_NAMELEN
   395  3c8b a325               	lda 3+34,s
   396  3c8d 851c               	sta d7
   397  3c8f 20ad3c             	jsr xp_blk
   398  3c92 a02400             	ldy #36
   399                          @rs:
   400  3c95 b740               	lda [t0],y
   401  3c97 9744               	sta [t1],y
   402  3c99 c8                 	iny
   403  3c9a c8                 	iny
   404  3c9b c04400             	cpy #68
   405  3c9e d0f5               	bne @rs
   406  3ca0 a347               	lda 3+68,s
   407  3ca2 8518               	sta d6
   408  3ca4 641a               	stz d6+2
   409  3ca6 60                 	rts
   410                          @sn:
   411  3ca7 a900004c721f       	+ERROR E_SN
   412                          
   413                          ; (called by subscripts only) t0 = subscripts' block on the stack, t1 = A6+D_NAME-36
   414                          xp_blk:
   415  3cad 3b                 	tsc
   416  3cae 18                 	clc
   417  3caf 690500             	adc #5
   418  3cb2 8540               	sta t0
   419  3cb4 6442               	stz t0+2
   420  3cb6 18a538693c008544...	+LEAD D_NAME-36, t1
   421  3cc5 60                 	rts
   422                          
   423                          ; D0 = D0 * D1 (the low 32 bits). keeps the other registers
   424                          xp_mullo:
   425  3cc6 a5008560a5028562   	+MOV32 d0, rt_x
   426  3cce a5048564a5068566   	+MOV32 d1, rt_y
   427  3cd6 20f600             	jsr rt_mulu32
   428  3cd9 a5688500a56a8502   	+MOV32 rt_r, d0
   429  3ce1 60                 	rts
   430                          
   431                          ; an assignment target at A5 (variable or array element) -> A1 data, D7 kind
   432                          target:
   433  3ce2 20f538             	jsr getname
   434  3ce5 a734               	lda [a5]
   435  3ce7 29ff00             	and #$00ff
   436  3cea c92800             	cmp #'('
   437  3ced f003               	beq @a
   438  3cef 4ca53a             	jmp scalar
   439                          @a:
   440  3cf2 a90100             	lda #1				; make the array if it isn't there
   441  3cf5 8514               	sta d5
   442  3cf7 6416               	stz d5+2
   443                          	; fall into arrayref
   444                          
   445                          ; an array element: D_NAME, kind D7, A5 at the (. The array has to have been made with
   446                          ; DIM (D5 isn't used any more)
   447                          ; -> A1 element, D7 kind
   448                          arrayref:
   449  3cf9 a514               	lda d5
   450  3cfb 48                 	pha
   451  3cfc 3b                 	tsc
   452  3cfd 38                 	sec
   453  3cfe e94800             	sbc #SUBBLK
   454  3d01 1b                 	tcs
   455  3d02 20ff3b             	jsr subscripts
   456  3d05 a349               	lda SUBBLK+1,s
   457  3d07 8514               	sta d5
   458  3d09 a51c               	lda d7
   459  3d0b 098000             	ora #$80
   460  3d0e 851c               	sta d7
   461  3d10 20d239             	jsr findvar
   462  3d13 d006               	bne @have
   463  3d15 a91a004c721f       	+ERROR E_AN			; no DIM for it
   464                          @have:
   465  3d1b 20803a             	jsr vardata			; A1 = ndims.w, counts
   466  3d1e a724               	lda [a1]
   467  3d20 c518               	cmp d6
   468  3d22 f006               	beq @nd
   469                          @bs:
   470  3d24 a90a004c721f       	+ERROR E_BS
   471                          @nd:
   472  3d2a 18a5246902008524...	+ADDI32 2, a1
   473                          	; offset = ((i0 * c1 + i1) * c2 + i2) ...
   474  3d39 64006402           	+CLR32 d0
   475  3d3d 3b                 	tsc
   476  3d3e 1a                 	inc
   477  3d3f 8548               	sta t2				; the indexes
   478  3d41 644a               	stz t2+2
   479  3d43 644c               	stz t3
   480                          @o:
   481  3d45 a724               	lda [a1]			; count
   482  3d47 8504               	sta d1
   483  3d49 a00200             	ldy #2
   484  3d4c b724               	lda [a1],y
   485  3d4e 8506               	sta d1+2
   486  3d50 18a5246904008524...	+ADDI32 4, a1
   487  3d5f a44c               	ldy t3				; index
   488  3d61 b748               	lda [t2],y
   489  3d63 8508               	sta d2
   490  3d65 c8                 	iny
   491  3d66 c8                 	iny
   492  3d67 b748               	lda [t2],y
   493  3d69 850a               	sta d2+2
   494  3d6b a50ac506d004a508...	+CMP32 d1, d2
   495  3d75 b0ad               	bcs @bs
   496  3d77 20c63c             	jsr xp_mullo
   497  3d7a 18a50065088500a5...	+ADD32 d2, d0
   498  3d87 a54c               	lda t3
   499  3d89 18                 	clc
   500  3d8a 690400             	adc #4
   501  3d8d 854c               	sta t3
   502  3d8f 4a                 	lsr
   503  3d90 4a                 	lsr
   504  3d91 c518               	cmp d6
   505  3d93 d0b0               	bne @o
   506  3d95 a51c               	lda d7
   507  3d97 297f00             	and #$007f
   508  3d9a 851c               	sta d7
   509  3d9c aa                 	tax
   510  3d9d bda03a             	lda ksize,x
   511  3da0 29ff00             	and #$00ff
   512  3da3 8504               	sta d1
   513  3da5 6406               	stz d1+2
   514  3da7 20c63c             	jsr xp_mullo
   515  3daa 18a52465008524a5...	+ADD32 d0, a1
   516  3db7 3b                 	tsc
   517  3db8 18                 	clc
   518  3db9 694a00             	adc #SUBBLK+2
   519  3dbc 1b                 	tcs
   520  3dbd 60                 	rts
   521                          
   522                          ; make array D_NAME of kind D7 (bit 7 set or not) with D6 dimensions, counts at A2
   523                          makearray:
   524  3dbe a51c               	lda d7
   525  3dc0 098000             	ora #$80
   526  3dc3 851c               	sta d7
   527  3dc5 a90100             	lda #1				; elements
   528  3dc8 8510               	sta d4
   529  3dca 6412               	stz d4+2
   530  3dcc 644c               	stz t3
   531                          @t:
   532  3dce a44c               	ldy t3
   533  3dd0 b728               	lda [a2],y
   534  3dd2 8564               	sta rt_y
   535  3dd4 c8                 	iny
   536  3dd5 c8                 	iny
   537  3dd6 b728               	lda [a2],y
   538  3dd8 8566               	sta rt_y+2
   539  3dda 0564               	ora rt_y
   540  3ddc f018               	beq @fc
   541  3dde a5108560a5128562   	+MOV32 d4, rt_x
   542  3de6 20f600             	jsr rt_mulu32
   543  3de9 a56c               	lda rt_r+4
   544  3deb 056e               	ora rt_r+6
   545  3ded d007               	bne @fc
   546  3def a56a               	lda rt_r+2
   547  3df1 c90001             	cmp #$0100
   548  3df4 9006               	bcc @k
   549                          @fc:
   550  3df6 a906004c721f       	+ERROR E_FC
   551                          @k:
   552  3dfc a5688510a56a8512   	+MOV32 rt_r, d4
   553  3e04 a54c               	lda t3
   554  3e06 18                 	clc
   555  3e07 690400             	adc #4
   556  3e0a 854c               	sta t3
   557  3e0c 4a                 	lsr
   558  3e0d 4a                 	lsr
   559  3e0e c518               	cmp d6
   560  3e10 d0bc               	bne @t
   561  3e12 a51c               	lda d7
   562  3e14 297f00             	and #$007f
   563  3e17 aa                 	tax
   564  3e18 bda03a             	lda ksize,x
   565  3e1b 29ff00             	and #$00ff
   566  3e1e 8504               	sta d1
   567  3e20 6406               	stz d1+2
   568  3e22 a5108500a5128502   	+MOV32 d4, d0
   569  3e2a 20c63c             	jsr xp_mullo			; bytes of elements
   570  3e2d d41ad418           	+PUSH32 d6
   571  3e31 d42ad428           	+PUSH32 a2
   572  3e35 a518               	lda d6
   573  3e37 0a                 	asl
   574  3e38 0a                 	asl
   575  3e39 1a                 	inc
   576  3e3a 1a                 	inc
   577  3e3b 18                 	clc
   578  3e3c 6500               	adc d0
   579  3e3e 8518               	sta d6				; data size
   580  3e40 a502               	lda d0+2
   581  3e42 690000             	adc #0
   582  3e45 851a               	sta d6+2
   583  3e47 20bd3a             	jsr newvar
   584  3e4a 68852868852a       	+POP32 a2
   585  3e50 68851868851a       	+POP32 d6
   586  3e56 a518               	lda d6
   587  3e58 8724               	sta [a1]
   588  3e5a 18a5246902008524...	+ADDI32 2, a1
   589  3e69 a518               	lda d6
   590  3e6b 0a                 	asl
   591  3e6c 0a                 	asl
   592  3e6d 854c               	sta t3
   593  3e6f a00000             	ldy #0
   594                          @c:
   595  3e72 b728               	lda [a2],y
   596  3e74 9724               	sta [a1],y
   597  3e76 c8                 	iny
   598  3e77 c8                 	iny
   599  3e78 c44c               	cpy t3
   600  3e7a d0f6               	bne @c
   601  3e7c 60                 	rts
   602                          
   603                          ; store VA in the variable at A1 of kind D7
   604                          assign:
   605  3e7d a51c               	lda d7
   606  3e7f c90400             	cmp #K_STR
   607  3e82 f079               	beq @str
   608  3e84 a08000b738         	+LDD D_VA
   609  3e89 c90300             	cmp #T_STR
   610  3e8c f07c               	beq @tm
   611  3e8e 18a5386980008520...	+LEAD D_VA, a0
   612  3e9d a51c               	lda d7
   613  3e9f c90300             	cmp #K_FLT
   614  3ea2 f03a               	beq @flt
   615  3ea4 d426d424           	+PUSH32 a1
   616  3ea8 d41ed41c           	+PUSH32 d7
   617  3eac 209b78             	jsr toint
   618  3eaf 68851c68851e       	+POP32 d7
   619  3eb5 688524688526       	+POP32 a1
   620  3ebb a00000             	ldy #0
   621  3ebe a51c               	lda d7
   622  3ec0 c90100             	cmp #K_INT
   623  3ec3 f00e               	beq @i32
   624  3ec5 a500               	lda d0
   625  3ec7 8724               	sta [a1]
   626  3ec9 a00200             	ldy #2
   627  3ecc a502               	lda d0+2
   628  3ece 9724               	sta [a1],y
   629  3ed0 a00400             	ldy #4
   630                          @i32:
   631  3ed3 a504               	lda d1
   632  3ed5 9724               	sta [a1],y
   633  3ed7 c8                 	iny
   634  3ed8 c8                 	iny
   635  3ed9 a506               	lda d1+2
   636  3edb 9724               	sta [a1],y
   637  3edd 60                 	rts
   638                          @flt:
   639  3ede d426d424           	+PUSH32 a1
   640  3ee2 20f378             	jsr toflt
   641  3ee5 68852c68852e       	+POP32 a3
   642  3eeb 18a5386984008520...	+LEAD D_VA+4, a0
   643  3efa 4ccb77             	jmp fcopy
   644                          @str:
   645  3efd a08000b738         	+LDD D_VA
   646  3f02 c90300             	cmp #T_STR
   647  3f05 d003               	bne @tm
   648  3f07 4c9a80             	jmp strassign
   649                          @tm:
   650  3f0a a903004c721f       	+ERROR E_TM
   651                          
   652                          ; load the variable at A1 of kind D7 into VA
   653                          loadvar:
   654  3f10 18a5386980008520...	+LEAD D_VA, a0
   655  3f1f a51c               	lda d7
   656  3f21 c90100             	cmp #K_INT
   657  3f24 f039               	beq @i32
   658  3f26 a20800             	ldx #8
   659  3f29 a00100             	ldy #T_INT
   660  3f2c c90400             	cmp #K_STR
   661  3f2f d003               	bne @nf
   662  3f31 a00300             	ldy #T_STR
   663                          @nf:
   664  3f34 c90300             	cmp #K_FLT
   665  3f37 d006               	bne @cp
   666  3f39 a00200             	ldy #T_FLT
   667  3f3c a20a00             	ldx #10
   668                          @cp:
   669  3f3f 98                 	tya
   670  3f40 8720               	sta [a0]			; the type
   671  3f42 18a5386984008540...	+LEAD D_VA+4, t0
   672  3f51 a00000             	ldy #0
   673                          @l:
   674  3f54 b724               	lda [a1],y
   675  3f56 9740               	sta [t0],y
   676  3f58 c8                 	iny
   677  3f59 c8                 	iny
   678  3f5a ca                 	dex
   679  3f5b ca                 	dex
   680  3f5c d0f6               	bne @l
   681  3f5e 60                 	rts
   682                          @i32:
   683  3f5f a724               	lda [a1]
   684  3f61 8504               	sta d1
   685  3f63 a00200             	ldy #2
   686  3f66 b724               	lda [a1],y
   687  3f68 8506               	sta d1+2
   688  3f6a a20000             	ldx #0
   689  3f6d c90080             	cmp #$8000
   690  3f70 9001               	bcc @p
   691  3f72 ca                 	dex
   692                          @p:
   693  3f73 8600               	stx d0
   694  3f75 8602               	stx d0+2
   695  3f77 4c6884             	jmp setint
   696                          
   697                          ; ---------------------------------------------------------------- expressions
   698                          
   699                          ; evaluate the expression at A5 into VA
   700                          eval:
   701  3f7a 3b                 	tsc
   702  3f7b c90020             	cmp #STKLIMIT
   703  3f7e b006               	bcs ex_xor
   704  3f80 a90e004c721f       	+ERROR E_ST
   705                          
   706                          ex_xor:
   707  3f86 a20000             	ldx #xp_dxor-xp_d
   708  3f89 8021               	bra xp_level
   709                          ex_or:
   710  3f8b a20800             	ldx #xp_dor-xp_d
   711  3f8e 801c               	bra xp_level
   712                          ex_and:
   713  3f90 a21000             	ldx #xp_dand-xp_d
   714  3f93 8017               	bra xp_level
   715                          ex_add:
   716  3f95 a21800             	ldx #xp_dadd-xp_d
   717  3f98 8012               	bra xp_level
   718                          ex_mod:
   719  3f9a a22000             	ldx #xp_dmod-xp_d
   720  3f9d 800d               	bra xp_level
   721                          ex_idiv:
   722  3f9f a22800             	ldx #xp_didiv-xp_d
   723  3fa2 8008               	bra xp_level
   724                          ex_mul:
   725  3fa4 a23000             	ldx #xp_dmul-xp_d
   726  3fa7 8003               	bra xp_level
   727                          ex_pow:
   728  3fa9 a23800             	ldx #xp_dpow-xp_d
   729                          	; fall into xp_level
   730                          
   731                          ; a level of binary operators: X = its descriptor in xp_d. left operand, then while one of
   732                          ; the level's operators follows: push VA, the right operand, VA = VB op VA
   733                          xp_level:
   734  3fac da                 	phx
   735  3fad fc0f40             	jsr (xp_d,x)
   736                          @l:
   737  3fb0 20ed0f             	jsr peek
   738  3fb3 a301               	lda 1,s
   739  3fb5 aa                 	tax
   740  3fb6 a500               	lda d0
   741  3fb8 29ff00             	and #$00ff
   742  3fbb 8540               	sta t0
   743  3fbd bd1340             	lda xp_d+4,x
   744  3fc0 29ff00             	and #$00ff
   745  3fc3 c540               	cmp t0
   746  3fc5 f00f               	beq @o1
   747  3fc7 bd1540             	lda xp_d+6,x
   748  3fca 29ff00             	and #$00ff
   749  3fcd c540               	cmp t0
   750  3fcf d03c               	bne @r
   751  3fd1 bd1640             	lda xp_d+7,x
   752  3fd4 8003               	bra @o
   753                          @o1:
   754  3fd6 bd1440             	lda xp_d+5,x
   755                          @o:
   756  3fd9 29ff00             	and #$00ff
   757  3fdc 48                 	pha				; the operator
   758  3fdd e634d002e636       	+INC32 a5
   759  3fe3 a08e00b738488888...	+PUSHVA
   760  3ff0 a313               	lda 16+2+1,s			; the level (under VA and the operator)
   761  3ff2 aa                 	tax
   762  3ff3 fc1140             	jsr (xp_d+2,x)
   763  3ff6 a09000689738c8c8...	+POPVB
   764  4003 68                 	pla
   765  4004 8500               	sta d0
   766  4006 6402               	stz d0+2
   767  4008 206a43             	jsr binop
   768  400b 80a3               	bra @l
   769                          @r:
   770  400d fa                 	plx
   771  400e 60                 	rts
   772                          
   773                          ; the levels: left operand, right operand, then two operator characters with their
   774                          ; OP_ codes (the same one twice when the level has one operator)
   775                          xp_d:
   776                          xp_dxor:
   777  400f 8b3f8b3f           	!word ex_or, ex_or
   778  4013 c60ac60a           	!byte TK_XOR, OP_XOR, TK_XOR, OP_XOR
   779                          xp_dor:
   780  4017 903f903f           	!word ex_and, ex_and
   781  401b c509c509           	!byte TK_OR, OP_OR, TK_OR, OP_OR
   782                          xp_dand:
   783  401f 4f404f40           	!word ex_not, ex_not
   784  4023 c408c408           	!byte TK_AND, OP_AND, TK_AND, OP_AND
   785                          xp_dadd:
   786  4027 9a3f9a3f           	!word ex_mod, ex_mod
   787  402b 2b012d02           	!byte '+', OP_ADD, '-', OP_SUB
   788                          xp_dmod:
   789  402f 9f3f9f3f           	!word ex_idiv, ex_idiv
   790  4033 c806c806           	!byte TK_MOD, OP_MOD, TK_MOD, OP_MOD
   791                          xp_didiv:
   792  4037 a43fa43f           	!word ex_mul, ex_mul
   793  403b 5c055c05           	!byte 92, OP_IDIV, 92, OP_IDIV	; backslash
   794                          xp_dmul:
   795  403f 09410941           	!word ex_neg, ex_neg
   796  4043 2a032f04           	!byte '*', OP_MUL, '/', OP_DIV
   797                          xp_dpow:
   798  4047 91410e41           	!word primary, powarg		; the right side of ^ can have a sign (2^-1)
   799  404b 5e075e07           	!byte '^', OP_POW, '^', OP_POW
   800                          
   801                          ex_not:
   802  404f 20ed0f             	jsr peek
   803  4052 a500               	lda d0
   804  4054 29ff00             	and #$00ff
   805  4057 c9c700             	cmp #TK_NOT
   806  405a d03a               	bne ex_rel
   807  405c e634d002e636       	+INC32 a5
   808  4062 204f40             	jsr ex_not
   809  4065 18a5386980008520...	+LEAD D_VA, a0
   810  4074 209b78             	jsr toint
   811  4077 a50049ffff8500a5...	+NOT32 d0
   812  4085 a50449ffff8504a5...	+NOT32 d1
   813  4093 4c6884             	jmp setint
   814                          
   815                          ex_rel:
   816  4096 20953f             	jsr ex_add
   817                          @l:
   818  4099 20ed0f             	jsr peek
   819  409c a20000             	ldx #0				; mask
   820  409f a500               	lda d0
   821                          @o:
   822  40a1 29ff00             	and #$00ff
   823  40a4 c93d00             	cmp #'='
   824  40a7 d006               	bne @lt
   825  40a9 8a                 	txa
   826  40aa 090100             	ora #1
   827  40ad 8014               	bra @n
   828                          @lt:
   829  40af c93c00             	cmp #'<'
   830  40b2 d006               	bne @gt
   831  40b4 8a                 	txa
   832  40b5 090200             	ora #2
   833  40b8 8009               	bra @n
   834                          @gt:
   835  40ba c93e00             	cmp #'>'
   836  40bd d00f               	bne @e
   837  40bf 8a                 	txa
   838  40c0 090400             	ora #4
   839                          @n:
   840  40c3 aa                 	tax
   841  40c4 e634d002e636       	+INC32 a5
   842  40ca a734               	lda [a5]
   843  40cc 80d3               	bra @o
   844                          @e:
   845  40ce 8a                 	txa
   846  40cf f031               	beq @r
   847  40d1 c90700             	cmp #7				; <=> isn't an operator
   848  40d4 f02d               	beq @sn
   849  40d6 48                 	pha
   850  40d7 a08e00b738488888...	+PUSHVA
   851  40e4 20953f             	jsr ex_add
   852  40e7 a09000689738c8c8...	+POPVB
   853  40f4 68                 	pla
   854  40f5 18                 	clc
   855  40f6 691000             	adc #OP_REL
   856  40f9 8500               	sta d0
   857  40fb 6402               	stz d0+2
   858  40fd 206a43             	jsr binop
   859  4100 8097               	bra @l
   860                          @r:
   861  4102 60                 	rts
   862                          @sn:
   863  4103 a900004c721f       	+ERROR E_SN
   864                          
   865                          ; unary minus binds less tightly than ^ (-2^2 is -4)
   866                          ex_neg:
   867  4109 a2a93f             	ldx #ex_pow
   868  410c 8003               	bra xp_sign
   869                          powarg:					; the right side of ^ can have a sign (2^-1)
   870  410e a29141             	ldx #primary
   871                          	; fall into xp_sign
   872                          
   873                          ; signs, then the operand: X = the routine for the operand without a sign
   874                          xp_sign:
   875  4111 ca                 	dex
   876  4112 da                 	phx				; rts goes to it
   877                          @l:
   878  4113 20ed0f             	jsr peek
   879  4116 a500               	lda d0
   880  4118 29ff00             	and #$00ff
   881  411b c92b00             	cmp #'+'
   882  411e d008               	bne @m
   883  4120 e634d002e636       	+INC32 a5
   884  4126 80eb               	bra @l
   885                          @m:
   886  4128 c92d00             	cmp #'-'
   887  412b f001               	beq @n
   888  412d 60                 	rts				; to the routine
   889                          @n:
   890  412e e634d002e636       	+INC32 a5
   891  4134 a301               	lda 1,s
   892  4136 aa                 	tax
   893  4137 e8                 	inx
   894  4138 201141             	jsr xp_sign
   895  413b 68                 	pla
   896                          	; fall into negva
   897                          
   898                          ; VA = -VA
   899                          negva:
   900  413c a08000b738         	+LDD D_VA
   901  4141 c90100             	cmp #T_INT
   902  4144 d032               	bne @f
   903  4146 18a5386980008520...	+LEAD D_VA, a0
   904  4155 209b78             	jsr toint
   905  4158 38                 	sec
   906  4159 a90000             	lda #0
   907  415c e504               	sbc d1
   908  415e 8504               	sta d1
   909  4160 a90000             	lda #0
   910  4163 e506               	sbc d1+2
   911  4165 8506               	sta d1+2
   912  4167 a90000             	lda #0
   913  416a e500               	sbc d0
   914  416c 8500               	sta d0
   915  416e a90000             	lda #0
   916  4171 e502               	sbc d0+2
   917  4173 8502               	sta d0+2
   918  4175 4c6884             	jmp setint
   919                          @f:
   920  4178 c90200             	cmp #T_FLT
   921  417b d00e               	bne @tm
   922  417d a08d00             	ldy #D_VA+13			; the sign is the top bit of the last byte
   923  4180 e220               	+A8
   924  4182 b738               	lda [a6],y
   925  4184 4980               	eor #$80
   926  4186 9738               	sta [a6],y
   927  4188 c220               	+A16
   928  418a 60                 	rts
   929                          @tm:
   930  418b a903004c721f       	+ERROR E_TM
   931                          
   932                          primary:
   933  4191 3b                 	tsc
   934  4192 c90020             	cmp #STKLIMIT
   935  4195 9029               	bcc @st
   936  4197 20ed0f             	jsr peek
   937  419a a500               	lda d0
   938  419c 29ff00             	and #$00ff
   939  419f 208639             	jsr xp_digit
   940  41a2 9028               	bcc @num
   941  41a4 c92e00             	cmp #'.'
   942  41a7 f023               	beq @num
   943  41a9 c92600             	cmp #'&'
   944  41ac f01e               	beq @num
   945  41ae c92200             	cmp #34
   946  41b1 f031               	beq @str
   947  41b3 c92800             	cmp #'('
   948  41b6 f067               	beq @par
   949  41b8 207939             	jsr xp_alpha
   950  41bb 9073               	bcc @var
   951  41bd 4c6442             	jmp xp_ptok
   952                          @st:
   953  41c0 a90e004c721f       	+ERROR E_ST
   954                          @sn:
   955  41c6 a900004c721f       	+ERROR E_SN
   956                          @num:
   957  41cc a5348520a5368522   	+MOV32 a5, a0
   958  41d4 209e7c             	jsr parsenum
   959  41d7 a500               	lda d0
   960  41d9 30eb               	bmi @sn				; D0 = -1: not a number
   961  41db a5208534a5228536   	+MOV32 a0, a5
   962  41e3 60                 	rts
   963                          @str:
   964  41e4 e634d002e636       	+INC32 a5
   965  41ea a5348500a5368502   	+MOV32 a5, d0			; the pointer
   966  41f2 a00000             	ldy #0
   967                          @sl:
   968  41f5 b734               	lda [a5],y
   969  41f7 29ff00             	and #$00ff
   970  41fa f00c               	beq @se
   971  41fc c8                 	iny
   972  41fd c92200             	cmp #34
   973  4200 d0f3               	bne @sl
   974  4202 88                 	dey				; the closing quote isn't part of it
   975  4203 8404               	sty d1
   976  4205 c8                 	iny
   977  4206 8002               	bra @sz
   978                          @se:
   979  4208 8404               	sty d1
   980                          @sz:
   981  420a 6406               	stz d1+2
   982  420c 98                 	tya
   983  420d 18                 	clc
   984  420e 6534               	adc a5
   985  4210 8534               	sta a5
   986  4212 a536               	lda a5+2
   987  4214 690000             	adc #0
   988  4217 8536               	sta a5+2
   989  4219 a90300             	lda #T_STR
   990  421c 4ce542             	jmp xp_setv
   991                          @par:
   992  421f e634d002e636       	+INC32 a5
   993  4225 207a3f             	jsr eval
   994  4228 a92900             	lda #')'
   995  422b 8500               	sta d0
   996  422d 4cfe0f             	jmp expect
   997                          @var:
   998  4230 20f538             	jsr getname
   999  4233 a734               	lda [a5]
  1000  4235 29ff00             	and #$00ff
  1001  4238 c92800             	cmp #'('
  1002  423b d00a               	bne @scalar
  1003  423d 6414               	stz d5
  1004  423f 6416               	stz d5+2
  1005  4241 20f93c             	jsr arrayref
  1006  4244 4c103f             	jmp loadvar
  1007                          @scalar:
  1008  4247 20d239             	jsr findvar
  1009  424a f006               	beq @zero
  1010  424c 20803a             	jsr vardata
  1011  424f 4c103f             	jmp loadvar
  1012                          @zero:
  1013  4252 18a53869b0008524...	+LEAD D_VZERO, a1		; a variable that doesn't exist yet reads as 0 or ""
  1014  4261 4c103f             	jmp loadvar
  1015                          
  1016                          ; primary: a token (a function, CALL, LOMEM, HIMEM, FN, a two byte token)
  1017                          xp_ptok:
  1018  4264 c9cd00             	cmp #TK_FIRSTFN
  1019  4267 9013               	bcc @kw
  1020  4269 c9f900             	cmp #TK_LASTFN+1
  1021  426c b03a               	bcs @ext
  1022  426e e634d002e636       	+INC32 a5
  1023  4274 e9cc00             	sbc #TK_FIRSTFN-1		; carry is clear
  1024  4277 0a                 	asl
  1025  4278 aa                 	tax
  1026  4279 7c1243             	jmp (fntab,x)
  1027                          @kw:
  1028  427c e634d002e636       	+INC32 a5
  1029  4282 c9a400             	cmp #TK_CALL
  1030  4285 d003               	bne @k1
  1031  4287 4ccb8c             	jmp fn_call
  1032                          @k1:
  1033  428a c9ad00             	cmp #TK_LOMEM
  1034  428d d003               	bne @k2
  1035  428f 4cab8c             	jmp fn_lomem
  1036                          @k2:
  1037  4292 c9ae00             	cmp #TK_HIMEM
  1038  4295 d003               	bne @k3
  1039  4297 4cb68c             	jmp fn_himem
  1040                          @k3:
  1041  429a c9cc00             	cmp #TK_FN
  1042  429d d003               	bne @sn
  1043  429f 4c7d56             	jmp fn_user
  1044                          @sn:
  1045  42a2 a900004c721f       	+ERROR E_SN
  1046                          ; a two byte token in an expression
  1047                          @ext:
  1048  42a8 c9ff00             	cmp #TK_EXT
  1049  42ab d0f5               	bne @sn
  1050  42ad e634d002e636       	+INC32 a5
  1051  42b3 a734               	lda [a5]
  1052  42b5 29ff00             	and #$00ff
  1053  42b8 e634d002e636       	+INC32 a5
  1054  42be c91300             	cmp #TX_TEXTWIDTH
  1055  42c1 d003               	bne @x0
  1056  42c3 4c6b77             	jmp fn_textwidth
  1057                          @x0:
  1058  42c6 c93200             	cmp #TX_SHAPESIZE		; the sprites: b816sx.a
  1059  42c9 9008               	bcc @x1
  1060  42cb c96200             	cmp #TX_SNDLAST+1
  1061  42ce b0d2               	bcs @sn
  1062  42d0 4c8cad             	jmp sx_fn
  1063                          @x1:
  1064  42d3 c90200             	cmp #TX_FIRSTFN
  1065  42d6 90ca               	bcc @sn
  1066  42d8 c90c00             	cmp #TX_LASTFN+1
  1067  42db b0c5               	bcs @sn
  1068  42dd e90100             	sbc #TX_FIRSTFN-1		; carry is clear
  1069  42e0 0a                 	asl
  1070  42e1 aa                 	tax
  1071  42e2 7cfe42             	jmp (fntab2,x)
  1072                          
  1073                          
  1074                          ; VA = type A, data D0:D1 (8 bytes)
  1075                          xp_setv:
  1076  42e5 a08000             	ldy #D_VA
  1077  42e8 9738               	sta [a6],y
  1078  42ea a20000             	ldx #0
  1079  42ed a08400             	ldy #D_VA+4
  1080                          @l:
  1081  42f0 b500               	lda d0,x
  1082  42f2 9738               	sta [a6],y
  1083  42f4 c8                 	iny
  1084  42f5 c8                 	iny
  1085  42f6 e8                 	inx
  1086  42f7 e8                 	inx
  1087  42f8 e00800             	cpx #8
  1088  42fb d0f3               	bne @l
  1089  42fd 60                 	rts
  1090                          
  1091                          fntab2:
  1092  42fe 698adb89e989f089...	!word fn_time,fn_tyear,fn_tmonth,fn_tdom,fn_tdow,fn_thour,fn_tminute,fn_tsecond
  1093  430e e289138a           	!word fn_tms,fn_tepoch
  1094                          
  1095                          fntab:
  1096  4312 7885bd8510861a86...	!word fn_sgn,fn_int,fn_fix,fn_abs,fn_sqr,fn_rnd,fn_log,fn_log
  1097  4322 5d86688670867886...	!word fn_log10,fn_exp,fn_sin,fn_cos,fn_tan,fn_atn,fn_asn,fn_acs
  1098  4332 9a86568b398c518c...	!word fn_pi,fn_root,fn_peek,fn_fre,fn_len,fn_asc,fn_val,fn_chr
  1099  4342 b58d518e608e8c8e...	!word fn_str,fn_left,fn_right,fn_mid,fn_hex,fn_dec,fn_instr
  1100  4350 7b91eb91fd910292...	!word fn_string,fn_space,fn_ucase,fn_lcase,fn_inkey,fn_pos,fn_cint,fn_err,fn_erl,fn_rndbyte,fn_irnd
  1101  4366 2c9bd69b           	!word fn_eof,fn_lof
  1102                          
  1103                          ; ---------------------------------------------------------------- operators
  1104                          
  1105                          ; VA = VB op VA, D0 = the operator (D7 = it too, as on the 68000). The operator stays on
  1106                          ; the stack (3,s in xp_bop) so no callee has to keep D7
  1107                          binop:
  1108  436a a500               	lda d0
  1109  436c 851c               	sta d7
  1110  436e 641e               	stz d7+2
  1111  4370 48                 	pha
  1112  4371 207643             	jsr xp_bop
  1113  4374 68                 	pla
  1114  4375 60                 	rts
  1115                          
  1116                          xp_bop:
  1117  4376 a08000b738         	+LDD D_VA
  1118  437b aa                 	tax
  1119  437c a09000b738         	+LDD D_VB
  1120  4381 c90300             	cmp #T_STR
  1121  4384 d003               	bne @ns
  1122  4386 4cc044             	jmp @str
  1123                          @ns:
  1124  4389 e00300             	cpx #T_STR
  1125  438c d003               	bne @nt
  1126  438e 4ce044             	jmp @tm
  1127                          @nt:
  1128  4391 8544               	sta t1				; VB's type
  1129  4393 8640               	stx t0				; VA's
  1130  4395 a303               	lda 3,s
  1131  4397 c91000             	cmp #OP_REL
  1132  439a b00e               	bcs @mixed
  1133  439c aa                 	tax
  1134  439d bdf944             	lda xp_cls-1,x
  1135  43a0 29ff00             	and #$00ff
  1136  43a3 f005               	beq @mixed
  1137  43a5 4a                 	lsr
  1138  43a6 b06d               	bcs @float
  1139  43a8 800e               	bra @int
  1140                          @mixed:
  1141  43aa a540               	lda t0				; + - * and comparisons: integers if both are
  1142  43ac c90100             	cmp #T_INT
  1143  43af d064               	bne @float
  1144  43b1 a544               	lda t1
  1145  43b3 c90100             	cmp #T_INT
  1146  43b6 d05d               	bne @float
  1147                          @int:
  1148  43b8 18a5386990008520...	+LEAD D_VB, a0
  1149  43c7 209b78             	jsr toint
  1150  43ca d402d400           	+PUSH32 d0
  1151  43ce d406d404           	+PUSH32 d1
  1152  43d2 18a5386980008520...	+LEAD D_VA, a0
  1153  43e1 209b78             	jsr toint
  1154  43e4 a5008508a502850a   	+MOV32 d0, d2
  1155  43ec a504850ca506850e   	+MOV32 d1, d3
  1156  43f4 688504688506       	+POP32 d1
  1157  43fa 688500688502       	+POP32 d0
  1158                          	; D0:D1 = left, D2:D3 = right
  1159  4400 a303               	lda 3,s
  1160  4402 c91000             	cmp #OP_REL
  1161  4405 b008               	bcs @icmp
  1162  4407 0a                 	asl
  1163  4408 aa                 	tax
  1164  4409 fc0945             	jsr (xp_it-2,x)
  1165  440c 4c6884             	jmp setint
  1166                          @icmp:
  1167  440f 203679             	jsr cmp64
  1168  4412 829300             	brl @relres
  1169                          @float:
  1170  4415 18a5386990008520...	+LEAD D_VB, a0
  1171  4424 20f378             	jsr toflt
  1172  4427 18a5386980008520...	+LEAD D_VA, a0
  1173  4436 20f378             	jsr toflt
  1174  4439 a09400             	ldy #D_VB+4
  1175  443c a20000             	ldx #0
  1176  443f 20e644             	jsr xp_tofp
  1177  4442 a08400             	ldy #D_VA+4
  1178  4445 a21000             	ldx #FPARG-FPACC
  1179  4448 20e644             	jsr xp_tofp
  1180  444b a303               	lda 3,s
  1181  444d c91000             	cmp #OP_REL
  1182  4450 b043               	bcs @fcmp
  1183  4452 aa                 	tax
  1184  4453 bd0345             	lda xp_ft-1,x
  1185  4456 29ff00             	and #$00ff
  1186  4459 aa                 	tax
  1187  445a e220               	+A8
  1188  445c a920               	lda #X
  1189  445e 9f00fc1b           	sta IO,x
  1190  4462 c220               	+A16
  1191  4464 a303               	lda 3,s
  1192  4466 c90400             	cmp #OP_DIV
  1193  4469 d009               	bne @fk
  1194  446b afbffc1b           	lda FPCOND
  1195  446f 298000             	and #$0080
  1196  4472 d066               	bne @dz
  1197                          @fk:
  1198  4474 203d78             	jsr fcheck
  1199  4477 a20000             	ldx #0
  1200  447a a08400             	ldy #D_VA+4
  1201                          @fc:
  1202  447d bfe0fc1b           	lda FPACC,x
  1203  4481 9738               	sta [a6],y
  1204  4483 c8                 	iny
  1205  4484 c8                 	iny
  1206  4485 e8                 	inx
  1207  4486 e8                 	inx
  1208  4487 e00a00             	cpx #10
  1209  448a d0f1               	bne @fc
  1210  448c a90200             	lda #T_FLT
  1211  448f a080009738         	+STD D_VA
  1212  4494 60                 	rts
  1213                          @fcmp:
  1214  4495 e220               	+A8
  1215  4497 a920               	lda #X
  1216  4499 8f4ffc1b           	sta FP_CMP
  1217  449d c220               	+A16
  1218  449f afbffc1b           	lda FPCOND
  1219  44a3 29ff00             	and #$00ff
  1220  44a6 8510               	sta d4
  1221                          @relres:
  1222                          	; D4 = what was found (1 equal, 2 less, 4 greater); the operator wants op-OP_REL
  1223  44a8 a303               	lda 3,s
  1224  44aa 38                 	sec
  1225  44ab e91000             	sbc #OP_REL
  1226  44ae 2510               	and d4
  1227  44b0 f003               	beq @z
  1228  44b2 a9ffff             	lda #$ffff
  1229                          @z:
  1230  44b5 8500               	sta d0
  1231  44b7 8502               	sta d0+2
  1232  44b9 8504               	sta d1
  1233  44bb 8506               	sta d1+2
  1234  44bd 4c6884             	jmp setint
  1235                          @str:
  1236  44c0 e00300             	cpx #T_STR
  1237  44c3 d01b               	bne @tm
  1238  44c5 a303               	lda 3,s
  1239  44c7 c90100             	cmp #OP_ADD
  1240  44ca d003               	bne @s1
  1241  44cc 4cd07f             	jmp concat
  1242                          @s1:
  1243  44cf c91000             	cmp #OP_REL
  1244  44d2 900c               	bcc @tm
  1245  44d4 206c79             	jsr strcmp
  1246  44d7 82ceff             	brl @relres
  1247                          @dz:
  1248  44da a905004c721f       	+ERROR E_DZ
  1249                          @tm:
  1250  44e0 a903004c721f       	+ERROR E_TM
  1251                          
  1252                          ; 10 bytes from D_xx(A6) (Y) to FPACC+X (X = 0 or 16 for FPARG)
  1253                          xp_tofp:
  1254  44e6 b738               	lda [a6],y
  1255  44e8 9fe0fc1b           	sta FPACC,x
  1256  44ec c8                 	iny
  1257  44ed c8                 	iny
  1258  44ee e8                 	inx
  1259  44ef e8                 	inx
  1260  44f0 8a                 	txa
  1261  44f1 290f00             	and #$000f
  1262  44f4 c90a00             	cmp #10
  1263  44f7 d0ed               	bne xp_tofp
  1264  44f9 60                 	rts
  1265                          
  1266                          ; how each operator 1-10 is done: 0 integers if both are, 1 float, 2 integers
  1267                          xp_cls:
  1268  44fa 0000000102020102...	!byte 0,0,0,1,2,2,1,2,2,2
  1269                          
  1270                          ; the FP command for + - * / and ^ (the low byte of its address)
  1271                          xp_ft:
  1272  4504 4445424300004e     	!byte <FP_ADD,<FP_SUB,<FP_MUL,<FP_DIV,0,0,<FP_POW
  1273                          
  1274                          ; integer operations: D0:D1 = D0:D1 op D2:D3
  1275                          xp_it:
  1276  450b 1f4539450b7a0000...	!word xp_iadd,xp_isub,mul64,0,divs64,xp_imod,0,xp_iand,xp_ior,xp_ixor
  1277                          
  1278                          xp_iadd:
  1279  451f 18                 	clc
  1280  4520 a504               	lda d1
  1281  4522 650c               	adc d3
  1282  4524 8504               	sta d1
  1283  4526 a506               	lda d1+2
  1284  4528 650e               	adc d3+2
  1285  452a 8506               	sta d1+2
  1286  452c a500               	lda d0
  1287  452e 6508               	adc d2
  1288  4530 8500               	sta d0
  1289  4532 a502               	lda d0+2
  1290  4534 650a               	adc d2+2
  1291  4536 8502               	sta d0+2
  1292  4538 60                 	rts
  1293                          xp_isub:
  1294  4539 38                 	sec
  1295  453a a504               	lda d1
  1296  453c e50c               	sbc d3
  1297  453e 8504               	sta d1
  1298  4540 a506               	lda d1+2
  1299  4542 e50e               	sbc d3+2
  1300  4544 8506               	sta d1+2
  1301  4546 a500               	lda d0
  1302  4548 e508               	sbc d2
  1303  454a 8500               	sta d0
  1304  454c a502               	lda d0+2
  1305  454e e50a               	sbc d2+2
  1306  4550 8502               	sta d0+2
  1307  4552 60                 	rts
  1308                          xp_imod:
  1309  4553 208f7a             	jsr divs64
  1310  4556 a5088500a50a8502   	+MOV32 d2, d0
  1311  455e a50c8504a50e8506   	+MOV32 d3, d1
  1312  4566 60                 	rts
  1313                          xp_iand:
  1314  4567 a20600             	ldx #6
  1315                          @l:
  1316  456a b500               	lda d0,x
  1317  456c 3508               	and d2,x
  1318  456e 9500               	sta d0,x
  1319  4570 ca                 	dex
  1320  4571 ca                 	dex
  1321  4572 10f6               	bpl @l
  1322  4574 60                 	rts
  1323                          xp_ior:
  1324  4575 a20600             	ldx #6
  1325                          @l:
  1326  4578 b500               	lda d0,x
  1327  457a 1508               	ora d2,x
  1328  457c 9500               	sta d0,x
  1329  457e ca                 	dex
  1330  457f ca                 	dex
  1331  4580 10f6               	bpl @l
  1332  4582 60                 	rts
  1333                          xp_ixor:
  1334  4583 a20600             	ldx #6
  1335                          @l:
  1336  4586 b500               	lda d0,x
  1337  4588 5508               	eor d2,x
  1338  458a 9500               	sta d0,x
  1339  458c ca                 	dex
  1340  458d ca                 	dex
  1341  458e 10f6               	bpl @l
  1342  4590 60                 	rts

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
    65  4591 a504               	lda d1
    66  4593 48                 	pha
    67  4594 a500               	lda d0
    68  4596 48                 	pha
    69  4597 a90000             	lda #0
    70  459a a0e001             	ldy #D_GCNT
    71  459d 9738               	sta [a6],y
    72  459f a92800             	lda #'('
    73  45a2 20e445             	jsr gf_skip
    74  45a5 48                 	pha				; S+1 parentheses?, S+3 fewest, S+5 most
    75                          @l:
    76  45a6 20fe45             	jsr gf_int32
    77  45a9 a0e001             	ldy #D_GCNT
    78  45ac b738               	lda [a6],y
    79  45ae c305               	cmp 5,s
    80  45b0 b02c               	bcs @sn				; too many
    81  45b2 1a                 	inc
    82  45b3 9738               	sta [a6],y
    83  45b5 3a                 	dec
    84  45b6 0a                 	asl
    85  45b7 0a                 	asl
    86  45b8 69c001             	adc #D_GARG
    87  45bb a8                 	tay
    88  45bc 201646             	jsr gf_std1
    89  45bf a92c00             	lda #','
    90  45c2 20e445             	jsr gf_skip
    91  45c5 d0df               	bne @l
    92  45c7 68                 	pla
    93  45c8 f008               	beq @c
    94  45ca a92900850020fe0f   	+EXPECT ')'
    95                          @c:
    96  45d2 a0e001             	ldy #D_GCNT
    97  45d5 b738               	lda [a6],y
    98  45d7 c301               	cmp 1,s
    99  45d9 fa                 	plx
   100  45da fa                 	plx
   101  45db 9001               	bcc @sn
   102  45dd 60                 	rts
   103                          @sn:
   104  45de a900004c721f       	+ERROR E_SN
   105                          
   106                          ; A = a character: if it's next (after spaces), take it and return A = 1 (Z clear),
   107                          ; otherwise A = 0 (Z set)
   108                          gf_skip:
   109  45e4 48                 	pha
   110  45e5 20ed0f             	jsr peek
   111  45e8 68                 	pla
   112  45e9 4500               	eor d0
   113  45eb 29ff00             	and #$00ff
   114  45ee d00a               	bne @n
   115  45f0 e634d002e636       	+INC32 a5
   116  45f6 a90100             	lda #1
   117  45f9 60                 	rts
   118                          @n:
   119  45fa a90000             	lda #0
   120  45fd 60                 	rts
   121                          
   122                          ; a whole number that fits in 32 bits (signed) -> D1
   123                          gf_int32:
   124  45fe 20d183             	jsr evalint
   125  4601 a506               	lda d1+2
   126  4603 0a                 	asl
   127  4604 a90000             	lda #0
   128  4607 9001               	bcc @p
   129  4609 3a                 	dec
   130                          @p:
   131  460a c500               	cmp d0
   132  460c d005               	bne @fc
   133  460e c502               	cmp d0+2
   134  4610 d001               	bne @fc
   135  4612 60                 	rts
   136                          @fc:
   137  4613 4ceb84             	jmp fcerr
   138                          
   139                          ; the long at D_xx(A6) (Y = xx) = D1
   140                          gf_std1:
   141  4616 a504               	lda d1
   142  4618 9738               	sta [a6],y
   143  461a c8                 	iny
   144  461b c8                 	iny
   145  461c a506               	lda d1+2
   146  461e 9738               	sta [a6],y
   147  4620 60                 	rts
   148                          
   149                          ; gargs with D0 = A, D1 = X
   150                          gf_ga:
   151  4621 8500               	sta d0
   152  4623 8604               	stx d1
   153  4625 4c9145             	jmp gargs
   154                          
   155                          ; one argument -> D0
   156                          gf_arg1:
   157  4628 a90100             	lda #1
   158  462b aa                 	tax
   159  462c 202146             	jsr gf_ga
   160  462f a0c001b7388500c8...	+LDD32 D_GARG,d0
   161  463c 60                 	rts
   162                          
   163                          ; the video mode = A
   164                          gf_setmode:
   165  463d e220               	+A8
   166  463f 8f20fc1b           	sta IO_VIDMODE
   167  4643 c220               	+A16
   168  4645 60                 	rts
   169                          
   170                          ; after an error or Ctrl-Z in a graphics mode, go back to text so the message shows
   171                          textback:
   172  4646 af20fc1b           	lda IO_VIDMODE
   173  464a 29ff00             	and #$00ff
   174  464d c90800             	cmp #8
   175  4650 b009               	bcs @r
   176  4652 a90900             	lda #9
   177  4655 203d46             	jsr gf_setmode
   178  4658 4cac27             	jmp st_cls
   179                          @r:
   180  465b 60                 	rts
   181                          
   182                          ; GR(mode): 0, 1, 2 (16 colors) or 4, 5, 6 (4096 colors). Clears the screen
   183                          st_gr:
   184  465c 202846             	jsr gf_arg1
   185  465f a502               	lda d0+2
   186  4661 d012               	bne @fc
   187  4663 a500               	lda d0
   188  4665 c90700             	cmp #7
   189  4668 b00b               	bcs @fc
   190  466a c90300             	cmp #3
   191  466d f006               	beq @fc
   192  466f 203d46             	jsr gf_setmode
   193  4672 4cfe46             	jmp st_grcls
   194                          @fc:
   195  4675 4ceb84             	jmp fcerr
   196                          
   197                          ; TEXT(mode): 8 (40 columns) or 9 (80 columns). Clears the screen
   198                          st_text:
   199  4678 202846             	jsr gf_arg1
   200  467b a502               	lda d0+2
   201  467d d012               	bne @fc
   202  467f a500               	lda d0
   203  4681 c90800             	cmp #8
   204  4684 f005               	beq @ok
   205  4686 c90900             	cmp #9
   206  4689 d006               	bne @fc
   207                          @ok:
   208  468b 203d46             	jsr gf_setmode
   209  468e 4cac27             	jmp st_cls
   210                          @fc:
   211  4691 4ceb84             	jmp fcerr
   212                          
   213                          ; the size of the graphics mode now in use -> D_GW, D_GH, D_GROW, D_GDEEP. Not a
   214                          ; graphics mode: Illegal function call
   215                          gsetup:
   216  4694 af20fc1b           	lda IO_VIDMODE
   217  4698 29ff00             	and #$00ff
   218  469b c90700             	cmp #7
   219  469e b023               	bcs @fc
   220  46a0 c90300             	cmp #3
   221  46a3 f01e               	beq @fc
   222  46a5 0a                 	asl
   223  46a6 0a                 	asl
   224  46a7 0a                 	asl
   225  46a8 aa                 	tax
   226  46a9 a0e401             	ldy #D_GW
   227                          @l:
   228  46ac bdc646             	lda gf_modes,x
   229  46af c0ea01             	cpy #D_GDEEP
   230  46b2 f008               	beq @b
   231  46b4 9738               	sta [a6],y
   232  46b6 e8                 	inx
   233  46b7 e8                 	inx
   234  46b8 c8                 	iny
   235  46b9 c8                 	iny
   236  46ba 80f0               	bra @l
   237                          @b:
   238  46bc e220               	+A8
   239  46be 9738               	sta [a6],y
   240  46c0 c220               	+A16
   241  46c2 60                 	rts
   242                          @fc:
   243  46c3 4ceb84             	jmp fcerr
   244                          gf_modes:
   245  46c6 780044003c000000...	!word 120,68,60,0, 240,136,120,0, 480,272,240,0, 0,0,0,0
   246  46e6 78004400f0000100...	!word 120,68,240,1, 240,136,480,1, 480,272,960,1
   247                          
   248                          ; GRCLS: clear the graphics screen to black
   249                          st_grcls:
   250  46fe 209446             	jsr gsetup
   251  4701 a0e601             	ldy #D_GH
   252  4704 b738               	lda [a6],y
   253  4706 8560               	sta rt_x
   254  4708 a0e801             	ldy #D_GROW
   255  470b b738               	lda [a6],y
   256  470d 8564               	sta rt_y
   257  470f 200800             	jsr rt_mulu16
   258  4712 a5688540a56a8542   	+MOV32 rt_r,t0
   259  471a 46426640           	+LSR32 t0			; words
   260  471e a900008520a91800...	+LDI32 VIDSTART,a0
   261  4728 a00000             	ldy #0
   262                          @c:
   263  472b a90000             	lda #0
   264  472e 9720               	sta [a0],y
   265  4730 c8                 	iny
   266  4731 c8                 	iny
   267  4732 d002               	bne @n
   268  4734 e622               	inc a0+2
   269                          @n:
   270  4736 a540d002c642c640   	+DEC32 t0
   271  473e a5400542           	+TST32 t0
   272  4742 d0e7               	bne @c
   273  4744 60                 	rts
   274                          
   275                          ; GRCOLOR(color): the color for drawing when none is given
   276                          st_grcolor:
   277  4745 202846             	jsr gf_arg1
   278  4748 a502               	lda d0+2
   279  474a d008               	bne @fc
   280  474c a500               	lda d0
   281  474e a0e201             	ldy #D_GRCOLOR
   282  4751 9738               	sta [a6],y
   283  4753 60                 	rts
   284                          @fc:
   285  4754 4ceb84             	jmp fcerr
   286                          
   287                          ; D7 = the color to draw with: argument D0 if there are more than D0 arguments, otherwise
   288                          ; GRCOLOR. 16 color modes: 0-15 (GRCOLOR uses its low 4 bits), put in both nibbles.
   289                          ; 4096 color modes: 16 bits (not swapped here: see the top)
   290                          gcolor:
   291  4757 a500               	lda d0
   292  4759 a0e001             	ldy #D_GCNT
   293  475c d738               	cmp [a6],y
   294  475e b025               	bcs @def
   295  4760 0a                 	asl
   296  4761 0a                 	asl
   297  4762 69c001             	adc #D_GARG
   298  4765 a8                 	tay
   299  4766 b738               	lda [a6],y
   300  4768 851c               	sta d7
   301  476a c8                 	iny
   302  476b c8                 	iny
   303  476c b738               	lda [a6],y
   304  476e 851e               	sta d7+2
   305  4770 d036               	bne @fc
   306  4772 a0ea01b73829ff00   	+LDDB D_GDEEP
   307  477a d02b               	bne @r
   308  477c a51c               	lda d7
   309  477e c91000             	cmp #16
   310  4781 b025               	bcs @fc
   311  4783 801a               	bra @nib
   312                          @def:
   313  4785 641e               	stz d7+2
   314  4787 a0e201             	ldy #D_GRCOLOR
   315  478a b738               	lda [a6],y
   316  478c 851c               	sta d7
   317  478e a0ea01b73829ff00   	+LDDB D_GDEEP
   318  4796 d00f               	bne @r
   319  4798 a51c               	lda d7
   320  479a 290f00             	and #15
   321  479d 851c               	sta d7
   322                          @nib:
   323  479f 0a                 	asl
   324  47a0 0a                 	asl
   325  47a1 0a                 	asl
   326  47a2 0a                 	asl
   327  47a3 051c               	ora d7
   328  47a5 851c               	sta d7
   329                          @r:
   330  47a7 60                 	rts
   331                          @fc:
   332  47a8 4ceb84             	jmp fcerr
   333                          
   334                          ; coordinates in D_GARG must be within -32768..32767
   335                          gcoords:
   336  47ab a0e001             	ldy #D_GCNT
   337  47ae b738               	lda [a6],y
   338  47b0 aa                 	tax
   339  47b1 a0c001             	ldy #D_GARG
   340                          @l:
   341  47b4 b738               	lda [a6],y
   342  47b6 0a                 	asl
   343  47b7 a90000             	lda #0
   344  47ba 9001               	bcc @p
   345  47bc 3a                 	dec
   346                          @p:
   347  47bd c8                 	iny
   348  47be c8                 	iny
   349  47bf d738               	cmp [a6],y
   350  47c1 d006               	bne @fc
   351  47c3 c8                 	iny
   352  47c4 c8                 	iny
   353  47c5 ca                 	dex
   354  47c6 d0ec               	bne @l
   355  47c8 60                 	rts
   356                          @fc:
   357  47c9 4ceb84             	jmp fcerr
   358                          
   359                          ; plot (D2, D3) in color D7 (off the screen: nothing). keeps everything but D0/D1/A0
   360                          pset:
   361  47cc a50a               	lda d2+2			; whole coordinates: anything off the screen (however
   362  47ce d053               	bne @r				; far) is left out, never wrapped around onto it
   363  47d0 a50e               	lda d3+2
   364  47d2 d04f               	bne @r
   365  47d4 a0e401             	ldy #D_GW
   366  47d7 a508               	lda d2
   367  47d9 d738               	cmp [a6],y
   368  47db b046               	bcs @r
   369  47dd a0e601             	ldy #D_GH
   370  47e0 a50c               	lda d3
   371  47e2 d738               	cmp [a6],y
   372  47e4 b03d               	bcs @r
   373  47e6 8560               	sta rt_x
   374  47e8 a0e801             	ldy #D_GROW
   375  47eb b738               	lda [a6],y
   376  47ed 8564               	sta rt_y
   377  47ef 200800             	jsr rt_mulu16
   378  47f2 a568               	lda rt_r
   379  47f4 8520               	sta a0
   380  47f6 a56a               	lda rt_r+2
   381  47f8 18                 	clc
   382  47f9 691800             	adc #VIDSTART >> 16
   383  47fc 8522               	sta a0+2
   384  47fe a0ea01b73829ff00   	+LDDB D_GDEEP
   385  4806 f01c               	beq @n
   386  4808 a06607b73829ff00   	+LDDB D_GRAD
   387  4810 f007               	beq @p
   388  4812 205452             	jsr gradpix			; -> D0, the pixel
   389  4815 a500               	lda d0
   390  4817 8002               	bra @s
   391                          @p:
   392  4819 a51c               	lda d7
   393                          @s:
   394  481b 48                 	pha
   395  481c a508               	lda d2
   396  481e 0a                 	asl
   397  481f a8                 	tay
   398  4820 68                 	pla
   399  4821 9720               	sta [a0],y
   400                          @r:
   401  4823 60                 	rts
   402                          @n:
   403  4824 a508               	lda d2
   404  4826 4a                 	lsr
   405  4827 a8                 	tay				; carry: the odd pixel
   406  4828 e220               	+A8
   407  482a a9f0               	lda #$f0			; the even pixel is the high nibble
   408  482c 9002               	bcc @e
   409  482e a90f               	lda #$0f
   410                          @e:
   411  4830 8582               	sta gf_m
   412  4832 b720               	lda [a0],y
   413  4834 451c               	eor d7
   414  4836 2582               	and gf_m
   415  4838 5720               	eor [a0],y
   416  483a 9720               	sta [a0],y
   417  483c c220               	+A16
   418  483e 60                 	rts
   419                          
   420                          ; the long at X (d2 or d3) at least 0 and the one at X+8 (d4 or d5) at most the word at
   421                          ; D_xx(A6) - 1 (Y = xx: D_GW or D_GH)
   422                          gf_clip:
   423  483f b502               	lda 2,x
   424  4841 1004               	bpl @a
   425  4843 7400               	stz 0,x
   426  4845 7402               	stz 2,x
   427                          @a:
   428  4847 b738               	lda [a6],y
   429  4849 3a                 	dec
   430  484a 8540               	sta t0
   431  484c d508               	cmp 8,x
   432  484e a90000             	lda #0
   433  4851 f50a               	sbc 10,x
   434  4853 5003               	bvc @v
   435  4855 490080             	eor #$8000
   436                          @v:
   437  4858 1006               	bpl @r
   438  485a a540               	lda t0
   439  485c 9508               	sta 8,x
   440  485e 740a               	stz 10,x
   441                          @r:
   442  4860 60                 	rts
   443                          
   444                          ; a horizontal line from D2 to D4 on row D3 (D2 <= D4). keeps D2-D7
   445                          hline:
   446  4861 a50e               	lda d3+2			; (unsigned: a row above the screen is huge)
   447  4863 d040               	bne @r
   448  4865 a0e601             	ldy #D_GH
   449  4868 a50c               	lda d3
   450  486a d738               	cmp [a6],y
   451  486c b037               	bcs @r
   452  486e d40ad408           	+PUSH32 d2
   453  4872 d412d410           	+PUSH32 d4
   454  4876 a20800             	ldx #d2
   455  4879 a0e401             	ldy #D_GW
   456  487c 203f48             	jsr gf_clip
   457                          @b:
   458  487f a510c508a512e50a...	+gf_slt d4,d2
   459  488c 300b               	bmi @e
   460  488e 20cc47             	jsr pset
   461  4891 e608d002e60a       	+INC32 d2
   462  4897 80e6               	bra @b
   463                          @e:
   464  4899 688510688512       	+POP32 d4
   465  489f 68850868850a       	+POP32 d2
   466                          @r:
   467  48a5 60                 	rts
   468                          
   469                          ; carry set if the longs at X and X+8 are both negative, or both at least the word at
   470                          ; D_xx(A6) (Y = xx)
   471                          gf_off:
   472  48a6 b738               	lda [a6],y
   473  48a8 8580               	sta gf_k
   474  48aa b502               	lda 2,x
   475  48ac 350a               	and 10,x
   476  48ae 3016               	bmi @y
   477  48b0 20bb48             	jsr @ge
   478  48b3 9014               	bcc @r
   479  48b5 8a                 	txa
   480  48b6 18                 	clc
   481  48b7 690800             	adc #8
   482  48ba aa                 	tax
   483                          @ge:
   484  48bb b502               	lda 2,x
   485  48bd 3009               	bmi @n
   486  48bf d005               	bne @y
   487  48c1 b500               	lda 0,x
   488  48c3 c580               	cmp gf_k
   489  48c5 60                 	rts
   490                          @y:
   491  48c6 38                 	sec
   492  48c7 60                 	rts
   493                          @n:
   494  48c8 18                 	clc
   495                          @r:
   496  48c9 60                 	rts
   497                          
   498                          ; D0 = the middle of the longs at X and X+8, worked out without overflowing
   499                          gf_mid:
   500  48ca b502               	lda 2,x
   501  48cc c90080             	cmp #$8000
   502  48cf 6a                 	ror
   503  48d0 8502               	sta d0+2
   504  48d2 b500               	lda 0,x
   505  48d4 6a                 	ror
   506  48d5 8500               	sta d0
   507  48d7 b50a               	lda 10,x
   508  48d9 c90080             	cmp #$8000
   509  48dc 6a                 	ror
   510  48dd 8542               	sta t0+2
   511  48df b508               	lda 8,x
   512  48e1 6a                 	ror
   513  48e2 8540               	sta t0
   514  48e4 b500               	lda 0,x
   515  48e6 3508               	and 8,x
   516  48e8 290100             	and #1
   517  48eb 18                 	clc
   518  48ec 6540               	adc t0
   519  48ee 8540               	sta t0
   520  48f0 9002               	bcc @n
   521  48f2 e642               	inc t0+2
   522                          @n:
   523  48f4 18a50065408500a5...	+ADD32 t0,d0
   524  4901 60                 	rts
   525                          
   526                          ; Z set if the longs at X and X+8 are equal
   527                          gf_eq:
   528  4902 b500               	lda 0,x
   529  4904 d508               	cmp 8,x
   530  4906 d004               	bne @r
   531  4908 b502               	lda 2,x
   532  490a d50a               	cmp 10,x
   533                          @r:
   534  490c 60                 	rts
   535                          
   536                          ; a line from (D2, D3) to (D4, D5) in color D7 (Bresenham)
   537                          dline:
   538                          	; wholly to one side of the screen: nothing to draw
   539  490d a20800             	ldx #d2
   540  4910 a0e401             	ldy #D_GW
   541  4913 20a648             	jsr gf_off
   542  4916 b075               	bcs @r
   543  4918 a20c00             	ldx #d3
   544  491b a0e601             	ldy #D_GH
   545  491e 20a648             	jsr gf_off
   546  4921 b06a               	bcs @r
   547                          	; short enough to step along (every end within +-16384)?
   548  4923 a20800             	ldx #d2
   549                          @k:
   550  4926 b500               	lda 0,x
   551  4928 18                 	clc
   552  4929 690040             	adc #16384
   553  492c a8                 	tay
   554  492d b502               	lda 2,x
   555  492f 690000             	adc #0
   556  4932 d00f               	bne @split
   557  4934 98                 	tya
   558  4935 300c               	bmi @split
   559  4937 e8                 	inx
   560  4938 e8                 	inx
   561  4939 e8                 	inx
   562  493a e8                 	inx
   563  493b e01800             	cpx #d5+4
   564  493e d0e6               	bne @k
   565  4940 4cb049             	jmp dline_raw
   566                          @split:
   567                          	; in two at the middle (worked out without overflowing)
   568  4943 d416d414           	+PUSH32 d5
   569  4947 d412d410           	+PUSH32 d4
   570  494b a20c00             	ldx #d3
   571  494e 20ca48             	jsr gf_mid
   572  4951 a5008514a5028516   	+MOV32 d0,d5			; the middle y
   573  4959 d402d400           	+PUSH32 d0
   574  495d a20800             	ldx #d2
   575  4960 20ca48             	jsr gf_mid
   576  4963 a5008510a5028512   	+MOV32 d0,d4			; the middle x
   577  496b d402d400           	+PUSH32 d0
   578  496f 200d49             	jsr dline			; (x0, y0) to the middle
   579  4972 68850868850a       	+POP32 d2
   580  4978 68850c68850e       	+POP32 d3
   581  497e 688510688512       	+POP32 d4
   582  4984 688514688516       	+POP32 d5
   583  498a 4c0d49             	jmp dline			; the middle to (x1, y1)
   584                          @r:
   585  498d 60                 	rts
   586                          
   587                          ; the long at X = its absolute value, the long at X+8 = 1 or -1 (its sign)
   588                          gf_abss:
   589  498e a90100             	lda #1
   590  4991 9508               	sta 8,x
   591  4993 740a               	stz 10,x
   592  4995 b502               	lda 2,x
   593  4997 1016               	bpl @r
   594  4999 a9ffff             	lda #$ffff
   595  499c 9508               	sta 8,x
   596  499e 950a               	sta 10,x
   597  49a0 38                 	sec
   598  49a1 a90000             	lda #0
   599  49a4 f500               	sbc 0,x
   600  49a6 9500               	sta 0,x
   601  49a8 a90000             	lda #0
   602  49ab f502               	sbc 2,x
   603  49ad 9502               	sta 2,x
   604                          @r:
   605  49af 60                 	rts
   606                          
   607                          ; a line from (D2, D3) to (D4, D5), every end within +-16384 (Bresenham)
   608                          dline_raw:
   609  49b0 38                 	sec
   610  49b1 a510               	lda d4
   611  49b3 e508               	sbc d2
   612  49b5 8524               	sta a1
   613  49b7 a512               	lda d4+2
   614  49b9 e50a               	sbc d2+2
   615  49bb 8526               	sta a1+2
   616  49bd a22400             	ldx #a1
   617  49c0 208e49             	jsr gf_abss			; a1 = dx, a3 = sx
   618  49c3 38                 	sec
   619  49c4 a514               	lda d5
   620  49c6 e50c               	sbc d3
   621  49c8 8528               	sta a2
   622  49ca a516               	lda d5+2
   623  49cc e50e               	sbc d3+2
   624  49ce 852a               	sta a2+2
   625  49d0 a22800             	ldx #a2
   626  49d3 208e49             	jsr gf_abss			; a4 = sy
   627  49d6 38a90000e5288528...	+NEG32 a2			; -dy
   628  49e5 a5248518a526851a   	+MOV32 a1,d6
   629  49ed 18a51865288518a5...	+ADD32 a2,d6			; err
   630                          @l:
   631  49fa 20cc47             	jsr pset
   632  49fd a20800             	ldx #d2
   633  4a00 200249             	jsr gf_eq
   634  4a03 d008               	bne @s
   635  4a05 a20c00             	ldx #d3
   636  4a08 200249             	jsr gf_eq
   637  4a0b f05e               	beq @r
   638                          @s:
   639  4a0d a518               	lda d6
   640  4a0f 0a                 	asl
   641  4a10 8500               	sta d0
   642  4a12 a51a               	lda d6+2
   643  4a14 2a                 	rol
   644  4a15 8502               	sta d0+2			; e2
   645  4a17 a500c528a502e52a...	+gf_slt d0,a2
   646  4a24 301a               	bmi @n1
   647  4a26 18a51865288518a5...	+ADD32 a2,d6
   648  4a33 18a508652c8508a5...	+ADD32 a3,d2
   649                          @n1:
   650  4a40 a524c500a526e502...	+gf_slt a1,d0
   651  4a4d 30ab               	bmi @l
   652  4a4f 18a51865248518a5...	+ADD32 a1,d6
   653  4a5c 18a50c6530850ca5...	+ADD32 a4,d3
   654  4a69 808f               	bra @l
   655                          @r:
   656  4a6b 60                 	rts
   657                          
   658                          ; d2-d5 = the first four arguments
   659                          gf_ldargs:
   660  4a6c a20000             	ldx #0
   661  4a6f a0c001             	ldy #D_GARG
   662                          @l:
   663  4a72 b738               	lda [a6],y
   664  4a74 9508               	sta d2,x
   665  4a76 c8                 	iny
   666  4a77 c8                 	iny
   667  4a78 e8                 	inx
   668  4a79 e8                 	inx
   669  4a7a e01000             	cpx #16
   670  4a7d d0f3               	bne @l
   671  4a7f 60                 	rts
   672                          
   673                          ; PLOT(x, y [, color])
   674                          st_plot:
   675  4a80 a90200             	lda #2
   676  4a83 a20300             	ldx #3
   677  4a86 20984a             	jsr gf_gac
   678  4a89 4ccc47             	jmp pset
   679                          
   680                          ; LINE(x1, y1, x2, y2 [, color])
   681                          st_gline:
   682  4a8c 20924a             	jsr gfour
   683  4a8f 4c0d49             	jmp dline
   684                          
   685                          ; the four corners and the color of LINE, RECTANGLE and CIRCLE -> D2-D5, D7
   686                          gfour:
   687  4a92 a90400             	lda #4
   688  4a95 a20500             	ldx #5
   689                          ; A to X arguments, the last one the color: gsetup, D7 = the color, D2-D5 = the arguments
   690                          gf_gac:
   691  4a98 48                 	pha
   692  4a99 202146             	jsr gf_ga
   693  4a9c 209446             	jsr gsetup
   694  4a9f 68                 	pla
   695  4aa0 8500               	sta d0
   696  4aa2 205747             	jsr gcolor
   697  4aa5 4c6c4a             	jmp gf_ldargs
   698                          
   699                          ; put the corners in order: D2 <= D4, D3 <= D5
   700                          gorder:
   701  4aa8 a20800             	ldx #d2
   702  4aab 20b14a             	jsr gf_ord
   703  4aae a20c00             	ldx #d3
   704                          ; swap the longs at X and X+8 if the one at X+8 is less (signed)
   705                          gf_ord:
   706  4ab1 b508               	lda 8,x
   707  4ab3 d500               	cmp 0,x
   708  4ab5 b50a               	lda 10,x
   709  4ab7 f502               	sbc 2,x
   710  4ab9 5003               	bvc @v
   711  4abb 490080             	eor #$8000
   712                          @v:
   713  4abe 3001               	bmi gf_swap
   714  4ac0 60                 	rts
   715                          ; swap the longs at X and X+8
   716                          gf_swap:
   717  4ac1 b500               	lda 0,x
   718  4ac3 b408               	ldy 8,x
   719  4ac5 9508               	sta 8,x
   720  4ac7 9400               	sty 0,x
   721  4ac9 b502               	lda 2,x
   722  4acb b40a               	ldy 10,x
   723  4acd 950a               	sta 10,x
   724  4acf 9402               	sty 2,x
   725  4ad1 60                 	rts
   726                          
   727                          ; RECTANGLE(x1, y1, x2, y2 [, color])
   728                          st_rect:
   729  4ad2 20924a             	jsr gfour
   730  4ad5 20a84a             	jsr gorder
   731  4ad8 206148             	jsr hline			; top
   732  4adb a20c00             	ldx #d3
   733  4ade 20c14a             	jsr gf_swap
   734  4ae1 206148             	jsr hline			; bottom
   735  4ae4 a20c00             	ldx #d3
   736  4ae7 20c14a             	jsr gf_swap
   737  4aea d416d414           	+PUSH32 d5
   738  4aee d412d410           	+PUSH32 d4
   739  4af2 d40ed40c           	+PUSH32 d3
   740  4af6 d40ad408           	+PUSH32 d2
   741  4afa a5088510a50a8512   	+MOV32 d2,d4
   742  4b02 200d49             	jsr dline			; left
   743  4b05 68850868850a       	+POP32 d2
   744  4b0b 68850c68850e       	+POP32 d3
   745  4b11 688510688512       	+POP32 d4
   746  4b17 688514688516       	+POP32 d5
   747  4b1d a5108508a512850a   	+MOV32 d4,d2
   748  4b25 4c0d49             	jmp dline			; right
   749                          
   750                          ; FILLRECTANGLE(x1, y1, x2, y2 [, color])
   751                          st_fillrect:
   752  4b28 20924a             	jsr gfour
   753                          fillrect_core:
   754  4b2b 20a84a             	jsr gorder
   755  4b2e a20c00             	ldx #d3				; only the rows on the screen
   756  4b31 a0e601             	ldy #D_GH
   757  4b34 203f48             	jsr gf_clip
   758                          @l:
   759  4b37 a514c50ca516e50e...	+gf_slt d5,d3
   760  4b44 300b               	bmi @r
   761  4b46 206148             	jsr hline
   762  4b49 e60cd002e60e       	+INC32 d3
   763  4b4f 80e6               	bra @l
   764                          @r:
   765  4b51 60                 	rts
   766                          
   767                          ; CIRCLE(x1, y1, x2, y2 [, color]): the circle (or ellipse) that fits in the rectangle
   768                          st_circle:
   769  4b52 6418               	stz d6
   770  4b54 641a               	stz d6+2
   771  4b56 8007               	bra ellipse
   772                          ; FILLCIRCLE(x1, y1, x2, y2 [, color])
   773                          st_fillcircle:
   774  4b58 a90100             	lda #1
   775  4b5b 8518               	sta d6
   776  4b5d 641a               	stz d6+2
   777                          
   778                          ; Alois Zingl's ellipse in a rectangle. D6 = 1 to fill. The rectangle can be at most 512
   779                          ; pixels wide and high (to keep the arithmetic in 32 bits)
   780                          ellipse:
   781  4b5f d41ad418           	+PUSH32 d6
   782  4b63 20924a             	jsr gfour
   783  4b66 68851868851a       	+POP32 d6
   784                          ellipse_core:
   785  4b6c 20a84a             	jsr gorder
   786  4b6f a518               	lda d6
   787  4b71 85d8               	sta gf_efill
   788  4b73 38                 	sec
   789  4b74 a510               	lda d4
   790  4b76 e508               	sbc d2
   791  4b78 85c0               	sta gf_ea			; a
   792  4b7a a512               	lda d4+2
   793  4b7c e50a               	sbc d2+2
   794  4b7e d01f               	bne @big
   795  4b80 a5c0               	lda gf_ea
   796  4b82 c90102             	cmp #513
   797  4b85 b018               	bcs @big
   798  4b87 38                 	sec
   799  4b88 a514               	lda d5
   800  4b8a e50c               	sbc d3
   801  4b8c 85c4               	sta gf_eb			; b
   802  4b8e a516               	lda d5+2
   803  4b90 e50e               	sbc d3+2
   804  4b92 d00b               	bne @big
   805  4b94 64c2               	stz gf_ea+2
   806  4b96 64c6               	stz gf_eb+2
   807  4b98 a5c4               	lda gf_eb
   808  4b9a c90102             	cmp #513
   809  4b9d 9003               	bcc @ok
   810                          @big:
   811  4b9f 4ce972             	jmp bigellipse			; more than 512 across: row by row instead
   812                          @ok:
   813  4ba2 290100             	and #1
   814  4ba5 8518               	sta d6				; b1 = b & 1
   815  4ba7 641a               	stz d6+2
   816                          	; dx = 4*(1-a)*b*b
   817  4ba9 a5c4               	lda gf_eb
   818  4bab 8560               	sta rt_x
   819  4bad 8564               	sta rt_y
   820  4baf 200800             	jsr rt_mulu16			; b*b
   821  4bb2 a56885c8a56a85ca   	+MOV32 rt_r,gf_eb1
   822  4bba a5688560a56a8562   	+MOV32 rt_r,rt_x
   823  4bc2 a5c0               	lda gf_ea
   824  4bc4 38                 	sec
   825  4bc5 e90100             	sbc #1
   826  4bc8 8564               	sta rt_y
   827  4bca a90000             	lda #0
   828  4bcd e90000             	sbc #0
   829  4bd0 8566               	sta rt_y+2			; a-1
   830  4bd2 20f600             	jsr rt_mulu32			; (the low 32 bits)
   831  4bd5 a56885cca56a85ce   	+MOV32 rt_r,gf_edx
   832  4bdd 06cc26ce           	+LSL32 gf_edx
   833  4be1 06cc26ce           	+LSL32 gf_edx
   834  4be5 38a90000e5cc85cc...	+NEG32 gf_edx
   835                          	; dy = 4*(b1+1)*a*a
   836  4bf4 a5c0               	lda gf_ea
   837  4bf6 8560               	sta rt_x
   838  4bf8 8564               	sta rt_y
   839  4bfa 200800             	jsr rt_mulu16			; a*a
   840  4bfd a56885dca56a85de   	+MOV32 rt_r,gf_eaa
   841  4c05 a56885d0a56a85d2   	+MOV32 rt_r,gf_edy
   842  4c0d 06d026d2           	+LSL32 gf_edy
   843  4c11 06d026d2           	+LSL32 gf_edy
   844  4c15 a518               	lda d6
   845  4c17 f004               	beq @d1
   846  4c19 06d026d2           	+LSL32 gf_edy
   847                          @d1:
   848                          	; err = dx + dy + b1*a*a
   849  4c1d a5cc85d4a5ce85d6   	+MOV32 gf_edx,gf_eerr
   850  4c25 18a5d465d085d4a5...	+ADD32 gf_edy,gf_eerr
   851  4c32 a518               	lda d6
   852  4c34 f00d               	beq @e1
   853  4c36 18a5d465dc85d4a5...	+ADD32 gf_eaa,gf_eerr
   854                          @e1:
   855                          	; y0 += (b+1)/2, y1 = y0 - b1
   856  4c43 a5c4               	lda gf_eb
   857  4c45 1a                 	inc
   858  4c46 4a                 	lsr
   859  4c47 18                 	clc
   860  4c48 650c               	adc d3
   861  4c4a 850c               	sta d3
   862  4c4c a50e               	lda d3+2
   863  4c4e 690000             	adc #0
   864  4c51 850e               	sta d3+2
   865  4c53 38                 	sec
   866  4c54 a50c               	lda d3
   867  4c56 e518               	sbc d6
   868  4c58 8514               	sta d5
   869  4c5a a50e               	lda d3+2
   870  4c5c e90000             	sbc #0
   871  4c5f 8516               	sta d5+2
   872                          	; a = 8*a*a, b1 = 8*b*b
   873  4c61 a5dc85c0a5de85c2   	+MOV32 gf_eaa,gf_ea
   874  4c69 a20300             	ldx #3
   875                          @sh:
   876  4c6c 06c026c2           	+LSL32 gf_ea
   877  4c70 06c826ca           	+LSL32 gf_eb1
   878  4c74 ca                 	dex
   879  4c75 d0f5               	bne @sh
   880  4c77 a20e00             	ldx #14
   881                          @c:
   882  4c7a b508               	lda d2,x
   883  4c7c 95b0               	sta gf_ex0,x
   884  4c7e ca                 	dex
   885  4c7f ca                 	dex
   886  4c80 10f8               	bpl @c
   887                          @loop:
   888  4c82 20824d             	jsr gf_eld			; d2 = x0, d3 = y0, d4 = x1
   889  4c85 208e4d             	jsr gf_row
   890  4c88 a5bc850ca5be850e   	+MOV32 gf_ey1,d3
   891  4c90 208e4d             	jsr gf_row
   892  4c93 a5d4               	lda gf_eerr
   893  4c95 0a                 	asl
   894  4c96 8500               	sta d0
   895  4c98 a5d6               	lda gf_eerr+2
   896  4c9a 2a                 	rol
   897  4c9b 8502               	sta d0+2			; e2
   898  4c9d a5d0c500a5d2e502...	+gf_slt gf_edy,d0
   899  4caa 3028               	bmi @nx
   900  4cac e6b4d002e6b6       	+INC32 gf_ey0			; y step
   901  4cb2 a5bcd002c6bec6bc   	+DEC32 gf_ey1
   902  4cba 18a5d065c085d0a5...	+ADD32 gf_ea,gf_edy
   903  4cc7 18a5d465d085d4a5...	+ADD32 gf_edy,gf_eerr
   904                          @nx:
   905  4cd4 a500c5cca502e5ce...	+gf_slt d0,gf_edx
   906  4ce1 1019               	bpl @xs
   907  4ce3 a5d4               	lda gf_eerr
   908  4ce5 0a                 	asl
   909  4ce6 8504               	sta d1
   910  4ce8 a5d6               	lda gf_eerr+2
   911  4cea 2a                 	rol
   912  4ceb 8506               	sta d1+2
   913  4ced a5d0c504a5d2e506...	+gf_slt gf_edy,d1
   914  4cfa 1028               	bpl @ny
   915                          @xs:
   916  4cfc e6b0d002e6b2       	+INC32 gf_ex0			; x step
   917  4d02 a5b8d002c6bac6b8   	+DEC32 gf_ex1
   918  4d0a 18a5cc65c885cca5...	+ADD32 gf_eb1,gf_edx
   919  4d17 18a5d465cc85d4a5...	+ADD32 gf_edx,gf_eerr
   920                          @ny:
   921  4d24 a5b8c5b0a5bae5b2...	+gf_slt gf_ex1,gf_ex0
   922  4d31 3003               	bmi @tip
   923  4d33 4c824c             	jmp @loop
   924                          	; flat ellipses: finish the tips
   925                          @tip:
   926  4d36 38                 	sec
   927  4d37 a5b4               	lda gf_ey0
   928  4d39 e5bc               	sbc gf_ey1
   929  4d3b 8500               	sta d0
   930  4d3d a5b6               	lda gf_ey0+2
   931  4d3f e5be               	sbc gf_ey1+2
   932  4d41 8502               	sta d0+2
   933  4d43 a500c5c4a502e5c6...	+gf_slt d0,gf_eb
   934  4d50 102f               	bpl @done
   935  4d52 20824d             	jsr gf_eld
   936  4d55 a508d002c60ac608   	+DEC32 d2
   937  4d5d e610d002e612       	+INC32 d4
   938  4d63 208e4d             	jsr gf_row
   939  4d66 e6b4d002e6b6       	+INC32 gf_ey0
   940  4d6c a5bc850ca5be850e   	+MOV32 gf_ey1,d3
   941  4d74 208e4d             	jsr gf_row
   942  4d77 a5bcd002c6bec6bc   	+DEC32 gf_ey1
   943  4d7f 80b5               	bra @tip
   944                          @done:
   945  4d81 60                 	rts
   946                          
   947                          ; d2-d5 = the ellipse's x0, y0, x1, y1
   948                          gf_eld:
   949  4d82 a20e00             	ldx #14
   950                          @l:
   951  4d85 b5b0               	lda gf_ex0,x
   952  4d87 9508               	sta d2,x
   953  4d89 ca                 	dex
   954  4d8a ca                 	dex
   955  4d8b 10f8               	bpl @l
   956  4d8d 60                 	rts
   957                          
   958                          ; row D3: the points D2 and D4, or everything between them
   959                          gf_row:
   960  4d8e a5d8               	lda gf_efill
   961  4d90 f003               	beq @p
   962  4d92 4c6148             	jmp hline
   963                          @p:
   964  4d95 20cc47             	jsr pset
   965  4d98 a20800             	ldx #d2
   966  4d9b 20c14a             	jsr gf_swap
   967  4d9e 20cc47             	jsr pset
   968  4da1 a20800             	ldx #d2
   969  4da4 4cc14a             	jmp gf_swap
   970                          
   971                          ; ---------------------------------------------------------------- FP unit helpers
   972                          
   973                          ; FARG = A (a positive integer)
   974                          gf_argn:
   975  4da7 8504               	sta d1
   976  4da9 6406               	stz d1+2
   977  4dab 20b64d             	jsr gf_wri
   978  4dae a96000             	lda #XA
   979  4db1 a24700             	ldx #FP_ILOAD-IO
   980  4db4 8021               	bra gf_fa
   981                          ; FPINT = D1, sign extended
   982                          gf_wri:
   983  4db6 a504               	lda d1
   984  4db8 8fd8fc1b           	sta FPINT
   985  4dbc a506               	lda d1+2
   986  4dbe 8fdafc1b           	sta FPINT+2
   987  4dc2 c90080             	cmp #$8000
   988  4dc5 a90000             	lda #0
   989  4dc8 9001               	bcc @p
   990  4dca 3a                 	dec
   991                          @p:
   992  4dcb 8fdcfc1b           	sta FPINT+4
   993  4dcf 8fdefc1b           	sta FPINT+6
   994  4dd3 60                 	rts
   995                          
   996                          ; FP command: X = the soft switch (FP_xxx - IO), the command X (gf_fx) or A (gf_fa)
   997                          gf_fx:
   998  4dd4 a92000             	lda #X
   999                          gf_fa:
  1000  4dd7 e220               	+A8
  1001  4dd9 9f00fc1b           	sta IO,x
  1002  4ddd c220               	+A16
  1003  4ddf 60                 	rts
  1004                          
  1005                          ; FARG (A = xx) = the float at D_xx(A6)
  1006                          gf_argD:
  1007  4de0 20144e             	jsr gf_ptr
  1008  4de3 a91000             	lda #FPARG-FPACC
  1009  4de6 8006               	bra gf_get
  1010                          ; FACC = the float at D_xx(A6) (A = xx)
  1011                          gf_accD:
  1012  4de8 20144e             	jsr gf_ptr
  1013  4deb a90000             	lda #0
  1014                          ; FACC (A = 0) or FARG (A = 16) = the float at (gf_p)
  1015                          gf_get:
  1016  4dee 8580               	sta gf_k
  1017  4df0 a00800             	ldy #8
  1018                          @l:
  1019  4df3 98                 	tya
  1020  4df4 0580               	ora gf_k
  1021  4df6 aa                 	tax
  1022  4df7 b798               	lda [gf_p],y
  1023  4df9 9fe0fc1b           	sta FPACC,x
  1024  4dfd 88                 	dey
  1025  4dfe 88                 	dey
  1026  4dff 10f2               	bpl @l
  1027  4e01 60                 	rts
  1028                          
  1029                          ; the float at D_xx(A6) (A = xx) = FACC
  1030                          gf_stD:
  1031  4e02 20144e             	jsr gf_ptr
  1032  4e05 a00800             	ldy #8
  1033                          @l:
  1034  4e08 bb                 	tyx
  1035  4e09 bfe0fc1b           	lda FPACC,x
  1036  4e0d 9798               	sta [gf_p],y
  1037  4e0f 88                 	dey
  1038  4e10 88                 	dey
  1039  4e11 10f5               	bpl @l
  1040  4e13 60                 	rts
  1041                          
  1042                          ; gf_p = the address of D_xx(A6) (A = xx)
  1043                          gf_ptr:
  1044  4e14 18                 	clc
  1045  4e15 6538               	adc a6
  1046  4e17 8598               	sta gf_p
  1047  4e19 a53a               	lda a6+2
  1048  4e1b 690000             	adc #0
  1049  4e1e 859a               	sta gf_p+2
  1050  4e20 60                 	rts
  1051                          
  1052                          ; FARG = FACC
  1053                          gf_a2r:
  1054  4e21 a20800             	ldx #8
  1055                          @l:
  1056  4e24 bfe0fc1b           	lda FPACC,x
  1057  4e28 9ff0fc1b           	sta FPARG,x
  1058  4e2c ca                 	dex
  1059  4e2d ca                 	dex
  1060  4e2e 10f4               	bpl @l
  1061  4e30 60                 	rts
  1062                          
  1063                          ; Z clear if FACC is negative
  1064                          gf_neg:
  1065  4e31 a25300             	ldx #FP_CLASS-IO
  1066  4e34 20d44d             	jsr gf_fx
  1067  4e37 afbffc1b           	lda FPCOND
  1068  4e3b 290200             	and #2
  1069  4e3e 60                 	rts
  1070                          
  1071                          ; ---------------------------------------------------------------- gradients
  1072                          
  1073                          ; DITHER(0 or 1): gradients dithered (1, the start) or in plain bands (0)
  1074                          st_dither:
  1075  4e3f 202846             	jsr gf_arg1
  1076  4e42 a502               	lda d0+2
  1077  4e44 d012               	bne @fc
  1078  4e46 a500               	lda d0
  1079  4e48 c90200             	cmp #2
  1080  4e4b b00b               	bcs @fc
  1081  4e4d 3a                 	dec				; 0: $ff, no dither
  1082  4e4e a08207e2209738c2...	+STDB D_NODITHER
  1083  4e57 60                 	rts
  1084                          @fc:
  1085  4e58 4ceb84             	jmp fcerr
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
  1096  4e5b 6418               	stz d6
  1097  4e5d 641a               	stz d6+2
  1098  4e5f 8007               	bra grad
  1099                          st_gradcircle:
  1100  4e61 a90100             	lda #1
  1101  4e64 8518               	sta d6
  1102  4e66 641a               	stz d6+2
  1103                          grad:
  1104  4e68 a518               	lda d6
  1105  4e6a 48                 	pha
  1106  4e6b a92800             	lda #'('
  1107  4e6e 20e445             	jsr gf_skip
  1108  4e71 48                 	pha				; parentheses?
  1109  4e72 a90000             	lda #0
  1110  4e75 48                 	pha				; the argument
  1111                          @al:
  1112  4e76 20fe45             	jsr gf_int32
  1113  4e79 a301               	lda 1,s
  1114  4e7b c90400             	cmp #4
  1115  4e7e 900d               	bcc @st				; a coordinate
  1116  4e80 a506               	lda d1+2			; a color: 12 bits, $RGB
  1117  4e82 d076               	bne @fc
  1118  4e84 a504               	lda d1
  1119  4e86 c90010             	cmp #$1000
  1120  4e89 b06f               	bcs @fc
  1121  4e8b a301               	lda 1,s
  1122                          @st:
  1123  4e8d 0a                 	asl
  1124  4e8e 0a                 	asl
  1125  4e8f 69c001             	adc #D_GARG
  1126  4e92 a8                 	tay
  1127  4e93 201646             	jsr gf_std1
  1128  4e96 a92c00850020fe0f   	+EXPECT ','
  1129  4e9e 68                 	pla
  1130  4e9f 1a                 	inc
  1131  4ea0 48                 	pha
  1132  4ea1 c90600             	cmp #6
  1133  4ea4 90d0               	bcc @al
  1134  4ea6 68                 	pla
  1135                          	; the angle: 0-360
  1136  4ea7 20af83             	jsr evalnum
  1137  4eaa 18a5386980008520...	+LEAD D_VA,a0
  1138  4eb9 20f378             	jsr toflt
  1139  4ebc a98400             	lda #D_VA+4
  1140  4ebf 20e84d             	jsr gf_accD
  1141  4ec2 20314e             	jsr gf_neg
  1142  4ec5 d033               	bne @fc				; negative
  1143  4ec7 a96801             	lda #360
  1144  4eca 20a74d             	jsr gf_argn
  1145  4ecd a24f00             	ldx #FP_CMP-IO
  1146  4ed0 20d44d             	jsr gf_fx
  1147  4ed3 afbffc1b           	lda FPCOND
  1148  4ed7 290400             	and #4
  1149  4eda d01e               	bne @fc				; over 360
  1150  4edc 68                 	pla
  1151  4edd f008               	beq @np
  1152  4edf a92900850020fe0f   	+EXPECT ')'
  1153                          @np:
  1154  4ee7 209446             	jsr gsetup			; (not a graphics mode: Illegal function call)
  1155  4eea 68                 	pla
  1156  4eeb 8518               	sta d6
  1157  4eed 641a               	stz d6+2
  1158  4eef a0ea01b73829ff00   	+LDDB D_GDEEP
  1159  4ef7 d004               	bne @go
  1160  4ef9 60                 	rts				; modes 0-2: nothing to do
  1161                          @fc:
  1162  4efa 4ceb84             	jmp fcerr
  1163                          @go:
  1164                          	; the direction: the start color at bearing a (0 = up, clockwise) means values grow
  1165                          	; toward the opposite side, along (-sin a, cos a) on the screen (y goes down). In
  1166                          	; fixed point, 4096 = 1
  1167  4efd a98400             	lda #D_VA+4
  1168  4f00 20e84d             	jsr gf_accD
  1169  4f03 a97000             	lda #XA+16			; FARG = pi
  1170  4f06 a24000             	ldx #FP_INIT-IO
  1171  4f09 20d74d             	jsr gf_fa
  1172  4f0c a24200             	ldx #FP_MUL-IO
  1173  4f0f 20d44d             	jsr gf_fx
  1174  4f12 a9b400             	lda #180
  1175  4f15 20a74d             	jsr gf_argn
  1176  4f18 a24300             	ldx #FP_DIV-IO
  1177  4f1b 20d44d             	jsr gf_fx			; radians
  1178  4f1e a9a400             	lda #D_VC+4
  1179  4f21 20024e             	jsr gf_stD
  1180  4f24 a24a00             	ldx #FP_SIN-IO
  1181  4f27 20d44d             	jsr gf_fx
  1182  4f2a 20e650             	jsr @fix
  1183  4f2d a90000             	lda #0
  1184  4f30 38                 	sec
  1185  4f31 e504               	sbc d1
  1186  4f33 a06807             	ldy #D_GDX
  1187  4f36 9738               	sta [a6],y
  1188  4f38 a9a400             	lda #D_VC+4
  1189  4f3b 20e84d             	jsr gf_accD
  1190  4f3e a24b00             	ldx #FP_COS-IO
  1191  4f41 20d44d             	jsr gf_fx
  1192  4f44 20e650             	jsr @fix
  1193  4f47 a504               	lda d1
  1194  4f49 a06a07             	ldy #D_GDY
  1195  4f4c 9738               	sta [a6],y
  1196                          	; the colors: $RGB, each channel 0-15 made 0-255 (so the blend can be dithered)
  1197  4f4e a0d001             	ldy #D_GARG+16
  1198  4f51 b738               	lda [a6],y
  1199  4f53 8592               	sta gf_c0			; start
  1200  4f55 a0d401             	ldy #D_GARG+20
  1201  4f58 b738               	lda [a6],y
  1202  4f5a 8594               	sta gf_c1			; end
  1203  4f5c a20000             	ldx #0				; red, then green, then blue
  1204                          @cl:
  1205  4f5f a592               	lda gf_c0
  1206  4f61 200e51             	jsr @n17
  1207  4f64 8580               	sta gf_k
  1208  4f66 8a                 	txa
  1209  4f67 18                 	clc
  1210  4f68 697807             	adc #D_GC1
  1211  4f6b a8                 	tay
  1212  4f6c a580               	lda gf_k
  1213  4f6e e220               	+A8
  1214  4f70 9738               	sta [a6],y
  1215  4f72 c220               	+A16
  1216  4f74 a594               	lda gf_c1
  1217  4f76 200e51             	jsr @n17
  1218  4f79 38                 	sec
  1219  4f7a e580               	sbc gf_k
  1220  4f7c 48                 	pha
  1221  4f7d 8a                 	txa
  1222  4f7e 0a                 	asl
  1223  4f7f 697c07             	adc #D_GDR
  1224  4f82 a8                 	tay
  1225  4f83 68                 	pla
  1226  4f84 9738               	sta [a6],y
  1227  4f86 a00400             	ldy #4
  1228                          @c4:
  1229  4f89 0692               	asl gf_c0
  1230  4f8b 0694               	asl gf_c1
  1231  4f8d 88                 	dey
  1232  4f8e d0f9               	bne @c4
  1233  4f90 e8                 	inx
  1234  4f91 e00300             	cpx #3
  1235  4f94 d0c9               	bne @cl
  1236                          	; the corners, in order
  1237  4f96 206c4a             	jsr gf_ldargs
  1238  4f99 20a84a             	jsr gorder
  1239                          	; x and y parts of the value at the corners, 64 bits each: x0*dx x1*dx y0*dy y1*dy
  1240  4f9c a20800             	ldx #d2
  1241  4f9f a06807             	ldy #D_GDX
  1242  4fa2 205b51             	jsr gf_m64
  1243  4fa5 a2b000             	ldx #gf_p0
  1244  4fa8 20c651             	jsr gf_stq
  1245  4fab a21000             	ldx #d4
  1246  4fae a06807             	ldy #D_GDX
  1247  4fb1 205b51             	jsr gf_m64
  1248  4fb4 a2b800             	ldx #gf_p1
  1249  4fb7 20c651             	jsr gf_stq
  1250  4fba a20c00             	ldx #d3
  1251  4fbd a06a07             	ldy #D_GDY
  1252  4fc0 205b51             	jsr gf_m64
  1253  4fc3 a2c000             	ldx #gf_p2
  1254  4fc6 20c651             	jsr gf_stq
  1255  4fc9 a21400             	ldx #d5
  1256  4fcc a06a07             	ldy #D_GDY
  1257  4fcf 205b51             	jsr gf_m64
  1258  4fd2 a2c800             	ldx #gf_p3
  1259  4fd5 20c651             	jsr gf_stq
  1260  4fd8 a518               	lda d6
  1261  4fda d016               	bne @ell
  1262                          	; a rectangle: the smallest and largest of the corners' sums
  1263  4fdc 6496               	stz gf_mf
  1264  4fde 201b51             	jsr @mm
  1265  4fe1 a2d000             	ldx #gf_mn
  1266  4fe4 20c651             	jsr gf_stq			; the min
  1267  4fe7 a90080             	lda #$8000
  1268  4fea 8596               	sta gf_mf
  1269  4fec 201b51             	jsr @mm				; the max
  1270  4fef 829400             	brl @range
  1271                          @ell:
  1272                          	; an ellipse: the middle +- sqrt(A^2 + B^2), A and B half the x and y spans
  1273  4ff2 a2b800             	ldx #gf_p1
  1274  4ff5 20b551             	jsr gf_ldq
  1275  4ff8 a2b000             	ldx #gf_p0
  1276  4ffb 20f151             	jsr gf_subq
  1277  4ffe 202252             	jsr gf_asrq			; A
  1278  5001 203f51             	jsr @sq
  1279  5004 a9a400             	lda #D_VC+4
  1280  5007 20024e             	jsr gf_stD
  1281  500a a2c800             	ldx #gf_p3
  1282  500d 20b551             	jsr gf_ldq
  1283  5010 a2c000             	ldx #gf_p2
  1284  5013 20f151             	jsr gf_subq
  1285  5016 202252             	jsr gf_asrq			; B
  1286  5019 203f51             	jsr @sq
  1287  501c a9a400             	lda #D_VC+4
  1288  501f 20e04d             	jsr gf_argD
  1289  5022 a24400             	ldx #FP_ADD-IO
  1290  5025 20d44d             	jsr gf_fx
  1291  5028 a92100             	lda #X+1			; sqrt
  1292  502b a25200             	ldx #FP_FUNC-IO
  1293  502e 20d74d             	jsr gf_fa
  1294  5031 a92700             	lda #X+7			; rounded
  1295  5034 a25200             	ldx #FP_FUNC-IO
  1296  5037 20d74d             	jsr gf_fa
  1297  503a a25400             	ldx #FP_ISAVEC-IO
  1298  503d 20d44d             	jsr gf_fx
  1299  5040 a20600             	ldx #6
  1300                          @fq:
  1301  5043 bfd8fc1b           	lda FPINT,x
  1302  5047 95a8               	sta gf_t,x			; e
  1303  5049 ca                 	dex
  1304  504a ca                 	dex
  1305  504b 10f6               	bpl @fq
  1306  504d a2b000             	ldx #gf_p0			; the middle: the sum of all four, halved
  1307  5050 20b551             	jsr gf_ldq
  1308  5053 a2b800             	ldx #gf_p1
  1309  5056 20d751             	jsr gf_addq
  1310  5059 a2c000             	ldx #gf_p2
  1311  505c 20d751             	jsr gf_addq
  1312  505f a2c800             	ldx #gf_p3
  1313  5062 20d751             	jsr gf_addq
  1314  5065 202252             	jsr gf_asrq
  1315  5068 a2d800             	ldx #gf_mx
  1316  506b 20c651             	jsr gf_stq
  1317  506e a2a800             	ldx #gf_t
  1318  5071 20f151             	jsr gf_subq			; middle - e
  1319  5074 a2d000             	ldx #gf_mn
  1320  5077 20c651             	jsr gf_stq
  1321  507a a2d800             	ldx #gf_mx
  1322  507d 20b551             	jsr gf_ldq
  1323  5080 a2a800             	ldx #gf_t
  1324  5083 20d751             	jsr gf_addq			; middle + e
  1325                          @range:
  1326                          	; Q = the max: the range is max - min
  1327  5086 a2d000             	ldx #gf_mn
  1328  5089 20f151             	jsr gf_subq
  1329  508c a08c07             	ldy #D_GRANGE
  1330  508f a2a000             	ldx #gf_q
  1331  5092 203052             	jsr gf_xput
  1332  5095 a08407             	ldy #D_GMIN
  1333  5098 a2d000             	ldx #gf_mn
  1334  509b 203052             	jsr gf_xput
  1335  509e 6480               	stz gf_k			; the shift that brings it under 65536
  1336                          @sh:
  1337  50a0 a5a2               	lda gf_q+2
  1338  50a2 05a4               	ora gf_q+4
  1339  50a4 05a6               	ora gf_q+6
  1340  50a6 f00c               	beq @sd
  1341  50a8 46a6               	lsr gf_q+6
  1342  50aa 66a4               	ror gf_q+4
  1343  50ac 66a2               	ror gf_q+2
  1344  50ae 66a0               	ror gf_q
  1345  50b0 e680               	inc gf_k
  1346  50b2 80ec               	bra @sh
  1347                          @sd:
  1348  50b4 a580               	lda gf_k
  1349  50b6 a07407             	ldy #D_GSHIFT
  1350  50b9 9738               	sta [a6],y
  1351  50bb a5a0               	lda gf_q
  1352  50bd a07607             	ldy #D_GRNG16
  1353  50c0 9738               	sta [a6],y
  1354  50c2 a9ff00             	lda #$ff
  1355  50c5 a06607e2209738c2...	+STDB D_GRAD
  1356  50ce a518               	lda d6
  1357  50d0 d005               	bne @c
  1358  50d2 202b4b             	jsr fillrect_core
  1359  50d5 8003               	bra @done
  1360                          @c:
  1361  50d7 206c4b             	jsr ellipse_core		; (D6 = 1: filled)
  1362                          @done:
  1363  50da a06607e220a90097...	+CLRDB D_GRAD
  1364  50e5 60                 	rts
  1365                          ; FACC * 4096, rounded -> D1
  1366                          @fix:
  1367  50e6 a90010             	lda #4096
  1368  50e9 20a74d             	jsr gf_argn
  1369  50ec a24200             	ldx #FP_MUL-IO
  1370  50ef 20d44d             	jsr gf_fx
  1371  50f2 a92700             	lda #X+7
  1372  50f5 a25200             	ldx #FP_FUNC-IO
  1373  50f8 20d74d             	jsr gf_fa
  1374  50fb a25400             	ldx #FP_ISAVEC-IO
  1375  50fe 20d44d             	jsr gf_fx
  1376  5101 afd8fc1b           	lda FPINT
  1377  5105 8504               	sta d1
  1378  5107 afdafc1b           	lda FPINT+2
  1379  510b 8506               	sta d1+2
  1380  510d 60                 	rts
  1381                          ; the channel in bits 8-11 of A, 0-15, made 0-255
  1382                          @n17:
  1383  510e eb                 	xba
  1384  510f 290f00             	and #15
  1385  5112 8584               	sta gf_sg
  1386  5114 0a                 	asl
  1387  5115 0a                 	asl
  1388  5116 0a                 	asl
  1389  5117 0a                 	asl
  1390  5118 0584               	ora gf_sg
  1391  511a 60                 	rts
  1392                          ; Q = the min (gf_mf = 0) or max ($8000) of x0*dx and x1*dx, plus that of y0*dy and y1*dy
  1393                          @mm:
  1394  511b a2b000             	ldx #gf_p0
  1395  511e 20b551             	jsr gf_ldq
  1396  5121 a2b800             	ldx #gf_p1
  1397  5124 20ad51             	jsr gf_mmq
  1398  5127 a2a800             	ldx #gf_t
  1399  512a 20c651             	jsr gf_stq
  1400  512d a2c000             	ldx #gf_p2
  1401  5130 20b551             	jsr gf_ldq
  1402  5133 a2c800             	ldx #gf_p3
  1403  5136 20ad51             	jsr gf_mmq
  1404  5139 a2a800             	ldx #gf_t
  1405  513c 4cd751             	jmp gf_addq
  1406                          ; Q (a 64 bit integer) squared, as a float in FACC
  1407                          @sq:
  1408  513f a20600             	ldx #6
  1409                          @sl:
  1410  5142 b5a0               	lda gf_q,x
  1411  5144 9fd8fc1b           	sta FPINT,x
  1412  5148 ca                 	dex
  1413  5149 ca                 	dex
  1414  514a 10f6               	bpl @sl
  1415  514c a24700             	ldx #FP_ILOAD-IO
  1416  514f 20d44d             	jsr gf_fx
  1417  5152 20214e             	jsr gf_a2r
  1418  5155 a24200             	ldx #FP_MUL-IO
  1419  5158 4cd44d             	jmp gf_fx
  1420                          
  1421                          ; Q (gf_q, 64 bits) = the long at X (32 bits, signed) * the word at D_yy(A6) (Y = yy,
  1422                          ; signed)
  1423                          gf_m64:
  1424  515b 6484               	stz gf_sg
  1425  515d b500               	lda 0,x
  1426  515f 8560               	sta rt_x
  1427  5161 b502               	lda 2,x
  1428  5163 8562               	sta rt_x+2
  1429  5165 1011               	bpl @a
  1430  5167 38a90000e5608560...	+NEG32 rt_x
  1431  5176 e684               	inc gf_sg
  1432                          @a:
  1433  5178 6466               	stz rt_y+2
  1434  517a b738               	lda [a6],y
  1435  517c 1006               	bpl @b
  1436  517e 49ffff             	eor #$ffff
  1437  5181 1a                 	inc
  1438  5182 e684               	inc gf_sg
  1439                          @b:
  1440  5184 8564               	sta rt_y
  1441  5186 20f600             	jsr rt_mulu32
  1442  5189 a20600             	ldx #6
  1443                          @c:
  1444  518c b568               	lda rt_r,x
  1445  518e 95a0               	sta gf_q,x
  1446  5190 ca                 	dex
  1447  5191 ca                 	dex
  1448  5192 10f8               	bpl @c
  1449  5194 a584               	lda gf_sg
  1450  5196 4a                 	lsr
  1451  5197 9013               	bcc @r
  1452  5199 a20000             	ldx #0				; Q = -Q
  1453  519c 38                 	sec
  1454                          @n:
  1455  519d a90000             	lda #0
  1456  51a0 f5a0               	sbc gf_q,x
  1457  51a2 95a0               	sta gf_q,x
  1458  51a4 e8                 	inx
  1459  51a5 e8                 	inx
  1460  51a6 8a                 	txa
  1461  51a7 290800             	and #8
  1462  51aa f0f1               	beq @n
  1463                          @r:
  1464  51ac 60                 	rts
  1465                          
  1466                          ; Q = the smaller (gf_mf = 0) or the larger (gf_mf = $8000) of Q and the 64 bits at X
  1467                          ; (signed)
  1468                          gf_mmq:
  1469  51ad 200b52             	jsr gf_cmpq
  1470  51b0 4596               	eor gf_mf
  1471  51b2 1001               	bpl gf_ldq
  1472  51b4 60                 	rts
  1473                          ; Q = the 64 bits at X (direct page)
  1474                          gf_ldq:
  1475  51b5 b500               	lda 0,x
  1476  51b7 85a0               	sta gf_q
  1477  51b9 b502               	lda 2,x
  1478  51bb 85a2               	sta gf_q+2
  1479  51bd b504               	lda 4,x
  1480  51bf 85a4               	sta gf_q+4
  1481  51c1 b506               	lda 6,x
  1482  51c3 85a6               	sta gf_q+6
  1483  51c5 60                 	rts
  1484                          ; the 64 bits at X = Q
  1485                          gf_stq:
  1486  51c6 a5a0               	lda gf_q
  1487  51c8 9500               	sta 0,x
  1488  51ca a5a2               	lda gf_q+2
  1489  51cc 9502               	sta 2,x
  1490  51ce a5a4               	lda gf_q+4
  1491  51d0 9504               	sta 4,x
  1492  51d2 a5a6               	lda gf_q+6
  1493  51d4 9506               	sta 6,x
  1494  51d6 60                 	rts
  1495                          ; Q = Q + the 64 bits at X
  1496                          gf_addq:
  1497  51d7 18                 	clc
  1498  51d8 a5a0               	lda gf_q
  1499  51da 7500               	adc 0,x
  1500  51dc 85a0               	sta gf_q
  1501  51de a5a2               	lda gf_q+2
  1502  51e0 7502               	adc 2,x
  1503  51e2 85a2               	sta gf_q+2
  1504  51e4 a5a4               	lda gf_q+4
  1505  51e6 7504               	adc 4,x
  1506  51e8 85a4               	sta gf_q+4
  1507  51ea a5a6               	lda gf_q+6
  1508  51ec 7506               	adc 6,x
  1509  51ee 85a6               	sta gf_q+6
  1510  51f0 60                 	rts
  1511                          ; Q = Q - the 64 bits at X
  1512                          gf_subq:
  1513  51f1 38                 	sec
  1514  51f2 a5a0               	lda gf_q
  1515  51f4 f500               	sbc 0,x
  1516  51f6 85a0               	sta gf_q
  1517  51f8 a5a2               	lda gf_q+2
  1518  51fa f502               	sbc 2,x
  1519  51fc 85a2               	sta gf_q+2
  1520  51fe a5a4               	lda gf_q+4
  1521  5200 f504               	sbc 4,x
  1522  5202 85a4               	sta gf_q+4
  1523  5204 a5a6               	lda gf_q+6
  1524  5206 f506               	sbc 6,x
  1525  5208 85a6               	sta gf_q+6
  1526  520a 60                 	rts
  1527                          ; N set (and bit 15 of A) if Q < the 64 bits at X (signed)
  1528                          gf_cmpq:
  1529  520b 38                 	sec
  1530  520c a5a0               	lda gf_q
  1531  520e f500               	sbc 0,x
  1532  5210 a5a2               	lda gf_q+2
  1533  5212 f502               	sbc 2,x
  1534  5214 a5a4               	lda gf_q+4
  1535  5216 f504               	sbc 4,x
  1536  5218 a5a6               	lda gf_q+6
  1537  521a f506               	sbc 6,x
  1538  521c 5003               	bvc @v
  1539  521e 490080             	eor #$8000
  1540                          @v:
  1541  5221 60                 	rts
  1542                          ; Q = Q / 2 (signed)
  1543                          gf_asrq:
  1544  5222 a5a6               	lda gf_q+6
  1545  5224 c90080             	cmp #$8000
  1546  5227 66a6               	ror gf_q+6
  1547  5229 66a4               	ror gf_q+4
  1548  522b 66a2               	ror gf_q+2
  1549  522d 66a0               	ror gf_q
  1550  522f 60                 	rts
  1551                          ; the 64 bits at D_yy(A6) (Y = yy) = the 64 bits at X (direct page)
  1552                          gf_xput:
  1553  5230 a90400             	lda #4
  1554  5233 8584               	sta gf_sg
  1555                          @l:
  1556  5235 b500               	lda 0,x
  1557  5237 9738               	sta [a6],y
  1558  5239 e8                 	inx
  1559  523a e8                 	inx
  1560  523b c8                 	iny
  1561  523c c8                 	iny
  1562  523d c684               	dec gf_sg
  1563  523f d0f4               	bne @l
  1564  5241 60                 	rts
  1565                          ; the 64 bits at X (direct page) = the 64 bits at D_yy(A6) (Y = yy)
  1566                          gf_xget:
  1567  5242 a90400             	lda #4
  1568  5245 8584               	sta gf_sg
  1569                          @l:
  1570  5247 b738               	lda [a6],y
  1571  5249 9500               	sta 0,x
  1572  524b e8                 	inx
  1573  524c e8                 	inx
  1574  524d c8                 	iny
  1575  524e c8                 	iny
  1576  524f c684               	dec gf_sg
  1577  5251 d0f4               	bne @l
  1578  5253 60                 	rts
  1579                          
  1580                          ; the gradient's color at (D2, D3) -> D0 (a 4096 color pixel, not swapped: see the top).
  1581                          ; keeps everything else
  1582                          gradpix:
  1583  5254 a508               	lda d2
  1584  5256 8560               	sta rt_x
  1585  5258 a06807             	ldy #D_GDX
  1586  525b b738               	lda [a6],y
  1587  525d 8564               	sta rt_y
  1588  525f 203100             	jsr rt_muls16
  1589  5262 a56885a0a56a85a2   	+MOV32 rt_r,gf_q
  1590  526a a50c               	lda d3
  1591  526c 8560               	sta rt_x
  1592  526e a06a07             	ldy #D_GDY
  1593  5271 b738               	lda [a6],y
  1594  5273 8564               	sta rt_y
  1595  5275 203100             	jsr rt_muls16
  1596  5278 18a5a0656885a0a5...	+ADD32 rt_r,gf_q		; the value here (64 bits)
  1597  5285 a5a2               	lda gf_q+2
  1598  5287 c90080             	cmp #$8000
  1599  528a a90000             	lda #0
  1600  528d 9001               	bcc @x
  1601  528f 3a                 	dec
  1602                          @x:
  1603  5290 85a4               	sta gf_q+4
  1604  5292 85a6               	sta gf_q+6
  1605  5294 a20000             	ldx #0				; how far along from the start
  1606  5297 a08407             	ldy #D_GMIN
  1607  529a 38                 	sec
  1608                          @s:
  1609  529b b5a0               	lda gf_q,x
  1610  529d f738               	sbc [a6],y
  1611  529f 95a0               	sta gf_q,x
  1612  52a1 c8                 	iny
  1613  52a2 c8                 	iny
  1614  52a3 e8                 	inx
  1615  52a4 e8                 	inx
  1616  52a5 8a                 	txa
  1617  52a6 290800             	and #8
  1618  52a9 f0f0               	beq @s
  1619  52ab a5a6               	lda gf_q+6
  1620  52ad 1008               	bpl @p
  1621  52af 64a0               	stz gf_q
  1622  52b1 64a2               	stz gf_q+2
  1623  52b3 64a4               	stz gf_q+4
  1624  52b5 64a6               	stz gf_q+6
  1625                          @p:
  1626  52b7 a20000             	ldx #0				; no further than the end
  1627  52ba a08c07             	ldy #D_GRANGE
  1628  52bd 38                 	sec
  1629                          @c:
  1630  52be b738               	lda [a6],y
  1631  52c0 f5a0               	sbc gf_q,x
  1632  52c2 c8                 	iny
  1633  52c3 c8                 	iny
  1634  52c4 e8                 	inx
  1635  52c5 e8                 	inx
  1636  52c6 8a                 	txa
  1637  52c7 290800             	and #8
  1638  52ca f0f2               	beq @c
  1639  52cc b009               	bcs @q
  1640  52ce a08c07             	ldy #D_GRANGE
  1641  52d1 a2a000             	ldx #gf_q
  1642  52d4 204252             	jsr gf_xget
  1643                          @q:
  1644  52d7 6486               	stz gf_f			; the fraction, 0-256
  1645  52d9 a07607             	ldy #D_GRNG16
  1646  52dc b738               	lda [a6],y
  1647  52de f033               	beq @f
  1648  52e0 8564               	sta rt_y
  1649  52e2 a07407             	ldy #D_GSHIFT			; shift right: then it's under 65536
  1650  52e5 b738               	lda [a6],y
  1651  52e7 aa                 	tax
  1652                          @sl:
  1653  52e8 ca                 	dex
  1654  52e9 300a               	bmi @sd
  1655  52eb 46a6               	lsr gf_q+6
  1656  52ed 66a4               	ror gf_q+4
  1657  52ef 66a2               	ror gf_q+2
  1658  52f1 66a0               	ror gf_q
  1659  52f3 80f3               	bra @sl
  1660                          @sd:
  1661  52f5 a5a0               	lda gf_q			; (that, 16 bits) << 8 / the range
  1662  52f7 eb                 	xba
  1663  52f8 aa                 	tax
  1664  52f9 2900ff             	and #$ff00
  1665  52fc 8560               	sta rt_x
  1666  52fe 8a                 	txa
  1667  52ff 29ff00             	and #$00ff
  1668  5302 8562               	sta rt_x+2
  1669  5304 206300             	jsr rt_divu16
  1670  5307 a568               	lda rt_r
  1671  5309 c90101             	cmp #257
  1672  530c 9003               	bcc @fs
  1673  530e a90001             	lda #256
  1674                          @fs:
  1675  5311 8586               	sta gf_f
  1676                          @f:
  1677                          	; the dither for this pixel
  1678  5313 a50c               	lda d3
  1679  5315 290300             	and #3
  1680  5318 0a                 	asl
  1681  5319 0a                 	asl
  1682  531a 8580               	sta gf_k
  1683  531c a508               	lda d2
  1684  531e 290300             	and #3
  1685  5321 0580               	ora gf_k
  1686  5323 aa                 	tax
  1687  5324 a90800             	lda #8				; no dither: round to the nearest level
  1688  5327 8588               	sta gf_dt
  1689  5329 a08207b73829ff00   	+LDDB D_NODITHER
  1690  5331 d008               	bne @nd
  1691  5333 bd8a53             	lda gf_bayer,x
  1692  5336 29ff00             	and #$00ff
  1693  5339 8588               	sta gf_dt
  1694                          @nd:
  1695                          	; each channel: start + (end - start) * f / 256, then 8 bits -> 4
  1696  533b 6400               	stz d0				; the pixel
  1697  533d 6402               	stz d0+2
  1698  533f a20000             	ldx #0
  1699                          @ch:
  1700  5342 da                 	phx
  1701  5343 8a                 	txa
  1702  5344 0a                 	asl
  1703  5345 697c07             	adc #D_GDR
  1704  5348 a8                 	tay
  1705  5349 b738               	lda [a6],y
  1706  534b 8560               	sta rt_x
  1707  534d a586               	lda gf_f
  1708  534f 8564               	sta rt_y
  1709  5351 203100             	jsr rt_muls16
  1710  5354 a569               	lda rt_r+1			; (asr 8, the low word)
  1711  5356 8580               	sta gf_k
  1712  5358 a301               	lda 1,s
  1713  535a 18                 	clc
  1714  535b 697807             	adc #D_GC1
  1715  535e a8                 	tay
  1716  535f b738               	lda [a6],y
  1717  5361 29ff00             	and #$00ff
  1718  5364 18                 	clc
  1719  5365 6580               	adc gf_k
  1720  5367 18                 	clc
  1721  5368 6588               	adc gf_dt			; dither
  1722  536a 4a                 	lsr
  1723  536b 4a                 	lsr
  1724  536c 4a                 	lsr
  1725  536d 4a                 	lsr
  1726  536e c91000             	cmp #16
  1727  5371 9003               	bcc @cc
  1728  5373 a90f00             	lda #15
  1729                          @cc:
  1730  5376 8580               	sta gf_k
  1731  5378 a500               	lda d0
  1732  537a 0a                 	asl
  1733  537b 0a                 	asl
  1734  537c 0a                 	asl
  1735  537d 0a                 	asl
  1736  537e 0580               	ora gf_k
  1737  5380 8500               	sta d0
  1738  5382 fa                 	plx
  1739  5383 e8                 	inx
  1740  5384 e00300             	cpx #3
  1741  5387 d0b9               	bne @ch
  1742  5389 60                 	rts
  1743                          gf_bayer:
  1744  538a 0008020a0c040e06...	!byte 0,8,2,10, 12,4,14,6, 3,11,1,9, 15,7,13,5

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
    37  539a a02800b7388520c8...	+LDD32 D_CURLIN,a0
    38  53a7 a00200             	ldy #LNUM
    39  53aa b720               	lda [a0],y
    40  53ac c8                 	iny
    41  53ad c8                 	iny
    42  53ae 3720               	and [a0],y
    43  53b0 1a                 	inc				; DIRECT ($ffffffff)?
    44  53b1 d006               	bne +
    45  53b3 a918004c721f       	+ERROR E_ID
    46  53b9 20a85a             +	jsr df_peek
    47  53bc a2cc00             	ldx #TK_FN
    48  53bf c9cc00             	cmp #TK_FN
    49  53c2 f00e               	beq @ok
    50  53c4 a2c000             	ldx #TK_PROC
    51  53c7 c9c000             	cmp #TK_PROC
    52  53ca f006               	beq @ok
    53                          @sn:
    54  53cc a900004c721f       	+ERROR E_SN
    55                          @ok:
    56  53d2 8618               	stx d6
    57  53d4 641a               	stz d6+2
    58  53d6 e634d002e636       	+INC32 a5
    59  53dc d418               	pei (d6)
    60  53de 20f538             	jsr getname
    61  53e1 68                 	pla
    62  53e2 8518               	sta d6
    63  53e4 641a               	stz d6+2
    64  53e6 c9c000             	cmp #TK_PROC
    65  53e9 d007               	bne @k
    66  53eb a90500             	lda #K_PROC
    67  53ee 851c               	sta d7
    68  53f0 641e               	stz d7+2
    69                          @k:
    70  53f2 a51c               	lda d7
    71  53f4 094000             	ora #$40
    72  53f7 851c               	sta d7
    73  53f9 d418               	pei (d6)
    74  53fb 20d239             	jsr findvar
    75  53fe a5200522           	+TST32 a0
    76  5402 f005               	beq @new
    77  5404 20803a             	jsr vardata
    78  5407 800d               	bra @set
    79                          @new:
    80  5409 a908008518a90000...	+LDI32 8,d6
    81  5413 20bd3a             	jsr newvar
    82                          @set:
    83  5416 68                 	pla
    84  5417 8518               	sta d6
    85  5419 641a               	stz d6+2
    86  541b a534               	lda a5				; the parameters, then = expression or the body
    87  541d 8724               	sta [a1]
    88  541f a00200             	ldy #2
    89  5422 a536               	lda a5+2
    90  5424 9724               	sta [a1],y
    91  5426 a02800             	ldy #D_CURLIN
    92  5429 b738               	lda [a6],y
    93  542b aa                 	tax
    94  542c c8                 	iny
    95  542d c8                 	iny
    96  542e b738               	lda [a6],y
    97  5430 a00600             	ldy #6
    98  5433 9724               	sta [a1],y
    99  5435 88                 	dey
   100  5436 88                 	dey
   101  5437 8a                 	txa
   102  5438 9724               	sta [a1],y
   103                          	; past the parameters
   104  543a 20a85a             	jsr df_peek
   105  543d c92800             	cmp #'('
   106  5440 d014               	bne @np
   107                          @pp:
   108  5442 a73429ff00         	+GETC a5
   109  5447 aa                 	tax
   110  5448 e634d002e636       	+INC32 a5
   111  544e 8a                 	txa
   112  544f f028               	beq @sn1
   113  5451 c92900             	cmp #')'
   114  5454 d0ec               	bne @pp
   115                          @np:
   116  5456 20a85a             	jsr df_peek
   117  5459 c93d00             	cmp #'='
   118  545c d021               	bne @multi
   119  545e a518               	lda d6
   120  5460 c9c000             	cmp #TK_PROC
   121  5463 f014               	beq @sn1
   122  5465 a5348520a5368522   	+MOV32 a5,a0			; one line: nothing to run here
   123  546d 205e10             	jsr skipstmt
   124  5470 a5208534a5228536   	+MOV32 a0,a5
   125  5478 60                 	rts
   126                          @sn1:
   127  5479 a900004c721f       	+ERROR E_SN
   128                          @multi:
   129                          	; running into a multi-line definition: go past its END FN / END PROC
   130  547f a5348520a5368522   	+MOV32 a5,a0
   131  5487 a02800b7388524c8...	+LDD32 D_CURLIN,a1
   132  5494 64146416           	+CLR32 d5			; block IF depth
   133  5498 205e10             	jsr skipstmt
   134                          @l:
   135  549b 20b010             	jsr nextstmt
   136  549e a500               	lda d0
   137  54a0 3077               	bmi @df
   138  54a2 20b15a             	jsr df_pk0
   139  54a5 c98a00             	cmp #TK_IF
   140  54a8 f04a               	beq @if
   141  54aa c9a300             	cmp #TK_ENDIF
   142  54ad f057               	beq @endif
   143  54af c98000             	cmp #TK_END
   144  54b2 d060               	bne @n
   145  54b4 a5140516           	+TST32 d5
   146  54b8 d05a               	bne @n
   147  54ba a00100             	ldy #1
   148                          @e:
   149  54bd b720               	lda [a0],y
   150  54bf 29ff00             	and #$00ff
   151  54c2 c8                 	iny
   152  54c3 c92000             	cmp #' '
   153  54c6 f0f5               	beq @e
   154  54c8 c518               	cmp d6
   155  54ca d048               	bne @n
   156  54cc 98                 	tya				; found: carry on after it
   157  54cd 18                 	clc
   158  54ce 6520               	adc a0
   159  54d0 8534               	sta a5
   160  54d2 a522               	lda a0+2
   161  54d4 690000             	adc #0
   162  54d7 8536               	sta a5+2
   163  54d9 a02800a5249738c8...	+STD32 a1,D_CURLIN
   164  54e6 a05800e220a90097...	+CLRDB D_SLIF
   165  54f1 4cdb1d             	jmp after_stmt
   166                          @if:
   167  54f4 20fb2b             	jsr isblockif
   168  54f7 a500               	lda d0
   169  54f9 d006               	bne @ie
   170  54fb e614d002e616       	+INC32 d5
   171                          @ie:
   172  5501 20a010             	jsr skipeol
   173  5504 8095               	bra @l
   174                          @endif:
   175  5506 a5140516           	+TST32 d5
   176  550a f008               	beq @n
   177  550c a514d002c616c614   	+DEC32 d5
   178                          @n:
   179  5514 205e10             	jsr skipstmt
   180  5517 8082               	bra @l
   181                          @df:
   182  5519 a91b004c721f       	+ERROR E_DF
   183                          
   184                          ; the definition of FN/PROC D_NAME of kind D7 ($40 set) -> A1 = its data (pointer to the
   185                          ; parameters, line). If it hasn't been DEFined yet, it's looked for in the program
   186                          udef:
   187  551f 20d239             	jsr findvar
   188  5522 a5200522           	+TST32 a0
   189  5526 f003               	beq +
   190  5528 4c803a             	jmp vardata
   191  552b d41ad418           +	+PUSH32 d6
   192  552f d41ed41c           	+PUSH32 d7
   193  5533 a9cc00             	lda #TK_FN
   194  5536 a61c               	ldx d7
   195  5538 e04500             	cpx #$40+K_PROC
   196  553b d003               	bne +
   197  553d a9c000             	lda #TK_PROC
   198  5540 8518               +	sta d6
   199  5542 641a               	stz d6+2
   200  5544 18a5386900408524...	+LEAD D_SIZE,a1
   201                          @l:
   202  5553 a724               	lda [a1]
   203  5555 d012               	bne +
   204  5557 68851c68851e       	+POP32 d7
   205  555d 68851868851a       	+POP32 d6
   206  5563 a915004c721f       	+ERROR E_UF
   207  5569 18                 +	clc
   208  556a a524               	lda a1
   209  556c 690600             	adc #LH
   210  556f 8520               	sta a0
   211  5571 a526               	lda a1+2
   212  5573 690000             	adc #0
   213  5576 8522               	sta a0+2
   214  5578 20b15a             	jsr df_pk0
   215  557b c9b800             	cmp #TK_DEF
   216  557e d018               	bne @nx
   217  5580 e620d002e622       	+INC32 a0
   218  5586 20b15a             	jsr df_pk0
   219  5589 c518               	cmp d6
   220  558b d00b               	bne @nx
   221  558d e620d002e622       	+INC32 a0
   222  5593 20b15a             	jsr df_pk0
   223  5596 800e               	bra @nm
   224                          @nx:
   225  5598 a724               	lda [a1]
   226  559a 18                 	clc
   227  559b 6524               	adc a1
   228  559d 8524               	sta a1
   229  559f 9002               	bcc +
   230  55a1 e626               	inc a1+2
   231  55a3 4c5355             +	jmp @l
   232                          @nm:
   233                          	; the same name? (a3 = a0 - D_NAME, so [a3],y and [a6],y go side by side)
   234  55a6 38                 	sec
   235  55a7 a520               	lda a0
   236  55a9 e96000             	sbc #D_NAME
   237  55ac 852c               	sta a3
   238  55ae a522               	lda a0+2
   239  55b0 e90000             	sbc #0
   240  55b3 852e               	sta a3+2
   241  55b5 a05e00b738         	+LDD D_NAMELEN
   242  55ba 18                 	clc
   243  55bb 696000             	adc #D_NAME
   244  55be 858e               	sta df_t
   245  55c0 a06000             	ldy #D_NAME
   246                          @c:
   247  55c3 b72c               	lda [a3],y
   248  55c5 5738               	eor [a6],y
   249  55c7 29ff00             	and #$00ff
   250  55ca d0cc               	bne @nx
   251  55cc c8                 	iny
   252  55cd c48e               	cpy df_t
   253  55cf d0f2               	bne @c
   254  55d1 98                 	tya
   255  55d2 18                 	clc
   256  55d3 652c               	adc a3
   257  55d5 8520               	sta a0
   258  55d7 a52e               	lda a3+2
   259  55d9 690000             	adc #0
   260  55dc 8522               	sta a0+2
   261  55de a72029ff00         	+GETC a0			; the name has to end here
   262  55e3 8500               	sta d0
   263  55e5 201910             	jsr isalpha
   264  55e8 90ae               	bcc @nx
   265  55ea a72029ff00         	+GETC a0
   266  55ef 8500               	sta d0
   267  55f1 203310             	jsr isdigit
   268  55f4 90a2               	bcc @nx
   269                          	; and have the same type
   270  55f6 a72029ff00         	+GETC a0
   271  55fb a20400             	ldx #K_STR
   272  55fe c92400             	cmp #'$'
   273  5601 f015               	beq @s3
   274  5603 a20100             	ldx #K_INT
   275  5606 c92500             	cmp #'%'
   276  5609 f00d               	beq @s3
   277  560b a20200             	ldx #K_LONG
   278  560e c92600             	cmp #'&'
   279  5611 f005               	beq @s3
   280  5613 a20300             	ldx #K_FLT
   281  5616 8006               	bra @s4
   282                          @s3:
   283  5618 e620d002e622       	+INC32 a0			; past the suffix
   284                          @s4:
   285  561e a518               	lda d6
   286  5620 c9c000             	cmp #TK_PROC
   287  5623 d008               	bne @s5
   288  5625 e00300             	cpx #K_FLT			; a PROC name has no suffix
   289  5628 d00b               	bne @nx2
   290  562a a20500             	ldx #K_PROC
   291                          @s5:
   292  562d 8a                 	txa
   293  562e 094000             	ora #$40
   294  5631 c51c               	cmp d7
   295  5633 f003               	beq +
   296                          @nx2:
   297  5635 4c9855             	jmp @nx
   298                          +	; found: remember it
   299  5638 d422d420           	+PUSH32 a0
   300  563c d426d424           	+PUSH32 a1
   301  5640 a908008518a90000...	+LDI32 8,d6
   302  564a 20bd3a             	jsr newvar
   303  564d 68852868852a       	+POP32 a2
   304  5653 688520688522       	+POP32 a0
   305  5659 a520               	lda a0
   306  565b 8724               	sta [a1]
   307  565d a00200             	ldy #2
   308  5660 a522               	lda a0+2
   309  5662 9724               	sta [a1],y
   310  5664 c8                 	iny
   311  5665 c8                 	iny
   312  5666 a528               	lda a2
   313  5668 9724               	sta [a1],y
   314  566a c8                 	iny
   315  566b c8                 	iny
   316  566c a52a               	lda a2+2
   317  566e 9724               	sta [a1],y
   318  5670 68851c68851e       	+POP32 d7
   319  5676 68851868851a       	+POP32 d6
   320  567c 60                 	rts
   321                          
   322                          ; FNname[(arg, ...)]: a user function
   323                          fn_user:
   324  567d 20f538             	jsr getname
   325  5680 a51c               	lda d7
   326  5682 094000             	ora #$40
   327  5685 851c               	sta d7
   328  5687 a90100             	lda #1
   329  568a 801a               	bra df_uc
   330                          
   331                          ; PROCname[(arg, ...)]: run a procedure
   332                          st_proc:
   333  568c 20f538             	jsr getname
   334  568f a51c               	lda d7
   335  5691 c90300             	cmp #K_FLT			; no suffix
   336  5694 f006               	beq +
   337  5696 a900004c721f       	+ERROR E_SN
   338  569c a94500             +	lda #$40+K_PROC
   339  569f 851c               	sta d7
   340  56a1 641e               	stz d7+2
   341  56a3 a90200             	lda #2
   342                          df_uc:
   343  56a6 8514               	sta d5
   344  56a8 6416               	stz d5+2
   345                          	; fall into ucall
   346                          
   347                          ; call FN/PROC D_NAME (kind D7, $40 set; D5 = 1 FN, 2 PROC), A5 at its arguments
   348                          ucall:
   349  56aa d414               	pei (d5)
   350  56ac 201f55             	jsr udef			; -> A1
   351  56af 68                 	pla
   352  56b0 8514               	sta d5
   353  56b2 3b                 	tsc				; the frame
   354  56b3 38                 	sec
   355  56b4 e98802             	sbc #FN_XSIZE
   356  56b7 1b                 	tcs
   357  56b8 20df59             	jsr df_setfp
   358  56bb a0d001             	ldy #FN_TYPE
   359  56be a514               	lda d5
   360  56c0 9780               	sta [df_fp],y
   361  56c2 a00400             	ldy #FN_CNT
   362  56c5 a90000             	lda #0
   363  56c8 9780               	sta [df_fp],y
   364  56ca a51c               	lda d7
   365  56cc 293f00             	and #$3f
   366  56cf a00600             	ldy #FN_KIND
   367  56d2 9780               	sta [df_fp],y
   368  56d4 a23400             	ldx #a5
   369  56d7 a00800             	ldy #FN_CALLER
   370  56da 20095a             	jsr df_putl
   371  56dd a00400             	ldy #4
   372  56e0 b724               	lda [a1],y
   373  56e2 8540               	sta t0
   374  56e4 c8                 	iny
   375  56e5 c8                 	iny
   376  56e6 b724               	lda [a1],y
   377  56e8 8542               	sta t0+2
   378  56ea a24000             	ldx #t0
   379  56ed a0d401             	ldy #FN_LINE
   380  56f0 20095a             	jsr df_putl
   381  56f3 a724               	lda [a1]			; the definition
   382  56f5 8534               	sta a5
   383  56f7 a00200             	ldy #2
   384  56fa b724               	lda [a1],y
   385  56fc 8536               	sta a5+2
   386                          	; the parameter names
   387  56fe 20a85a             	jsr df_peek
   388  5701 c92800             	cmp #'('
   389  5704 d064               	bne @np
   390  5706 e634d002e636       	+INC32 a5
   391                          @pl:
   392  570c 20ed59             	jsr df_cnt
   393  570f c90800             	cmp #FN_MAX
   394  5712 b078               	bcs @sn
   395  5714 20f538             	jsr getname
   396  5717 20df59             	jsr df_setfp
   397  571a 20ed59             	jsr df_cnt
   398  571d 20f359             	jsr df_ent			; A0 = the entry
   399  5720 a05e00b738         	+LDD D_NAMELEN
   400  5725 eb                 	xba				; kind.b, namelen.b
   401  5726 051c               	ora d7
   402  5728 a00400             	ldy #4
   403  572b 9720               	sta [a0],y
   404  572d a05e00b738         	+LDD D_NAMELEN			; the name (padded to even: the pad is before the data)
   405  5732 18                 	clc
   406  5733 696000             	adc #D_NAME
   407  5736 858e               	sta df_t
   408  5738 18                 	clc
   409  5739 a520               	lda a0
   410  573b 69a6ff             	adc #6-D_NAME
   411  573e 852c               	sta a3
   412  5740 642e               	stz a3+2
   413  5742 a06000             	ldy #D_NAME
   414  5745 b738               -	lda [a6],y
   415  5747 972c               	sta [a3],y
   416  5749 c8                 	iny
   417  574a c8                 	iny
   418  574b c48e               	cpy df_t
   419  574d 90f6               	bcc -
   420  574f 20ed59             	jsr df_cnt
   421  5752 1a                 	inc
   422  5753 9780               	sta [df_fp],y
   423  5755 20a85a             	jsr df_peek
   424  5758 aa                 	tax
   425  5759 e634d002e636       	+INC32 a5
   426  575f 8a                 	txa
   427  5760 c92c00             	cmp #','
   428  5763 f0a7               	beq @pl
   429  5765 c92900             	cmp #')'
   430  5768 d022               	bne @sn
   431                          @np:
   432  576a a0d201             	ldy #FN_MULTI
   433  576d a90000             	lda #0
   434  5770 9780               	sta [df_fp],y
   435  5772 20a85a             	jsr df_peek
   436  5775 c93d00             	cmp #'='
   437  5778 d01e               	bne @mul
   438  577a a0d001             	ldy #FN_TYPE
   439  577d b780               	lda [df_fp],y
   440  577f c90200             	cmp #2
   441  5782 f008               	beq @sn
   442  5784 e634d002e636       	+INC32 a5
   443  578a 8014               	bra @ex
   444                          @sn:
   445  578c a900004c721f       	+ERROR E_SN
   446                          @tm:
   447  5792 a903004c721f       	+ERROR E_TM
   448                          @mul:
   449  5798 a90100             	lda #1				; the body starts after the DEF statement
   450  579b a0d201             	ldy #FN_MULTI
   451  579e 9780               	sta [df_fp],y
   452                          @ex:
   453  57a0 a23400             	ldx #a5
   454  57a3 a00c00             	ldy #FN_EXPR
   455  57a6 20095a             	jsr df_putl
   456                          	; the arguments, worked out where the function is used
   457  57a9 a23400             	ldx #a5
   458  57ac a00800             	ldy #FN_CALLER
   459  57af 20145a             	jsr df_getl
   460  57b2 20ed59             	jsr df_cnt
   461  57b5 d003               	bne +
   462  57b7 4c3f58             	jmp @go
   463  57ba a92800850020fe0f   +	+EXPECT '('
   464  57c2 a90000             	lda #0
   465                          @al:
   466  57c5 48                 	pha				; the argument's number
   467  57c6 207a3f             	jsr eval
   468  57c9 20da59             	jsr df_setfp2
   469  57cc a301               	lda 1,s
   470  57ce 20f359             	jsr df_ent			; A0 = the parameter
   471  57d1 a00400             	ldy #4
   472  57d4 b720               	lda [a0],y
   473  57d6 29ff00             	and #$00ff
   474  57d9 851c               	sta d7
   475  57db 641e               	stz d7+2
   476  57dd 20803a             	jsr vardata			; A1 = the parameter's data
   477  57e0 a90000             	lda #0				; (a fresh parameter: nothing to free)
   478  57e3 a00600             	ldy #6
   479  57e6 9724               -	sta [a1],y
   480  57e8 88                 	dey
   481  57e9 88                 	dey
   482  57ea 10fa               	bpl -
   483  57ec a51c               	lda d7
   484  57ee c90400             	cmp #K_STR
   485  57f1 d029               	bne @an
   486  57f3 a08000b738         	+LDD D_VA
   487  57f8 c90300             	cmp #T_STR
   488  57fb d095               	bne @tm
   489  57fd 38                 	sec				; strings are passed as they are
   490  57fe a524               	lda a1
   491  5800 e98400             	sbc #D_VA+4
   492  5803 852c               	sta a3
   493  5805 a526               	lda a1+2
   494  5807 e90000             	sbc #0
   495  580a 852e               	sta a3+2
   496  580c a08400             	ldy #D_VA+4
   497  580f b738               -	lda [a6],y
   498  5811 972c               	sta [a3],y
   499  5813 c8                 	iny
   500  5814 c8                 	iny
   501  5815 c08c00             	cpy #D_VA+12
   502  5818 d0f5               	bne -
   503  581a 8003               	bra @ad
   504                          @an:
   505  581c 207d3e             	jsr assign
   506                          @ad:
   507  581f 20da59             	jsr df_setfp2
   508  5822 68                 	pla
   509  5823 1a                 	inc
   510  5824 a00400             	ldy #FN_CNT
   511  5827 d780               	cmp [df_fp],y
   512  5829 f00c               	beq @ae
   513  582b 48                 	pha
   514  582c a92c00850020fe0f   	+EXPECT ','
   515  5834 68                 	pla
   516  5835 808e               	bra @al
   517                          @ae:
   518  5837 a92900850020fe0f   	+EXPECT ')'
   519                          @go:
   520  583f 20df59             	jsr df_setfp
   521  5842 a01407b7388540c8...	+LDD32 D_FNFRAME,t0
   522  584f a24000             	ldx #t0
   523  5852 a00000             	ldy #FN_PREV
   524  5855 20095a             	jsr df_putl
   525  5858 a01407a5809738c8...	+STD32 df_fp,D_FNFRAME
   526  5865 a23400             	ldx #a5
   527  5868 a00800             	ldy #FN_CALLER
   528  586b 20095a             	jsr df_putl
   529  586e a0d201             	ldy #FN_MULTI
   530  5871 b780               	lda [df_fp],y
   531  5873 d01c               	bne @body
   532                          	; one line: the expression
   533  5875 a23400             	ldx #a5
   534  5878 a00c00             	ldy #FN_EXPR
   535  587b 20145a             	jsr df_getl
   536  587e 207a3f             	jsr eval
   537  5881 20a85a             	jsr df_peek			; the definition has to end there
   538  5884 f008               	beq +
   539  5886 c93a00             	cmp #':'
   540  5889 f003               	beq +
   541  588b 82fefe             	brl @sn
   542  588e 82a700             +	brl @end
   543                          @body:
   544                          	; run the body like a program, until RETURN value or END PROC
   545  5891 a90000             	lda #0
   546  5894 20595a             	jsr df_xfer			; save the caller's state
   547  5897 203929             	jsr pushframe
   548  589a a90500             	lda #F_CALL
   549  589d a00000             	ldy #FR_TYPE
   550  58a0 9720               	sta [a0],y
   551  58a2 20df59             	jsr df_setfp
   552  58a5 a06007a5809738c8...	+STD32 df_fp,D_CALLFR
   553  58b2 a22000             	ldx #D_TMPPTR			; the caller's temporaries stay put
   554  58b5 a05807             	ldy #D_TMPBASE
   555  58b8 201f5a             	jsr df_dd
   556  58bb a21c00             	ldx #D_STRTOP			; and so do the strings it can see
   557  58be a05c07             	ldy #D_GCFLOOR
   558  58c1 201f5a             	jsr df_dd
   559  58c4 a24000             	ldx #t0
   560  58c7 a0d401             	ldy #FN_LINE
   561  58ca 20145a             	jsr df_getl
   562  58cd a02800a5409738c8...	+STD32 t0,D_CURLIN
   563  58da a23400             	ldx #a5
   564  58dd a00c00             	ldy #FN_EXPR
   565  58e0 20145a             	jsr df_getl
   566  58e3 a05800e220a90097...	+CLRDB D_SLIF
   567  58ee 20ca59             	jsr @run			; comes back at RETURN value / END PROC
   568  58f1 20df59             	jsr df_setfp
   569  58f4 a90100             	lda #1
   570  58f7 20595a             	jsr df_xfer			; and put it back
   571                          	; string parameters given new values in the body own heap blocks: let them go
   572  58fa a00400             	ldy #FN_CNT
   573  58fd b780               	lda [df_fp],y
   574  58ff 850c               	sta d3
   575  5901 18                 	clc
   576  5902 a580               	lda df_fp
   577  5904 691000             	adc #FN_ENT
   578  5907 8520               	sta a0
   579  5909 6422               	stz a0+2
   580                          @fp:
   581  590b c60c               	dec d3
   582  590d 3029               	bmi @end
   583  590f a00400             	ldy #4
   584  5912 b720               	lda [a0],y
   585  5914 29ff00             	and #$00ff
   586  5917 c90400             	cmp #K_STR
   587  591a d012               	bne @fx
   588  591c d40c               	pei (d3)
   589  591e d420               	pei (a0)
   590  5920 20803a             	jsr vardata
   591  5923 20a281             	jsr freestr
   592  5926 68                 	pla
   593  5927 8520               	sta a0
   594  5929 6422               	stz a0+2
   595  592b 68                 	pla
   596  592c 850c               	sta d3
   597                          @fx:
   598  592e 18                 	clc
   599  592f a520               	lda a0
   600  5931 693800             	adc #FN_ESIZE
   601  5934 8520               	sta a0
   602  5936 80d3               	bra @fp
   603                          @end:
   604  5938 20df59             	jsr df_setfp
   605  593b a24000             	ldx #t0
   606  593e a00000             	ldy #FN_PREV
   607  5941 20145a             	jsr df_getl
   608  5944 a01407a5409738c8...	+STD32 t0,D_FNFRAME
   609  5951 a23400             	ldx #a5
   610  5954 a00800             	ldy #FN_CALLER
   611  5957 20145a             	jsr df_getl
   612  595a a00600             	ldy #FN_KIND
   613  595d b780               	lda [df_fp],y
   614  595f 851c               	sta d7
   615  5961 641e               	stz d7+2
   616  5963 a0d001             	ldy #FN_TYPE
   617  5966 b780               	lda [df_fp],y
   618  5968 8514               	sta d5
   619  596a 6416               	stz d5+2
   620  596c 3b                 	tsc				; drop the frame
   621  596d 18                 	clc
   622  596e 698802             	adc #FN_XSIZE
   623  5971 1b                 	tcs
   624  5972 a514               	lda d5
   625  5974 c90200             	cmp #2
   626  5977 f04a               	beq @rts			; a PROC gives nothing back
   627                          	; the result as the function's type
   628  5979 a08000b738         	+LDD D_VA
   629  597e a61c               	ldx d7
   630  5980 e00400             	cpx #K_STR
   631  5983 d006               	bne @rn
   632  5985 c90300             	cmp #T_STR
   633  5988 d03a               	bne @tm2
   634  598a 60                 	rts
   635                          @rn:
   636  598b c90300             	cmp #T_STR
   637  598e f034               	beq @tm2
   638  5990 18a5386980008520...	+LEAD D_VA,a0
   639  599f a51c               	lda d7
   640  59a1 c90300             	cmp #K_FLT
   641  59a4 d003               	bne +
   642  59a6 4cf378             	jmp toflt
   643  59a9 d41c               +	pei (d7)
   644  59ab 209b78             	jsr toint
   645  59ae 68                 	pla
   646  59af c90100             	cmp #K_INT
   647  59b2 d00f               	bne @rts
   648  59b4 a90000             	lda #0				; 32 bits
   649  59b7 a606               	ldx d1+2
   650  59b9 1001               	bpl +
   651  59bb 3a                 	dec
   652  59bc 8500               +	sta d0
   653  59be 8502               	sta d0+2
   654  59c0 4c6884             	jmp setint
   655                          @rts:
   656  59c3 60                 	rts
   657                          @tm2:
   658  59c4 a903004c721f       	+ERROR E_TM
   659                          @run:
   660  59ca 3b                 	tsc				; each statement in the body starts from here
   661  59cb a05407             	ldy #D_STMTSP
   662  59ce 9738               	sta [a6],y
   663  59d0 c8                 	iny
   664  59d1 c8                 	iny
   665  59d2 a90000             	lda #0
   666  59d5 9738               	sta [a6],y
   667  59d7 4c8a1c             	jmp newstmt
   668                          
   669                          ; df_fp = the frame of the call being set up: called from ucall with nothing else on the
   670                          ; stack (df_setfp), or with one word on it (df_setfp2)
   671                          df_setfp2:
   672  59da a90500             	lda #5
   673  59dd 8003               	bra +
   674                          df_setfp:
   675  59df a90300             	lda #3
   676  59e2 8580               +	sta df_fp
   677  59e4 3b                 	tsc
   678  59e5 18                 	clc
   679  59e6 6580               	adc df_fp
   680  59e8 8580               	sta df_fp
   681  59ea 6482               	stz df_fp+2
   682  59ec 60                 	rts
   683                          
   684                          ; A = FN_CNT of the frame at df_fp (Z set if 0; Y = FN_CNT)
   685                          df_cnt:
   686  59ed a00400             	ldy #FN_CNT
   687  59f0 b780               	lda [df_fp],y
   688  59f2 60                 	rts
   689                          
   690                          ; A = a parameter's number -> A0 = its entry in the frame at df_fp
   691                          df_ent:
   692  59f3 0a                 	asl
   693  59f4 0a                 	asl
   694  59f5 0a                 	asl
   695  59f6 858e               	sta df_t			; * 8
   696  59f8 0a                 	asl
   697  59f9 0a                 	asl
   698  59fa 0a                 	asl				; * 64
   699  59fb 38                 	sec
   700  59fc e58e               	sbc df_t			; * 56
   701  59fe 18                 	clc
   702  59ff 691000             	adc #FN_ENT
   703  5a02 6580               	adc df_fp
   704  5a04 8520               	sta a0
   705  5a06 6422               	stz a0+2
   706  5a08 60                 	rts
   707                          
   708                          ; the long at frame offset Y = the direct page long at X / the other way round
   709                          df_putl:
   710  5a09 b500               	lda 0,x
   711  5a0b 9780               	sta [df_fp],y
   712  5a0d c8                 	iny
   713  5a0e c8                 	iny
   714  5a0f b502               	lda 2,x
   715  5a11 9780               	sta [df_fp],y
   716  5a13 60                 	rts
   717                          df_getl:
   718  5a14 b780               	lda [df_fp],y
   719  5a16 9500               	sta 0,x
   720  5a18 c8                 	iny
   721  5a19 c8                 	iny
   722  5a1a b780               	lda [df_fp],y
   723  5a1c 9502               	sta 2,x
   724  5a1e 60                 	rts
   725                          
   726                          ; the long at D_x(A6) (X = x) to D_y(A6) (Y = y)
   727                          df_dd:
   728  5a1f 848e               	sty df_t
   729  5a21 9b                 	txy
   730  5a22 b738               	lda [a6],y
   731  5a24 aa                 	tax
   732  5a25 c8                 	iny
   733  5a26 c8                 	iny
   734  5a27 b738               	lda [a6],y
   735  5a29 a48e               	ldy df_t
   736  5a2b c8                 	iny
   737  5a2c c8                 	iny
   738  5a2d 9738               	sta [a6],y
   739  5a2f 88                 	dey
   740  5a30 88                 	dey
   741  5a31 8a                 	txa
   742  5a32 9738               	sta [a6],y
   743  5a34 60                 	rts
   744                          
   745                          ; what a multi-line call saves: D_xxx offset, frame offset, bytes
   746                          df_xtab:
   747  5a35 2800d8010800       	!word D_CURLIN, FN_SCURL, 8	; D_CURLIN, D_STMT
   748  5a3b 5407e0011000       	!word D_STMTSP, FN_SSP, 16	; D_STMTSP, D_TMPBASE, D_GCFLOOR, D_CALLFR
   749  5a41 5800f0010100       	!word D_SLIF, FN_SSLIF, 1
   750  5a47 4800f4013800       	!word 72, FN_SAVE1, 56
   751  5a4d c0002c023000       	!word D_SWVAL, FN_SAVE2, 48
   752  5a53 18075c022c00       	!word D_UFMT, FN_SAVE3, 44
   753                          df_xend:
   754                          
   755                          ; A = 0: copy the caller's state (df_xtab) into the frame at df_fp; A <> 0: put it back
   756                          df_xfer:
   757  5a59 858c               	sta df_dir
   758  5a5b a20000             	ldx #0
   759                          @e:
   760  5a5e 18                 	clc
   761  5a5f a538               	lda a6
   762  5a61 7d355a             	adc df_xtab,x
   763  5a64 8584               	sta df_src
   764  5a66 a53a               	lda a6+2
   765  5a68 690000             	adc #0
   766  5a6b 8586               	sta df_src+2
   767  5a6d 18                 	clc
   768  5a6e a580               	lda df_fp
   769  5a70 7d375a             	adc df_xtab+2,x
   770  5a73 8588               	sta df_dst
   771  5a75 648a               	stz df_dst+2
   772  5a77 a58c               	lda df_dir
   773  5a79 f010               	beq @c
   774  5a7b a584               	lda df_src			; the other way round
   775  5a7d a488               	ldy df_dst
   776  5a7f 8588               	sta df_dst
   777  5a81 8484               	sty df_src
   778  5a83 a586               	lda df_src+2
   779  5a85 a48a               	ldy df_dst+2
   780  5a87 858a               	sta df_dst+2
   781  5a89 8486               	sty df_src+2
   782                          @c:
   783  5a8b bc395a             	ldy df_xtab+4,x
   784  5a8e e220               	+A8
   785  5a90 88                 -	dey
   786  5a91 b784               	lda [df_src],y
   787  5a93 9788               	sta [df_dst],y
   788  5a95 c00000             	cpy #0
   789  5a98 d0f6               	bne -
   790  5a9a c220               	+A16
   791  5a9c 8a                 	txa
   792  5a9d 18                 	clc
   793  5a9e 690600             	adc #6
   794  5aa1 aa                 	tax
   795  5aa2 e02400             	cpx #df_xend-df_xtab
   796  5aa5 d0b7               	bne @e
   797  5aa7 60                 	rts
   798                          
   799                          ; peek, with A = the character (high byte 0, Z set if it's 0)
   800                          df_peek:
   801  5aa8 20ed0f             	jsr peek
   802  5aab a500               	lda d0
   803  5aad 29ff00             	and #$00ff
   804  5ab0 60                 	rts
   805                          
   806                          ; peeka0, the same way
   807                          df_pk0:
   808  5ab1 20ed10             	jsr peeka0
   809  5ab4 a500               	lda d0
   810  5ab6 29ff00             	and #$00ff
   811  5ab9 60                 	rts
   812                          
   813                          ; ---------------------------------------------------------------- SWAP, MID$ =
   814                          
   815                          ; SWAP var, var (the same type)
   816                          st_swap:
   817  5aba 20e23c             	jsr target
   818  5abd d426d424           	+PUSH32 a1
   819  5ac1 d41c               	pei (d7)
   820  5ac3 a92c00850020fe0f   	+EXPECT ','
   821  5acb 20e23c             	jsr target
   822  5ace 68                 	pla
   823  5acf 8518               	sta d6
   824  5ad1 68852868852a       	+POP32 a2
   825  5ad7 a518               	lda d6
   826  5ad9 c51c               	cmp d7
   827  5adb d07c               	bne @tm
   828  5add a61c               	ldx d7
   829  5adf bda03a             	lda ksize,x
   830  5ae2 29ff00             	and #$00ff
   831  5ae5 aa                 	tax
   832  5ae6 a00000             	ldy #0
   833                          @s:
   834  5ae9 b724               	lda [a1],y
   835  5aeb 48                 	pha
   836  5aec b728               	lda [a2],y
   837  5aee 9724               	sta [a1],y
   838  5af0 68                 	pla
   839  5af1 9728               	sta [a2],y
   840  5af3 c8                 	iny
   841  5af4 c8                 	iny
   842  5af5 ca                 	dex
   843  5af6 ca                 	dex
   844  5af7 d0f0               	bne @s
   845  5af9 a51c               	lda d7
   846  5afb c90400             	cmp #K_STR
   847  5afe d058               	bne @r
   848                          	; the heap blocks know who owns them
   849  5b00 a5248520a5268522   	+MOV32 a1,a0
   850  5b08 a528852ca52a852e   	+MOV32 a2,a3
   851  5b10 20235b             	jsr @own
   852  5b13 a5288520a52a8522   	+MOV32 a2,a0
   853  5b1b a524852ca526852e   	+MOV32 a1,a3
   854                          @own:					; A0 now holds what A3 had
   855  5b23 a720               	lda [a0]
   856  5b25 8530               	sta a4
   857  5b27 a00200             	ldy #2
   858  5b2a b720               	lda [a0],y
   859  5b2c 8532               	sta a4+2
   860  5b2e 0530               	ora a4
   861  5b30 f026               	beq @r
   862  5b32 38a530e908008530...	+SUBI32 8,a4
   863  5b41 a730               	lda [a4]
   864  5b43 c52c               	cmp a3
   865  5b45 d011               	bne @r
   866  5b47 a00200             	ldy #2
   867  5b4a b730               	lda [a4],y
   868  5b4c c52e               	cmp a3+2
   869  5b4e d008               	bne @r
   870  5b50 a520               	lda a0
   871  5b52 8730               	sta [a4]
   872  5b54 a522               	lda a0+2
   873  5b56 9730               	sta [a4],y
   874                          @r:
   875  5b58 60                 	rts
   876                          @tm:
   877  5b59 a903004c721f       	+ERROR E_TM
   878                          
   879                          ; evalint, which has to fit in 32 bits (D0 = 0) -> D1
   880                          df_eint:
   881  5b5f 20d183             	jsr evalint
   882  5b62 a5000502           	+TST32 d0
   883  5b66 d001               	bne df_fc
   884  5b68 60                 	rts
   885                          df_fc:
   886  5b69 a906004c721f       	+ERROR E_FC
   887                          
   888                          ; MID$(var$, start [, n]) = string: replace characters (the length doesn't change)
   889                          st_midset:
   890  5b6f a92800850020fe0f   	+EXPECT '('
   891  5b77 20e23c             	jsr target
   892  5b7a a51c               	lda d7
   893  5b7c c90400             	cmp #K_STR
   894  5b7f f006               	beq +
   895  5b81 a903004c721f       	+ERROR E_TM
   896  5b87 d426d424           +	+PUSH32 a1
   897  5b8b a92c00850020fe0f   	+EXPECT ','
   898  5b93 205f5b             	jsr df_eint
   899  5b96 a5040506           	+TST32 d1
   900  5b9a f0cd               	beq df_fc
   901  5b9c d406d404           	+PUSH32 d1
   902  5ba0 a9ffff8504a90000...	+LDI32 65535,d1
   903  5baa 20a85a             	jsr df_peek
   904  5bad c92c00             	cmp #','
   905  5bb0 d009               	bne @nn
   906  5bb2 e634d002e636       	+INC32 a5
   907  5bb8 205f5b             	jsr df_eint
   908                          @nn:
   909  5bbb d406d404           	+PUSH32 d1
   910  5bbf a92900850020fe0f   	+EXPECT ')'
   911  5bc7 a93d00850020fe0f   	+EXPECT '='
   912  5bcf 20c083             	jsr evalstr
   913  5bd2 68850868850a       	+POP32 d2			; n
   914  5bd8 688504688506       	+POP32 d1			; start
   915  5bde 688524688526       	+POP32 a1			; the variable
   916  5be4 a00400             	ldy #4				; its length
   917  5be7 b724               	lda [a1],y
   918  5be9 850c               	sta d3
   919  5beb c8                 	iny
   920  5bec c8                 	iny
   921  5bed b724               	lda [a1],y
   922  5bef 850e               	sta d3+2
   923  5bf1 a50ec506d004a50c...	+CMP32 d1,d3
   924  5bfb b003               	bcs +
   925  5bfd 4c695b             	jmp df_fc
   926  5c00 38a50ce504850ca5...+	+SUB32 d1,d3
   927  5c0d e60cd002e60e       	+INC32 d3			; room from start to the end
   928  5c13 a08800b7388500c8...	+LDD32 D_VA+8,d0
   929  5c20 a502c50ad004a500...	+CMP32 d2,d0
   930  5c2a 9008               	bcc +
   931  5c2c a5088500a50a8502   	+MOV32 d2,d0
   932  5c34 a502c50ed004a500...+	+CMP32 d3,d0
   933  5c3e 9008               	bcc +
   934  5c40 a50c8500a50e8502   	+MOV32 d3,d0
   935  5c48 a724               +	lda [a1]
   936  5c4a 18                 	clc
   937  5c4b 6504               	adc d1
   938  5c4d aa                 	tax
   939  5c4e a00200             	ldy #2
   940  5c51 b724               	lda [a1],y
   941  5c53 6506               	adc d1+2
   942  5c55 8526               	sta a1+2
   943  5c57 8624               	stx a1
   944  5c59 a524d002c626c624   	+DEC32 a1
   945  5c61 a08400b7388520c8...	+LDD32 D_VA+4,a0
   946  5c6e 4c715c             	jmp movebytes
   947                          
   948                          ; copy D0 bytes from A0 to A1, the right way round if they overlap
   949                          movebytes:
   950  5c71 a5000502           	+TST32 d0
   951  5c75 f06d               	beq @r
   952  5c77 a526c522d004a524...	+CMP32 a0,a1
   953  5c81 b003               	bcs +
   954  5c83 4c5d7f             	jmp copyb
   955  5c86 f05c               +	beq @r
   956  5c88 18a52065008520a5...	+ADD32 d0,a0
   957  5c95 18a52465008524a5...	+ADD32 d0,a1
   958                          @c:					; backwards, up to 32K at a time
   959  5ca2 a500               	lda d0
   960  5ca4 a602               	ldx d0+2
   961  5ca6 f003               	beq +
   962  5ca8 a90080             	lda #$8000
   963  5cab 8590               +	sta df_n
   964  5cad 38                 	sec
   965  5cae a520               	lda a0
   966  5cb0 e590               	sbc df_n
   967  5cb2 8520               	sta a0
   968  5cb4 b002               	bcs +
   969  5cb6 c622               	dec a0+2
   970  5cb8 38                 +	sec
   971  5cb9 a524               	lda a1
   972  5cbb e590               	sbc df_n
   973  5cbd 8524               	sta a1
   974  5cbf b002               	bcs +
   975  5cc1 c626               	dec a1+2
   976  5cc3 38                 +	sec
   977  5cc4 a500               	lda d0
   978  5cc6 e590               	sbc df_n
   979  5cc8 8500               	sta d0
   980  5cca b002               	bcs +
   981  5ccc c602               	dec d0+2
   982  5cce a490               +	ldy df_n
   983  5cd0 e220               	+A8
   984  5cd2 88                 -	dey
   985  5cd3 b720               	lda [a0],y
   986  5cd5 9724               	sta [a1],y
   987  5cd7 c00000             	cpy #0
   988  5cda d0f6               	bne -
   989  5cdc c220               	+A16
   990  5cde a5000502           	+TST32 d0
   991  5ce2 d0be               	bne @c
   992                          @r:
   993  5ce4 60                 	rts
   994                          
   995                          ; ELSEIF reached by running: the end of a THEN part, go past ENDIF
   996                          st_elseif:
   997  5ce5 a90100             	lda #1
   998  5ce8 8518               	sta d6
   999  5cea 641a               	stz d6+2
  1000  5cec 4c6c2b             	jmp skipblock
  1001                          
  1002                          ; ---------------------------------------------------------------- ON ERROR, RESUME, ERROR
  1003                          
  1004                          ; ON ERROR GOTO line (0 = off)
  1005                          st_onerror:
  1006  5cef e634d002e636       	+INC32 a5
  1007  5cf5 20a85a             	jsr df_peek
  1008  5cf8 c98800             	cmp #TK_GOTO
  1009  5cfb d04a               	bne @sn
  1010  5cfd e634d002e636       	+INC32 a5
  1011  5d03 202e06             	jsr jumpline
  1012  5d06 a5000502           	+TST32 d0
  1013  5d0a f01a               	beq @off
  1014  5d0c a00807a5009738c8...	+STD32 d0,D_ONERR
  1015  5d19 a9ff00             	lda #$ff
  1016  5d1c a02e07e2209738c2...	+STDB D_ONERRF
  1017  5d25 60                 	rts
  1018                          @off:
  1019  5d26 a02e07e220a90097...	+CLRDB D_ONERRF
  1020  5d31 a02f07b73829ff00   	+LDDB D_INERR
  1021  5d39 f00b               	beq @r
  1022                          	; inside the handler: stop with the error after all
  1023  5d3b 204d5d             	jsr df_rsm
  1024  5d3e a02c07b738         	+LDD D_ERRCODE
  1025  5d43 4c721f             	jmp error
  1026                          @r:
  1027  5d46 60                 	rts
  1028                          @sn:
  1029  5d47 a900004c721f       	+ERROR E_SN
  1030                          
  1031                          ; leave the handler: back in the line of the error -> A0 = its statement
  1032                          df_rsm:
  1033  5d4d a02f07e220a90097...	+CLRDB D_INERR
  1034  5d58 a20c07             	ldx #D_ERRLIN
  1035  5d5b a02800             	ldy #D_CURLIN
  1036  5d5e 201f5a             	jsr df_dd
  1037  5d61 a01007b7388520c8...	+LDD32 D_ERRSTMT,a0
  1038  5d6e 60                 	rts
  1039                          
  1040                          ; RESUME [0 | NEXT | line]
  1041                          st_resume:
  1042  5d6f a02f07b73829ff00   	+LDDB D_INERR
  1043  5d77 f04c               	beq @rw
  1044  5d79 20a85a             	jsr df_peek
  1045  5d7c f026               	beq @same
  1046  5d7e c93a00             	cmp #':'
  1047  5d81 f021               	beq @same
  1048  5d83 c9a200             	cmp #TK_ELSE
  1049  5d86 f01c               	beq @same
  1050  5d88 c98200             	cmp #TK_NEXT
  1051  5d8b f01c               	beq @next
  1052  5d8d 202e06             	jsr jumpline
  1053  5d90 a5000502           	+TST32 d0
  1054  5d94 f00e               	beq @same
  1055  5d96 a02f07e220a90097...	+CLRDB D_INERR
  1056  5da1 4c5d1f             	jmp goline
  1057                          @same:
  1058  5da4 204d5d             	jsr df_rsm
  1059  5da7 8006               	bra @go
  1060                          @next:
  1061  5da9 204d5d             	jsr df_rsm
  1062  5dac 205e10             	jsr skipstmt
  1063                          @go:
  1064  5daf a5208534a5228536   	+MOV32 a0,a5
  1065  5db7 a05800e220a90097...	+CLRDB D_SLIF
  1066  5dc2 4c8a1c             	jmp newstmt
  1067                          @rw:
  1068  5dc5 a916004c721f       	+ERROR E_RW
  1069                          
  1070                          ; ERROR n: cause error n (1-255)
  1071                          st_error:
  1072  5dcb a0fc01             	ldy #D_PMWHAT			; ERROR 41 has no range to show
  1073  5dce a90000             	lda #0
  1074  5dd1 9738               	sta [a6],y
  1075  5dd3 c8                 	iny
  1076  5dd4 c8                 	iny
  1077  5dd5 9738               	sta [a6],y
  1078  5dd7 205f5b             	jsr df_eint
  1079  5dda a506               	lda d1+2
  1080  5ddc d030               	bne @fc
  1081  5dde a504               	lda d1
  1082  5de0 f02c               	beq @fc
  1083  5de2 c90001             	cmp #256
  1084  5de5 b027               	bcs @fc
  1085  5de7 a20000             	ldx #0
  1086                          @l:
  1087  5dea bd2a24             	lda gwnum,x
  1088  5ded 29ff00             	and #$00ff
  1089  5df0 c504               	cmp d1
  1090  5df2 f016               	beq @e
  1091  5df4 e8                 	inx
  1092  5df5 e02e00             	cpx #E_LAST+1
  1093  5df8 90f0               	bcc @l
  1094  5dfa a02407a5049738c8...	+STD32 d1,D_ERRNUM
  1095  5e07 a21700             	ldx #E_UP
  1096                          @e:
  1097  5e0a 8a                 	txa
  1098  5e0b 4c721f             	jmp error
  1099                          @fc:
  1100  5e0e 4c695b             	jmp df_fc
  1101                          
  1102                          fn_err:
  1103  5e11 a02407             	ldy #D_ERRNUM
  1104  5e14 8003               	bra +
  1105                          fn_erl:
  1106  5e16 a02807             	ldy #D_ERRLINE
  1107  5e19 b738               +	lda [a6],y
  1108  5e1b 8504               	sta d1
  1109  5e1d c8                 	iny
  1110  5e1e c8                 	iny
  1111  5e1f b738               	lda [a6],y
  1112  5e21 8506               	sta d1+2
  1113  5e23 64006402           	+CLR32 d0
  1114  5e27 4c6884             	jmp setint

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
    24  5e2a e634d002e636       	+INC32 a5
    25  5e30 a0f807b73829ff00   	+LDDB D_FOUT			; (as evalp)
    26  5e38 48                 	pha
    27  5e39 a0f807e220a90097...	+CLRDB D_FOUT
    28  5e44 20c083             	jsr evalstr
    29  5e47 68                 	pla
    30  5e48 a0f807e2209738c2...	+STDB D_FOUT
    31  5e51 a08400b7388540c8...	+LDD32 D_VA+4, t0
    32  5e5e a01807a5409738c8...	+STD32 t0, D_UFMT
    33  5e6b a08800b7388540c8...	+LDD32 D_VA+8, t0
    34  5e78 a01c07a5409738c8...	+STD32 t0, D_UFLEN
    35  5e85 a5400542           	+TST32 t0
    36  5e89 d006               	bne +
    37  5e8b a906004c721f       	+ERROR E_FC
    38  5e91 a02007a900009738...+	+CLRD32 D_UPOS
    39  5e9d a03007e220a90097...	+CLRDB D_UNL
    40  5ea8 20495f             	jsr us_peek
    41  5eab c93b00             	cmp #';'
    42  5eae f00b               	beq @s
    43  5eb0 c92c00             	cmp #','
    44  5eb3 f006               	beq @s
    45  5eb5 a900004c721f       	+ERROR E_SN
    46                          @s:
    47  5ebb e634d002e636       	+INC32 a5
    48                          @item:
    49  5ec1 20495f             	jsr us_peek
    50  5ec4 f06a               	beq @fin
    51  5ec6 c93a00             	cmp #':'
    52  5ec9 f065               	beq @fin
    53  5ecb c9a200             	cmp #TK_ELSE
    54  5ece f060               	beq @fin
    55  5ed0 a90100             	lda #1				; print up to the next field, going round if need be
    56  5ed3 8500               	sta d0
    57  5ed5 205b5f             	jsr ufield
    58  5ed8 20c032             	jsr evalp
    59  5edb a03107b73829ff00   	+LDDB D_UTYPE
    60  5ee3 c90100             	cmp #1
    61  5ee6 f00f               	beq @num
    62  5ee8 a08000b738         	+LDD D_VA
    63  5eed c90300             	cmp #T_STR
    64  5ef0 d051               	bne @tm
    65  5ef2 20be61             	jsr ustr
    66  5ef5 800d               	bra @sep
    67                          @num:
    68  5ef7 a08000b738         	+LDD D_VA
    69  5efc c90300             	cmp #T_STR
    70  5eff f042               	beq @tm
    71  5f01 203c62             	jsr unum
    72                          @sep:
    73  5f04 a03007e220a90097...	+CLRDB D_UNL
    74  5f0f 20495f             	jsr us_peek
    75  5f12 c93b00             	cmp #';'
    76  5f15 f005               	beq @more
    77  5f17 c92c00             	cmp #','
    78  5f1a d014               	bne @fin
    79                          @more:
    80  5f1c e634d002e636       	+INC32 a5
    81  5f22 a9ff00             	lda #$ff
    82  5f25 a03007e2209738c2...	+STDB D_UNL
    83  5f2e 8091               	bra @item
    84                          @fin:
    85  5f30 6400               	stz d0				; the text after the last field
    86  5f32 205b5f             	jsr ufield
    87  5f35 a03007b73829ff00   	+LDDB D_UNL
    88  5f3d d003               	bne @r
    89  5f3f 20330e             	jsr crlf
    90                          @r:
    91  5f42 60                 	rts
    92                          @tm:
    93  5f43 a903004c721f       	+ERROR E_TM
    94                          
    95                          ; peek, then A = the character (high byte 0), Z set at the end of the line
    96                          us_peek:
    97  5f49 20ed0f             	jsr peek
    98  5f4c a500               	lda d0
    99  5f4e 29ff00             	and #$00ff
   100  5f51 60                 	rts
   101                          
   102                          ; D_UPOS = D_UPOS + 1 -> A (the format is at most 65535 bytes: the high word stays 0)
   103                          us_incpos:
   104  5f52 a02007             	ldy #D_UPOS
   105  5f55 b738               	lda [a6],y
   106  5f57 1a                 	inc
   107  5f58 9738               	sta [a6],y
   108  5f5a 60                 	rts
   109                          
   110                          ; print the format's text from D_UPOS up to the next field and read that field into D_U...
   111                          ; D0 = 1: go round to the start at the end (there must be a field somewhere); 0: stop at
   112                          ; the end
   113                          ufield:
   114  5f5b a500               	lda d0
   115  5f5d 8510               	sta d4
   116  5f5f 6414               	stz d5				; went round already
   117  5f61 a01807b7388528c8...	+LDD32 D_UFMT, a2
   118                          @l:
   119  5f6e a02007b738         	+LDD D_UPOS
   120  5f73 850c               	sta d3
   121  5f75 a01c07             	ldy #D_UFLEN
   122  5f78 d738               	cmp [a6],y
   123  5f7a 9018               	bcc @c
   124  5f7c a510               	lda d4
   125  5f7e f052               	beq @none
   126  5f80 a514               	lda d5
   127  5f82 d05a               	bne @fc
   128  5f84 e614               	inc d5
   129  5f86 a02007a900009738...	+CLRD32 D_UPOS
   130  5f92 80da               	bra @l
   131                          @c:
   132  5f94 18                 	clc				; A0 = the format + D_UPOS
   133  5f95 a528               	lda a2
   134  5f97 650c               	adc d3
   135  5f99 8520               	sta a0
   136  5f9b a52a               	lda a2+2
   137  5f9d 690000             	adc #0
   138  5fa0 8522               	sta a0+2
   139  5fa2 20fa5f             	jsr ustart			; a field here?
   140  5fa5 a03107b73829ff00   	+LDDB D_UTYPE
   141  5fad d02e               	bne @r
   142  5faf a72029ff00         	+GETC a0
   143  5fb4 c95f00             	cmp #'_'			; _ prints the next character as it is
   144  5fb7 d00f               	bne @p
   145  5fb9 20525f             	jsr us_incpos
   146  5fbc a01c07             	ldy #D_UFLEN
   147  5fbf d738               	cmp [a6],y
   148  5fc1 b0ab               	bcs @l
   149  5fc3 a00100             	ldy #1
   150  5fc6 b720               	lda [a0],y
   151                          @p:
   152  5fc8 8500               	sta d0
   153  5fca 20960d             	jsr putc
   154  5fcd 20525f             	jsr us_incpos
   155  5fd0 809c               	bra @l
   156                          @none:
   157  5fd2 a03107e220a90097...	+CLRDB D_UTYPE
   158                          @r:
   159  5fdd 60                 	rts
   160                          @fc:
   161  5fde a906004c721f       	+ERROR E_FC
   162                          
   163                          ; D_UTYPE = A, D_UPOS = D_UPOS + Y
   164                          us_settype:
   165  5fe4 8482               	sty us_tmp
   166  5fe6 a03107e2209738c2...	+STDB D_UTYPE
   167  5fef a02007             	ldy #D_UPOS
   168  5ff2 b738               	lda [a6],y
   169  5ff4 18                 	clc
   170  5ff5 6582               	adc us_tmp
   171  5ff7 9738               	sta [a6],y
   172  5ff9 60                 	rts
   173                          
   174                          ; is there a field at A0 (position D_UPOS)? sets D_UTYPE (0 = no) and moves D_UPOS past it
   175                          ; (Y below is the 68000's A3 - A0, us_rem is A1 - A0)
   176                          ustart:
   177  5ffa a03107e220a90097...	+CLRDB D_UTYPE
   178  6005 a01c07             	ldy #D_UFLEN
   179  6008 b738               	lda [a6],y
   180  600a a02007             	ldy #D_UPOS
   181  600d 38                 	sec
   182  600e f738               	sbc [a6],y
   183  6010 8580               	sta us_rem
   184  6012 a72029ff00         	+GETC a0
   185  6017 c92100             	cmp #'!'
   186  601a d005               	bne @bs
   187  601c a90200             	lda #2
   188  601f 8008               	bra @one
   189                          @bs:
   190  6021 c92600             	cmp #'&'
   191  6024 d008               	bne @bk
   192  6026 a90400             	lda #4
   193                          @one:
   194  6029 a00100             	ldy #1
   195  602c 80b6               	bra us_settype
   196                          @bk:
   197  602e c95c00             	cmp #92				; backslash
   198  6031 d023               	bne @n
   199  6033 a00100             	ldy #1
   200                          @bl:
   201  6036 206161             	jsr us_chr
   202  6039 b01a               	bcs @no				; no closing \: just text
   203  603b c92000             	cmp #' '
   204  603e d003               	bne @be
   205  6040 c8                 	iny
   206  6041 80f3               	bra @bl
   207                          @be:
   208  6043 c95c00             	cmp #92
   209  6046 d00d               	bne @no
   210  6048 c8                 	iny
   211  6049 98                 	tya
   212  604a a040079738         	+STD D_UWID
   213  604f a8                 	tay
   214  6050 a90300             	lda #3
   215  6053 808f               	bra us_settype
   216                          @no:
   217  6055 60                 	rts
   218                          @n:
   219                          	; a number field? + # . $$ ** **$
   220  6056 a20c00             	ldx #12
   221  6059 7484               -	stz us_f,x			; UBEF UDIG UDEC UPT UCOMMA UPLUS UTRAIL USTAR UDOLLAR UEXP
   222  605b ca                 	dex
   223  605c ca                 	dex
   224  605d 10fa               	bpl -
   225  605f a00000             	ldy #0
   226  6062 c92b00             	cmp #'+'
   227  6065 d00e               	bne @st
   228                          	; + only starts a field if # or . (then #) or $$ or ** follows
   229  6067 c8                 	iny
   230  6068 207561             	jsr us_numahead
   231  606b b0e8               	bcs @no
   232  606d a28c00             	ldx #us_plus
   233  6070 206b61             	jsr us_setff
   234  6073 e684               	inc us_bef
   235                          @st:
   236  6075 20ae61             	jsr us_is2star
   237  6078 d018               	bne @dl
   238  607a a28e00             	ldx #us_star
   239  607d 206b61             	jsr us_setff
   240  6080 e684               	inc us_bef
   241  6082 e684               	inc us_bef
   242  6084 c8                 	iny
   243  6085 c8                 	iny
   244  6086 206161             	jsr us_chr
   245  6089 b02c               	bcs @digs
   246  608b c92400             	cmp #'$'
   247  608e d027               	bne @digs
   248  6090 8015               	bra @dol1
   249                          @dl:
   250  6092 206161             	jsr us_chr
   251  6095 c92400             	cmp #'$'
   252  6098 d018               	bne @digs0
   253  609a c8                 	iny
   254  609b 206161             	jsr us_chr
   255  609e b0b5               	bcs @no
   256  60a0 c92400             	cmp #'$'
   257  60a3 d0b0               	bne @no
   258  60a5 e684               	inc us_bef
   259                          @dol1:
   260  60a7 a28f00             	ldx #us_dollar
   261  60aa 206b61             	jsr us_setff
   262  60ad e684               	inc us_bef
   263  60af c8                 	iny
   264  60b0 8005               	bra @digs
   265                          @digs0:
   266                          	; it has to start with # or .#
   267  60b2 207561             	jsr us_numahead
   268  60b5 b09e               	bcs @no
   269                          @digs:
   270  60b7 206161             	jsr us_chr
   271  60ba 9003               	bcc +
   272  60bc 828700             	brl @end
   273  60bf c92300             +	cmp #'#'
   274  60c2 d007               	bne @cm
   275  60c4 e684               	inc us_bef
   276  60c6 e686               	inc us_dig
   277  60c8 c8                 	iny
   278  60c9 80ec               	bra @digs
   279                          @cm:
   280  60cb c92c00             	cmp #','
   281  60ce d00f               	bne @pt
   282  60d0 a584               	lda us_bef			; a comma only counts inside the digits
   283  60d2 f072               	beq @end
   284  60d4 a28b00             	ldx #us_comma
   285  60d7 206b61             	jsr us_setff
   286  60da e684               	inc us_bef
   287  60dc c8                 	iny
   288  60dd 80d8               	bra @digs
   289                          @pt:
   290  60df c92e00             	cmp #'.'
   291  60e2 d016               	bne @ex
   292  60e4 a28a00             	ldx #us_pt
   293  60e7 206b61             	jsr us_setff
   294  60ea c8                 	iny
   295                          @dd:
   296  60eb 206161             	jsr us_chr
   297  60ee b056               	bcs @end
   298  60f0 c92300             	cmp #'#'
   299  60f3 d005               	bne @ex
   300  60f5 e688               	inc us_dec
   301  60f7 c8                 	iny
   302  60f8 80f1               	bra @dd
   303                          @ex:
   304                          	; ^^^^
   305  60fa 98                 	tya
   306  60fb 18                 	clc
   307  60fc 690400             	adc #4
   308  60ff c580               	cmp us_rem
   309  6101 f002               	beq +
   310  6103 b01c               	bcs @tr
   311  6105 bb                 +	tyx
   312  6106 b720               	lda [a0],y
   313  6108 c95e5e             	cmp #'^'+'^'*256
   314  610b d013               	bne @tr0
   315  610d c8                 	iny
   316  610e c8                 	iny
   317  610f b720               	lda [a0],y
   318  6111 c95e5e             	cmp #'^'+'^'*256
   319  6114 d00a               	bne @tr0
   320  6116 a29000             	ldx #us_exp
   321  6119 206b61             	jsr us_setff
   322  611c c8                 	iny
   323  611d c8                 	iny
   324  611e 8001               	bra @tr
   325                          @tr0:
   326  6120 9b                 	txy
   327                          @tr:
   328  6121 206161             	jsr us_chr
   329  6124 b020               	bcs @end
   330  6126 c92d00             	cmp #'-'
   331  6129 d005               	bne @tp
   332  612b a90100             	lda #1
   333  612e 800f               	bra @tset
   334                          @tp:
   335  6130 c92b00             	cmp #'+'
   336  6133 d011               	bne @end
   337  6135 a58c               	lda us_plus
   338  6137 29ff00             	and #$00ff
   339  613a d00a               	bne @end
   340  613c a90200             	lda #2
   341                          @tset:
   342  613f a28d00             	ldx #us_trail
   343  6142 206e61             	jsr us_setb
   344  6145 c8                 	iny
   345                          @end:
   346  6146 a20000             	ldx #0				; the field's description to D_UBEF..D_UEXP
   347  6149 5a                 	phy
   348  614a a03207             	ldy #D_UBEF
   349  614d b584               -	lda us_f,x
   350  614f 9738               	sta [a6],y
   351  6151 e8                 	inx
   352  6152 e8                 	inx
   353  6153 c8                 	iny
   354  6154 c8                 	iny
   355  6155 e00e00             	cpx #14
   356  6158 d0f3               	bne -
   357  615a 7a                 	ply
   358  615b a90100             	lda #1
   359  615e 4ce45f             	jmp us_settype
   360                          
   361                          ; the format byte at A0+Y -> A (carry clear), or carry set at the end of the format
   362                          us_chr:
   363  6161 c480               	cpy us_rem
   364  6163 b005               	bcs +
   365  6165 b720               	lda [a0],y
   366  6167 29ff00             	and #$00ff
   367  616a 60                 +	rts
   368                          
   369                          ; the byte at direct page X = $ff (us_setff) or A (us_setb)
   370                          us_setff:
   371  616b a9ff00             	lda #$ff
   372                          us_setb:
   373  616e e220               	+A8
   374  6170 9500               	sta 0,x
   375  6172 c220               	+A16
   376  6174 60                 	rts
   377                          
   378                          ; does a number field start at A0+Y? (# or .# or $$ or **) carry clear if so. keeps Y
   379                          us_numahead:
   380  6175 5a                 	phy
   381  6176 206161             	jsr us_chr
   382  6179 b02d               	bcs @nah
   383  617b c92300             	cmp #'#'
   384  617e f02b               	beq @yes
   385  6180 c92e00             	cmp #'.'
   386  6183 d00d               	bne @na2
   387  6185 c8                 	iny
   388  6186 206161             	jsr us_chr
   389  6189 b01d               	bcs @nah
   390  618b c92300             	cmp #'#'
   391  618e f01b               	beq @yes
   392  6190 8016               	bra @nah
   393                          @na2:
   394  6192 c92400             	cmp #'$'
   395  6195 f005               	beq @na3
   396  6197 c92a00             	cmp #'*'
   397  619a d00c               	bne @nah
   398                          @na3:
   399  619c 8582               	sta us_tmp
   400  619e c8                 	iny
   401  619f 206161             	jsr us_chr
   402  61a2 b004               	bcs @nah
   403  61a4 c582               	cmp us_tmp
   404  61a6 f003               	beq @yes
   405                          @nah:
   406  61a8 7a                 	ply
   407  61a9 38                 	sec
   408  61aa 60                 	rts
   409                          @yes:
   410  61ab 7a                 	ply
   411  61ac 18                 	clc
   412  61ad 60                 	rts
   413                          
   414                          ; ** at A0+Y? Z set if so. keeps Y
   415                          us_is2star:
   416  61ae 98                 	tya
   417  61af 1a                 	inc
   418  61b0 c580               	cmp us_rem
   419  61b2 b006               	bcs +
   420  61b4 b720               	lda [a0],y
   421  61b6 c92a2a             	cmp #'*'+'*'*256
   422  61b9 60                 	rts
   423  61ba a90100             +	lda #1
   424  61bd 60                 	rts
   425                          
   426                          ; print the string VA in the field just read
   427                          ustr:
   428  61be a08400b7388520c8...	+LDD32 D_VA+4, a0
   429  61cb a08800b7388504c8...	+LDD32 D_VA+8, d1
   430  61d8 a03107b73829ff00   	+LDDB D_UTYPE
   431  61e0 c90400             	cmp #4
   432  61e3 d003               	bne +
   433  61e5 4cca0e             	jmp putn			; & all of it
   434  61e8 a20100             +	ldx #1				; ! one character
   435  61eb c90200             	cmp #2
   436  61ee f006               	beq @w
   437  61f0 a04007b738         	+LDD D_UWID
   438  61f5 aa                 	tax
   439                          @w:
   440  61f6 8608               	stx d2
   441  61f8 640a               	stz d2+2
   442  61fa a50ac506d004a508...	+CMP32 d1, d2			; D1 <= D2: all of it
   443  6204 b008               	bcs @p
   444  6206 a5088504a50a8506   	+MOV32 d2, d1
   445                          @p:
   446  620e 38a508e5048508a5...	+SUB32 d1, d2			; padding
   447  621b d408               	pei (d2)
   448  621d 20ca0e             	jsr putn
   449  6220 68                 	pla
   450  6221 8508               	sta d2
   451                          @sp:
   452  6223 a508               	lda d2
   453  6225 f007               	beq @r
   454  6227 20380e             	jsr space
   455  622a c608               	dec d2
   456  622c 80f5               	bra @sp
   457                          @r:
   458  622e 60                 	rts
   459                          
   460                          ; A (low byte) to (A1)+, for unum. keeps X and Y
   461                          us_out:
   462  622f e220               	+A8
   463  6231 8724               	sta [a1]
   464  6233 c220               	+A16
   465  6235 e624d002e626       	+INC32 a1
   466  623b 60                 	rts
   467                          
   468                          ; print the number VA in the field just read
   469                          unum:
   470  623c 18a5386980008520...	+LEAD D_VA, a0
   471  624b 20f378             	jsr toflt
   472  624e a20000             	ldx #0				; the float to FPACC (both little endian)
   473  6251 a08400             	ldy #D_VA+4
   474  6254 b738               -	lda [a6],y
   475  6256 9fe0fc1b           	sta FPACC,x
   476  625a c8                 	iny
   477  625b c8                 	iny
   478  625c e8                 	inx
   479  625d e8                 	inx
   480  625e e00a00             	cpx #10
   481  6261 d0f1               	bne -
   482  6263 e220               	+A8
   483  6265 a920               	lda #X
   484  6267 8f53fc1b           	sta FP_CLASS
   485  626b c220               	+A16
   486  626d afbffc1b           	lda FPCOND
   487  6271 290200             	and #2
   488  6274 851c               	sta d7				; D7 = negative
   489  6276 641e               	stz d7+2
   490  6278 e220               	+A8
   491  627a a922               	lda #X+2			; |x|
   492  627c 8f52fc1b           	sta FP_FUNC
   493  6280 c220               	+A16
   494  6282 a03e07b73829ff00   	+LDDB D_UEXP
   495  628a aa                 	tax
   496  628b a03607b738         	+LDD D_UDEC
   497  6290 c91400             	cmp #20
   498  6293 9003               	bcc +
   499  6295 a91300             	lda #19
   500  6298 092000             +	ora #X
   501  629b e220               	+A8
   502  629d e00000             	cpx #0
   503  62a0 d006               	bne @e
   504  62a2 8f55fc1b           	sta FP_TOAF
   505  62a6 8004               	bra @t
   506                          @e:
   507  62a8 8f56fc1b           	sta FP_TOAE
   508                          @t:
   509  62ac afbffc1b           	lda FPCOND
   510  62b0 c220               	+A16
   511  62b2 292000             	and #$20
   512  62b5 f003               	beq +
   513  62b7 824f01             	brl @over
   514                          +	; the digits before the point (or the mantissa's one digit), then the rest
   515  62ba a20000             	ldx #0				; integer digits
   516  62bd a04001             	ldy #D_SCRATCH
   517  62c0 e220               	+A8
   518                          @i:
   519  62c2 bfc0fc1b           	lda FPASCII,x
   520  62c6 f00e               	beq @ie
   521  62c8 c92e               	cmp #'.'
   522  62ca f00a               	beq @ie
   523  62cc c945               	cmp #'E'
   524  62ce f006               	beq @ie
   525  62d0 9738               	sta [a6],y
   526  62d2 e8                 	inx
   527  62d3 c8                 	iny
   528  62d4 80ec               	bra @i
   529                          @ie:
   530  62d6 c220               	+A16
   531  62d8 860c               	stx d3
   532  62da 8a                 	txa				; A4 = the rest: .digits and/or E+nn
   533  62db 18                 	clc
   534  62dc 69c0fc             	adc #FPASCII & $ffff
   535  62df 8530               	sta a4
   536  62e1 a91b00             	lda #FPASCII >> 16
   537  62e4 8532               	sta a4+2
   538                          	; "0" with no # before the point prints nothing there
   539  62e6 e00100             	cpx #1
   540  62e9 d016               	bne @bl
   541  62eb a04001b73829ff00   	+LDDB D_SCRATCH
   542  62f3 c93000             	cmp #'0'
   543  62f6 d009               	bne @bl
   544  62f8 a03407b738         	+LDD D_UDIG
   545  62fd d002               	bne @bl
   546  62ff 640c               	stz d3
   547                          @bl:
   548                          	; build the left part at D_NUMBUF: sign, $, digits with commas
   549  6301 18a5386900018524...	+LEAD D_NUMBUF, a1
   550  6310 a03a07b73829ff00   	+LDDB D_UPLUS
   551  6318 f00f               	beq @ns
   552  631a a92b00             	lda #'+'
   553  631d a61c               	ldx d7
   554  631f f003               	beq @ps
   555  6321 a92d00             	lda #'-'
   556                          @ps:
   557  6324 202f62             	jsr us_out
   558  6327 8014               	bra @dol
   559                          @ns:
   560  6329 a03b07b73829ff00   	+LDDB D_UTRAIL
   561  6331 d00a               	bne @dol
   562  6333 a51c               	lda d7
   563  6335 f006               	beq @dol
   564  6337 a92d00             	lda #'-'
   565  633a 202f62             	jsr us_out
   566                          @dol:
   567  633d a03d07b73829ff00   	+LDDB D_UDOLLAR
   568  6345 f006               	beq @dg
   569  6347 a92400             	lda #'$'
   570  634a 202f62             	jsr us_out
   571                          @dg:
   572  634d a03907b73829ff00   	+LDDB D_UCOMMA
   573  6355 8544               	sta t1
   574  6357 a50c               	lda d3
   575  6359 8510               	sta d4				; digits left
   576  635b a04001             	ldy #D_SCRATCH
   577  635e 8020               	bra @de
   578                          @dl:
   579  6360 b738               	lda [a6],y
   580  6362 c8                 	iny
   581  6363 202f62             	jsr us_out
   582  6366 c610               	dec d4
   583  6368 f016               	beq @de
   584  636a a544               	lda t1
   585  636c f012               	beq @de
   586  636e a510               	lda d4				; a comma when the digits left are a multiple of 3
   587  6370 38                 	sec
   588  6371 e90300             -	sbc #3
   589  6374 f004               	beq +
   590  6376 b0f9               	bcs -
   591  6378 8006               	bra @de
   592  637a a92c00             +	lda #','
   593  637d 202f62             	jsr us_out
   594                          @de:
   595  6380 a510               	lda d4
   596  6382 d0dc               	bne @dl
   597                          	; pad to the width
   598  6384 a524               	lda a1
   599  6386 38                 	sec
   600  6387 e538               	sbc a6
   601  6389 38                 	sec
   602  638a e90001             	sbc #D_NUMBUF
   603  638d 8540               	sta t0				; length
   604  638f a90000             	lda #0
   605  6392 202f62             	jsr us_out
   606  6395 a03207b738         	+LDD D_UBEF
   607  639a 38                 	sec
   608  639b e540               	sbc t0
   609  639d b00b               	bcs @pad
   610  639f a92500             	lda #'%'			; too wide: % and all of it
   611  63a2 8500               	sta d0
   612  63a4 20960d             	jsr putc
   613  63a7 a90000             	lda #0
   614                          @pad:
   615  63aa 8508               	sta d2
   616  63ac a22000             	ldx #' '
   617  63af a03c07b73829ff00   	+LDDB D_USTAR
   618  63b7 f003               	beq +
   619  63b9 a22a00             	ldx #'*'
   620  63bc 8600               +	stx d0
   621                          @pl:
   622  63be a508               	lda d2
   623  63c0 f007               	beq @pp
   624  63c2 20960d             	jsr putc
   625  63c5 c608               	dec d2
   626  63c7 80f5               	bra @pl
   627                          @pp:
   628  63c9 18a5386900018520...	+LEAD D_NUMBUF, a0
   629  63d8 207f0e             	jsr puts
   630                          	; the point, the decimals and the exponent
   631  63db a5308520a5328522   	+MOV32 a4, a0
   632  63e3 207f0e             	jsr puts
   633                          	; a trailing sign
   634  63e6 a03b07b73829ff00   	+LDDB D_UTRAIL
   635  63ee f018               	beq @r
   636  63f0 aa                 	tax
   637  63f1 a92d00             	lda #'-'
   638  63f4 a41c               	ldy d7
   639  63f6 d00b               	bne @tc
   640  63f8 a92000             	lda #' '
   641  63fb e00200             	cpx #2
   642  63fe d003               	bne @tc
   643  6400 a92b00             	lda #'+'
   644                          @tc:
   645  6403 8500               	sta d0
   646  6405 4c960d             	jmp putc
   647                          @r:
   648  6408 60                 	rts
   649                          @over:
   650  6409 a92500             	lda #'%'			; doesn't fit at all
   651  640c 8500               	sta d0
   652  640e 20960d             	jsr putc
   653  6411 20b37b             	jsr numtext
   654  6414 4c7f0e             	jmp puts
   655                          
   656                          ; ---------------------------------------------------------------- RENUM
   657                          
   658                          ; RENUM [new [, from [, step]]]: renumber the lines from line "from" on (default: all),
   659                          ; starting at new (default 10), step apart (default 10), and change the line numbers in
   660                          ; GOTO, GOSUB, THEN, ELSE, ON ... GOTO/GOSUB, RESTORE, RUN and RESUME to match
   661                          st_renum:
   662  6417 a90000             	lda #0				; D_RNEW, D_RFROM, D_RSTEP
   663  641a a04407             	ldy #D_RNEW
   664  641d 9738               -	sta [a6],y
   665  641f c8                 	iny
   666  6420 c8                 	iny
   667  6421 c05007             	cpy #D_RNEW+12
   668  6424 d0f7               	bne -
   669  6426 a90a00             	lda #10
   670  6429 a04407             	ldy #D_RNEW
   671  642c 9738               	sta [a6],y
   672  642e a04c07             	ldy #D_RSTEP
   673  6431 9738               	sta [a6],y
   674  6433 a94407             	lda #D_RNEW
   675  6436 8508               	sta d2
   676  6438 208265             	jsr us_optnum
   677  643b d02d               	bne @go
   678  643d e634d002e636       	+INC32 a5
   679  6443 a94807             	lda #D_RFROM
   680  6446 8508               	sta d2
   681  6448 208265             	jsr us_optnum
   682  644b d01d               	bne @go
   683  644d e634d002e636       	+INC32 a5
   684  6453 20b505             	jsr linenum
   685  6456 a5000502           	+TST32 d0
   686  645a d006               	bne +
   687  645c a906004c721f       	+ERROR E_FC
   688  6462 a94c07             +	lda #D_RSTEP
   689  6465 8508               	sta d2
   690  6467 209c65             	jsr us_stnum
   691                          @go:
   692                          	; the line before "from" has to stay below the new numbers, and the last new number
   693                          	; has to fit
   694  646a 64106412           	+CLR32 d4			; lines being renumbered
   695  646e a9ffff             	lda #$ffff			; the line before "from" (none)
   696  6471 8514               	sta d5
   697  6473 8516               	sta d5+2
   698  6475 20a965             	jsr us_first
   699                          @c:
   700  6478 f020               	beq @ce
   701  647a 20c865             	jsr us_cmpfrom
   702  647d b010               	bcs @in
   703  647f a00200             	ldy #LNUM
   704  6482 b720               	lda [a0],y
   705  6484 8514               	sta d5
   706  6486 a00400             	ldy #LNUM+2
   707  6489 b720               	lda [a0],y
   708  648b 8516               	sta d5+2
   709  648d 8006               	bra @cn
   710                          @in:
   711  648f e610d002e612       	+INC32 d4
   712                          @cn:
   713  6495 20ba65             	jsr us_next
   714  6498 80de               	bra @c
   715                          @ce:
   716  649a a5100512           	+TST32 d4
   717  649e d003               	bne +
   718  64a0 82cd00             	brl @done
   719  64a3 a514               +	lda d5
   720  64a5 2516               	and d5+2
   721  64a7 c9ffff             	cmp #$ffff
   722  64aa f019               	beq @lo
   723  64ac a04407b7388540c8...	+LDD32 D_RNEW, t0
   724  64b9 a516c542d004a514...	+CMP32 t0, d5
   725  64c3 b062               	bcs @fc
   726                          @lo:
   727  64c5 a5108500a5128502   	+MOV32 d4, d0
   728  64cd a500d002c602c600   	+DEC32 d0
   729  64d5 a04c07b7388504c8...	+LDD32 D_RSTEP, d1
   730  64e2 20e479             	jsr umul32
   731  64e5 a5000502           	+TST32 d0
   732  64e9 d03c               	bne @fc
   733  64eb a04407b7388540c8...	+LDD32 D_RNEW, t0
   734  64f8 18a50465408504a5...	+ADD32 t0, d1
   735  6505 b020               	bcs @fc
   736  6507 a504               	lda d1
   737  6509 2506               	and d1+2
   738  650b c9ffff             	cmp #$ffff			; DIRECT
   739  650e f017               	beq @fc
   740                          	; pass 1: the references (the line numbers aren't changed yet)
   741  6510 20a965             	jsr us_first
   742                          @p1:
   743  6513 f018               	beq @p2
   744  6515 d422d420           	+PUSH32 a0
   745  6519 207c66             	jsr rnline
   746  651c 688520688522       	+POP32 a0
   747  6522 20ba65             	jsr us_next
   748  6525 80ec               	bra @p1
   749                          @fc:
   750  6527 a906004c721f       	+ERROR E_FC
   751                          @p2:
   752                          	; pass 2: the line numbers
   753  652d a04407b7388504c8...	+LDD32 D_RNEW, d1
   754  653a 20a965             	jsr us_first
   755                          @q:
   756  653d f031               	beq @done
   757  653f 20c865             	jsr us_cmpfrom
   758  6542 9027               	bcc @qn
   759  6544 a00200             	ldy #LNUM
   760  6547 a504               	lda d1
   761  6549 9720               	sta [a0],y
   762  654b c8                 	iny
   763  654c c8                 	iny
   764  654d a506               	lda d1+2
   765  654f 9720               	sta [a0],y
   766  6551 a04c07b7388540c8...	+LDD32 D_RSTEP, t0
   767  655e 18a50465408504a5...	+ADD32 t0, d1
   768                          @qn:
   769  656b 20ba65             	jsr us_next
   770  656e 80cd               	bra @q
   771                          @done:
   772  6570 200c0d             	jsr clear_all
   773  6573 a04000a900009738...	+CLRD32 D_CONTPTR
   774  657f 4c9104             	jmp ready
   775                          
   776                          ; an optional line number at A5 to the long at D2(A6), then Z set if a comma follows
   777                          us_optnum:
   778  6582 20495f             	jsr us_peek
   779  6585 203310             	jsr isdigit
   780  6588 b009               	bcs +
   781  658a 20b505             	jsr linenum
   782  658d 209c65             	jsr us_stnum
   783  6590 20ed0f             	jsr peek
   784  6593 a500               +	lda d0
   785  6595 29ff00             	and #$00ff
   786  6598 c92c00             	cmp #','
   787  659b 60                 	rts
   788                          
   789                          ; the long at D2(A6) = D0
   790                          us_stnum:
   791  659c a408               	ldy d2
   792  659e a500               	lda d0
   793  65a0 9738               	sta [a6],y
   794  65a2 c8                 	iny
   795  65a3 c8                 	iny
   796  65a4 a502               	lda d0+2
   797  65a6 9738               	sta [a6],y
   798  65a8 60                 	rts
   799                          
   800                          ; A0 = the first program line, then as us_next
   801                          us_first:
   802  65a9 18a5386900408520...	+LEAD D_SIZE, a0
   803  65b8 800b               	bra +
   804                          ; A0 = the next line; A = its length word, Z set at the end of the program
   805                          us_next:
   806  65ba 18                 	clc
   807  65bb a720               	lda [a0]
   808  65bd 6520               	adc a0
   809  65bf 8520               	sta a0
   810  65c1 9002               	bcc +
   811  65c3 e622               	inc a0+2
   812  65c5 a720               +	lda [a0]
   813  65c7 60                 	rts
   814                          
   815                          ; compare line A0's number with D_RFROM: carry set if LNUM(A0) >= D_RFROM. keeps X
   816                          us_cmpfrom:
   817  65c8 a00400             	ldy #LNUM+2
   818  65cb b720               	lda [a0],y
   819  65cd a04a07             	ldy #D_RFROM+2
   820  65d0 d738               	cmp [a6],y
   821  65d2 d00a               	bne +
   822  65d4 a00200             	ldy #LNUM
   823  65d7 b720               	lda [a0],y
   824  65d9 a04807             	ldy #D_RFROM
   825  65dc d738               	cmp [a6],y
   826  65de 60                 +	rts
   827                          
   828                          ; the new number for old line D0 -> D1, carry set if there's no such line
   829                          rnmap:
   830  65df d40ad408           	+PUSH32 d2
   831  65e3 d422d420           	+PUSH32 a0
   832  65e7 6408640a           	+CLR32 d2			; index among the renumbered lines
   833  65eb 20a965             	jsr us_first
   834                          @l:
   835  65ee f064               	beq @no
   836  65f0 a00200             	ldy #LNUM
   837  65f3 b720               	lda [a0],y
   838  65f5 c500               	cmp d0
   839  65f7 d04b               	bne @n
   840  65f9 a00400             	ldy #LNUM+2
   841  65fc b720               	lda [a0],y
   842  65fe c502               	cmp d0+2
   843  6600 d042               	bne @n
   844  6602 a5008504a5028506   	+MOV32 d0, d1			; found; it keeps its number if it's before "from"
   845  660a 20c865             	jsr us_cmpfrom
   846  660d 9032               	bcc @yes
   847  660f a5088500a50a8502   	+MOV32 d2, d0
   848  6617 a04c07b7388504c8...	+LDD32 D_RSTEP, d1
   849  6624 20d879             	jsr mul32lo
   850  6627 a04407b7388504c8...	+LDD32 D_RNEW, d1
   851  6634 18a50465008504a5...	+ADD32 d0, d1
   852                          @yes:
   853  6641 18                 	clc
   854  6642 8011               	bra +
   855                          @n:
   856  6644 20c865             	jsr us_cmpfrom
   857  6647 9006               	bcc @nx
   858  6649 e608d002e60a       	+INC32 d2
   859                          @nx:
   860  664f 20ba65             	jsr us_next
   861  6652 809a               	bra @l
   862                          @no:
   863  6654 38                 	sec
   864  6655 688520688522       +	+POP32 a0			; (POP32 keeps the carry)
   865  665b 68850868850a       	+POP32 d2
   866  6661 60                 	rts
   867                          
   868                          ; (A2)+ -> (A3)+ and A, Z set if it's 0
   869                          us_mv:
   870  6662 a728               	lda [a2]
   871  6664 29ff00             	and #$00ff
   872  6667 e628d002e62a       	+INC32 a2
   873                          ; A (low byte) -> (A3)+. keeps A and gives Z for it
   874                          us_st3:
   875  666d aa                 	tax
   876  666e e220               	+A8
   877  6670 872c               	sta [a3]
   878  6672 c220               	+A16
   879  6674 e62cd002e62e       	+INC32 a3
   880  667a 8a                 	txa
   881  667b 60                 	rts
   882                          
   883                          ; rewrite the references in line A0 (into D_CRUNCH, then back into the line)
   884                          rnline:
   885  667c a5208530a5228532   	+MOV32 a0, a4			; the line
   886  6684 18                 	clc				; from
   887  6685 a520               	lda a0
   888  6687 690600             	adc #LH
   889  668a 8528               	sta a2
   890  668c a522               	lda a0+2
   891  668e 690000             	adc #0
   892  6691 852a               	sta a2+2
   893  6693 18a538690003852c...	+LEAD D_CRUNCH, a3		; to
   894                          @l:
   895  66a2 206266             	jsr us_mv
   896  66a5 d003               	bne +
   897  66a7 82f701             	brl @end
   898  66aa c92200             +	cmp #34
   899  66ad f05a               	beq @str
   900  66af c98e00             	cmp #TK_REM
   901  66b2 f064               	beq @raw
   902  66b4 c9ac00             	cmp #TK_APOS
   903  66b7 f05f               	beq @raw
   904  66b9 c98300             	cmp #TK_DATA
   905  66bc f065               	beq @data
   906  66be c98800             	cmp #TK_GOTO
   907  66c1 f023               	beq @list
   908  66c3 c98c00             	cmp #TK_GOSUB
   909  66c6 f01e               	beq @list
   910  66c8 c9c100             	cmp #TK_THEN
   911  66cb f014               	beq @one
   912  66cd c9a200             	cmp #TK_ELSE
   913  66d0 f00f               	beq @one
   914  66d2 c98b00             	cmp #TK_RESTORE
   915  66d5 f00a               	beq @one
   916  66d7 c98900             	cmp #TK_RUN
   917  66da f005               	beq @one
   918  66dc c9bb00             	cmp #TK_RESUME
   919  66df d0c1               	bne @l
   920                          @one:
   921  66e1 204867             	jsr @num
   922  66e4 80bc               	bra @l
   923                          @list:
   924  66e6 204867             	jsr @num
   925  66e9 b0b7               	bcs @l
   926                          @ll:
   927  66eb a728               	lda [a2]			; , another number (ON ... GOTO)
   928  66ed 29ff00             	and #$00ff
   929  66f0 c92000             	cmp #' '
   930  66f3 d005               	bne @lc
   931  66f5 206266             	jsr us_mv
   932  66f8 80f1               	bra @ll
   933                          @lc:
   934  66fa c92c00             	cmp #','
   935  66fd d0a3               	bne @l
   936  66ff 206266             	jsr us_mv
   937  6702 204867             	jsr @num
   938  6705 90e4               	bcc @ll
   939  6707 8099               	bra @l
   940                          @str:
   941  6709 206266             	jsr us_mv
   942  670c d003               	bne +
   943  670e 829001             	brl @end
   944  6711 c92200             +	cmp #34
   945  6714 d0f3               	bne @str
   946  6716 808a               	bra @l
   947                          @raw:
   948  6718 206266             	jsr us_mv
   949  671b d0fb               	bne @raw
   950  671d 828101             	brl @end
   951                          @tol:
   952  6720 827fff             	brl @l
   953                          @data:
   954  6723 6404               	stz d1
   955                          @dl:
   956  6725 a728               	lda [a2]
   957  6727 29ff00             	and #$00ff
   958  672a f0f4               	beq @tol
   959  672c c92200             	cmp #34
   960  672f d009               	bne @dq
   961  6731 aa                 	tax
   962  6732 a504               	lda d1
   963  6734 490100             	eor #1
   964  6737 8504               	sta d1
   965  6739 8a                 	txa
   966                          @dq:
   967  673a a604               	ldx d1
   968  673c d005               	bne @dc
   969  673e c93a00             	cmp #':'
   970  6741 f0dd               	beq @tol
   971                          @dc:
   972  6743 206266             	jsr us_mv
   973  6746 80dd               	bra @dl
   974                          ; spaces, then a line number to change. carry set if there was no number
   975                          @num:
   976  6748 a728               	lda [a2]
   977  674a 29ff00             	and #$00ff
   978  674d c92000             	cmp #' '
   979  6750 d005               	bne @nd
   980  6752 206266             	jsr us_mv
   981  6755 80f1               	bra @num
   982                          @nd:
   983  6757 8500               	sta d0
   984  6759 203310             	jsr isdigit
   985  675c 9001               	bcc +
   986  675e 60                 	rts				; carry set: no number
   987                          +	; read it (an overflowing number is left alone)
   988  675f a5288524a52a8526   	+MOV32 a2, a1
   989  6767 64006402           	+CLR32 d0
   990                          @nr:
   991  676b a728               	lda [a2]
   992  676d 29ff00             	and #$00ff
   993  6770 38                 	sec
   994  6771 e93000             	sbc #'0'
   995  6774 9055               	bcc @ne
   996  6776 c90a00             	cmp #10
   997  6779 b050               	bcs @ne
   998  677b 8504               	sta d1
   999  677d e628d002e62a       	+INC32 a2
  1000  6783 a502c99919d005a5...	+CMPI32 429496730, d0
  1001  678f b031               	bcs @nbig
  1002  6791 a5008540a5028542   	+MOV32 d0, t0			; D0 = D0 * 10 + the digit
  1003  6799 06002602           	+LSL32 d0
  1004  679d 06002602           	+LSL32 d0
  1005  67a1 18a50065408500a5...	+ADD32 t0, d0
  1006  67ae 06002602           	+LSL32 d0
  1007  67b2 18                 	clc
  1008  67b3 a500               	lda d0
  1009  67b5 6504               	adc d1
  1010  67b7 8500               	sta d0
  1011  67b9 a502               	lda d0+2
  1012  67bb 690000             	adc #0
  1013  67be 8502               	sta d0+2
  1014  67c0 90a9               	bcc @nr
  1015                          @nbig:
  1016  67c2 a9ffff             	lda #$ffff
  1017  67c5 8500               	sta d0
  1018  67c7 8502               	sta d0+2
  1019  67c9 80a0               	bra @nr
  1020                          @ne:
  1021  67cb a5008514a5028516   	+MOV32 d0, d5
  1022  67d3 20df65             	jsr rnmap
  1023  67d6 b039               	bcs @nf
  1024                          	; write the new number
  1025  67d8 64006402           	+CLR32 d0
  1026  67dc d42ad428           	+PUSH32 a2
  1027  67e0 d42ed42c           	+PUSH32 a3
  1028  67e4 d432d430           	+PUSH32 a4
  1029  67e8 20377b             	jsr itoa
  1030  67eb 688530688532       	+POP32 a4
  1031  67f1 68852c68852e       	+POP32 a3
  1032  67f7 68852868852a       	+POP32 a2
  1033                          @nw:
  1034  67fd a72029ff00         	+GETC a0
  1035  6802 f00b               	beq @nok
  1036  6804 206d66             	jsr us_st3
  1037  6807 e620d002e622       	+INC32 a0
  1038  680d 80ee               	bra @nw
  1039                          @nok:
  1040  680f 18                 	clc
  1041  6810 60                 	rts
  1042                          @nf:
  1043                          	; no such line: leave it, and say so
  1044  6811 d426d424           	+PUSH32 a1
  1045  6815 d42ad428           	+PUSH32 a2
  1046  6819 d42ed42c           	+PUSH32 a3
  1047  681d d432d430           	+PUSH32 a4
  1048  6821 20500e             	jsr pstr
  1049  6824 556e646566696e65...	!tx "Undefined line ",0
  1050  6834 64006402           	+CLR32 d0
  1051  6838 a5148504a5168506   	+MOV32 d5, d1
  1052  6840 20290f             	jsr pint
  1053  6843 20500e             	jsr pstr
  1054  6846 20696e2000         	!tx " in ",0
  1055  684b a301               	lda 1,s				; A4 again (pint can change it)
  1056  684d 8530               	sta a4
  1057  684f a303               	lda 3,s
  1058  6851 8532               	sta a4+2
  1059  6853 64006402           	+CLR32 d0
  1060  6857 a00200             	ldy #LNUM
  1061  685a b730               	lda [a4],y
  1062  685c 8504               	sta d1
  1063  685e a00400             	ldy #LNUM+2
  1064  6861 b730               	lda [a4],y
  1065  6863 8506               	sta d1+2
  1066  6865 20290f             	jsr pint
  1067  6868 20330e             	jsr crlf
  1068  686b 688530688532       	+POP32 a4
  1069  6871 68852c68852e       	+POP32 a3
  1070  6877 68852868852a       	+POP32 a2
  1071  687d 688524688526       	+POP32 a1
  1072                          @nc:
  1073  6883 a526c52ad004a524...	+CMP32 a2, a1
  1074  688d b010               	bcs @nok2
  1075  688f a72429ff00         	+GETC a1
  1076  6894 206d66             	jsr us_st3
  1077  6897 e624d002e626       	+INC32 a1
  1078  689d 80e4               	bra @nc
  1079                          @nok2:
  1080  689f 18                 	clc
  1081  68a0 60                 	rts
  1082                          @end:
  1083                          	; put it back in the line, which may be longer or shorter now
  1084  68a1 a52c               	lda a3
  1085  68a3 38                 	sec
  1086  68a4 e538               	sbc a6
  1087  68a6 38                 	sec
  1088  68a7 e90003             	sbc #D_CRUNCH
  1089  68aa 8518               	sta d6				; the text with its zero
  1090  68ac 641a               	stz d6+2
  1091  68ae c9f501             	cmp #MAXLINE+1
  1092  68b1 9006               	bcc +
  1093  68b3 a914004c721f       	+ERROR E_LL
  1094  68b9 18                 +	clc
  1095  68ba 690700             	adc #LH+1
  1096  68bd 29feff             	and #$fffe
  1097  68c0 8514               	sta d5				; the new size
  1098  68c2 6416               	stz d5+2
  1099  68c4 a730               	lda [a4]
  1100  68c6 8510               	sta d4				; the old size
  1101  68c8 6412               	stz d4+2
  1102  68ca a514               	lda d5
  1103  68cc 38                 	sec
  1104  68cd e510               	sbc d4
  1105  68cf 8504               	sta d1				; how much longer
  1106  68d1 a90000             	lda #0
  1107  68d4 e90000             	sbc #0
  1108  68d7 8506               	sta d1+2
  1109  68d9 a504               	lda d1
  1110  68db d003               	bne +
  1111  68dd 824701             	brl @copy
  1112  68e0 d406d404           +	+PUSH32 d1
  1113  68e4 d416d414           	+PUSH32 d5
  1114  68e8 d41ad418           	+PUSH32 d6
  1115  68ec d432d430           	+PUSH32 a4
  1116  68f0 a506               	lda d1+2
  1117  68f2 1003               	bpl +
  1118  68f4 829b00             	brl @shrink
  1119  68f7 a01000b7388524c8...+	+LDD32 D_PRGEND, a1
  1120  6904 18a52465048524a5...	+ADD32 d1, a1
  1121  6911 18a5246902048524...	+ADDI32 2+1024, a1
  1122  6920 a00c00b7388540c8...	+LDD32 D_MEMTOP, t0
  1123  692d a526c542d004a524...	+CMP32 t0, a1
  1124  6937 9006               	bcc +
  1125  6939 a901004c721f       	+ERROR E_OM
  1126  693f a5308520a5328522   +	+MOV32 a4, a0			; the rest of the program moves up
  1127  6947 18a52065108520a5...	+ADD32 d4, a0
  1128  6954 a01000b7388524c8...	+LDD32 D_PRGEND, a1
  1129  6961 18a5246902008524...	+ADDI32 2, a1
  1130  6970 a5048514a5068516   	+MOV32 d1, d5
  1131  6978 a5248504a5268506   	+MOV32 a1, d1
  1132  6980 38a504e5208504a5...	+SUB32 a0, d1
  1133  698d 20b40c             	jsr moveup
  1134  6990 8056               	bra @moved
  1135                          @shrink:
  1136  6992 a5308524a5328526   	+MOV32 a4, a1			; the rest of the program moves down
  1137  699a 18a52465108524a5...	+ADD32 d4, a1
  1138  69a7 a5308528a532852a   	+MOV32 a4, a2
  1139  69af 18a52865148528a5...	+ADD32 d5, a2
  1140  69bc a01000b7388504c8...	+LDD32 D_PRGEND, d1
  1141  69c9 18a5046902008504...	+ADDI32 2, d1
  1142  69d8 38a504e5248504a5...	+SUB32 a1, d1
  1143  69e5 208c0c             	jsr movedown
  1144                          @moved:
  1145  69e8 688530688532       	+POP32 a4
  1146  69ee 68851868851a       	+POP32 d6
  1147  69f4 688514688516       	+POP32 d5
  1148  69fa 688504688506       	+POP32 d1
  1149  6a00 a01000b7388540c8...	+LDD32 D_PRGEND, t0
  1150  6a0d 18a54065048540a5...	+ADD32 d1, t0
  1151  6a1a a01000a5409738c8...	+STD32 t0, D_PRGEND
  1152                          @copy:
  1153  6a27 a514               	lda d5
  1154  6a29 8730               	sta [a4]
  1155  6a2b 18a53869fa028540...	+LEAD D_CRUNCH-LH, t0		; D_CRUNCH to LH(A4), D6 bytes
  1156  6a3a a518               	lda d6
  1157  6a3c 18                 	clc
  1158  6a3d 690600             	adc #LH
  1159  6a40 8544               	sta t1
  1160  6a42 a00600             	ldy #LH
  1161  6a45 e220               	+A8
  1162  6a47 b740               -	lda [t0],y
  1163  6a49 9730               	sta [a4],y
  1164  6a4b c8                 	iny
  1165  6a4c c444               	cpy t1
  1166  6a4e d0f7               	bne -
  1167  6a50 a518               	lda d6				; LH + an odd length: there's a padding byte
  1168  6a52 4a                 	lsr
  1169  6a53 9004               	bcc +
  1170  6a55 a900               	lda #0
  1171  6a57 9730               	sta [a4],y
  1172  6a59 c220               +	+A16
  1173  6a5b 60                 	rts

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
    12  6a5c 206e6a             	jsr pk_inblk
    13  6a5f a542c91700d005a5...	+CMPI32 BASTOP+1,t0		; ends above BASTOP (the file buffers)?
    14  6a6b b04a               	bcs pk_fc
    15  6a6d 60                 	rts
    16                          
    17                          ; [A1, A1+D4) at or above DEF_LOMEM and not in the block (else Illegal function call).
    18                          ; t0 = A1+D4 afterwards. keeps everything else
    19                          pk_inblk:
    20  6a6e a526c90100d005a5...	+CMPI32 DEF_LOMEM,a1
    21  6a7a 903b               	bcc pk_fc
    22  6a7c 18                 	clc
    23  6a7d a524               	lda a1
    24  6a7f 6510               	adc d4
    25  6a81 8540               	sta t0
    26  6a83 a526               	lda a1+2
    27  6a85 6512               	adc d4+2
    28  6a87 8542               	sta t0+2
    29  6a89 a00800b7388544c8...	+LDD32 D_HIMEM,t1
    30  6a96 e644d002e646       	+INC32 t1			; the block is [LOMEM, HIMEM+1)
    31  6a9c a526c546d004a524...	+CMP32 t1,a1
    32  6aa6 b00e               	bcs @ok				; starts above it
    33  6aa8 a542c53ad004a540...	+CMP32 a6,t0
    34  6ab2 f002               	beq @ok
    35  6ab4 b001               	bcs pk_fc			; ends inside or above its start
    36                          @ok:
    37  6ab6 60                 	rts
    38                          pk_fc:
    39  6ab7 a906004c721f       	+ERROR E_FC
    40                          
    41                          ; A0 = A0 + the word at (A0): the next line
    42                          pk_nxt:
    43  6abd a720               	lda [a0]
    44  6abf 18                 	clc
    45  6ac0 6520               	adc a0
    46  6ac2 8520               	sta a0
    47  6ac4 9002               	bcc @r
    48  6ac6 e622               	inc a0+2
    49                          @r:
    50  6ac8 60                 	rts
    51                          
    52                          ; MLIST address: the program listing (as LIST shows it, each line ending with a line
    53                          ; feed) at address, then a zero byte. Says how long that is, the zero included
    54                          st_mlist:
    55  6ac9 20e683             	jsr evaladdr
    56  6acc a5048524a5068526   	+MOV32 d1,a1
    57  6ad4 20ff6a             	jsr mltlen
    58  6ad7 205c6a             	jsr memrange
    59  6ada d412d410           	+PUSH32 d4
    60  6ade d426d424           	+PUSH32 a1
    61  6ae2 20236b             	jsr mlistto
    62  6ae5 20500e             	jsr pstr
    63  6ae8 4c69737465642000   	!tx "Listed ",0
    64  6af0 688514688516       	+POP32 d5
    65  6af6 688510688512       	+POP32 d4
    66  6afc 4c6b6b             	jmp pk_tail
    67                          
    68                          ; the length of the program's listing as MLIST makes it (every line with its line feed,
    69                          ; then a zero) -> D4. Keeps A1
    70                          mltlen:
    71  6aff a90100             	lda #1
    72  6b02 8510               	sta d4
    73  6b04 6412               	stz d4+2
    74  6b06 20a66b             	jsr pk_first
    75                          @n:
    76  6b09 a720               	lda [a0]
    77  6b0b f015               	beq @ne
    78  6b0d 20aa1a             	jsr linelen
    79  6b10 38                 	sec				; + 1
    80  6b11 a510               	lda d4
    81  6b13 6500               	adc d0
    82  6b15 8510               	sta d4
    83  6b17 a512               	lda d4+2
    84  6b19 6502               	adc d0+2
    85  6b1b 8512               	sta d4+2
    86  6b1d 20bd6a             	jsr pk_nxt
    87  6b20 80e7               	bra @n
    88                          @ne:
    89  6b22 60                 	rts
    90                          
    91                          ; list the program at A1, as LIST shows it, each line ending with a line feed, then a
    92                          ; zero (the room was checked: mltlen). Keeps D4
    93                          mlistto:
    94  6b23 d412d410           	+PUSH32 d4
    95  6b27 a0d007a5249738c8...	+STD32 a1,D_OUTPTR		; putc writes there now
    96  6b34 20a66b             	jsr pk_first
    97                          @l:
    98  6b37 a720               	lda [a0]
    99  6b39 f008               	beq @e
   100  6b3b 207b1b             	jsr listline
   101  6b3e 20bd6a             	jsr pk_nxt
   102  6b41 80f4               	bra @l
   103                          @e:
   104  6b43 a0d007b7388520c8...	+LDD32 D_OUTPTR,a0
   105  6b50 e220               	+A8
   106  6b52 a900               	lda #0
   107  6b54 8720               	sta [a0]
   108  6b56 c220               	+A16
   109  6b58 a0d007a900009738...	+CLRD32 D_OUTPTR		; back on the screen
   110  6b64 688510688512       	+POP32 d4
   111  6b6a 60                 	rts
   112                          
   113                          ; print D4 as pdechex does, then " bytes at $" and D5 in 6 hex digits, a new line
   114                          pk_tail:
   115  6b6b d416d414           	+PUSH32 d5
   116  6b6f a5108504a5128506   	+MOV32 d4,d1
   117  6b77 20a66e             	jsr pdechex
   118  6b7a 20500e             	jsr pstr
   119  6b7d 2062797465732061...	!tx " bytes at $",0
   120  6b89 688504688506       	+POP32 d1
   121  6b8f a90600             	lda #6
   122  6b92 20986b             	jsr pk_hex
   123  6b95 4c330e             	jmp crlf
   124                          
   125                          ; print D1 in hex, at least A digits
   126                          pk_hex:
   127  6b98 8508               	sta d2
   128  6b9a 640a               	stz d2+2
   129  6b9c 64006402           	+CLR32 d0
   130  6ba0 20118f             	jsr hextext
   131  6ba3 4c7f0e             	jmp puts
   132                          
   133                          ; A0 = the first line (D_SIZE(A6))
   134                          pk_first:
   135  6ba6 a90040             	lda #D_SIZE
   136  6ba9 a22000             	ldx #a0
   137                          	; fall into pk_lea
   138                          
   139                          ; the pseudo register at X = A6 + A
   140                          pk_lea:
   141  6bac 18                 	clc
   142  6bad 6538               	adc a6
   143  6baf 9500               	sta 0,x
   144  6bb1 a53a               	lda a6+2
   145  6bb3 690000             	adc #0
   146  6bb6 9502               	sta 2,x
   147  6bb8 60                 	rts
   148                          
   149                          ; INGEST address: the text at address, up to a zero byte, is merged into the program a
   150                          ; line at a time, as if it had been typed: a numbered line goes in (replacing one with
   151                          ; that number), a number on its own deletes that line. Blank lines are skipped; lines
   152                          ; end with a line feed, a carriage return, or both. The variables are cleared afterwards
   153                          st_ingest:
   154  6bb9 20e683             	jsr evaladdr
   155  6bbc a5048528a506852a   	+MOV32 d1,a2
   156  6bc4 a5048520a5068522   	+MOV32 d1,a0			; find the end
   157                          @z:
   158  6bcc a522c92000d005a5...	+CMPI32 X1CEND,a0
   159  6bd8 9003               	bcc @z1
   160  6bda 4cb76a             	jmp pk_fc			; no zero before the end of memory
   161                          @z1:
   162  6bdd a720               	lda [a0]
   163  6bdf e620d002e622       	+INC32 a0
   164  6be5 29ff00             	and #$00ff
   165  6be8 d0e2               	bne @z
   166  6bea a5208510a5228512   	+MOV32 a0,d4
   167  6bf2 38a510e5288510a5...	+SUB32 a2,d4			; its length (with the zero)
   168  6bff a5288524a52a8526   	+MOV32 a2,a1
   169  6c07 206e6a             	jsr pk_inblk			; it mustn't be where the program goes (or in low memory)
   170  6c0a a0d407a5289738c8...	+STD32 a2,D_INGP
   171  6c17 a0d807a900009738...	+CLRD32 D_INGN
   172  6c23 a0dc07a900009738...	+CLRD32 D_INGL
   173                          @line:
   174  6c2f a0dc07             	ldy #D_INGL
   175  6c32 200d6e             	jsr pk_incd
   176  6c35 a0d407b7388528c8...	+LDD32 D_INGP,a2
   177  6c42 20976c             	jsr ingline			; -> A2 at the line's end
   178                          @eol:
   179  6c45 a728               	lda [a2]			; past the line end: CR, LF or CR LF
   180  6c47 29ff00             	and #$00ff
   181  6c4a f02b               	beq @done
   182  6c4c e628d002e62a       	+INC32 a2
   183  6c52 c90d00             	cmp #13
   184  6c55 d010               	bne @nx
   185  6c57 a728               	lda [a2]
   186  6c59 29ff00             	and #$00ff
   187  6c5c c90a00             	cmp #10
   188  6c5f d006               	bne @nx
   189  6c61 e628d002e62a       	+INC32 a2
   190                          @nx:
   191  6c67 a0d407a5289738c8...	+STD32 a2,D_INGP
   192  6c74 4c2f6c             	jmp @line
   193                          @done:
   194  6c77 201c6e             	jsr pk_clr
   195  6c7a 20500e             	jsr pstr
   196  6c7d 496e676573746564...	!tx "Ingested ",0
   197  6c87 a0d807b7388504c8...	+LDD32 D_INGN,d1
   198  6c94 4c2c6e             	jmp pk_lines
   199                          
   200                          ; one line of text at A2 (ending with a zero, a CR or a LF) into the program, as if it
   201                          ; had been typed: a numbered line goes in (replacing one with that number), a number on
   202                          ; its own deletes that line, a blank line is skipped (INGEST, LOADTEXT). -> A2 at the
   203                          ; line's end. The variables are cleared (clear_all). A line without a number: a message
   204                          ; ("Line D_INGL of the text ...") and Syntax error; one too long: Line too long. Changes
   205                          ; A5 and every pseudo register but A6
   206                          ingline:
   207                          @sp:
   208  6c97 a728               	lda [a2]			; leading spaces and tabs
   209  6c99 29ff00             	and #$00ff
   210  6c9c c92000             	cmp #' '
   211  6c9f f005               	beq @sk
   212  6ca1 c90900             	cmp #9
   213  6ca4 d008               	bne @se
   214                          @sk:
   215  6ca6 e628d002e62a       	+INC32 a2
   216  6cac 80e9               	bra @sp
   217                          @se:
   218  6cae c90000             	cmp #0
   219  6cb1 d001               	bne @s1
   220  6cb3 60                 	rts
   221                          @s1:
   222  6cb4 c90d00             	cmp #13
   223  6cb7 f005               	beq @e1				; a blank line
   224  6cb9 c90a00             	cmp #10
   225  6cbc d001               	bne @s2
   226                          @e1:
   227  6cbe 60                 	rts
   228                          @s2:
   229                          	; the line, up to its end, into a temporary copy (tabs made spaces)
   230  6cbf a00000             	ldy #0
   231                          @ll:
   232  6cc2 b728               	lda [a2],y
   233  6cc4 29ff00             	and #$00ff
   234  6cc7 f013               	beq @le
   235  6cc9 c90d00             	cmp #13
   236  6ccc f00e               	beq @le
   237  6cce c90a00             	cmp #10
   238  6cd1 f009               	beq @le
   239  6cd3 c8                 	iny
   240  6cd4 d0ec               	bne @ll				; (65536 or more: too long)
   241                          @ls:
   242  6cd6 a914004c721f       	+ERROR E_LL
   243                          @le:
   244  6cdc c0ffff             	cpy #$ffff
   245  6cdf f0f5               	beq @ls				; (with the zero, more than 65535)
   246  6ce1 840c               	sty d3
   247  6ce3 640e               	stz d3+2
   248  6ce5 c8                 	iny
   249  6ce6 8400               	sty d0
   250  6ce8 6402               	stz d0+2
   251  6cea d42ad428           	+PUSH32 a2
   252  6cee d40ed40c           	+PUSH32 d3
   253  6cf2 201d7f             	jsr talloc			; -> A0
   254  6cf5 68850c68850e       	+POP32 d3
   255  6cfb 68852868852a       	+POP32 a2
   256  6d01 a5208534a5228536   	+MOV32 a0,a5
   257  6d09 a00000             	ldy #0
   258  6d0c e220               	+A8
   259                          @cl:
   260  6d0e c40c               	cpy d3
   261  6d10 f00d               	beq @ce
   262  6d12 b728               	lda [a2],y
   263  6d14 c909               	cmp #9
   264  6d16 d002               	bne @cs
   265  6d18 a920               	lda #' '
   266                          @cs:
   267  6d1a 9720               	sta [a0],y
   268  6d1c c8                 	iny
   269  6d1d 80ef               	bra @cl
   270                          @ce:
   271  6d1f a900               	lda #0
   272  6d21 9720               	sta [a0],y
   273  6d23 c220               	+A16
   274  6d25 18a528650c8528a5...	+ADD32 d3,a2
   275  6d32 a0d407a5289738c8...	+STD32 a2,D_INGP		; (at the end of this line)
   276  6d3f a73429ff00         	+GETC a5
   277  6d44 8500               	sta d0
   278  6d46 6402               	stz d0+2
   279  6d48 203310             	jsr isdigit
   280  6d4b 9003               	bcc @dg
   281  6d4d 4cb46d             	jmp @nonum
   282                          @dg:
   283                          	; the same as a line typed in
   284  6d50 20b505             	jsr linenum
   285  6d53 a500851ca502851e   	+MOV32 d0,d7
   286  6d5b 20da0f             	jsr skipsp
   287  6d5e a90003             	lda #D_CRUNCH
   288  6d61 a22400             	ldx #a1
   289  6d64 20ac6b             	jsr pk_lea
   290  6d67 205411             	jsr crunch
   291  6d6a a5248518a526851a   	+MOV32 a1,d6
   292  6d72 a90003             	lda #D_CRUNCH
   293  6d75 a22000             	ldx #a0
   294  6d78 20ac6b             	jsr pk_lea
   295  6d7b 38a518e5208518a5...	+SUB32 a0,d6
   296  6d88 a51ac90000d005a5...	+CMPI32 1,d6
   297  6d94 d004               	bne @ins
   298  6d96 6418641a           	+CLR32 d6			; just a number: delete that line
   299                          @ins:
   300  6d9a 20710b             	jsr edit_line
   301  6d9d 200c0d             	jsr clear_all
   302  6da0 a0d807             	ldy #D_INGN
   303  6da3 200d6e             	jsr pk_incd
   304  6da6 a0d407b7388528c8...	+LDD32 D_INGP,a2
   305  6db3 60                 	rts
   306                          @nonum:
   307  6db4 201c6e             	jsr pk_clr
   308  6db7 20500e             	jsr pstr
   309  6dba 4c696e652000       	!tx "Line ",0
   310  6dc0 64006402           	+CLR32 d0
   311  6dc4 a0dc07b7388504c8...	+LDD32 D_INGL,d1
   312  6dd1 20290f             	jsr pint
   313  6dd4 20500e             	jsr pstr
   314  6dd7 206f662074686520...	!tx " of the text has no line number: ",0
   315  6df9 a5348520a5368522   	+MOV32 a5,a0
   316  6e01 207f0e             	jsr puts
   317  6e04 20330e             	jsr crlf
   318  6e07 a900004c721f       	+ERROR E_SN
   319                          
   320                          ; the long at D_x(A6) (Y = x) plus one
   321                          pk_incd:
   322  6e0d b738               	lda [a6],y
   323  6e0f 1a                 	inc
   324  6e10 9738               	sta [a6],y
   325  6e12 d007               	bne @r
   326  6e14 c8                 	iny
   327  6e15 c8                 	iny
   328  6e16 b738               	lda [a6],y
   329  6e18 1a                 	inc
   330  6e19 9738               	sta [a6],y
   331                          @r:
   332  6e1b 60                 	rts
   333                          
   334                          ; the program has changed: clear the variables, can't CONTinue
   335                          pk_clr:
   336  6e1c 200c0d             	jsr clear_all
   337  6e1f a04000a900009738...	+CLRD32 D_CONTPTR
   338  6e2b 60                 	rts
   339                          
   340                          ; print D1 (unsigned), then " lines", a new line, and back to Ready
   341                          pk_lines:
   342  6e2c 64006402           	+CLR32 d0
   343  6e30 20290f             	jsr pint
   344  6e33 20500e             	jsr pstr
   345  6e36 206c696e65730d00   	!tx " lines",13,0
   346  6e3e 4c9104             	jmp ready			; (the program has changed: anything running stops)
   347                          
   348                          ; ---------------------------------------------------------------- PACK, UNPACK
   349                          
   350                          ; a big endian long at A0 (any address) -> D0, A0 after it
   351                          getlong:
   352  6e41 a00200             	ldy #2
   353  6e44 b720               	lda [a0],y
   354  6e46 eb                 	xba
   355  6e47 8500               	sta d0
   356  6e49 a720               	lda [a0]
   357  6e4b eb                 	xba
   358  6e4c 8502               	sta d0+2
   359  6e4e 18a5206904008520...	+ADDI32 4,a0
   360  6e5d 60                 	rts
   361                          ; D0 as a big endian long at A1 (any address), A1 after it. keeps D0
   362                          putlong:
   363  6e5e a502               	lda d0+2
   364  6e60 eb                 	xba
   365  6e61 8724               	sta [a1]
   366  6e63 a00200             	ldy #2
   367  6e66 a500               	lda d0
   368  6e68 eb                 	xba
   369  6e69 9724               	sta [a1],y
   370  6e6b 18a5246904008524...	+ADDI32 4,a1
   371  6e7a 60                 	rts
   372                          
   373                          ; the sum of D1 bytes at A0 -> D0 (a byte sum: the same whichever way round the words
   374                          ; and longs are). changes A0, D1
   375                          cksum:
   376  6e7b 64006402           	+CLR32 d0
   377  6e7f a00000             	ldy #0
   378                          @l:
   379  6e82 a5040506           	+TST32 d1
   380  6e86 f01d               	beq @r
   381  6e88 b720               	lda [a0],y
   382  6e8a 29ff00             	and #$00ff
   383  6e8d 18                 	clc
   384  6e8e 6500               	adc d0
   385  6e90 8500               	sta d0
   386  6e92 9002               	bcc @n
   387  6e94 e602               	inc d0+2
   388                          @n:
   389  6e96 c8                 	iny
   390  6e97 d002               	bne @d
   391  6e99 e622               	inc a0+2			; on to the next 64K
   392                          @d:
   393  6e9b a504d002c606c604   	+DEC32 d1
   394  6ea3 80dd               	bra @l
   395                          @r:
   396  6ea5 60                 	rts
   397                          
   398                          ; print D1 as decimal, then " ($hex)"
   399                          pdechex:
   400  6ea6 d406d404           	+PUSH32 d1
   401  6eaa 64006402           	+CLR32 d0
   402  6eae 20290f             	jsr pint
   403  6eb1 20500e             	jsr pstr
   404  6eb4 20282400           	!tx " ($",0
   405  6eb8 688504688506       	+POP32 d1
   406  6ebe a90100             	lda #1
   407  6ec1 20986b             	jsr pk_hex
   408  6ec4 a92900             	lda #')'
   409  6ec7 8500               	sta d0
   410  6ec9 4c960d             	jmp putc
   411                          
   412                          ; one line header from A0 to A1 with its words and long the other way round (A0 = A1
   413                          ; is fine): little endian <-> big endian. -> X = the length word as it was at A0, A =
   414                          ; that word swapped
   415                          pk_swl:
   416  6ecc a00400             	ldy #4
   417  6ecf b720               	lda [a0],y
   418  6ed1 eb                 	xba
   419  6ed2 48                 	pha
   420  6ed3 a00200             	ldy #2
   421  6ed6 b720               	lda [a0],y
   422  6ed8 eb                 	xba
   423  6ed9 a00400             	ldy #4
   424  6edc 9724               	sta [a1],y			; (the high and low words change places too)
   425  6ede 68                 	pla
   426  6edf a00200             	ldy #2
   427  6ee2 9724               	sta [a1],y
   428  6ee4 a720               	lda [a0]
   429  6ee6 aa                 	tax
   430  6ee7 eb                 	xba
   431  6ee8 8724               	sta [a1]
   432  6eea 60                 	rts
   433                          
   434                          ; the line headers from A0 to A1 (the text is already there), up to the zero word.
   435                          ; Carry set: A0 is little endian (PACK); clear: A0 is big endian (UNPACK). A0 ends at
   436                          ; the zero word
   437                          pk_conv:
   438  6eeb 08                 	php
   439                          @l:
   440  6eec a720               	lda [a0]
   441  6eee f01e               	beq @d
   442  6ef0 20cc6e             	jsr pk_swl
   443  6ef3 28                 	plp
   444  6ef4 08                 	php
   445  6ef5 9001               	bcc @a
   446  6ef7 8a                 	txa
   447                          @a:
   448  6ef8 48                 	pha
   449  6ef9 18                 	clc
   450  6efa 6520               	adc a0
   451  6efc 8520               	sta a0
   452  6efe 9002               	bcc @b
   453  6f00 e622               	inc a0+2
   454                          @b:
   455  6f02 68                 	pla
   456  6f03 18                 	clc
   457  6f04 6524               	adc a1
   458  6f06 8524               	sta a1
   459  6f08 90e2               	bcc @l
   460  6f0a e626               	inc a1+2
   461  6f0c 80de               	bra @l
   462                          @d:
   463  6f0e 28                 	plp
   464  6f0f 60                 	rts
   465                          
   466                          ; PACK address: the program, packed (see PACKVER) at address
   467                          st_pack:
   468  6f10 20e683             	jsr evaladdr
   469  6f13 a5048524a5068526   	+MOV32 d1,a1			; where
   470  6f1b 20446f             	jsr pklen
   471                          	; it has to be in RAM, not in the stack's low memory, not in BASIC's own block
   472  6f1e 205c6a             	jsr memrange
   473  6f21 d426d424           	+PUSH32 a1
   474  6f25 20856f             	jsr packto
   475  6f28 688514688516       	+POP32 d5
   476  6f2e 20500e             	jsr pstr
   477  6f31 5061636b65642000   	!tx "Packed ",0
   478  6f39 4c6b6b             	jmp pk_tail
   479                          pk_sig:
   480  6f3c 494d4c4250524f47   	!tx "IMLBPROG"
   481                          
   482                          ; D3.L = the program's lines' length (with the zero word), D4.L = the length of a pack of
   483                          ; them. Keeps the rest
   484                          pklen:
   485  6f44 a01000b738850cc8...	+LDD32 D_PRGEND,d3
   486  6f51 18a50c6902c0850c...	+ADDI32 2-D_SIZE,d3
   487  6f60 38a50ce538850ca5...	+SUB32 a6,d3
   488  6f6d a50c8510a50e8512   	+MOV32 d3,d4
   489  6f75 18a5106914008510...	+ADDI32 PK_HDR,d4
   490  6f84 60                 	rts
   491                          
   492                          ; pack the program (D3 from pklen) at A1: the header, then the lines, their headers big
   493                          ; endian as the 68000 has them. Keeps D3-D7/A2-A6
   494                          packto:
   495  6f85 d426d424           	+PUSH32 a1
   496  6f89 a00600             	ldy #6
   497                          @s:
   498  6f8c b93c6f             	lda pk_sig,y
   499  6f8f 9724               	sta [a1],y
   500  6f91 88                 	dey
   501  6f92 88                 	dey
   502  6f93 10f7               	bpl @s
   503  6f95 18a5246908008524...	+ADDI32 8,a1
   504  6fa4 a904008500a90000...	+LDI32 PACKVER,d0
   505  6fae 205e6e             	jsr putlong
   506  6fb1 a50c8500a50e8502   	+MOV32 d3,d0
   507  6fb9 205e6e             	jsr putlong
   508  6fbc 20a66b             	jsr pk_first
   509  6fbf a50c8504a50e8506   	+MOV32 d3,d1
   510  6fc7 207b6e             	jsr cksum
   511  6fca 205e6e             	jsr putlong
   512  6fcd 20a66b             	jsr pk_first			; the lines
   513  6fd0 a50c8500a50e8502   	+MOV32 d3,d0
   514  6fd8 205d7f             	jsr copyb
   515                          	; their headers big endian, as the 68000 has them
   516  6fdb a301               	lda 1,s
   517  6fdd 8524               	sta a1
   518  6fdf a303               	lda 3,s
   519  6fe1 8526               	sta a1+2
   520  6fe3 18a5246914008524...	+ADDI32 PK_HDR,a1
   521  6ff2 20a66b             	jsr pk_first
   522  6ff5 38                 	sec
   523  6ff6 20eb6e             	jsr pk_conv
   524  6ff9 68                 	pla
   525  6ffa 68                 	pla
   526  6ffb 60                 	rts
   527                          
   528                          ; UNPACK address: replace the program with the one packed at address (the variables
   529                          ; are cleared). Everything is checked before the program is touched
   530                          st_unpack:
   531  6ffc 20e683             	jsr evaladdr
   532  6fff a5048528a506852a   	+MOV32 d1,a2			; the pack
   533  7007 a90000851ca92000...	+LDI32 X1CEND,d7		; (it can be anywhere in memory)
   534  7011 202c70             	jsr unpackfrom
   535  7014 20500e             	jsr pstr
   536  7017 556e7061636b6564...	!tx "Unpacked ",0
   537  7021 a5148504a5168506   	+MOV32 d5,d1
   538  7029 4c2c6e             	jmp pk_lines
   539                          
   540                          ; replace the program with the pack at A2, which can't go past D7 (the variables are
   541                          ; cleared, the files closed) -> D5.L = the lines. Everything is checked before the program
   542                          ; is touched: Not a packed program, Packed by another BASIC version, Out of memory
   543                          unpackfrom:
   544  702c a5288500a52a8502   	+MOV32 a2,d0
   545  7034 18a5006914008500...	+ADDI32 PK_HDR,d0
   546  7043 a502c51ed004a500...	+CMP32 d7,d0
   547  704d f002               	beq +
   548  704f b044               	bcs @np
   549                          +
   550  7051 a00600             	ldy #6
   551                          @s:
   552  7054 b728               	lda [a2],y
   553  7056 d93c6f             	cmp pk_sig,y
   554  7059 d03a               	bne @np
   555  705b 88                 	dey
   556  705c 88                 	dey
   557  705d 10f5               	bpl @s
   558  705f a5288520a52a8522   	+MOV32 a2,a0
   559  7067 18a5206908008520...	+ADDI32 8,a0
   560  7076 20416e             	jsr getlong
   561  7079 a500d002c602c600   	+DEC32 d0			; (1 or 2)
   562  7081 a502c90000d005a5...	+CMPI32 PACKVER,d0
   563  708d 9012               	bcc @v
   564  708f a91f004c721f       	+ERROR E_PV
   565                          @np:
   566  7095 a91e004c721f       	+ERROR E_NP
   567                          @om:
   568  709b a901004c721f       	+ERROR E_OM
   569                          @v:
   570  70a1 20416e             	jsr getlong
   571  70a4 a500850ca502850e   	+MOV32 d0,d3			; the lines' length
   572  70ac 20416e             	jsr getlong
   573  70af a5008510a5028512   	+MOV32 d0,d4			; their checksum
   574                          	; a sensible length that fits (with room to spare) in this block
   575  70b7 a50ec90000d005a5...	+CMPI32 2,d3			; (2: an empty program, just the zero word)
   576  70c3 90d0               	bcc @np
   577  70c5 a50c               	lda d3
   578  70c7 4a                 	lsr
   579  70c8 b0cb               	bcs @np
   580  70ca a5288500a52a8502   	+MOV32 a2,d0
   581  70d2 18a5006914008500...	+ADDI32 PK_HDR,d0
   582  70e1 18a500650c8500a5...	+ADD32 d3,d0
   583  70ee a502c51ed004a500...	+CMP32 d7,d0
   584  70f8 f002               	beq +
   585  70fa b099               	bcs @np
   586                          +
   587  70fc a90044             	lda #D_SIZE+1024
   588  70ff a22000             	ldx #a0
   589  7102 20ac6b             	jsr pk_lea
   590  7105 18a520650c8520a5...	+ADD32 d3,a0
   591  7112 a00c00b7388540c8...	+LDD32 D_MEMTOP,t0
   592  711f a522c542d004a520...	+CMP32 t0,a0
   593  7129 9003               	bcc @o1
   594  712b 4c9b70             	jmp @om
   595                          @o1:
   596  712e 205e72             	jsr pk_pkl			; A0 = the pack's lines
   597  7131 a50c8504a50e8506   	+MOV32 d3,d1
   598  7139 207b6e             	jsr cksum
   599  713c a502c512d004a500...	+CMP32 d4,d0
   600  7146 f003               	beq @c1
   601  7148 4c9570             	jmp @np
   602                          @c1:
   603                          	; the lines: each one's length is even and big enough, the numbers go up, the
   604                          	; text ends with a zero, and the zero word comes right at the end
   605  714b 205e72             	jsr pk_pkl			; this line
   606  714e a520852ca522852e   	+MOV32 a0,a3
   607  7156 18a52c650c852ca5...	+ADD32 d3,a3
   608  7163 38a52ce90200852c...	+SUBI32 2,a3			; where the zero word has to be
   609  7172 64146416           	+CLR32 d5			; lines
   610  7176 6418641a           	+CLR32 d6			; the next number has to be at least this
   611                          @ln:
   612  717a a720               	lda [a0]			; the length (big endian)
   613  717c eb                 	xba
   614  717d 8500               	sta d0
   615  717f 6402               	stz d0+2
   616  7181 a500               	lda d0				; (xba sets Z from 8 bits only)
   617  7183 d003               	bne @nz
   618  7185 4c1172             	jmp @end
   619                          @nz:
   620  7188 4a                 	lsr
   621  7189 b072               	bcs @np2
   622  718b a500               	lda d0
   623  718d c90700             	cmp #LH+1
   624  7190 906b               	bcc @np2
   625  7192 a5208524a5228526   	+MOV32 a0,a1
   626  719a 18a52465008524a5...	+ADD32 d0,a1			; the next line
   627  71a7 a526c52ed004a524...	+CMP32 a3,a1
   628  71b1 f002               	beq @in
   629  71b3 b048               	bcs @np2
   630                          @in:
   631  71b5 a00200             	ldy #2				; the number (big endian)
   632  71b8 b720               	lda [a0],y
   633  71ba eb                 	xba
   634  71bb 8506               	sta d1+2
   635  71bd a00400             	ldy #4
   636  71c0 b720               	lda [a0],y
   637  71c2 eb                 	xba
   638  71c3 8504               	sta d1
   639  71c5 a506c9ffffd005a5...	+CMPI32 DIRECT,d1
   640  71d1 b02a               	bcs @np2
   641  71d3 a506c51ad004a504...	+CMP32 d6,d1
   642  71dd 901e               	bcc @np2
   643  71df a5048518a506851a   	+MOV32 d1,d6
   644  71e7 e618d002e61a       	+INC32 d6
   645  71ed a400               	ldy d0				; the text's zero (or the padding after it)
   646  71ef 88                 	dey
   647  71f0 88                 	dey
   648  71f1 b720               	lda [a0],y
   649  71f3 8900ff             	bit #$ff00
   650  71f6 f008               	beq @zok
   651  71f8 89ff00             	bit #$00ff
   652  71fb f003               	beq @zok
   653                          @np2:
   654  71fd 4c9570             	jmp @np
   655                          @zok:
   656  7200 e614d002e616       	+INC32 d5
   657  7206 a5248520a5268522   	+MOV32 a1,a0
   658  720e 4c7a71             	jmp @ln
   659                          @end:
   660  7211 a522c52ed004a520...	+CMP32 a3,a0
   661  721b d0e0               	bne @np2
   662                          	; all good: in it goes
   663  721d d416d414           	+PUSH32 d5
   664  7221 205e72             	jsr pk_pkl
   665  7224 a90040             	lda #D_SIZE
   666  7227 a22400             	ldx #a1
   667  722a 20ac6b             	jsr pk_lea
   668  722d a50c8500a50e8502   	+MOV32 d3,d0
   669  7235 20715c             	jsr movebytes
   670  7238 20a66b             	jsr pk_first			; the headers little endian
   671  723b a5208524a5228526   	+MOV32 a0,a1
   672  7243 18                 	clc
   673  7244 20eb6e             	jsr pk_conv
   674  7247 a01000a5209738c8...	+STD32 a0,D_PRGEND		; (the zero word)
   675  7254 201c6e             	jsr pk_clr
   676  7257 688514688516       	+POP32 d5
   677  725d 60                 	rts
   678                          
   679                          ; A0 = the pack's lines (A2 + PK_HDR)
   680                          pk_pkl:
   681  725e a5288520a52a8522   	+MOV32 a2,a0
   682  7266 18a5206914008520...	+ADDI32 PK_HDR,a0
   683  7275 60                 	rts
   684                          
   685                          ; ---------------------------------------------------------------- big ellipses
   686                          
   687                          ; FACC (or FARG) = ((the long at X) op (the long at Y)) / 2, op: carry clear +, set -;
   688                          ; then stored at D_xxx(A6), A = xxx
   689                          pk_eh:
   690  7276 48                 	pha
   691  7277 08                 	php
   692  7278 5a                 	phy
   693  7279 209d72             	jsr pk_ldx
   694  727c 208875             	jsr bf_ldi
   695  727f fa                 	plx
   696  7280 209d72             	jsr pk_ldx
   697  7283 208d75             	jsr bf_argi
   698  7286 a20400             	ldx #FP_ADD-FP_INIT
   699  7289 28                 	plp
   700  728a 9001               	bcc @a
   701  728c e8                 	inx				; FP_SUB
   702                          @a:
   703  728d 20dd75             	jsr pk_fx
   704  7290 20d175             	jsr bf_half
   705  7293 68                 	pla
   706  7294 a22c00             	ldx #a3
   707  7297 20ac6b             	jsr pk_lea
   708  729a 4cb975             	jmp bf_st
   709                          
   710                          ; D1 = the pseudo register at X
   711                          pk_ldx:
   712  729d b500               	lda 0,x
   713  729f 8504               	sta d1
   714  72a1 b502               	lda 2,x
   715  72a3 8506               	sta d1+2
   716  72a5 60                 	rts
   717                          
   718                          ; A1-A4 = the four D_E.. addresses from pk_etab+Y (Y = 0 rows, 8 columns)
   719                          pk_ld4:
   720  72a6 a22400             	ldx #a1
   721                          @l:
   722  72a9 b9bb72             	lda pk_etab,y
   723  72ac 20ac6b             	jsr pk_lea
   724  72af c8                 	iny
   725  72b0 c8                 	iny
   726  72b1 e8                 	inx
   727  72b2 e8                 	inx
   728  72b3 e8                 	inx
   729  72b4 e8                 	inx
   730  72b5 e03400             	cpx #a1+16
   731  72b8 d0ef               	bne @l
   732  72ba 60                 	rts
   733                          pk_etab:
   734  72bb a007b8079407ac07   	!word D_ECY, D_EB, D_ECX, D_EA	; rows
   735  72c3 9407ac07a007b807   	!word D_ECX, D_EA, D_ECY, D_EB	; columns
   736                          
   737                          ; is the loop over: the pseudo register at X (not negative) >= A (the screen size), or
   738                          ; greater than D0 (signed)? carry set if so
   739                          pk_lim:
   740  72cb 8540               	sta t0
   741  72cd b502               	lda 2,x
   742  72cf d016               	bne @y
   743  72d1 b500               	lda 0,x
   744  72d3 c540               	cmp t0
   745  72d5 b010               	bcs @y
   746  72d7 38                 	sec
   747  72d8 a500               	lda d0
   748  72da f500               	sbc 0,x
   749  72dc a502               	lda d0+2
   750  72de f502               	sbc 2,x
   751  72e0 5003               	bvc @v
   752  72e2 490080             	eor #$8000
   753                          @v:
   754  72e5 0a                 	asl				; carry = the sign of D0 - it
   755  72e6 60                 	rts
   756                          @y:
   757  72e7 38                 	sec
   758  72e8 60                 	rts
   759                          
   760                          ; an ellipse in the rectangle D2-D5 (in order) more than 512 pixels across: worked out a
   761                          ; row (and, for the outline, a column) at a time on the screen, with floats. D6 = fill
   762                          ; (stack, after the pushes: D2 at 1,s, D3 5, D4 9, D5 13, D6 17, D7 21)
   763                          bigellipse:
   764  72e9 a50ac512d004a508...	+CMP32 d4,d2
   765  72f3 d003               	bne @w
   766  72f5 4c0d49             	jmp dline			; no width: a line (D4 = D2 already)
   767                          @w:
   768  72f8 a50ec516d004a50c...	+CMP32 d5,d3
   769  7302 d003               	bne @h
   770  7304 4c6148             	jmp hline			; no height
   771                          @h:
   772  7307 d41ed41c           	+PUSH32 d7
   773  730b d41ad418           	+PUSH32 d6
   774  730f d416d414           	+PUSH32 d5
   775  7313 d412d410           	+PUSH32 d4
   776  7317 d40ed40c           	+PUSH32 d3
   777  731b d40ad408           	+PUSH32 d2
   778                          	; the middle and the half sizes
   779  731f a20800             	ldx #d2
   780  7322 a01000             	ldy #d4
   781  7325 a99407             	lda #D_ECX
   782  7328 18                 	clc
   783  7329 207672             	jsr pk_eh
   784  732c a21000             	ldx #d4
   785  732f a00800             	ldy #d2
   786  7332 a9ac07             	lda #D_EA
   787  7335 38                 	sec
   788  7336 207672             	jsr pk_eh
   789  7339 a20c00             	ldx #d3
   790  733c a01400             	ldy #d5
   791  733f a9a007             	lda #D_ECY
   792  7342 18                 	clc
   793  7343 207672             	jsr pk_eh
   794  7346 a21400             	ldx #d5
   795  7349 a00c00             	ldy #d3
   796  734c a9b807             	lda #D_EB
   797  734f 38                 	sec
   798  7350 207672             	jsr pk_eh
   799                          	; the rows on the screen: x = middle +- a * sqrt(1 - ((y - middle) / b)^2)
   800  7353 a305               	lda 5,s
   801  7355 850c               	sta d3
   802  7357 a307               	lda 7,s
   803  7359 850e               	sta d3+2
   804  735b 1004               	bpl @rl
   805  735d 640c640e           	+CLR32 d3
   806                          @rl:
   807  7361 a30d               	lda 13,s
   808  7363 8500               	sta d0
   809  7365 a30f               	lda 15,s
   810  7367 8502               	sta d0+2
   811  7369 a0e601b738         	+LDD D_GH
   812  736e a20c00             	ldx #d3
   813  7371 20cb72             	jsr pk_lim
   814  7374 b044               	bcs @rd
   815  7376 a50c8504a50e8506   	+MOV32 d3,d1
   816  737e a00000             	ldy #0
   817  7381 20a672             	jsr pk_ld4
   818  7384 205374             	jsr bf_span			; -> D2, D4 (or N set: no span)
   819  7387 3029               	bmi @rn
   820  7389 a315               	lda 21,s			; the color
   821  738b 851c               	sta d7
   822  738d a317               	lda 23,s
   823  738f 851e               	sta d7+2
   824  7391 a311               	lda 17,s			; fill?
   825  7393 0313               	ora 19,s
   826  7395 d018               	bne @rf
   827  7397 20cc47             	jsr pset
   828  739a a508               	lda d2				; exg d2,d4
   829  739c a610               	ldx d4
   830  739e 8510               	sta d4
   831  73a0 8608               	stx d2
   832  73a2 a50a               	lda d2+2
   833  73a4 a612               	ldx d4+2
   834  73a6 8512               	sta d4+2
   835  73a8 860a               	stx d2+2
   836  73aa 20cc47             	jsr pset
   837  73ad 8003               	bra @rn
   838                          @rf:
   839  73af 206148             	jsr hline
   840                          @rn:
   841  73b2 e60cd002e60e       	+INC32 d3
   842  73b8 80a7               	bra @rl
   843                          @rd:
   844  73ba a311               	lda 17,s
   845  73bc 0313               	ora 19,s
   846  73be d06e               	bne @done
   847                          	; the outline needs the columns too (where it's steep, rows leave gaps)
   848  73c0 a301               	lda 1,s
   849  73c2 8508               	sta d2
   850  73c4 a303               	lda 3,s
   851  73c6 850a               	sta d2+2
   852  73c8 1004               	bpl @cl
   853  73ca 6408640a           	+CLR32 d2
   854                          @cl:
   855  73ce a309               	lda 9,s
   856  73d0 8500               	sta d0
   857  73d2 a30b               	lda 11,s
   858  73d4 8502               	sta d0+2
   859  73d6 a0e401b738         	+LDD D_GW
   860  73db a20800             	ldx #d2
   861  73de 20cb72             	jsr pk_lim
   862  73e1 b04b               	bcs @done
   863  73e3 a5088504a50a8506   	+MOV32 d2,d1
   864  73eb d40ad408           	+PUSH32 d2
   865  73ef a00800             	ldy #8
   866  73f2 20a672             	jsr pk_ld4
   867  73f5 205374             	jsr bf_span			; -> D2, D4: the top and bottom
   868  73f8 3026               	bmi @cn
   869  73fa a508850ca50a850e   	+MOV32 d2,d3
   870  7402 a301               	lda 1,s
   871  7404 8508               	sta d2
   872  7406 a303               	lda 3,s
   873  7408 850a               	sta d2+2
   874  740a a319               	lda 25,s
   875  740c 851c               	sta d7
   876  740e a31b               	lda 27,s
   877  7410 851e               	sta d7+2
   878  7412 20cc47             	jsr pset
   879  7415 a510850ca512850e   	+MOV32 d4,d3
   880  741d 20cc47             	jsr pset
   881                          @cn:
   882  7420 68850868850a       	+POP32 d2
   883  7426 e608d002e60a       	+INC32 d2
   884  742c 80a0               	bra @cl
   885                          @done:
   886  742e 68850868850a       	+POP32 d2
   887  7434 68850c68850e       	+POP32 d3
   888  743a 688510688512       	+POP32 d4
   889  7440 688514688516       	+POP32 d5
   890  7446 68851868851a       	+POP32 d6
   891  744c 68851c68851e       	+POP32 d7
   892  7452 60                 	rts
   893                          
   894                          ; for row (or column) D1 of an ellipse with middle (A1) and half size (A2) that way,
   895                          ; and middle (A3) and half size (A4) the other way: the two ends of the span across it
   896                          ; -> D2, D4 (clamped to -1..32767). N set (D0 = -1) if it doesn't reach that row. keeps
   897                          ; D3, D5-D7, A1-A4
   898                          bf_span:
   899  7453 d42ed42c           	+PUSH32 a3			; the other middle
   900  7457 208875             	jsr bf_ldi			; ((D1 - middle) / half) ^ 2
   901  745a a5248520a5268522   	+MOV32 a1,a0
   902  7462 20a175             	jsr bf_arg
   903  7465 a20500             	ldx #FP_SUB-FP_INIT
   904  7468 20dd75             	jsr pk_fx
   905  746b a5288520a52a8522   	+MOV32 a2,a0
   906  7473 20a175             	jsr bf_arg
   907  7476 a20300             	ldx #FP_DIV-FP_INIT
   908  7479 20dd75             	jsr pk_fx
   909  747c a9e0fc8520a91b00...	+LDI32 FPACC,a0
   910  7486 20a175             	jsr bf_arg
   911  7489 a20200             	ldx #FP_MUL-FP_INIT
   912  748c 20dd75             	jsr pk_fx
   913  748f 206975             	jsr pk_stet
   914  7492 a92100             	lda #X+1			; 1 - that
   915  7495 a20000             	ldx #0
   916  7498 20e075             	jsr pk_fv
   917  749b 207475             	jsr pk_aret
   918  749e a20500             	ldx #FP_SUB-FP_INIT
   919  74a1 20dd75             	jsr pk_fx
   920  74a4 a21300             	ldx #FP_CLASS-FP_INIT
   921  74a7 20dd75             	jsr pk_fx
   922  74aa e220               	+A8
   923  74ac afbffc1b           	lda FPCOND
   924  74b0 c220               	+A16
   925  74b2 290200             	and #2
   926  74b5 d047               	bne @none			; negative: the ellipse doesn't reach this far
   927  74b7 a92100             	lda #X+1			; sqrt * the other half: how far either side
   928  74ba a21200             	ldx #FP_FUNC-FP_INIT
   929  74bd 20e075             	jsr pk_fv
   930  74c0 a5308520a5328522   	+MOV32 a4,a0
   931  74c8 20a175             	jsr bf_arg
   932  74cb a20200             	ldx #FP_MUL-FP_INIT
   933  74ce 20dd75             	jsr pk_fx
   934  74d1 206975             	jsr pk_stet
   935  74d4 a20500             	ldx #FP_SUB-FP_INIT		; other middle - that
   936  74d7 201275             	jsr pk_end
   937  74da a5048508a506850a   	+MOV32 d1,d2
   938  74e2 a20400             	ldx #FP_ADD-FP_INIT		; other middle + that
   939  74e5 201275             	jsr pk_end
   940  74e8 a5048510a5068512   	+MOV32 d1,d4
   941  74f0 68852c68852e       	+POP32 a3
   942  74f6 64006402           	+CLR32 d0
   943  74fa a90000             	lda #0
   944  74fd 60                 	rts
   945                          @none:
   946  74fe 68852c68852e       	+POP32 a3
   947  7504 a9ffff8500a9ffff...	+LDI32 -1,d0
   948  750e a9ffff             	lda #$ffff
   949  7511 60                 	rts
   950                          
   951                          ; (bf_span) FACC = the other middle (pushed by bf_span) op D_ET (X = op) -> D1
   952                          pk_end:
   953  7512 da                 	phx
   954  7513 a305               	lda 5,s
   955  7515 8520               	sta a0
   956  7517 a307               	lda 7,s
   957  7519 8522               	sta a0+2
   958  751b a9e0fc852ca91b00...	+LDI32 FPACC,a3
   959  7525 20cb77             	jsr fcopy
   960  7528 207475             	jsr pk_aret
   961  752b fa                 	plx
   962  752c 20dd75             	jsr pk_fx
   963                          	; fall into bf_int
   964                          
   965                          ; FACC rounded -> D1, clamped to -1..32767 (off the screen either way)
   966                          bf_int:
   967  752f a92700             	lda #X+7
   968  7532 a21200             	ldx #FP_FUNC-FP_INIT
   969  7535 20e075             	jsr pk_fv
   970  7538 a21400             	ldx #FP_ISAVEC-FP_INIT
   971  753b 20dd75             	jsr pk_fx
   972  753e 206478             	jsr rdfpint
   973  7541 a502               	lda d0+2
   974  7543 300e               	bmi @neg
   975  7545 0500               	ora d0
   976  7547 0506               	ora d1+2
   977  7549 d013               	bne @big
   978  754b a504               	lda d1
   979  754d c90080             	cmp #32768
   980  7550 b00c               	bcs @big
   981  7552 60                 	rts
   982                          @neg:
   983  7553 a9ffff8504a9ffff...	+LDI32 -1,d1
   984  755d 60                 	rts
   985                          @big:
   986  755e a9ff7f8504a90000...	+LDI32 32767,d1
   987  7568 60                 	rts
   988                          
   989                          ; D_ET(A6) = FACC; FARG = D_ET(A6)
   990                          pk_stet:
   991  7569 a9c407             	lda #D_ET
   992  756c a22c00             	ldx #a3
   993  756f 20ac6b             	jsr pk_lea
   994  7572 8045               	bra bf_st
   995                          pk_aret:
   996  7574 a9c407             	lda #D_ET
   997  7577 a22000             	ldx #a0
   998  757a 20ac6b             	jsr pk_lea
   999  757d 8022               	bra bf_arg
  1000                          
  1001                          ; A = the sign of D1 as a word ($0000 or $ffff)
  1002                          pk_sgn:
  1003  757f a90000             	lda #0
  1004  7582 a606               	ldx d1+2
  1005  7584 1001               	bpl @r
  1006  7586 3a                 	dec
  1007                          @r:
  1008  7587 60                 	rts
  1009                          
  1010                          ; D1 (32 bits, signed) -> FACC / FARG (D0 = its sign; keeps D1)
  1011                          bf_ldi:
  1012  7588 a92000             	lda #X
  1013  758b 8003               	bra pk_ild
  1014                          bf_argi:
  1015  758d a96000             	lda #XA
  1016                          pk_ild:
  1017  7590 48                 	pha
  1018  7591 207f75             	jsr pk_sgn
  1019  7594 8500               	sta d0
  1020  7596 8502               	sta d0+2
  1021  7598 204b78             	jsr wrfpint
  1022  759b 68                 	pla
  1023  759c a20700             	ldx #FP_ILOAD-FP_INIT
  1024  759f 803f               	bra pk_fv
  1025                          ; FARG = the float at A0
  1026                          bf_arg:
  1027  75a1 d42ed42c           	+PUSH32 a3
  1028  75a5 a9f0fc852ca91b00...	+LDI32 FPARG,a3
  1029  75af 20cb77             	jsr fcopy
  1030  75b2 68852c68852e       	+POP32 a3
  1031  75b8 60                 	rts
  1032                          ; the float at A3 = FACC
  1033                          bf_st:
  1034  75b9 d422d420           	+PUSH32 a0
  1035  75bd a9e0fc8520a91b00...	+LDI32 FPACC,a0
  1036  75c7 20cb77             	jsr fcopy
  1037  75ca 688520688522       	+POP32 a0
  1038  75d0 60                 	rts
  1039                          ; FACC = FACC / 2
  1040                          bf_half:
  1041  75d1 a96200             	lda #XA+2
  1042  75d4 a20000             	ldx #0
  1043  75d7 20e075             	jsr pk_fv
  1044  75da a20300             	ldx #FP_DIV-FP_INIT
  1045                          	; fall into pk_fx
  1046                          
  1047                          ; an FP command: A (8 bits) to FP_INIT+X; pk_fx sends X (FACC, 80 bit)
  1048                          pk_fx:
  1049  75dd a92000             	lda #X
  1050                          pk_fv:
  1051  75e0 e220               	+A8
  1052  75e2 9f40fc1b           	sta FP_INIT,x
  1053  75e6 c220               	+A16
  1054  75e8 60                 	rts
  1055                          
  1056                          
  1057                          ; ---------------------------------------------------------------- DRAWTEXT, TEXTWIDTH
  1058                          
  1059                          ; A1 = the glyph in "font" of character A (not in the font: the box)
  1060                          pk_glyph:
  1061  75e9 38                 	sec
  1062  75ea e92000             	sbc #32
  1063  75ed 9005               	bcc @box
  1064  75ef c95f00             	cmp #95
  1065  75f2 9003               	bcc @g
  1066                          @box:
  1067  75f4 a95f00             	lda #95
  1068                          @g:
  1069  75f7 8524               	sta a1				; * 10
  1070  75f9 0a                 	asl
  1071  75fa 0a                 	asl
  1072  75fb 6524               	adc a1
  1073  75fd 0a                 	asl
  1074  75fe 18                 	clc
  1075  75ff 69001d             	adc #font & $ffff
  1076  7602 8524               	sta a1
  1077  7604 a91c00             	lda #(font >> 16) & $ffff
  1078  7607 690000             	adc #0
  1079  760a 8526               	sta a1+2
  1080  760c 60                 	rts
  1081                          
  1082                          ; a whole number (32 bits) to the long at D_xxx(A6), A = xxx
  1083                          pk_crd:
  1084  760d 48                 	pha
  1085  760e 20d183             	jsr evalint
  1086  7611 207f75             	jsr pk_sgn
  1087  7614 c500               	cmp d0
  1088  7616 d010               	bne @fc
  1089  7618 c502               	cmp d0+2
  1090  761a d00c               	bne @fc
  1091  761c 7a                 	ply
  1092  761d a504               	lda d1
  1093  761f 9738               	sta [a6],y
  1094  7621 c8                 	iny
  1095  7622 c8                 	iny
  1096  7623 a506               	lda d1+2
  1097  7625 9738               	sta [a6],y
  1098  7627 60                 	rts
  1099                          @fc:
  1100  7628 4ceb84             	jmp fcerr
  1101                          
  1102                          ; D0 = the next character (peek): A = it, 8 bits
  1103                          pk_peek:
  1104  762b 20ed0f             	jsr peek
  1105  762e a500               	lda d0
  1106  7630 29ff00             	and #$00ff
  1107  7633 60                 	rts
  1108                          
  1109                          ; DRAWTEXT(x, y, text$ [, color]): text in BASIC's font (see "font" at the end), the top
  1110                          ; left corner of the first letter at (x, y), in GRCOLOR or the color given. Only the
  1111                          ; letters' pixels are drawn; anything off the screen is left out
  1112                          st_drawtext:
  1113  7634 f40000             	pea 0				; parentheses?
  1114  7637 202b76             	jsr pk_peek
  1115  763a c92800             	cmp #'('
  1116  763d d00b               	bne @a
  1117  763f e634d002e636       	+INC32 a5
  1118  7645 a90100             	lda #1
  1119  7648 8301               	sta 1,s
  1120                          @a:
  1121  764a a9c001             	lda #D_GARG
  1122  764d 200d76             	jsr pk_crd
  1123  7650 a92c00850020fe0f   	+EXPECT ','
  1124  7658 a9c401             	lda #D_GARG+4
  1125  765b 200d76             	jsr pk_crd
  1126  765e a92c00850020fe0f   	+EXPECT ','
  1127  7666 20c083             	jsr evalstr
  1128  7669 a08600             	ldy #D_VA+6			; the text: pointer, then length (on top)
  1129  766c b738               	lda [a6],y
  1130  766e 48                 	pha
  1131  766f a08400             	ldy #D_VA+4
  1132  7672 b738               	lda [a6],y
  1133  7674 48                 	pha
  1134  7675 a08a00             	ldy #D_VA+10
  1135  7678 b738               	lda [a6],y
  1136  767a 48                 	pha
  1137  767b a08800             	ldy #D_VA+8
  1138  767e b738               	lda [a6],y
  1139  7680 48                 	pha
  1140  7681 a90200             	lda #2
  1141  7684 a0e0019738         	+STD D_GCNT
  1142  7689 202b76             	jsr pk_peek
  1143  768c c92c00             	cmp #','
  1144  768f d014               	bne @nc
  1145  7691 e634d002e636       	+INC32 a5
  1146  7697 a9c801             	lda #D_GARG+8
  1147  769a 200d76             	jsr pk_crd
  1148  769d a90300             	lda #3
  1149  76a0 a0e0019738         	+STD D_GCNT
  1150                          @nc:
  1151  76a5 a309               	lda 9,s
  1152  76a7 f008               	beq @np
  1153  76a9 a92900850020fe0f   	+EXPECT ')'
  1154                          @np:
  1155  76b1 209446             	jsr gsetup			; (not a graphics mode: Illegal function call)
  1156  76b4 a90200             	lda #2
  1157  76b7 8500               	sta d0
  1158  76b9 6402               	stz d0+2
  1159  76bb 205747             	jsr gcolor			; -> D7
  1160  76be 688510688512       	+POP32 d4			; characters
  1161  76c4 68852868852a       	+POP32 a2
  1162  76ca 68                 	pla
  1163  76cb a0c001b7388514c8...	+LDD32 D_GARG,d5		; x
  1164  76d8 a0c401b7388518c8...	+LDD32 D_GARG+4,d6		; y
  1165                          @ch:
  1166  76e5 a5100512           	+TST32 d4
  1167  76e9 f07f               	beq @r
  1168  76eb a510d002c612c610   	+DEC32 d4
  1169  76f3 a728               	lda [a2]
  1170  76f5 29ff00             	and #$00ff
  1171  76f8 e628d002e62a       	+INC32 a2
  1172  76fe 20e975             	jsr pk_glyph
  1173  7701 a724               	lda [a1]			; its width
  1174  7703 29ff00             	and #$00ff
  1175  7706 48                 	pha
  1176  7707 e624d002e626       	+INC32 a1
  1177  770d a518850ca51a850e   	+MOV32 d6,d3			; row by row
  1178  7715 a90800             	lda #8
  1179  7718 8530               	sta a4
  1180                          @row:
  1181  771a a724               	lda [a1]
  1182  771c 29ff00             	and #$00ff
  1183  771f 852c               	sta a3
  1184  7721 e624d002e626       	+INC32 a1
  1185  7727 a52c               	lda a3
  1186  7729 f025               	beq @rn				; nothing on this row
  1187  772b a5148508a516850a   	+MOV32 d5,d2
  1188                          @col:
  1189  7733 a508               	lda d2
  1190  7735 38                 	sec
  1191  7736 e514               	sbc d5
  1192  7738 c301               	cmp 1,s
  1193  773a b014               	bcs @rn
  1194  773c 062c               	asl a3				; bit 7 is the left pixel
  1195  773e a52c               	lda a3
  1196  7740 890001             	bit #$0100
  1197  7743 f003               	beq @cn
  1198  7745 20cc47             	jsr pset
  1199                          @cn:
  1200  7748 e608d002e60a       	+INC32 d2
  1201  774e 80e3               	bra @col
  1202                          @rn:
  1203  7750 e60cd002e60e       	+INC32 d3
  1204  7756 c630               	dec a4
  1205  7758 10c0               	bpl @row
  1206  775a 68                 	pla
  1207  775b 38                 	sec				; on to the next letter, a pixel further
  1208  775c 6514               	adc d5
  1209  775e 8514               	sta d5
  1210  7760 a516               	lda d5+2
  1211  7762 690000             	adc #0
  1212  7765 8516               	sta d5+2
  1213  7767 4ce576             	jmp @ch
  1214                          @r:
  1215  776a 60                 	rts
  1216                          
  1217                          ; TEXTWIDTH(text$): how many pixels wide DRAWTEXT draws it (the letters and the 1 pixel
  1218                          ; gaps between them; 0 for "")
  1219                          fn_textwidth:
  1220  776b 205484             	jsr pstrarg
  1221  776e a08400b7388528c8...	+LDD32 D_VA+4,a2
  1222  777b a08800b7388510c8...	+LDD32 D_VA+8,d4
  1223  7788 64046406           	+CLR32 d1			; the width
  1224  778c a5100512           	+TST32 d4
  1225  7790 f032               	beq @r
  1226                          @l:
  1227  7792 a728               	lda [a2]
  1228  7794 29ff00             	and #$00ff
  1229  7797 e628d002e62a       	+INC32 a2
  1230  779d 20e975             	jsr pk_glyph
  1231  77a0 a724               	lda [a1]
  1232  77a2 29ff00             	and #$00ff
  1233  77a5 38                 	sec				; and the gap after it
  1234  77a6 6504               	adc d1
  1235  77a8 8504               	sta d1
  1236  77aa 9002               	bcc @n
  1237  77ac e606               	inc d1+2
  1238                          @n:
  1239  77ae a510d002c612c610   	+DEC32 d4
  1240  77b6 a5100512           	+TST32 d4
  1241  77ba d0d6               	bne @l
  1242  77bc a504d002c606c604   	+DEC32 d1			; (no gap after the last one)
  1243                          @r:
  1244  77c4 64006402           	+CLR32 d0
  1245  77c8 4c6884             	jmp setint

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
    29  77cb a00800             	ldy #8
    30  77ce b720               -	lda [a0],y
    31  77d0 972c               	sta [a3],y
    32  77d2 88                 	dey
    33  77d3 88                 	dey
    34  77d4 10f8               	bpl -
    35  77d6 60                 	rts
    36                          
    37                          ; FPACC = the 10 bytes at D_VA+4 / at A0+4; and back. They keep the pseudo registers
    38                          nm_vain:
    39  77d7 200b78             	jsr nm_pva
    40                          nm_fin:
    41  77da a00000             	ldy #0
    42  77dd bb                 -	tyx
    43  77de b780               	lda [nm_p],y
    44  77e0 9fe0fc1b           	sta FPACC,x
    45  77e4 c8                 	iny
    46  77e5 c8                 	iny
    47  77e6 c00a00             	cpy #10
    48  77e9 d0f2               	bne -
    49  77eb 60                 	rts
    50                          nm_a0in:
    51  77ec 201b78             	jsr nm_pa0
    52  77ef 80e9               	bra nm_fin
    53                          nm_vaout:
    54  77f1 200b78             	jsr nm_pva
    55  77f4 8003               	bra nm_fout
    56                          nm_a0out:
    57  77f6 201b78             	jsr nm_pa0
    58                          nm_fout:
    59  77f9 a00000             	ldy #0
    60  77fc bb                 -	tyx
    61  77fd bfe0fc1b           	lda FPACC,x
    62  7801 9780               	sta [nm_p],y
    63  7803 c8                 	iny
    64  7804 c8                 	iny
    65  7805 c00a00             	cpy #10
    66  7808 d0f2               	bne -
    67  780a 60                 	rts
    68                          nm_pva:
    69  780b 18a5386984008580...	+LEAD D_VA+4,nm_p
    70  781a 60                 	rts
    71                          nm_pa0:
    72  781b 18                 	clc
    73  781c a520               	lda a0
    74  781e 690400             	adc #4
    75  7821 8580               	sta nm_p
    76  7823 a522               	lda a0+2
    77  7825 690000             	adc #0
    78  7828 8582               	sta nm_p+2
    79  782a 60                 	rts
    80                          
    81                          ; FP_CLASS on FACC -> A = FPCOND
    82                          nm_class:
    83  782b e220               	+A8
    84  782d a920               	lda #X
    85  782f 8f53fc1b           	sta FP_CLASS
    86  7833 afbffc1b           	lda FPCOND
    87  7837 c220               	+A16
    88  7839 29ff00             	and #$00ff
    89  783c 60                 	rts
    90                          
    91                          ; FACC after an operation: infinite -> Overflow, not a number -> Illegal function call
    92                          fcheck:
    93  783d 202b78             	jsr nm_class
    94  7840 892000             	bit #$20
    95  7843 d038               	bne nm_ov
    96  7845 891000             	bit #$10
    97  7848 d039               	bne nm_fc
    98  784a 60                 	rts
    99                          
   100                          ; D0:D1 to FPINT (little endian). keeps all registers
   101                          wrfpint:
   102  784b a504               	lda d1
   103  784d 8fd8fc1b           	sta FPINT
   104  7851 a506               	lda d1+2
   105  7853 8fdafc1b           	sta FPINT+2
   106  7857 a500               	lda d0
   107  7859 8fdcfc1b           	sta FPINT+4
   108  785d a502               	lda d0+2
   109  785f 8fdefc1b           	sta FPINT+6
   110  7863 60                 	rts
   111                          
   112                          ; FPINT -> D0:D1
   113                          rdfpint:
   114  7864 afd8fc1b           	lda FPINT
   115  7868 8504               	sta d1
   116  786a afdafc1b           	lda FPINT+2
   117  786e 8506               	sta d1+2
   118  7870 afdcfc1b           	lda FPINT+4
   119  7874 8500               	sta d0
   120  7876 afdefc1b           	lda FPINT+6
   121  787a 8502               	sta d0+2
   122  787c 60                 	rts
   123                          
   124                          nm_ov:
   125  787d a904004c721f       	+ERROR E_OV
   126                          nm_fc:
   127  7883 a906004c721f       	+ERROR E_FC
   128                          nm_tm:
   129  7889 a903004c721f       	+ERROR E_TM
   130                          nm_om:
   131  788f a901004c721f       	+ERROR E_OM
   132                          nm_ls:
   133  7895 a90c004c721f       	+ERROR E_LS
   134                          
   135                          ; the value at A0 to an integer (floats are rounded), in place -> D0:D1. keeps A0-A2
   136                          toint:
   137  789b a720               	lda [a0]
   138  789d c90100             	cmp #T_INT
   139  78a0 d014               	bne @f
   140  78a2 a00400             	ldy #4				; D0:D1 = the 8 bytes at A0+4 (high long first)
   141  78a5 a20000             	ldx #0
   142  78a8 b720               -	lda [a0],y
   143  78aa 9500               	sta d0,x
   144  78ac c8                 	iny
   145  78ad c8                 	iny
   146  78ae e8                 	inx
   147  78af e8                 	inx
   148  78b0 e00800             	cpx #8
   149  78b3 d0f3               	bne -
   150  78b5 60                 	rts
   151                          @f:
   152  78b6 c90200             	cmp #T_FLT
   153  78b9 d0ce               	bne nm_tm
   154  78bb 20ec77             	jsr nm_a0in
   155  78be e220               	+A8
   156  78c0 a927               	lda #X+7			; round
   157  78c2 8f52fc1b           	sta FP_FUNC
   158  78c6 a920               	lda #X
   159  78c8 8f54fc1b           	sta FP_ISAVEC
   160  78cc afbffc1b           	lda FPCOND
   161  78d0 c220               	+A16
   162  78d2 292000             	and #$20
   163  78d5 d0a6               	bne nm_ov
   164  78d7 206478             	jsr rdfpint
   165  78da a90100             	lda #T_INT
   166  78dd 8720               	sta [a0]
   167  78df a00400             	ldy #4
   168  78e2 a20000             	ldx #0
   169  78e5 b500               -	lda d0,x
   170  78e7 9720               	sta [a0],y
   171  78e9 c8                 	iny
   172  78ea c8                 	iny
   173  78eb e8                 	inx
   174  78ec e8                 	inx
   175  78ed e00800             	cpx #8
   176  78f0 d0f3               	bne -
   177  78f2 60                 	rts
   178                          
   179                          ; the value at A0 to a float, in place. keeps A0-A2 (and all the others)
   180                          toflt:
   181  78f3 a720               	lda [a0]
   182  78f5 c90200             	cmp #T_FLT
   183  78f8 f03b               	beq @r
   184  78fa c90100             	cmp #T_INT
   185  78fd d08a               	bne nm_tm
   186  78ff a00800             	ldy #8				; FPINT = the low long, then the high long
   187  7902 b720               	lda [a0],y
   188  7904 8fd8fc1b           	sta FPINT
   189  7908 a00a00             	ldy #10
   190  790b b720               	lda [a0],y
   191  790d 8fdafc1b           	sta FPINT+2
   192  7911 a00400             	ldy #4
   193  7914 b720               	lda [a0],y
   194  7916 8fdcfc1b           	sta FPINT+4
   195  791a a00600             	ldy #6
   196  791d b720               	lda [a0],y
   197  791f 8fdefc1b           	sta FPINT+6
   198  7923 e220               	+A8
   199  7925 a920               	lda #X
   200  7927 8f47fc1b           	sta FP_ILOAD
   201  792b c220               	+A16
   202  792d a90200             	lda #T_FLT
   203  7930 8720               	sta [a0]
   204  7932 20f677             	jsr nm_a0out
   205                          @r:
   206  7935 60                 	rts
   207                          
   208                          ; compare D0:D1 with D2:D3 (signed) -> D4 = 1 equal, 2 less, 4 greater
   209                          cmp64:
   210  7936 a50a               	lda d2+2
   211  7938 490080             	eor #$8000
   212  793b 8598               	sta nm_s
   213  793d a502               	lda d0+2
   214  793f 490080             	eor #$8000
   215  7942 c598               	cmp nm_s
   216  7944 d012               	bne @ne
   217  7946 a500               	lda d0
   218  7948 c508               	cmp d2
   219  794a d00c               	bne @ne
   220  794c a506               	lda d1+2
   221  794e c50e               	cmp d3+2
   222  7950 d006               	bne @ne
   223  7952 a504               	lda d1
   224  7954 c50c               	cmp d3
   225  7956 f00c               	beq nm_eq
   226                          @ne:
   227  7958 9005               	bcc nm_lt
   228                          nm_gt:
   229  795a a90400             	lda #4
   230  795d 8008               	bra nm_d4
   231                          nm_lt:
   232  795f a90200             	lda #2
   233  7962 8003               	bra nm_d4
   234                          nm_eq:
   235  7964 a90100             	lda #1
   236                          nm_d4:
   237  7967 8510               	sta d4
   238  7969 6412               	stz d4+2
   239  796b 60                 	rts
   240                          
   241                          ; compare the strings VB and VA -> D4 = 1 equal, 2 less, 4 greater
   242                          strcmp:
   243  796c a09400b7388520c8...	+LDD32 D_VB+4,a0
   244  7979 a09800b7388500c8...	+LDD32 D_VB+8,d0
   245  7986 a08400b7388524c8...	+LDD32 D_VA+4,a1
   246  7993 a08800b7388504c8...	+LDD32 D_VA+8,d1
   247  79a0 a502c506d004a500...	+CMP32 d1,d0			; the shorter length (strings are at most 65535 long)
   248  79aa a600               	ldx d0
   249  79ac 9002               	bcc @m
   250  79ae a604               	ldx d1
   251                          @m:
   252  79b0 a00000             	ldy #0
   253  79b3 e00000             	cpx #0
   254  79b6 f010               	beq @len
   255                          @l:
   256  79b8 e220               	+A8
   257  79ba b720               	lda [a0],y
   258  79bc d724               	cmp [a1],y
   259  79be c220               	+A16
   260  79c0 909d               	bcc nm_lt
   261  79c2 d096               	bne nm_gt
   262  79c4 c8                 	iny
   263  79c5 ca                 	dex
   264  79c6 d0f0               	bne @l
   265                          @len:
   266  79c8 a502c506d004a500...	+CMP32 d1,d0
   267  79d2 908b               	bcc nm_lt
   268  79d4 d084               	bne nm_gt
   269  79d6 808c               	bra nm_eq
   270                          
   271                          ; D0 = D0 * D1, the low 32 bits. keeps D1-D7
   272                          mul32lo:
   273  79d8 20f879             	jsr nm_mu
   274  79db a5688500a56a8502   	+MOV32 rt_r,d0
   275  79e3 60                 	rts
   276                          
   277                          ; D0:D1 = D0 * D1 (unsigned 32 x 32 -> 64). keeps D2-D7
   278                          umul32:
   279  79e4 20f879             	jsr nm_mu
   280  79e7 a5688504a56a8506   	+MOV32 rt_r,d1
   281  79ef a56c8500a56e8502   	+MOV32 rt_r+4,d0
   282  79f7 60                 	rts
   283                          
   284                          nm_mu:
   285  79f8 a5008560a5028562   	+MOV32 d0,rt_x
   286  7a00 a5048564a5068566   	+MOV32 d1,rt_y
   287  7a08 4cf600             	jmp rt_mulu32
   288                          
   289                          ; D0:D1 = D0:D1 * D2:D3 (the low 64 bits). keeps D2-D7
   290                          mul64:
   291  7a0b a5048560a5068562   	+MOV32 d1,rt_x			; alo*blo, 64 bits
   292  7a13 a50c8564a50e8566   	+MOV32 d3,rt_y
   293  7a1b 20f600             	jsr rt_mulu32
   294  7a1e a20600             	ldx #6
   295  7a21 b568               -	lda rt_r,x
   296  7a23 9588               	sta nm_w,x
   297  7a25 ca                 	dex
   298  7a26 ca                 	dex
   299  7a27 10f8               	bpl -
   300  7a29 a5008560a5028562   	+MOV32 d0,rt_x			; + ahi*blo << 32
   301  7a31 a50c8564a50e8566   	+MOV32 d3,rt_y
   302  7a39 20607a             	jsr nm_mad
   303  7a3c a5048560a5068562   	+MOV32 d1,rt_x			; + alo*bhi << 32
   304  7a44 a5088564a50a8566   	+MOV32 d2,rt_y
   305  7a4c 20607a             	jsr nm_mad
   306  7a4f a5888504a58a8506   	+MOV32 nm_w,d1
   307  7a57 a58c8500a58e8502   	+MOV32 nm_w+4,d0
   308  7a5f 60                 	rts
   309                          
   310                          nm_mad:
   311  7a60 20f600             	jsr rt_mulu32
   312  7a63 18                 	clc
   313  7a64 a58c               	lda nm_w+4
   314  7a66 6568               	adc rt_r
   315  7a68 858c               	sta nm_w+4
   316  7a6a a58e               	lda nm_w+6
   317  7a6c 656a               	adc rt_r+2
   318  7a6e 858e               	sta nm_w+6
   319  7a70 60                 	rts
   320                          
   321                          ; the 64 bit number at direct page X (high long), X+4 (low long) = -itself
   322                          nm_neg64:
   323  7a71 38                 	sec
   324  7a72 a90000             	lda #0
   325  7a75 f504               	sbc 4,x
   326  7a77 9504               	sta 4,x
   327  7a79 a90000             	lda #0
   328  7a7c f506               	sbc 6,x
   329  7a7e 9506               	sta 6,x
   330  7a80 a90000             	lda #0
   331  7a83 f500               	sbc 0,x
   332  7a85 9500               	sta 0,x
   333  7a87 a90000             	lda #0
   334  7a8a f502               	sbc 2,x
   335  7a8c 9502               	sta 2,x
   336  7a8e 60                 	rts
   337                          
   338                          ; D0:D1 / D2:D3 (signed, rounding toward zero) -> D0:D1 quotient, D2:D3 remainder (with
   339                          ; the sign of the dividend). keeps D4-D7
   340                          divs64:
   341  7a8f a508               	lda d2
   342  7a91 050a               	ora d2+2
   343  7a93 050c               	ora d3
   344  7a95 050e               	ora d3+2
   345  7a97 d006               	bne @go
   346  7a99 a905004c721f       	+ERROR E_DZ
   347                          @go:
   348  7a9f 6498               	stz nm_s
   349  7aa1 a502               	lda d0+2
   350  7aa3 100b               	bpl @p1
   351  7aa5 a20000             	ldx #d0
   352  7aa8 20717a             	jsr nm_neg64
   353  7aab a90300             	lda #3
   354  7aae 8598               	sta nm_s
   355                          @p1:
   356  7ab0 a50a               	lda d2+2
   357  7ab2 100d               	bpl @p2
   358  7ab4 a20800             	ldx #d2
   359  7ab7 20717a             	jsr nm_neg64
   360  7aba a598               	lda nm_s
   361  7abc 490100             	eor #1
   362  7abf 8598               	sta nm_s
   363                          @p2:
   364  7ac1 6488               	stz nm_w			; the remainder (little endian)
   365  7ac3 648a               	stz nm_w+2
   366  7ac5 648c               	stz nm_w+4
   367  7ac7 648e               	stz nm_w+6
   368  7ac9 a24000             	ldx #64
   369                          @l:
   370  7acc 0604               	asl d1
   371  7ace 2606               	rol d1+2
   372  7ad0 2600               	rol d0
   373  7ad2 2602               	rol d0+2
   374  7ad4 2688               	rol nm_w
   375  7ad6 268a               	rol nm_w+2
   376  7ad8 268c               	rol nm_w+4
   377  7ada 268e               	rol nm_w+6
   378  7adc a58e               	lda nm_w+6
   379  7ade c50a               	cmp d2+2
   380  7ae0 d010               	bne @c
   381  7ae2 a58c               	lda nm_w+4
   382  7ae4 c508               	cmp d2
   383  7ae6 d00a               	bne @c
   384  7ae8 a58a               	lda nm_w+2
   385  7aea c50e               	cmp d3+2
   386  7aec d004               	bne @c
   387  7aee a588               	lda nm_w
   388  7af0 c50c               	cmp d3
   389                          @c:
   390  7af2 901b               	bcc @nx
   391  7af4 38                 	sec
   392  7af5 a588               	lda nm_w
   393  7af7 e50c               	sbc d3
   394  7af9 8588               	sta nm_w
   395  7afb a58a               	lda nm_w+2
   396  7afd e50e               	sbc d3+2
   397  7aff 858a               	sta nm_w+2
   398  7b01 a58c               	lda nm_w+4
   399  7b03 e508               	sbc d2
   400  7b05 858c               	sta nm_w+4
   401  7b07 a58e               	lda nm_w+6
   402  7b09 e50a               	sbc d2+2
   403  7b0b 858e               	sta nm_w+6
   404  7b0d e604               	inc d1				; a quotient bit (bit 0 is clear after the shift)
   405                          @nx:
   406  7b0f ca                 	dex
   407  7b10 d0ba               	bne @l
   408  7b12 a588850ca58a850e   	+MOV32 nm_w,d3
   409  7b1a a58c8508a58e850a   	+MOV32 nm_w+4,d2
   410  7b22 4698               	lsr nm_s
   411  7b24 9006               	bcc @q
   412  7b26 a20000             	ldx #d0
   413  7b29 20717a             	jsr nm_neg64
   414                          @q:
   415  7b2c 4698               	lsr nm_s
   416  7b2e 9006               	bcc @r
   417  7b30 a20800             	ldx #d2
   418  7b33 20717a             	jsr nm_neg64
   419                          @r:
   420  7b36 60                 	rts
   421                          
   422                          ; D0:D1 as signed decimal text -> A0 (zero terminated, in D_NUMBUF). keeps D0-D7/A1-A6
   423                          itoa:
   424  7b37 a5008588a502858a   	+MOV32 d0,nm_w			; nm_w = |D0:D1| (high long first)
   425  7b3f a504858ca506858e   	+MOV32 d1,nm_w+4
   426  7b47 6498               	stz nm_s
   427  7b49 a502               	lda d0+2
   428  7b4b 1008               	bpl @p
   429  7b4d e698               	inc nm_s
   430  7b4f a28800             	ldx #nm_w
   431  7b52 20717a             	jsr nm_neg64
   432                          @p:
   433  7b55 a02801             	ldy #D_NUMBUF+40
   434  7b58 a90000             	lda #0
   435                          @l:
   436  7b5b e220               	+A8
   437  7b5d 9738               	sta [a6],y
   438  7b5f c220               	+A16
   439  7b61 a90000             	lda #0				; nm_w = nm_w / 10, A = the remainder
   440  7b64 a24000             	ldx #64
   441                          @d:
   442  7b67 068c               	asl nm_w+4
   443  7b69 268e               	rol nm_w+6
   444  7b6b 2688               	rol nm_w
   445  7b6d 268a               	rol nm_w+2
   446  7b6f 2a                 	rol
   447  7b70 c90a00             	cmp #10
   448  7b73 9005               	bcc @n
   449  7b75 e90a00             	sbc #10
   450  7b78 e68c               	inc nm_w+4
   451                          @n:
   452  7b7a ca                 	dex
   453  7b7b d0ea               	bne @d
   454  7b7d 093000             	ora #'0'
   455  7b80 88                 	dey
   456  7b81 a688               	ldx nm_w
   457  7b83 d0d6               	bne @l
   458  7b85 a68a               	ldx nm_w+2
   459  7b87 d0d2               	bne @l
   460  7b89 a68c               	ldx nm_w+4
   461  7b8b d0ce               	bne @l
   462  7b8d a68e               	ldx nm_w+6
   463  7b8f d0ca               	bne @l
   464  7b91 e220               	+A8
   465  7b93 9738               	sta [a6],y
   466  7b95 c220               	+A16
   467  7b97 a598               	lda nm_s
   468  7b99 f00a               	beq nm_a0y
   469  7b9b 88                 	dey
   470  7b9c a92d00             	lda #'-'
   471  7b9f e220               	+A8
   472  7ba1 9738               	sta [a6],y
   473  7ba3 c220               	+A16
   474                          ; A0 = A6 + Y
   475                          nm_a0y:
   476  7ba5 98                 	tya
   477  7ba6 18                 	clc
   478  7ba7 6538               	adc a6
   479  7ba9 8520               	sta a0
   480  7bab a53a               	lda a6+2
   481  7bad 690000             	adc #0
   482  7bb0 8522               	sta a0+2
   483  7bb2 60                 	rts
   484                          
   485                          ; VA (a number) as text -> A0 (zero terminated), no spaces added
   486                          numtext:
   487  7bb3 a08000b738         	+LDD D_VA
   488  7bb8 c90100             	cmp #T_INT
   489  7bbb d01d               	bne @f
   490  7bbd a08400b7388500c8...	+LDD32 D_VA+4,d0
   491  7bca a08800b7388504c8...	+LDD32 D_VA+8,d1
   492  7bd7 4c377b             	jmp itoa
   493                          @f:
   494  7bda 20d777             	jsr nm_vain
   495  7bdd e220               	+A8
   496  7bdf a932               	lda #X+18			; 18 significant digits
   497  7be1 8f51fc1b           	sta FP_TOA
   498  7be5 a20000             	ldx #0
   499  7be8 a00001             	ldy #D_NUMBUF
   500  7beb bfc0fc1b           -	lda FPASCII,x
   501  7bef 9738               	sta [a6],y
   502  7bf1 f00b               	beq @z
   503  7bf3 e8                 	inx
   504  7bf4 c8                 	iny
   505  7bf5 e02000             	cpx #32
   506  7bf8 d0f1               	bne -
   507  7bfa a900               	lda #0
   508  7bfc 9738               	sta [a6],y
   509                          @z:
   510  7bfe c220               	+A16
   511  7c00 a00001             	ldy #D_NUMBUF
   512  7c03 20a57b             	jsr nm_a0y
   513  7c06 a720               	lda [a0]			; -0 is 0
   514  7c08 c92d30             	cmp #'-'+'0'*256
   515  7c0b d010               	bne @r
   516  7c0d a00200             	ldy #2
   517  7c10 b720               	lda [a0],y
   518  7c12 29ff00             	and #$00ff
   519  7c15 d006               	bne @r
   520  7c17 e620d002e622       	+INC32 a0
   521                          @r:
   522  7c1d 60                 	rts
   523                          
   524                          ; is the character in A (low byte) a hex digit? -> carry clear and A = its value if so
   525                          nm_hexa:
   526  7c1e 29ff00             	and #$00ff
   527  7c21 c96100             	cmp #'a'
   528  7c24 9003               	bcc @u
   529  7c26 e92000             	sbc #$20
   530                          @u:
   531  7c29 38                 	sec
   532  7c2a e93000             	sbc #'0'
   533  7c2d 9014               	bcc @no
   534  7c2f c90a00             	cmp #10
   535  7c32 900d               	bcc @ok
   536  7c34 e90700             	sbc #7
   537  7c37 c90a00             	cmp #10
   538  7c3a 9007               	bcc @no
   539  7c3c c91000             	cmp #16
   540  7c3f b001               	bcs @r
   541                          @ok:
   542  7c41 18                 	clc
   543                          @r:
   544  7c42 60                 	rts
   545                          @no:
   546  7c43 38                 	sec
   547  7c44 60                 	rts
   548                          
   549                          ; is the character in A a digit? carry clear if so. keeps A
   550                          nm_dig:
   551  7c45 c93000             	cmp #'0'
   552  7c48 9004               	bcc @no
   553  7c4a c93a00             	cmp #'9'+1
   554  7c4d 60                 	rts
   555                          @no:
   556  7c4e 38                 	sec
   557  7c4f 60                 	rts
   558                          
   559                          ; is D0.B a hex digit? -> D0 = its value, carry clear if so
   560                          hexval:
   561  7c50 a500               	lda d0
   562  7c52 201e7c             	jsr nm_hexa
   563  7c55 b002               	bcs @r
   564  7c57 8500               	sta d0
   565                          @r:
   566  7c59 60                 	rts
   567                          
   568                          ; D0:D1 = D0:D1 << 1
   569                          nm_x2:
   570  7c5a 0604               	asl d1
   571  7c5c 2606               	rol d1+2
   572  7c5e 2600               	rol d0
   573  7c60 2602               	rol d0+2
   574  7c62 60                 	rts
   575                          
   576                          ; hex digits at A0 -> D0:D1, D2 = how many. Overflow if more than 16
   577                          hexnum:
   578  7c63 64006402           	+CLR32 d0
   579  7c67 64046406           	+CLR32 d1
   580  7c6b 6408640a           	+CLR32 d2
   581                          @l:
   582  7c6f a720               	lda [a0]
   583  7c71 201e7c             	jsr nm_hexa
   584  7c74 b024               	bcs @e
   585  7c76 850c               	sta d3
   586  7c78 640e               	stz d3+2
   587  7c7a e620d002e622       	+INC32 a0
   588  7c80 e608               	inc d2
   589  7c82 a508               	lda d2
   590  7c84 c91100             	cmp #17
   591  7c87 b012               	bcs @ov
   592  7c89 a20400             	ldx #4
   593  7c8c 205a7c             -	jsr nm_x2
   594  7c8f ca                 	dex
   595  7c90 d0fa               	bne -
   596  7c92 a504               	lda d1
   597  7c94 050c               	ora d3
   598  7c96 8504               	sta d1
   599  7c98 80d5               	bra @l
   600                          @e:
   601  7c9a 60                 	rts
   602                          @ov:
   603  7c9b 4c7d78             	jmp nm_ov
   604                          
   605                          ; a number at A0 -> VA, A0 after it. N set (D0 = -1) if there isn't one. Forms: 123 (an
   606                          ; integer), 1.5 or 1E10 (a float), &HFF or 0FFh (hex, 64 bits)
   607                          parsenum:
   608  7c9e a720               	lda [a0]
   609  7ca0 29ff00             	and #$00ff
   610  7ca3 c92600             	cmp #'&'
   611  7ca6 d02b               	bne @h
   612  7ca8 a00100             	ldy #1
   613  7cab b720               	lda [a0],y
   614  7cad 29ff00             	and #$00ff
   615  7cb0 c94800             	cmp #'H'
   616  7cb3 f005               	beq @amp
   617  7cb5 c96800             	cmp #'h'
   618  7cb8 d016               	bne @fl
   619                          @amp:
   620  7cba 18a5206902008520...	+ADDI32 2,a0
   621  7cc9 20637c             	jsr hexnum
   622  7ccc a508               	lda d2
   623  7cce d02d               	bne @int
   624                          @fl:
   625  7cd0 828001             	brl @fail
   626                          @h:
   627  7cd3 a00000             	ldy #0				; hex with an h at the end? (it has to start with a digit)
   628                          @hl:
   629  7cd6 b720               	lda [a0],y
   630  7cd8 201e7c             	jsr nm_hexa
   631  7cdb b003               	bcs @he
   632  7cdd c8                 	iny
   633  7cde 80f6               	bra @hl
   634                          @he:
   635  7ce0 c00000             	cpy #0
   636  7ce3 f023               	beq @dec
   637  7ce5 b720               	lda [a0],y
   638  7ce7 29ff00             	and #$00ff
   639  7cea c94800             	cmp #'H'
   640  7ced f005               	beq @hx
   641  7cef c96800             	cmp #'h'
   642  7cf2 d014               	bne @dec
   643                          @hx:
   644  7cf4 20637c             	jsr hexnum
   645  7cf7 e620d002e622       	+INC32 a0			; the h
   646                          @int:
   647  7cfd 206884             	jsr setint
   648  7d00 a90000             	lda #0
   649  7d03 8500               	sta d0
   650  7d05 8502               	sta d0+2
   651  7d07 60                 	rts
   652                          @dec:
   653  7d08 a00000             	ldy #0				; Y: length so far
   654  7d0b a20000             	ldx #0				; digits
   655  7d0e 649a               	stz nm_f			; float?
   656                          @d1:
   657  7d10 b720               	lda [a0],y
   658  7d12 29ff00             	and #$00ff
   659  7d15 20457c             	jsr nm_dig
   660  7d18 b004               	bcs @pt
   661  7d1a c8                 	iny
   662  7d1b e8                 	inx
   663  7d1c 80f2               	bra @d1
   664                          @pt:
   665  7d1e c92e00             	cmp #'.'
   666  7d21 d011               	bne @ex
   667  7d23 e69a               	inc nm_f
   668  7d25 c8                 	iny
   669                          @d2:
   670  7d26 b720               	lda [a0],y
   671  7d28 29ff00             	and #$00ff
   672  7d2b 20457c             	jsr nm_dig
   673  7d2e b004               	bcs @ex
   674  7d30 c8                 	iny
   675  7d31 e8                 	inx
   676  7d32 80f2               	bra @d2
   677                          @ex:
   678  7d34 869c               	stx nm_n
   679  7d36 8a                 	txa
   680  7d37 f03b               	beq @chk			; no digits: fails below
   681  7d39 b720               	lda [a0],y
   682  7d3b 29ff00             	and #$00ff
   683  7d3e c94500             	cmp #'E'
   684  7d41 f005               	beq @e1
   685  7d43 c96500             	cmp #'e'
   686  7d46 d02c               	bne @chk
   687                          @e1:
   688  7d48 bb                 	tyx				; in case it isn't an exponent
   689  7d49 c8                 	iny
   690  7d4a b720               	lda [a0],y
   691  7d4c 29ff00             	and #$00ff
   692  7d4f c92b00             	cmp #'+'
   693  7d52 f005               	beq @e2
   694  7d54 c92d00             	cmp #'-'
   695  7d57 d001               	bne @e3
   696                          @e2:
   697  7d59 c8                 	iny
   698                          @e3:
   699  7d5a b720               	lda [a0],y
   700  7d5c 29ff00             	and #$00ff
   701  7d5f 20457c             	jsr nm_dig
   702  7d62 9003               	bcc @e4
   703  7d64 9b                 	txy				; not an exponent after all
   704  7d65 800d               	bra @chk
   705                          @e4:
   706  7d67 e69a               	inc nm_f
   707                          @e5:
   708  7d69 c8                 	iny
   709  7d6a b720               	lda [a0],y
   710  7d6c 29ff00             	and #$00ff
   711  7d6f 20457c             	jsr nm_dig
   712  7d72 90f5               	bcc @e5
   713                          @chk:
   714  7d74 849e               	sty nm_len			; nm_st = the start, A0 after the number
   715  7d76 a52085a0a52285a2   	+MOV32 a0,nm_st
   716  7d7e 98                 	tya
   717  7d7f 18                 	clc
   718  7d80 6520               	adc a0
   719  7d82 8520               	sta a0
   720  7d84 a522               	lda a0+2
   721  7d86 690000             	adc #0
   722  7d89 8522               	sta a0+2
   723  7d8b a59c               	lda nm_n
   724  7d8d d003               	bne @nz
   725  7d8f 4c537e             	jmp @fail
   726                          @nz:
   727  7d92 a59a               	lda nm_f
   728  7d94 d075               	bne @flt
   729  7d96 a59c               	lda nm_n
   730  7d98 c91400             	cmp #20
   731  7d9b b06e               	bcs @flt
   732                          	; an integer of up to 19 digits (too big for 64 bits signed: a float)
   733  7d9d 64006402           	+CLR32 d0
   734  7da1 64046406           	+CLR32 d1
   735  7da5 a00000             	ldy #0
   736                          @il:
   737  7da8 c49e               	cpy nm_len
   738  7daa f058               	beq @ichk
   739  7dac 205a7c             	jsr nm_x2			; *2
   740  7daf a5008590a5028592   	+MOV32 d0,nm_t
   741  7db7 a5048594a5068596   	+MOV32 d1,nm_t+4
   742  7dbf 205a7c             	jsr nm_x2			; *8
   743  7dc2 205a7c             	jsr nm_x2
   744  7dc5 b7a0               	lda [nm_st],y			; + the digit
   745  7dc7 29ff00             	and #$00ff
   746  7dca 38                 	sec
   747  7dcb e93000             	sbc #'0'
   748  7dce 18                 	clc
   749  7dcf 6504               	adc d1
   750  7dd1 8504               	sta d1
   751  7dd3 a506               	lda d1+2
   752  7dd5 690000             	adc #0
   753  7dd8 8506               	sta d1+2
   754  7dda a500               	lda d0
   755  7ddc 690000             	adc #0
   756  7ddf 8500               	sta d0
   757  7de1 a502               	lda d0+2
   758  7de3 690000             	adc #0
   759  7de6 8502               	sta d0+2
   760  7de8 18                 	clc				; + *2
   761  7de9 a504               	lda d1
   762  7deb 6594               	adc nm_t+4
   763  7ded 8504               	sta d1
   764  7def a506               	lda d1+2
   765  7df1 6596               	adc nm_t+6
   766  7df3 8506               	sta d1+2
   767  7df5 a500               	lda d0
   768  7df7 6590               	adc nm_t
   769  7df9 8500               	sta d0
   770  7dfb a502               	lda d0+2
   771  7dfd 6592               	adc nm_t+2
   772  7dff 8502               	sta d0+2
   773  7e01 c8                 	iny
   774  7e02 80a4               	bra @il
   775                          @ichk:
   776  7e04 a502               	lda d0+2
   777  7e06 3003               	bmi @flt
   778  7e08 4cfd7c             	jmp @int
   779                          @flt:
   780                          	; the driver reads it
   781  7e0b a59e               	lda nm_len
   782  7e0d c92000             	cmp #32
   783  7e10 b041               	bcs @fail
   784  7e12 a00000             	ldy #0
   785  7e15 e220               	+A8
   786  7e17 c49e               -	cpy nm_len
   787  7e19 f00a               	beq +
   788  7e1b b7a0               	lda [nm_st],y
   789  7e1d bb                 	tyx
   790  7e1e 9fc0fc1b           	sta FPASCII,x
   791  7e22 c8                 	iny
   792  7e23 80f2               	bra -
   793  7e25 bb                 +	tyx
   794  7e26 a900               	lda #0
   795  7e28 9fc0fc1b           	sta FPASCII,x
   796  7e2c a920               	lda #X
   797  7e2e 8f50fc1b           	sta FP_FROMA
   798  7e32 afbffc1b           	lda FPCOND
   799  7e36 c220               	+A16
   800  7e38 294000             	and #$40
   801  7e3b d016               	bne @fail
   802  7e3d 203d78             	jsr fcheck
   803  7e40 20f177             	jsr nm_vaout
   804  7e43 a90200             	lda #T_FLT
   805  7e46 a080009738         	+STD D_VA
   806  7e4b a90000             	lda #0
   807  7e4e 8500               	sta d0
   808  7e50 8502               	sta d0+2
   809  7e52 60                 	rts
   810                          @fail:
   811  7e53 a9ffff             	lda #$ffff
   812  7e56 8500               	sta d0
   813  7e58 8502               	sta d0+2
   814  7e5a 60                 	rts
   815                          
   816                          ; text at A0, length D0, to a number in VA. D0 = 0 if it was all a number (spaces around
   817                          ; it are fine), 1 if a number had other text after it, -1 if there was no number (VA = 0)
   818                          strnum:
   819  7e5b a502               	lda d0+2
   820  7e5d d007               	bne @63
   821  7e5f a500               	lda d0
   822  7e61 c94000             	cmp #64
   823  7e64 9003               	bcc @c
   824                          @63:
   825  7e66 a93f00             	lda #63
   826                          @c:
   827  7e69 aa                 	tax
   828  7e6a 18a5386940018524...	+LEAD D_SCRATCH,a1
   829  7e79 a00000             	ldy #0
   830  7e7c e220               	+A8
   831  7e7e e00000             	cpx #0
   832  7e81 f008               	beq @z
   833  7e83 b720               -	lda [a0],y
   834  7e85 9724               	sta [a1],y
   835  7e87 c8                 	iny
   836  7e88 ca                 	dex
   837  7e89 d0f8               	bne -
   838                          @z:
   839  7e8b a900               	lda #0
   840  7e8d 9724               	sta [a1],y
   841  7e8f c220               	+A16
   842  7e91 a5248520a5268522   	+MOV32 a1,a0
   843  7e99 20ed10             	jsr peeka0
   844  7e9c 641c641e           	+CLR32 d7			; negative
   845  7ea0 a500               	lda d0
   846  7ea2 29ff00             	and #$00ff
   847  7ea5 c92d00             	cmp #'-'
   848  7ea8 d004               	bne @pl
   849  7eaa e61c               	inc d7
   850  7eac 8005               	bra @sg
   851                          @pl:
   852  7eae c92b00             	cmp #'+'
   853  7eb1 d006               	bne @n
   854                          @sg:
   855  7eb3 e620d002e622       	+INC32 a0
   856                          @n:
   857  7eb9 a720               	lda [a0]
   858  7ebb 29ff00             	and #$00ff
   859  7ebe c92e00             	cmp #'.'
   860  7ec1 f00a               	beq @p
   861  7ec3 c92600             	cmp #'&'
   862  7ec6 f005               	beq @p
   863  7ec8 20457c             	jsr nm_dig
   864  7ecb b02a               	bcs @none
   865                          @p:
   866  7ecd 209e7c             	jsr parsenum			; (keeps D7)
   867  7ed0 a502               	lda d0+2
   868  7ed2 3023               	bmi @none
   869  7ed4 a51c               	lda d7
   870  7ed6 f00d               	beq @e
   871  7ed8 d422d420           	+PUSH32 a0
   872  7edc 203c41             	jsr negva
   873  7edf 688520688522       	+POP32 a0
   874                          @e:
   875  7ee5 20ed10             	jsr peeka0
   876  7ee8 a500               	lda d0
   877  7eea 29ff00             	and #$00ff
   878  7eed f003               	beq @s
   879  7eef a90100             	lda #1
   880                          @s:
   881  7ef2 6402               	stz d0+2
   882  7ef4 8500               	sta d0
   883  7ef6 60                 	rts
   884                          @none:
   885  7ef7 64006402           	+CLR32 d0
   886  7efb 64046406           	+CLR32 d1
   887  7eff 206884             	jsr setint
   888  7f02 a9ffff             	lda #$ffff
   889  7f05 8500               	sta d0
   890  7f07 8502               	sta d0+2
   891  7f09 60                 	rts
   892                          
   893                          ; ---------------------------------------------------------------- strings
   894                          
   895                          ; D1 = (D0 + 1) and -2
   896                          nm_even:
   897  7f0a 18                 	clc
   898  7f0b a500               	lda d0
   899  7f0d 690100             	adc #1
   900  7f10 29feff             	and #$fffe
   901  7f13 8504               	sta d1
   902  7f15 a502               	lda d0+2
   903  7f17 690000             	adc #0
   904  7f1a 8506               	sta d1+2
   905  7f1c 60                 	rts
   906                          
   907                          ; room for D0 bytes of temporary string -> A0. keeps D0
   908                          talloc:
   909  7f1d 200a7f             	jsr nm_even
   910  7f20 a02000b7388520c8...	+LDD32 D_TMPPTR,a0
   911  7f2d 38a520e5048520a5...	+SUB32 d1,a0
   912  7f3a a01e00             	ldy #D_STRTOP+2
   913  7f3d a522               	lda a0+2
   914  7f3f d738               	cmp [a6],y
   915  7f41 d007               	bne @c
   916  7f43 a01c00             	ldy #D_STRTOP
   917  7f46 a520               	lda a0
   918  7f48 d738               	cmp [a6],y
   919                          @c:
   920  7f4a b003               	bcs @ok
   921  7f4c 4c8f78             	jmp nm_om
   922                          @ok:
   923  7f4f a02000a5209738c8...	+STD32 a0,D_TMPPTR
   924  7f5c 60                 	rts
   925                          
   926                          ; copy D0 bytes from A0 to A1 (A0 and A1 end after them, D0 = 0)
   927                          copyb:
   928  7f5d a500               	lda d0
   929  7f5f 0502               	ora d0+2
   930  7f61 f03f               	beq @r
   931  7f63 a00000             	ldy #0
   932  7f66 a600               	ldx d0				; X: the count mod 65536, D0+2: the 64K rounds left
   933  7f68 d002               	bne @l
   934  7f6a c602               	dec d0+2
   935                          @l:
   936  7f6c e220               	+A8
   937  7f6e b720               	lda [a0],y
   938  7f70 9724               	sta [a1],y
   939  7f72 c220               	+A16
   940  7f74 c8                 	iny
   941  7f75 d004               	bne @n
   942  7f77 e622               	inc a0+2
   943  7f79 e626               	inc a1+2
   944                          @n:
   945  7f7b ca                 	dex
   946  7f7c d0ee               	bne @l
   947  7f7e a502               	lda d0+2
   948  7f80 f004               	beq @d
   949  7f82 c602               	dec d0+2
   950  7f84 80e6               	bra @l
   951                          @d:
   952  7f86 6400               	stz d0
   953  7f88 98                 	tya
   954  7f89 18                 	clc
   955  7f8a 6520               	adc a0
   956  7f8c 8520               	sta a0
   957  7f8e a522               	lda a0+2
   958  7f90 690000             	adc #0
   959  7f93 8522               	sta a0+2
   960  7f95 98                 	tya
   961  7f96 18                 	clc
   962  7f97 6524               	adc a1
   963  7f99 8524               	sta a1
   964  7f9b a526               	lda a1+2
   965  7f9d 690000             	adc #0
   966  7fa0 8526               	sta a1+2
   967                          @r:
   968  7fa2 60                 	rts
   969                          
   970                          ; VA = a new temporary string of D0 bytes -> A0 = where to put them. keeps D0
   971                          mkstr:
   972  7fa3 a502               	lda d0+2
   973  7fa5 d026               	bne nm_lsj
   974  7fa7 201d7f             	jsr talloc
   975                          nm_setstr:
   976  7faa a90300             	lda #T_STR
   977  7fad a080009738         	+STD D_VA
   978  7fb2 a08400a5209738c8...	+STD32 a0,D_VA+4
   979  7fbf a08800a5009738c8...	+STD32 d0,D_VA+8
   980  7fcc 60                 	rts
   981                          nm_lsj:
   982  7fcd 4c9578             	jmp nm_ls
   983                          
   984                          ; VA = VB + VA (strings)
   985                          concat:
   986  7fd0 a09800b7388500c8...	+LDD32 D_VB+8,d0
   987  7fdd a08800             	ldy #D_VA+8
   988  7fe0 18                 	clc
   989  7fe1 a500               	lda d0
   990  7fe3 7738               	adc [a6],y
   991  7fe5 8500               	sta d0
   992  7fe7 c8                 	iny
   993  7fe8 c8                 	iny
   994  7fe9 a502               	lda d0+2
   995  7feb 7738               	adc [a6],y
   996  7fed 8502               	sta d0+2
   997  7fef d0dc               	bne nm_lsj
   998  7ff1 201d7f             	jsr talloc
   999  7ff4 a5208524a5228526   	+MOV32 a0,a1
  1000  7ffc d422d420           	+PUSH32 a0
  1001  8000 d402d400           	+PUSH32 d0
  1002  8004 a09400b7388520c8...	+LDD32 D_VB+4,a0
  1003  8011 a09800b7388500c8...	+LDD32 D_VB+8,d0
  1004  801e 205d7f             	jsr copyb
  1005  8021 a08400b7388520c8...	+LDD32 D_VA+4,a0
  1006  802e a08800b7388500c8...	+LDD32 D_VA+8,d0
  1007  803b 205d7f             	jsr copyb
  1008  803e 688500688502       	+POP32 d0
  1009  8044 688520688522       	+POP32 a0
  1010  804a 825dff             	brl nm_setstr
  1011                          
  1012                          ; nm_sz = the size of a heap block holding as many characters as the long at direct
  1013                          ; page X (BLKSIZE: ((n + 1) and -2) + 8)
  1014                          nm_bsz:
  1015  804d 18                 	clc
  1016  804e b500               	lda 0,x
  1017  8050 690900             	adc #9
  1018  8053 29feff             	and #$fffe
  1019  8056 85ac               	sta nm_sz
  1020  8058 b502               	lda 2,x
  1021  805a 690000             	adc #0
  1022  805d 85ae               	sta nm_sz+2
  1023  805f 60                 	rts
  1024                          
  1025                          ; D1 = BLKSIZE(D0)
  1026                          nm_blksz:
  1027  8060 a20000             	ldx #d0
  1028  8063 204d80             	jsr nm_bsz
  1029  8066 a5ac8504a5ae8506   	+MOV32 nm_sz,d1
  1030  806e 60                 	rts
  1031                          
  1032                          ; A0 = STRTOP, A2 = A0 + D1: carry set if A2 <= TMPPTR (it fits)
  1033                          nm_fit:
  1034  806f a01c00b7388520c8...	+LDD32 D_STRTOP,a0
  1035  807c 18                 	clc
  1036  807d a520               	lda a0
  1037  807f 6504               	adc d1
  1038  8081 8528               	sta a2
  1039  8083 a522               	lda a0+2
  1040  8085 6506               	adc d1+2
  1041  8087 852a               	sta a2+2
  1042  8089 a02200             	ldy #D_TMPPTR+2
  1043  808c b738               	lda [a6],y
  1044  808e c52a               	cmp a2+2
  1045  8090 d007               	bne @r
  1046  8092 a02000             	ldy #D_TMPPTR
  1047  8095 b738               	lda [a6],y
  1048  8097 c528               	cmp a2
  1049                          @r:
  1050  8099 60                 	rts
  1051                          
  1052                          ; store the string VA in the descriptor at A1 (a string variable)
  1053                          strassign:
  1054  809a a08800b7388500c8...	+LDD32 D_VA+8,d0
  1055  80a7 a500               	lda d0
  1056  80a9 0502               	ora d0+2
  1057  80ab d018               	bne @ne
  1058  80ad 20a281             	jsr freestr			; empty
  1059  80b0 a90000             	lda #0
  1060  80b3 8724               	sta [a1]
  1061  80b5 a00200             	ldy #2
  1062  80b8 9724               	sta [a1],y
  1063  80ba a00400             	ldy #4
  1064  80bd 9724               	sta [a1],y
  1065  80bf a00600             	ldy #6
  1066  80c2 9724               	sta [a1],y
  1067  80c4 60                 	rts
  1068                          @ne:
  1069  80c5 206080             	jsr nm_blksz
  1070  80c8 206f80             	jsr nm_fit
  1071  80cb b045               	bcs @ok
  1072  80cd d402d400           	+PUSH32 d0
  1073  80d1 d406d404           	+PUSH32 d1
  1074  80d5 d426d424           	+PUSH32 a1
  1075  80d9 18a5386984008540...	+LEAD D_VA+4,t0			; the source can move too
  1076  80e8 a04400a5409738c8...	+STD32 t0,D_GCROOT
  1077  80f5 203c82             	jsr gc
  1078  80f8 688524688526       	+POP32 a1
  1079  80fe 688504688506       	+POP32 d1
  1080  8104 688500688502       	+POP32 d0
  1081  810a 206f80             	jsr nm_fit
  1082  810d b003               	bcs @ok
  1083  810f 4c8f78             	jmp nm_om
  1084                          @ok:
  1085  8112 a01c00a5289738c8...	+STD32 a2,D_STRTOP
  1086  811f a524               	lda a1				; owner
  1087  8121 8720               	sta [a0]
  1088  8123 a00200             	ldy #2
  1089  8126 a526               	lda a1+2
  1090  8128 9720               	sta [a0],y
  1091  812a a00400             	ldy #4				; length
  1092  812d a500               	lda d0
  1093  812f 9720               	sta [a0],y
  1094  8131 a00600             	ldy #6
  1095  8134 a502               	lda d0+2
  1096  8136 9720               	sta [a0],y
  1097  8138 18a5206908008520...	+ADDI32 8,a0
  1098  8147 a520852ca522852e   	+MOV32 a0,a3			; the characters
  1099  814f d402d400           	+PUSH32 d0
  1100  8153 d426d424           	+PUSH32 a1
  1101  8157 d42ed42c           	+PUSH32 a3
  1102  815b a5208524a5228526   	+MOV32 a0,a1
  1103  8163 a08400b7388520c8...	+LDD32 D_VA+4,a0
  1104  8170 205d7f             	jsr copyb
  1105  8173 68852c68852e       	+POP32 a3
  1106  8179 688524688526       	+POP32 a1
  1107  817f 688500688502       	+POP32 d0
  1108  8185 20a281             	jsr freestr
  1109  8188 a52c               	lda a3
  1110  818a 8724               	sta [a1]
  1111  818c a00200             	ldy #2
  1112  818f a52e               	lda a3+2
  1113  8191 9724               	sta [a1],y
  1114  8193 a00400             	ldy #4
  1115  8196 a500               	lda d0
  1116  8198 9724               	sta [a1],y
  1117  819a a00600             	ldy #6
  1118  819d a502               	lda d0+2
  1119  819f 9724               	sta [a1],y
  1120                          nm_rts:
  1121  81a1 60                 	rts
  1122                          
  1123                          ; the descriptor at A1 lets go of its heap block. keeps D0/A1/A3
  1124                          freestr:
  1125  81a2 a724               	lda [a1]
  1126  81a4 8508               	sta d2
  1127  81a6 a00200             	ldy #2
  1128  81a9 b724               	lda [a1],y
  1129  81ab 850a               	sta d2+2
  1130  81ad 0508               	ora d2
  1131  81af f0f0               	beq nm_rts
  1132  81b1 a508               	lda d2				; only a heap block can be let go of (a parameter can
  1133  81b3 4a                 	lsr				; point at program text or a temporary string)
  1134  81b4 b0eb               	bcs nm_rts
  1135  81b6 a01800b7388540c8...	+LDD32 D_STRBOT,t0
  1136  81c3 a50ac542d004a508...	+CMP32 t0,d2
  1137  81cd 906c               	bcc @r
  1138  81cf a01c00b7388540c8...	+LDD32 D_STRTOP,t0
  1139  81dc a50ac542d004a508...	+CMP32 t0,d2
  1140  81e6 b053               	bcs @r
  1141  81e8 38                 	sec
  1142  81e9 a508               	lda d2
  1143  81eb e90800             	sbc #8
  1144  81ee 8528               	sta a2
  1145  81f0 a50a               	lda d2+2
  1146  81f2 e90000             	sbc #0
  1147  81f5 852a               	sta a2+2
  1148  81f7 a728               	lda [a2]			; the block's owner must be A1
  1149  81f9 c524               	cmp a1
  1150  81fb d03e               	bne @r
  1151  81fd a00200             	ldy #2
  1152  8200 b728               	lda [a2],y
  1153  8202 c526               	cmp a1+2
  1154  8204 d035               	bne @r
  1155  8206 a90000             	lda #0
  1156  8209 8728               	sta [a2]
  1157  820b 9728               	sta [a2],y
  1158  820d a00400             	ldy #4				; its length
  1159  8210 b728               	lda [a2],y
  1160  8212 8540               	sta t0
  1161  8214 a00600             	ldy #6
  1162  8217 b728               	lda [a2],y
  1163  8219 8542               	sta t0+2
  1164  821b a24000             	ldx #t0
  1165  821e 204d80             	jsr nm_bsz
  1166  8221 a5ac8504a5ae8506   	+MOV32 nm_sz,d1
  1167  8229 a02400             	ldy #D_GARBAGE
  1168  822c 18                 	clc
  1169  822d b738               	lda [a6],y
  1170  822f 6504               	adc d1
  1171  8231 9738               	sta [a6],y
  1172  8233 c8                 	iny
  1173  8234 c8                 	iny
  1174  8235 b738               	lda [a6],y
  1175  8237 6506               	adc d1+2
  1176  8239 9738               	sta [a6],y
  1177                          @r:
  1178  823b 60                 	rts
  1179                          
  1180                          ; garbage collection: slide the live strings in the heap down over the dead ones. A live
  1181                          ; block's owner still points at it. D_GCROOT, if set, is one more string pointer to update.
  1182                          ; keeps all the pseudo registers
  1183                          gc:
  1184  823c a05c07b7388580c8...	+LDD32 D_GCFLOOR,nm_p		; in an FN/PROC call: only what the call made
  1185  8249 a5800582           	+TST32 nm_p
  1186  824d d00d               	bne @fl
  1187  824f a01800b7388580c8...	+LDD32 D_STRBOT,nm_p
  1188                          @fl:
  1189  825c a5808584a5828586   	+MOV32 nm_p,nm_q		; nm_p: from, nm_q: to
  1190  8264 a01c00b73885a4c8...	+LDD32 D_STRTOP,nm_top
  1191  8271 a04400b73885b4c8...	+LDD32 D_GCROOT,nm_root
  1192                          @l:
  1193  827e a582c5a6d004a580...	+CMP32 nm_top,nm_p
  1194  8288 9042               	bcc @go
  1195  828a a01c00a5849738c8...	+STD32 nm_q,D_STRTOP
  1196  8297 a02400a900009738...	+CLRD32 D_GARBAGE
  1197  82a3 a04400a900009738...	+CLRD32 D_GCROOT
  1198  82af 60                 	rts
  1199                          @same:
  1200  82b0 18a58465ac8584a5...	+ADD32 nm_sz,nm_q
  1201                          @dead:
  1202  82bd 18a58065ac8580a5...	+ADD32 nm_sz,nm_p
  1203  82ca 80b2               	bra @l
  1204                          @go:
  1205  82cc a00400             	ldy #4				; the length
  1206  82cf b780               	lda [nm_p],y
  1207  82d1 85a8               	sta nm_bl
  1208  82d3 c8                 	iny
  1209  82d4 c8                 	iny
  1210  82d5 b780               	lda [nm_p],y
  1211  82d7 85aa               	sta nm_bl+2
  1212  82d9 a2a800             	ldx #nm_bl
  1213  82dc 204d80             	jsr nm_bsz
  1214  82df a780               	lda [nm_p]			; owner
  1215  82e1 85b0               	sta nm_own
  1216  82e3 a00200             	ldy #2
  1217  82e6 b780               	lda [nm_p],y
  1218  82e8 85b2               	sta nm_own+2
  1219  82ea 05b0               	ora nm_own
  1220  82ec f0cf               	beq @dead
  1221  82ee 18                 	clc				; nm_e = from + 8
  1222  82ef a580               	lda nm_p
  1223  82f1 690800             	adc #8
  1224  82f4 85bc               	sta nm_e
  1225  82f6 a582               	lda nm_p+2
  1226  82f8 690000             	adc #0
  1227  82fb 85be               	sta nm_e+2
  1228  82fd a7b0               	lda [nm_own]
  1229  82ff c5bc               	cmp nm_e
  1230  8301 d0ba               	bne @dead
  1231  8303 b7b0               	lda [nm_own],y
  1232  8305 c5be               	cmp nm_e+2
  1233  8307 d0b4               	bne @dead
  1234  8309 18                 	clc				; the owner points at the new place
  1235  830a a584               	lda nm_q
  1236  830c 690800             	adc #8
  1237  830f 87b0               	sta [nm_own]
  1238  8311 a586               	lda nm_q+2
  1239  8313 690000             	adc #0
  1240  8316 97b0               	sta [nm_own],y
  1241  8318 a5b4               	lda nm_root
  1242  831a 05b6               	ora nm_root+2
  1243  831c f04c               	beq @mv
  1244  831e a7b4               	lda [nm_root]			; root pointer
  1245  8320 85b8               	sta nm_r
  1246  8322 b7b4               	lda [nm_root],y
  1247  8324 85ba               	sta nm_r+2
  1248  8326 a5bac5bed004a5b8...	+CMP32 nm_e,nm_r
  1249  8330 9038               	bcc @mv
  1250  8332 18a5bc65a885bca5...	+ADD32 nm_bl,nm_e
  1251  833f a5bac5bed004a5b8...	+CMP32 nm_e,nm_r
  1252  8349 f002               	beq @rt
  1253  834b b01d               	bcs @mv
  1254                          @rt:
  1255  834d 18                 	clc
  1256  834e a5b8               	lda nm_r
  1257  8350 6584               	adc nm_q
  1258  8352 85b8               	sta nm_r
  1259  8354 a5ba               	lda nm_r+2
  1260  8356 6586               	adc nm_q+2
  1261  8358 85ba               	sta nm_r+2
  1262  835a 38                 	sec
  1263  835b a5b8               	lda nm_r
  1264  835d e580               	sbc nm_p
  1265  835f 87b4               	sta [nm_root]
  1266  8361 a00200             	ldy #2
  1267  8364 a5ba               	lda nm_r+2
  1268  8366 e582               	sbc nm_p+2
  1269  8368 97b4               	sta [nm_root],y
  1270                          @mv:
  1271  836a a586c582d004a584...	+CMP32 nm_p,nm_q
  1272  8374 d003               	bne @cp
  1273  8376 4cb082             	jmp @same
  1274                          @cp:
  1275  8379 a5ae               	lda nm_sz+2			; X = words to move
  1276  837b 4a                 	lsr
  1277  837c a5ac               	lda nm_sz
  1278  837e 6a                 	ror
  1279  837f aa                 	tax
  1280  8380 a00000             	ldy #0
  1281                          @c:
  1282  8383 b780               	lda [nm_p],y
  1283  8385 9784               	sta [nm_q],y
  1284  8387 c8                 	iny
  1285  8388 c8                 	iny
  1286  8389 d004               	bne @cn
  1287  838b e682               	inc nm_p+2
  1288  838d e686               	inc nm_q+2
  1289                          @cn:
  1290  838f ca                 	dex
  1291  8390 d0f1               	bne @c
  1292  8392 98                 	tya
  1293  8393 18                 	clc
  1294  8394 6580               	adc nm_p
  1295  8396 8580               	sta nm_p
  1296  8398 a582               	lda nm_p+2
  1297  839a 690000             	adc #0
  1298  839d 8582               	sta nm_p+2
  1299  839f 98                 	tya
  1300  83a0 18                 	clc
  1301  83a1 6584               	adc nm_q
  1302  83a3 8584               	sta nm_q
  1303  83a5 a586               	lda nm_q+2
  1304  83a7 690000             	adc #0
  1305  83aa 8586               	sta nm_q+2
  1306  83ac 82cffe             	brl @l
  1307                          
  1308                          ; ---------------------------------------------------------------- evaluation helpers
  1309                          
  1310                          evalnum:
  1311  83af 207a3f             	jsr eval
  1312  83b2 a08000b738         	+LDD D_VA
  1313  83b7 c90300             	cmp #T_STR
  1314  83ba f001               	beq @tm
  1315  83bc 60                 	rts
  1316                          @tm:
  1317  83bd 4c8978             	jmp nm_tm
  1318                          
  1319                          evalstr:
  1320  83c0 207a3f             	jsr eval
  1321  83c3 a08000b738         	+LDD D_VA
  1322  83c8 c90300             	cmp #T_STR
  1323  83cb d001               	bne @tm
  1324  83cd 60                 	rts
  1325                          @tm:
  1326  83ce 4c8978             	jmp nm_tm
  1327                          
  1328                          ; -> D0:D1
  1329                          evalint:
  1330  83d1 20af83             	jsr evalnum
  1331  83d4 18a5386980008520...	+LEAD D_VA,a0
  1332  83e3 4c9b78             	jmp toint
  1333                          
  1334                          ; a 24 bit address -> D1
  1335                          evaladdr:
  1336  83e6 20d183             	jsr evalint
  1337  83e9 a506               	lda d1+2
  1338  83eb c90001             	cmp #$0100
  1339  83ee 800c               	bra nm_chk
  1340                          
  1341                          ; 0-255 -> D1
  1342                          evalbyte:
  1343  83f0 20d183             	jsr evalint
  1344  83f3 a506               	lda d1+2
  1345  83f5 d00e               	bne nm_fcj
  1346  83f7 a504               	lda d1
  1347  83f9 c90001             	cmp #256
  1348                          nm_chk:					; carry clear and D0 = 0, or Illegal function call
  1349  83fc b007               	bcs nm_fcj
  1350  83fe a500               	lda d0
  1351  8400 0502               	ora d0+2
  1352  8402 d001               	bne nm_fcj
  1353  8404 60                 	rts
  1354                          nm_fcj:
  1355  8405 4c8378             	jmp nm_fc
  1356                          
  1357                          ; a condition -> D0 = 0 if false (Z set if so)
  1358                          evaltruth:
  1359  8408 20af83             	jsr evalnum
  1360  840b a08000b738         	+LDD D_VA
  1361  8410 c90100             	cmp #T_INT
  1362  8413 d021               	bne @f
  1363  8415 a08400b7388500c8...	+LDD32 D_VA+4,d0
  1364  8422 a08800             	ldy #D_VA+8
  1365  8425 b738               	lda [a6],y
  1366  8427 0500               	ora d0
  1367  8429 8500               	sta d0
  1368  842b c8                 	iny
  1369  842c c8                 	iny
  1370  842d b738               	lda [a6],y
  1371  842f 0502               	ora d0+2
  1372  8431 8502               	sta d0+2
  1373  8433 0500               	ora d0
  1374  8435 60                 	rts
  1375                          @f:
  1376  8436 20d777             	jsr nm_vain
  1377  8439 202b78             	jsr nm_class
  1378  843c 290100             	and #1
  1379  843f 490100             	eor #1
  1380  8442 6402               	stz d0+2
  1381  8444 8500               	sta d0
  1382  8446 60                 	rts
  1383                          
  1384                          ; ( number ) -> VA
  1385                          pnum:
  1386  8447 a92800850020fe0f   	+EXPECT '('
  1387  844f 20af83             	jsr evalnum
  1388  8452 800b               	bra nm_close
  1389                          
  1390                          ; ( string ) -> VA
  1391                          pstrarg:
  1392  8454 a92800850020fe0f   	+EXPECT '('
  1393  845c 20c083             	jsr evalstr
  1394                          nm_close:
  1395  845f a92900850020fe0f   	+EXPECT ')'
  1396  8467 60                 	rts
  1397                          
  1398                          ; VA = the integer D0:D1
  1399                          setint:
  1400  8468 a90100             	lda #T_INT
  1401  846b a080009738         	+STD D_VA
  1402  8470 a08400             	ldy #D_VA+4
  1403  8473 a20000             	ldx #0
  1404  8476 b500               -	lda d0,x
  1405  8478 9738               	sta [a6],y
  1406  847a c8                 	iny
  1407  847b c8                 	iny
  1408  847c e8                 	inx
  1409  847d e8                 	inx
  1410  847e e00800             	cpx #8
  1411  8481 d0f3               	bne -
  1412  8483 60                 	rts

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
    16  8484 204784             	jsr pnum
    17  8487 20f184             	jsr fu_vaflt
    18  848a a08400             	ldy #D_VA+4
    19                          ; the float at D_Y(A6) -> FACC (fu_yarg: -> FARG). changes A, X, Y, t0
    20                          fu_yacc:
    21  848d a20000             	ldx #0
    22                          fu_yfp:
    23  8490 a90500             	lda #5
    24  8493 8540               	sta t0
    25  8495 b738               -	lda [a6],y
    26  8497 9fe0fc1b           	sta FPACC,x
    27  849b c8                 	iny
    28  849c c8                 	iny
    29  849d e8                 	inx
    30  849e e8                 	inx
    31  849f c640               	dec t0
    32  84a1 d0f2               	bne -
    33  84a3 60                 	rts
    34                          fu_yarg:
    35  84a4 a21000             	ldx #FPARG-FPACC
    36  84a7 80e7               	bra fu_yfp
    37                          
    38                          ; FACC -> the float at D_Y(A6). changes A, X, Y
    39                          fu_accy:
    40  84a9 a20000             	ldx #0
    41  84ac bfe0fc1b           -	lda FPACC,x
    42  84b0 9738               	sta [a6],y
    43  84b2 c8                 	iny
    44  84b3 c8                 	iny
    45  84b4 e8                 	inx
    46  84b5 e8                 	inx
    47  84b6 e00a00             	cpx #10
    48  84b9 d0f1               	bne -
    49  84bb 60                 	rts
    50                          
    51                          ; FP command: write A (8 bits) to the switch at IO+X -> A = FPCOND (16 bits, Z if 0)
    52                          fu_class:
    53  84bc a92000             	lda #X
    54  84bf a25300             	ldx #FP_CLASS-IO
    55                          fu_fp:
    56  84c2 e220               	+A8
    57  84c4 9f00fc1b           	sta IO,x
    58  84c8 c220               	+A16
    59  84ca afbffc1b           	lda FPCOND
    60  84ce 29ff00             	and #$00ff
    61  84d1 60                 	rts
    62                          
    63                          fu_positive:
    64  84d2 20bc84             	jsr fu_class
    65  84d5 290300             	and #3
    66  84d8 d011               	bne fcerr
    67  84da 60                 	rts
    68                          
    69                          ; A = the byte limit check: D0:D1 must be 0-255 (fu_u8) or 0-65535 (fu_u16)
    70                          fu_u8:
    71  84db a504               	lda d1
    72  84dd c90001             	cmp #256
    73  84e0 b009               	bcs fcerr
    74                          fu_u16:
    75  84e2 a500               	lda d0
    76  84e4 0502               	ora d0+2
    77  84e6 0506               	ora d1+2
    78  84e8 d001               	bne fcerr
    79  84ea 60                 	rts
    80                          
    81                          fcerr:
    82  84eb a906004c721f       	+ERROR E_FC
    83                          
    84                          ; VA to a float / an integer (-> D0:D1), in place
    85                          fu_vaflt:
    86  84f1 18a5386980008520...	+LEAD D_VA,a0
    87  8500 4cf378             	jmp toflt
    88                          fu_vaint:
    89  8503 18a5386980008520...	+LEAD D_VA,a0
    90  8512 4c9b78             	jmp toint
    91                          
    92                          ; VA (a string) -> A0 = its text, D0 = its length
    93                          fu_vastr:
    94  8515 a08400b7388520c8...	+LDD32 D_VA+4,a0
    95  8522 a08800b7388500c8...	+LDD32 D_VA+8,d0
    96  852f 60                 	rts
    97                          
    98                          ; Z set if the next character at A5 (after spaces) is A. fu_take also takes it
    99                          fu_isnext:
   100  8530 48                 	pha
   101  8531 20ed0f             	jsr peek
   102  8534 68                 	pla
   103  8535 4500               	eor d0
   104  8537 29ff00             	and #$00ff
   105  853a 60                 	rts
   106                          fu_take:
   107  853b 203085             	jsr fu_isnext
   108  853e d009               	bne +
   109  8540 e634d002e636       	+INC32 a5
   110  8546 a90000             	lda #0
   111  8549 60                 +	rts
   112                          
   113                          ; VA = an integer: fu_setsx: A (signed 16 bits); fu_set32s: D1 (signed 32 bits);
   114                          ; fu_setb: A.b; fu_setw: A.w; fu_setd1: D1 (unsigned); fu_zero: 0
   115                          fu_setsx:
   116  854a 8504               	sta d1
   117  854c 0a                 	asl
   118  854d a90000             	lda #0
   119  8550 9001               	bcc +
   120  8552 3a                 	dec
   121  8553 8506               +	sta d1+2
   122  8555 801a               	bra fu_setd0a
   123                          fu_set32s:
   124  8557 a506               	lda d1+2
   125  8559 0a                 	asl
   126  855a a90000             	lda #0
   127  855d 9012               	bcc fu_setd0a
   128  855f 3a                 	dec
   129  8560 800f               	bra fu_setd0a
   130                          fu_zero:
   131  8562 a90000             	lda #0
   132  8565 8003               	bra fu_setw
   133                          fu_setb:
   134  8567 29ff00             	and #$00ff
   135                          fu_setw:
   136  856a 8504               	sta d1
   137  856c 6406               	stz d1+2
   138                          fu_setd1:
   139  856e a90000             	lda #0
   140                          fu_setd0a:
   141  8571 8500               	sta d0
   142  8573 8502               	sta d0+2
   143  8575 4c6884             	jmp setint
   144                          
   145                          fn_sgn:
   146  8578 204784             	jsr pnum
   147  857b a08000b738         	+LDD D_VA
   148  8580 c90100             	cmp #T_INT
   149  8583 d01a               	bne @f
   150  8585 a08600             	ldy #D_VA+6
   151  8588 b738               	lda [a6],y			; the top word
   152  858a 302c               	bmi @neg
   153  858c a08400             	ldy #D_VA+4
   154  858f 1738               	ora [a6],y
   155  8591 a08800             	ldy #D_VA+8
   156  8594 1738               	ora [a6],y
   157  8596 a08a00             	ldy #D_VA+10
   158  8599 1738               	ora [a6],y
   159  859b f0ad               	beq fu_setsx
   160  859d 800f               	bra @one
   161                          @f:
   162  859f a08400             	ldy #D_VA+4
   163  85a2 208d84             	jsr fu_yacc
   164  85a5 20bc84             	jsr fu_class
   165  85a8 4a                 	lsr
   166  85a9 b008               	bcs @zero
   167  85ab 4a                 	lsr
   168  85ac b00a               	bcs @neg
   169                          @one:
   170  85ae a90100             	lda #1
   171  85b1 8097               	bra fu_setsx
   172                          @zero:
   173  85b3 a90000             	lda #0
   174  85b6 8092               	bra fu_setsx
   175                          @neg:
   176  85b8 a9ffff             	lda #$ffff
   177  85bb 808d               	bra fu_setsx
   178                          
   179                          ; INT(number or string): the largest integer not above it. A string that isn't a number is 0
   180                          ; (fn_round: A = the FP_FUNC command instead of D6)
   181                          fn_int:
   182  85bd a92400             	lda #X+4			; floor
   183                          fn_round:
   184  85c0 48                 	pha
   185  85c1 208d8c             	jsr pnum0
   186  85c4 a08000b738         	+LDD D_VA
   187  85c9 c90300             	cmp #T_STR
   188  85cc d00f               	bne @n
   189  85ce 201585             	jsr fu_vastr
   190  85d1 205b7e             	jsr strnum
   191  85d4 a5000502           	+TST32 d0
   192  85d8 f003               	beq @n
   193  85da 68                 	pla
   194  85db 8085               	bra fu_zero
   195                          @n:
   196  85dd a08000b738         	+LDD D_VA
   197  85e2 c90100             	cmp #T_INT
   198  85e5 f021               	beq @r
   199  85e7 a08400             	ldy #D_VA+4
   200  85ea 208d84             	jsr fu_yacc
   201  85ed 68                 	pla
   202  85ee a25200             	ldx #FP_FUNC-IO
   203  85f1 20c284             	jsr fu_fp
   204  85f4 a92000             	lda #X
   205  85f7 a25400             	ldx #FP_ISAVEC-IO
   206  85fa 20c284             	jsr fu_fp
   207  85fd 292000             	and #$20
   208  8600 d008               	bne @ov
   209  8602 206478             	jsr rdfpint
   210  8605 4c6884             	jmp setint
   211                          @r:
   212  8608 68                 	pla
   213  8609 60                 	rts
   214                          @ov:
   215  860a a904004c721f       	+ERROR E_OV
   216                          
   217                          fn_fix:
   218  8610 a92600             	lda #X+6			; toward zero
   219  8613 80ab               	bra fn_round
   220                          fn_cint:
   221  8615 a92700             	lda #X+7			; nearest
   222  8618 80a6               	bra fn_round
   223                          
   224                          fn_abs:
   225  861a 204784             	jsr pnum
   226  861d a08000b738         	+LDD D_VA
   227  8622 c90100             	cmp #T_INT
   228  8625 d00a               	bne @f
   229  8627 a08600             	ldy #D_VA+6
   230  862a b738               	lda [a6],y
   231  862c 100d               	bpl @r
   232  862e 4c3c41             	jmp negva
   233                          @f:
   234  8631 a08c00             	ldy #D_VA+12			; the sign and exponent word
   235  8634 b738               	lda [a6],y
   236  8636 29ff7f             	and #$7fff
   237  8639 9738               	sta [a6],y
   238                          @r:
   239  863b 60                 	rts
   240                          
   241                          fn_sqr:
   242  863c 208484             	jsr pflt
   243  863f 20bc84             	jsr fu_class
   244  8642 290200             	and #2
   245  8645 f003               	beq +
   246  8647 4ceb84             	jmp fcerr
   247  864a a92100             +	lda #X+1
   248  864d 805f               	bra fu_fpfunc
   249                          
   250                          fn_log:
   251  864f 208484             	jsr pflt
   252  8652 20d284             	+POSITIVE
   253  8655 a92000             	lda #X
   254  8658 a24600             	ldx #FP_LN-IO
   255  865b 8054               	bra fu_fpres
   256                          
   257                          fn_log10:
   258  865d 208484             	jsr pflt
   259  8660 20d284             	+POSITIVE
   260  8663 a92000             	lda #X+0
   261  8666 8046               	bra fu_fpfunc
   262                          
   263                          fn_exp:
   264  8668 a92000             	lda #X
   265  866b a24900             	ldx #FP_EXP-IO
   266  866e 8035               	bra fu_pfx
   267                          fn_sin:
   268  8670 a92000             	lda #X
   269  8673 a24a00             	ldx #FP_SIN-IO
   270  8676 802d               	bra fu_pfx
   271                          fn_cos:
   272  8678 a92000             	lda #X
   273  867b a24b00             	ldx #FP_COS-IO
   274  867e 8025               	bra fu_pfx
   275                          fn_tan:
   276  8680 a92000             	lda #X
   277  8683 a24c00             	ldx #FP_TAN-IO
   278  8686 801d               	bra fu_pfx
   279                          fn_atn:
   280  8688 a92000             	lda #X
   281  868b a24d00             	ldx #FP_ATN-IO
   282  868e 8015               	bra fu_pfx
   283                          fn_asn:
   284  8690 a92800             	lda #X+8
   285  8693 800d               	bra fu_pffunc
   286                          fn_acs:
   287  8695 a92900             	lda #X+9
   288  8698 8008               	bra fu_pffunc
   289                          
   290                          fn_pi:
   291  869a a93000             	lda #X+16
   292  869d a24000             	ldx #FP_INIT-IO
   293  86a0 800f               	bra fu_fpres
   294                          
   295                          ; ( number ) to FACC, then the FP command A at IO+X, then fresult (fu_pffunc: an FP_FUNC)
   296                          fu_pffunc:
   297  86a2 a25200             	ldx #FP_FUNC-IO
   298                          fu_pfx:
   299  86a5 48                 	pha
   300  86a6 da                 	phx
   301  86a7 208484             	jsr pflt
   302  86aa fa                 	plx
   303  86ab 68                 	pla
   304  86ac 8003               	bra fu_fpres
   305                          fu_fpfunc:
   306  86ae a25200             	ldx #FP_FUNC-IO
   307                          fu_fpres:
   308  86b1 20c284             	jsr fu_fp
   309                          ; FACC -> VA, after checking it
   310                          fresult:
   311  86b4 203d78             	jsr fcheck
   312  86b7 a08400             	ldy #D_VA+4
   313  86ba 20a984             	jsr fu_accy
   314  86bd a90200             	lda #T_FLT
   315  86c0 a080009738         	+STD D_VA
   316  86c5 60                 	rts
   317                          
   318                          ; D0:D1 = 8 random bytes
   319                          fu_rnd8:
   320  86c6 a20700             	ldx #7
   321  86c9 e220               	+A8
   322  86cb 8f21fc1b           -	sta IO_RANDBYTE			; makes a new random byte
   323  86cf af21fc1b           	lda IO_RANDBYTE
   324  86d3 9500               	sta d0,x
   325  86d5 ca                 	dex
   326  86d6 10f3               	bpl -
   327  86d8 c220               	+A16
   328  86da 60                 	rts
   329                          
   330                          ; RND or RND(x): a random number from 0 up to (not including) 1
   331                          fn_rnd:
   332  86db a92800             	lda #'('
   333  86de 203085             	jsr fu_isnext
   334  86e1 d003               	bne @g
   335  86e3 204784             	jsr pnum
   336                          @g:
   337  86e6 20c686             	jsr fu_rnd8
   338  86e9 a502               	lda d0+2
   339  86eb 29ff3f             	and #$3fff			; 62 bits
   340  86ee 8502               	sta d0+2
   341  86f0 204b78             	jsr wrfpint
   342  86f3 a92000             	lda #X
   343  86f6 a24700             	ldx #FP_ILOAD-IO
   344  86f9 20c284             	jsr fu_fp
   345  86fc a900008500a90040...	+LDI32 $40000000,d0		; 2^62
   346  8706 64046406           	+CLR32 d1
   347  870a 204b78             	jsr wrfpint
   348  870d a96000             	lda #XA
   349  8710 a24700             	ldx #FP_ILOAD-IO
   350  8713 20c284             	jsr fu_fp
   351  8716 a92000             	lda #X
   352  8719 a24300             	ldx #FP_DIV-IO
   353  871c 8093               	bra fu_fpres
   354                          
   355                          ; ---------------------------------------------------------------- time
   356                          
   357                          ; TIMEGET: read the clock. TIME$ and the TIME... variables all describe that moment
   358                          st_timeget:
   359  871e e220               	+A8
   360  8720 8fb2fc1b           	sta IO_CLOCK_UPDATE
   361  8724 c220               	+A16
   362  8726 60                 	rts
   363                          
   364                          ; ---------------------------------------------------------------- SLEEP, BEEP
   365                          
   366                          ; SLEEP ms: wait ms milliseconds (0 to 2^32 - 1), by the clock; Ctrl-Z stops it. It waits
   367                          ; up to 30000 ms at a time (beepnow counts within a minute). t4 = the ms left (32 bits),
   368                          ; t5 = this time's, t2 = when it began
   369                          st_sleep:
   370  8727 20d183             	jsr evalint
   371  872a a5000502           	+TST32 d0
   372  872e d04c               	bne @fc
   373  8730 a504               	lda d1
   374  8732 8550               	sta t4
   375  8734 a506               	lda d1+2
   376  8736 8552               	sta t4+2
   377                          @chunk:
   378  8738 a550               	lda t4
   379  873a 0552               	ora t4+2
   380  873c d001               	bne +
   381  873e 60                 	rts
   382  873f a552               +	lda t4+2			; this time's: up to 30000
   383  8741 d007               	bne @big
   384  8743 a550               	lda t4
   385  8745 c93175             	cmp #30001
   386  8748 9003               	bcc @small
   387                          @big:
   388  874a a93075             	lda #30000
   389                          @small:
   390  874d 8554               	sta t5
   391  874f a550               	lda t4
   392  8751 38                 	sec
   393  8752 e554               	sbc t5
   394  8754 8550               	sta t4
   395  8756 a552               	lda t4+2
   396  8758 e90000             	sbc #0
   397  875b 8552               	sta t4+2
   398  875d 202889             	jsr beepnow
   399  8760 8548               	sta t2
   400                          @w:
   401  8762 20ff1b             	jsr brkkey			; Ctrl-Z?
   402  8765 f003               	beq @nb
   403  8767 4c5824             	jmp do_break
   404                          @nb:
   405  876a 202889             	jsr beepnow
   406  876d 38                 	sec
   407  876e e548               	sbc t2
   408  8770 b004               	bcs +
   409  8772 18                 	clc
   410  8773 6960ea             	adc #60000			; (past a minute)
   411  8776 c554               +	cmp t5
   412  8778 90e8               	bcc @w
   413  877a 80bc               	bra @chunk
   414                          @fc:
   415  877c 4c8378             	jmp nm_fc
   416                          
   417                          
   418                          ; BEEP frequency, ms [, volume [, pan]]: a sine wave of 1-7000 Hz for 0-30000 ms, at a
   419                          ; volume of 0-65535 (default $B000) and a pan of -32768 (left) to 32767 (right; default
   420                          ; 0, the middle), on voice 31 (docs/audio.md), then silence. It waits (Ctrl-Z stops it). One cycle of the sine plays over and over:
   421                          ; the longest of the tables (64 samples ... 4) that the rate (frequency x samples, up to
   422                          ; 28000 a second) allows. t4 = the frequency, t5 = the time, t4+2 = the volume, t5+2 =
   423                          ; the pan, t6 = the table, t7 = its samples, t3 = the rate, t2 = when it started
   424                          st_beep:
   425  877f 20d183             	jsr evalint
   426  8782 a5000502           	+TST32 d0
   427  8786 d02f               	bne @fc1
   428  8788 a506               	lda d1+2
   429  878a d02b               	bne @fc1
   430  878c a504               	lda d1
   431  878e f027               	beq @fc1
   432  8790 c9591b             	cmp #7001
   433  8793 b022               	bcs @fc1
   434  8795 8550               	sta t4
   435  8797 a92c00850020fe0f   	+EXPECT ','
   436  879f 20d183             	jsr evalint
   437  87a2 a5000502           	+TST32 d0
   438  87a6 d00f               	bne @fc1
   439  87a8 a506               	lda d1+2
   440  87aa d00b               	bne @fc1
   441  87ac a504               	lda d1
   442  87ae c93175             	cmp #30001
   443  87b1 b004               	bcs @fc1
   444  87b3 8554               	sta t5
   445  87b5 8003               	bra +
   446                          @fc1:
   447  87b7 4c8378             	jmp nm_fc
   448  87ba a900b0             +	lda #$b000			; (the volume and the pan, if they aren't given)
   449  87bd 8552               	sta t4+2
   450  87bf 6456               	stz t5+2
   451  87c1 20ed0f             	jsr peek
   452  87c4 c92c00             	cmp #','
   453  87c7 d050               	bne @args
   454  87c9 e634d002e636       	+INC32 a5
   455  87cf 20d183             	jsr evalint			; the volume: 0-65535
   456  87d2 a5000502           	+TST32 d0
   457  87d6 d0df               	bne @fc1
   458  87d8 a506               	lda d1+2
   459  87da d0db               	bne @fc1
   460  87dc a504               	lda d1
   461  87de 8552               	sta t4+2
   462  87e0 20ed0f             	jsr peek
   463  87e3 c92c00             	cmp #','
   464  87e6 d031               	bne @args
   465  87e8 e634d002e636       	+INC32 a5
   466  87ee 20d183             	jsr evalint			; the pan: -32768 to 32767
   467  87f1 a500               	lda d0
   468  87f3 2502               	and d0+2
   469  87f5 c9ffff             	cmp #$ffff
   470  87f8 f010               	beq @neg
   471  87fa a5000502           	+TST32 d0
   472  87fe d0b7               	bne @fc1
   473  8800 a506               	lda d1+2
   474  8802 d0b3               	bne @fc1
   475  8804 a504               	lda d1
   476  8806 3039               	bmi @fc				; (32768 and up)
   477  8808 800b               	bra @pan
   478                          @neg:
   479  880a a506               	lda d1+2			; (negative: D0 is -1, D1 at least -32768)
   480  880c c9ffff             	cmp #$ffff
   481  880f d0a6               	bne @fc1
   482  8811 a504               	lda d1
   483  8813 10a2               	bpl @fc1
   484                          @pan:
   485  8815 a504               	lda d1
   486  8817 8556               	sta t5+2
   487                          @args:
   488  8819 a554               	lda t5
   489  881b d001               	bne +
   490  881d 60                 	rts
   491  881e a95389             +	lda #beepsine			; the table: 64 samples while they fit
   492  8821 8558               	sta t6
   493  8823 a94000             	lda #64
   494  8826 855c               	sta t7
   495  8828 a20000             	ldx #0
   496                          @t:
   497  882b a550               	lda t4
   498  882d dd4989             	cmp beeplim,x
   499  8830 9012               	bcc @ok
   500  8832 f010               	beq @ok
   501  8834 a558               	lda t6				; (the next table follows)
   502  8836 18                 	clc
   503  8837 655c               	adc t7
   504  8839 8558               	sta t6
   505  883b 465c               	lsr t7
   506  883d e8                 	inx
   507  883e e8                 	inx
   508  883f 80ea               	bra @t
   509                          @fc:
   510  8841 4c8378             	jmp nm_fc
   511                          @ok:
   512  8844 a550               	lda t4				; the rate: the frequency x the samples
   513  8846 a65c               	ldx t7
   514                          @m:
   515  8848 e00100             	cpx #1
   516  884b f008               	beq @g
   517  884d 0a                 	asl
   518  884e 48                 	pha
   519  884f 8a                 	txa
   520  8850 4a                 	lsr
   521  8851 aa                 	tax
   522  8852 68                 	pla
   523  8853 80f3               	bra @m
   524                          @g:
   525  8855 854c               	sta t3
   526  8857 af11fd1b           	lda IO_SND_ON			; the sound on, if it isn't (and then the mix / 1:
   527  885b 298000             	and #$0080			; BEEP alone at its full level)
   528  885e d010               	bne +
   529  8860 e220               	+A8
   530  8862 a980               	lda #$80
   531  8864 8f11fd1b           	sta IO_SND_ON
   532  8868 a900               	lda #0
   533  886a 8f28fd1b           	sta IO_SND_MIX
   534  886e c220               	+A16
   535  8870 a91d00             +	lda #(CB >> 16)			; start, end, loop start, loop end: the cycle
   536  8873 8506               	sta d1+2
   537  8875 a558               	lda t6
   538  8877 8504               	sta d1
   539  8879 a20000             	ldx #0
   540  887c 200989             	jsr beepreg
   541  887f a558               	lda t6
   542  8881 18                 	clc
   543  8882 655c               	adc t7
   544  8884 3a                 	dec
   545  8885 8504               	sta d1
   546  8887 a20100             	ldx #1
   547  888a 200989             	jsr beepreg
   548  888d a558               	lda t6
   549  888f 8504               	sta d1
   550  8891 a20200             	ldx #2
   551  8894 200989             	jsr beepreg
   552  8897 a558               	lda t6
   553  8899 18                 	clc
   554  889a 655c               	adc t7
   555  889c 3a                 	dec
   556  889d 8504               	sta d1
   557  889f a20300             	ldx #3
   558  88a2 200989             	jsr beepreg
   559  88a5 6406               	stz d1+2			; the rate
   560  88a7 a54c               	lda t3
   561  88a9 8504               	sta d1
   562  88ab a20400             	ldx #4
   563  88ae 200989             	jsr beepreg
   564  88b1 a552               	lda t4+2			; the volume, the pan, no filter
   565  88b3 8504               	sta d1
   566  88b5 a20500             	ldx #5
   567  88b8 200989             	jsr beepreg
   568  88bb a556               	lda t5+2
   569  88bd 8504               	sta d1
   570  88bf a20600             	ldx #6
   571  88c2 200989             	jsr beepreg
   572  88c5 6404               	stz d1
   573  88c7 a20700             	ldx #7
   574  88ca 200989             	jsr beepreg
   575  88cd e220               	+A8
   576  88cf a91f               	lda #BEEPVOICE
   577  88d1 8f07fd1b           	sta IO_SND_TRIGGER
   578  88d5 c220               	+A16
   579  88d7 202889             	jsr beepnow			; wait: t5 ms by the clock
   580  88da 8548               	sta t2
   581                          @w:
   582  88dc 20ff1b             	jsr brkkey			; Ctrl-Z?
   583  88df f00d               	beq @nb
   584  88e1 e220               	+A8
   585  88e3 a91f               	lda #BEEPVOICE
   586  88e5 8f09fd1b           	sta IO_SND_OFF
   587  88e9 c220               	+A16
   588  88eb 4c5824             	jmp do_break
   589                          @nb:
   590  88ee 202889             	jsr beepnow
   591  88f1 38                 	sec
   592  88f2 e548               	sbc t2
   593  88f4 b004               	bcs +
   594  88f6 18                 	clc
   595  88f7 6960ea             	adc #60000			; (past a minute)
   596  88fa c554               +	cmp t5
   597  88fc 90de               	bcc @w
   598  88fe e220               	+A8
   599  8900 a91f               	lda #BEEPVOICE
   600  8902 8f09fd1b           	sta IO_SND_OFF
   601  8906 c220               	+A16
   602  8908 60                 	rts
   603                          
   604                          ; register X of BEEP's voice = d1 (24 bits)
   605                          beepreg:
   606  8909 a504               	lda d1
   607  890b 8f02fd1b           	sta IO_SND_REG
   608  890f a506               	lda d1+2
   609  8911 29ff00             	and #$00ff
   610  8914 8f04fd1b           	sta IO_SND_REG+2
   611  8918 e220               	+A8
   612  891a 8a                 	txa
   613  891b 8f06fd1b           	sta IO_SND_REG_SELECT
   614  891f a91f               	lda #BEEPVOICE
   615  8921 8f01fd1b           	sta IO_SND_REG_WRITE
   616  8925 c220               	+A16
   617  8927 60                 	rts
   618                          
   619                          ; A = the time within the minute, in ms
   620                          beepnow:
   621  8928 e220               	+A8
   622  892a 8fb2fc1b           	sta IO_CLOCK_UPDATE
   623  892e c220               	+A16
   624  8930 afacfc1b           	lda IO_CLOCK_SECOND
   625  8934 29ff00             	and #$00ff
   626  8937 aa                 	tax
   627  8938 afa8fc1b           	lda IO_CLOCK_MS
   628  893c e00000             -	cpx #0
   629  893f f007               	beq +
   630  8941 18                 	clc
   631  8942 69e803             	adc #1000
   632  8945 ca                 	dex
   633  8946 80f4               	bra -
   634  8948 60                 +	rts
   635                          
   636                          ; the highest frequency each table can play (28000 / its samples)
   637                          beeplim:
   638  8949 b5016b03d606ac0d...	!word 437,875,1750,3500,7000
   639                          ; one cycle of a sine wave (8 bit signed), as 64 samples, then 32, 16, 8 and 4
   640                          beepsine:
   641                          	; 64 samples
   642  8953 000c1925313c4751...	!byte $00,$0c,$19,$25,$31,$3c,$47,$51,$5a,$62,$6a,$70,$75,$7a,$7d,$7e
   643  8963 7f7e7d7a75706a62...	!byte $7f,$7e,$7d,$7a,$75,$70,$6a,$62,$5a,$51,$47,$3c,$31,$25,$19,$0c
   644  8973 00f4e7dbcfc4b9af...	!byte $00,$f4,$e7,$db,$cf,$c4,$b9,$af,$a6,$9e,$96,$90,$8b,$86,$83,$82
   645  8983 818283868b90969e...	!byte $81,$82,$83,$86,$8b,$90,$96,$9e,$a6,$af,$b9,$c4,$cf,$db,$e7,$f4
   646                          	; 32 samples
   647  8993 001931475a6a757d...	!byte $00,$19,$31,$47,$5a,$6a,$75,$7d,$7f,$7d,$75,$6a,$5a,$47,$31,$19
   648  89a3 00e7cfb9a6968b83...	!byte $00,$e7,$cf,$b9,$a6,$96,$8b,$83,$81,$83,$8b,$96,$a6,$b9,$cf,$e7
   649                          	; 16 samples
   650  89b3 00315a757f755a31...	!byte $00,$31,$5a,$75,$7f,$75,$5a,$31,$00,$cf,$a6,$8b,$81,$8b,$a6,$cf
   651                          	; 8 samples
   652  89c3 005a7f5a00a681a6   	!byte $00,$5a,$7f,$5a,$00,$a6,$81,$a6
   653                          	; 4 samples
   654  89cb 007f0081           	!byte $00,$7f,$00,$81
   655                          
   656                          ; a clock byte at A0 -> VA
   657                          tbyte:
   658  89cf a720               	lda [a0]
   659  89d1 4c6785             	jmp fu_setb
   660                          ; a 16 bit little endian clock value at A0 -> D1
   661                          tword:
   662  89d4 a720               	lda [a0]
   663  89d6 8504               	sta d1
   664  89d8 6406               	stz d1+2
   665  89da 60                 	rts
   666                          
   667                          fn_tyear:
   668  89db afaffc1b           	lda IO_CLOCK_YEAR
   669  89df 4c6a85             	jmp fu_setw
   670                          fn_tms:
   671  89e2 afa8fc1b           	lda IO_CLOCK_MS
   672  89e6 4c6a85             	jmp fu_setw
   673                          fn_tmonth:
   674  89e9 afadfc1b           	lda IO_CLOCK_MONTH
   675  89ed 4c6785             	jmp fu_setb
   676                          fn_tdom:
   677  89f0 afaefc1b           	lda IO_CLOCK_DOM
   678  89f4 4c6785             	jmp fu_setb
   679                          fn_tdow:
   680  89f7 afb1fc1b           	lda IO_CLOCK_DOW
   681  89fb 4c6785             	jmp fu_setb
   682                          fn_thour:
   683  89fe afaafc1b           	lda IO_CLOCK_HOUR
   684  8a02 4c6785             	jmp fu_setb
   685                          fn_tminute:
   686  8a05 afabfc1b           	lda IO_CLOCK_MINUTE
   687  8a09 4c6785             	jmp fu_setb
   688                          fn_tsecond:
   689  8a0c afacfc1b           	lda IO_CLOCK_SECOND
   690  8a10 4c6785             	jmp fu_setb
   691                          fn_tepoch:
   692  8a13 a20200             	ldx #2				; 8 bytes, little endian: low long -> D1, high -> D0
   693  8a16 bfa0fc1b           -	lda IO_CLOCK_EPOCH,x
   694  8a1a 9504               	sta d1,x
   695  8a1c bfa4fc1b           	lda IO_CLOCK_EPOCH+4,x
   696  8a20 9500               	sta d0,x
   697  8a22 ca                 	dex
   698  8a23 ca                 	dex
   699  8a24 10f0               	bpl -
   700  8a26 4c6884             	jmp setint
   701                          
   702                          ; D1.W as D2.W decimal digits (with leading zeros, more digits if it needs them) at A1
   703                          ; (A1 advances). keeps D0-D3/A0
   704                          tdec:
   705  8a29 a504               	lda d1
   706  8a2b 8560               	sta rt_x
   707  8a2d a20000             	ldx #0				; digits (pushed on the stack, last first)
   708                          @l:
   709  8a30 6462               	stz rt_x+2
   710  8a32 a90a00             	lda #10
   711  8a35 8564               	sta rt_y
   712  8a37 da                 	phx
   713  8a38 206300             	jsr rt_divu16
   714  8a3b fa                 	plx
   715  8a3c a56a               	lda rt_r+2
   716  8a3e 093000             	ora #'0'
   717  8a41 48                 	pha
   718  8a42 e8                 	inx
   719  8a43 a568               	lda rt_r
   720  8a45 8560               	sta rt_x
   721  8a47 d0e7               	bne @l
   722                          @z:
   723  8a49 e408               	cpx d2
   724  8a4b b007               	bcs @c
   725  8a4d a93000             	lda #'0'
   726  8a50 48                 	pha
   727  8a51 e8                 	inx
   728  8a52 80f5               	bra @z
   729                          @c:
   730  8a54 68                 	pla
   731  8a55 205c8a             	jsr fu_put1
   732  8a58 ca                 	dex
   733  8a59 d0f9               	bne @c
   734  8a5b 60                 	rts
   735                          
   736                          ; the byte A at A1, A1 + 1
   737                          fu_put1:
   738  8a5c e220               	+A8
   739  8a5e 8724               	sta [a1]
   740  8a60 c220               	+A16
   741  8a62 e624d002e626       	+INC32 a1
   742  8a68 60                 	rts
   743                          
   744                          ; TIME$: the time in ISO 8601 form, YYYY-MM-DDTHH:MM:SS.mmm (local time)
   745                          fn_time:
   746  8a69 18a5386900018524...	+LEAD D_NUMBUF,a1
   747  8a78 a20000             	ldx #0
   748                          @l:
   749  8a7b da                 	phx
   750  8a7c bdd98a             	lda fu_ttab+3,x			; added to it
   751  8a7f 29ff00             	and #$00ff
   752  8a82 8504               	sta d1
   753  8a84 bdd78a             	lda fu_ttab+1,x			; digits
   754  8a87 29ff00             	and #$00ff
   755  8a8a 8508               	sta d2
   756  8a8c bdd68a             	lda fu_ttab,x			; the clock field
   757  8a8f 29ff00             	and #$00ff
   758  8a92 aa                 	tax
   759  8a93 bf00fc1b           	lda IO,x
   760  8a97 a408               	ldy d2
   761  8a99 c00200             	cpy #2
   762  8a9c d003               	bne @w
   763  8a9e 29ff00             	and #$00ff			; 2 digits: a byte
   764                          @w:
   765  8aa1 18                 	clc
   766  8aa2 6504               	adc d1
   767  8aa4 8504               	sta d1
   768  8aa6 20298a             	jsr tdec
   769  8aa9 fa                 	plx
   770  8aaa bdd88a             	lda fu_ttab+2,x			; what follows it
   771  8aad 29ff00             	and #$00ff
   772  8ab0 f009               	beq @e
   773  8ab2 205c8a             	jsr fu_put1
   774  8ab5 e8                 	inx
   775  8ab6 e8                 	inx
   776  8ab7 e8                 	inx
   777  8ab8 e8                 	inx
   778  8ab9 80c0               	bra @l
   779                          @e:
   780  8abb 18a5386900018520...	+LEAD D_NUMBUF,a0
   781  8aca 38                 	sec
   782  8acb a524               	lda a1
   783  8acd e520               	sbc a0
   784  8acf 8500               	sta d0
   785  8ad1 6402               	stz d0+2
   786  8ad3 4c738f             	jmp copystr
   787                          
   788                          fu_ttab:				; clock field, digits, what follows, added to it
   789  8ad6 af042d00           	!byte IO_CLOCK_YEAR-IO, 4, '-', 0
   790  8ada ad022d01           	!byte IO_CLOCK_MONTH-IO, 2, '-', 1
   791  8ade ae025400           	!byte IO_CLOCK_DOM-IO, 2, 'T', 0
   792  8ae2 aa023a00           	!byte IO_CLOCK_HOUR-IO, 2, ':', 0
   793  8ae6 ab023a00           	!byte IO_CLOCK_MINUTE-IO, 2, ':', 0
   794  8aea ac022e00           	!byte IO_CLOCK_SECOND-IO, 2, '.', 0
   795  8aee a8030000           	!byte IO_CLOCK_MS-IO, 3, 0, 0
   796                          
   797                          ; RNDBYTE or RNDBYTE(): a random byte, 0-255
   798                          fn_rndbyte:
   799  8af2 a92800             	lda #'('
   800  8af5 203b85             	jsr fu_take
   801  8af8 d008               	bne @g
   802  8afa a92900850020fe0f   	+EXPECT ')'
   803                          @g:
   804  8b02 e220               	+A8
   805  8b04 8f21fc1b           	sta IO_RANDBYTE
   806  8b08 af21fc1b           	lda IO_RANDBYTE
   807  8b0c c220               	+A16
   808  8b0e 4c6785             	jmp fu_setb
   809                          
   810                          ; IRND(limit): a random integer from 0 to limit-1 (limit 1 or more, up to 64 bits)
   811                          fn_irnd:
   812  8b11 204784             	jsr pnum
   813  8b14 200385             	jsr fu_vaint
   814  8b17 a502               	lda d0+2
   815  8b19 3038               	bmi @fc
   816  8b1b 0500               	ora d0
   817  8b1d 0504               	ora d1
   818  8b1f 0506               	ora d1+2
   819  8b21 f030               	beq @fc
   820  8b23 a5008508a502850a   	+MOV32 d0,d2			; the limit
   821  8b2b a504850ca506850e   	+MOV32 d1,d3
   822  8b33 20c686             	jsr fu_rnd8			; 64 random bits, top bit cleared (so it's positive)
   823  8b36 a502               	lda d0+2
   824  8b38 29ff7f             	and #$7fff
   825  8b3b 8502               	sta d0+2
   826  8b3d 208f7a             	jsr divs64			; the remainder
   827  8b40 a5088500a50a8502   	+MOV32 d2,d0
   828  8b48 a50c8504a50e8506   	+MOV32 d3,d1
   829  8b50 4c6884             	jmp setint
   830                          @fc:
   831  8b53 4ceb84             	jmp fcerr
   832                          
   833                          ; ROOT(x, n): the nth root of x (an odd root of a negative number is negative)
   834                          fn_root:
   835  8b56 a92800850020fe0f   	+EXPECT '('
   836  8b5e 20af83             	jsr evalnum
   837  8b61 20f184             	jsr fu_vaflt
   838  8b64 a08e00b738488888...	+PUSHVA
   839  8b71 a92c00850020fe0f   	+EXPECT ','
   840  8b79 20af83             	jsr evalnum
   841  8b7c a92900850020fe0f   	+EXPECT ')'
   842  8b84 a09000689738c8c8...	+POPVB				; VB = x, VA = n
   843  8b91 20f184             	jsr fu_vaflt
   844                          	; VC = 1/n
   845  8b94 a08400             	ldy #D_VA+4
   846  8b97 20a484             	jsr fu_yarg
   847  8b9a a96000             	lda #XA
   848  8b9d a25300             	ldx #FP_CLASS-IO
   849  8ba0 20c284             	jsr fu_fp
   850  8ba3 4a                 	lsr
   851  8ba4 9003               	bcc +
   852  8ba6 4ceb84             	jmp fcerr
   853                          +
   854  8ba9 a92100             	lda #X+1
   855  8bac a24000             	ldx #FP_INIT-IO
   856  8baf 20c284             	jsr fu_fp
   857  8bb2 a92000             	lda #X
   858  8bb5 a24300             	ldx #FP_DIV-IO
   859  8bb8 20c284             	jsr fu_fp
   860  8bbb a0a400             	ldy #D_VC+4
   861  8bbe 20a984             	jsr fu_accy
   862  8bc1 641c               	stz d7				; negate the result?
   863  8bc3 a09400             	ldy #D_VB+4
   864  8bc6 208d84             	jsr fu_yacc
   865  8bc9 20bc84             	jsr fu_class
   866  8bcc 290200             	and #2
   867  8bcf f049               	beq @pos
   868                          	; x < 0: n has to be an odd integer. FACC = n, FARG = n rounded
   869  8bd1 a08400             	ldy #D_VA+4
   870  8bd4 208d84             	jsr fu_yacc
   871  8bd7 a92700             	lda #X+7
   872  8bda a25200             	ldx #FP_FUNC-IO
   873  8bdd 20c284             	jsr fu_fp
   874  8be0 a20800             	ldx #8
   875  8be3 bfe0fc1b           -	lda FPACC,x
   876  8be7 9ff0fc1b           	sta FPARG,x
   877  8beb ca                 	dex
   878  8bec ca                 	dex
   879  8bed 10f4               	bpl -
   880  8bef a08400             	ldy #D_VA+4
   881  8bf2 208d84             	jsr fu_yacc
   882  8bf5 a92000             	lda #X
   883  8bf8 a24f00             	ldx #FP_CMP-IO
   884  8bfb 20c284             	jsr fu_fp
   885  8bfe 4a                 	lsr
   886  8bff 9035               	bcc @fc				; not an integer
   887  8c01 200385             	jsr fu_vaint
   888  8c04 a504               	lda d1
   889  8c06 4a                 	lsr
   890  8c07 902d               	bcc @fc				; even
   891  8c09 a09400             	ldy #D_VB+4
   892  8c0c 208d84             	jsr fu_yacc
   893  8c0f a92200             	lda #X+2			; |x|
   894  8c12 a25200             	ldx #FP_FUNC-IO
   895  8c15 20c284             	jsr fu_fp
   896  8c18 e61c               	inc d7
   897                          @pos:
   898  8c1a a0a400             	ldy #D_VC+4
   899  8c1d 20a484             	jsr fu_yarg
   900  8c20 a92000             	lda #X
   901  8c23 a24e00             	ldx #FP_POW-IO
   902  8c26 20c284             	jsr fu_fp
   903  8c29 a51c               	lda d7
   904  8c2b d003               	bne +
   905  8c2d 4cb486             	jmp fresult
   906  8c30 a92300             +	lda #X+3			; negate
   907  8c33 4cae86             	jmp fu_fpfunc
   908                          @fc:
   909  8c36 4ceb84             	jmp fcerr
   910                          
   911                          fn_peek:
   912  8c39 a92800850020fe0f   	+EXPECT '('
   913  8c41 20e683             	jsr evaladdr
   914  8c44 a92900850020fe0f   	+EXPECT ')'
   915  8c4c a704               	lda [d1]
   916  8c4e 4c6785             	jmp fu_setb
   917                          
   918                          ; FRE(x): BASIC's free memory; FRE(1)-FRE(5): the sprite area and the assets (the
   919                          ; sprite worker's spfre, through sx_fre)
   920                          fn_fre:
   921  8c51 208d8c             	jsr pnum0
   922  8c54 a08000b738         	+LDD D_VA
   923  8c59 c90300             	cmp #T_STR
   924  8c5c f029               	beq @b
   925  8c5e 18a5386980008520...	+LEAD D_VA,a0
   926  8c6d 209b78             	jsr toint
   927  8c70 a500               	lda d0
   928  8c72 0502               	ora d0+2
   929  8c74 0506               	ora d1+2
   930  8c76 d00f               	bne @b
   931  8c78 a504               	lda d1
   932  8c7a f00b               	beq @b
   933  8c7c c90600             	cmp #6
   934  8c7f b006               	bcs @b
   935  8c81 2043b0             	jsr sx_fre
   936  8c84 4c6884             	jmp setint
   937                          @b:
   938  8c87 205b04             	jsr fre
   939  8c8a 4c6884             	jmp setint
   940                          
   941                          ; ( anything ), ignored
   942                          pnum0:
   943  8c8d a92800850020fe0f   	+EXPECT '('
   944  8c95 207a3f             	jsr eval
   945  8c98 a92900850020fe0f   	+EXPECT ')'
   946  8ca0 60                 	rts
   947                          
   948                          fn_pos:
   949  8ca1 208d8c             	jsr pnum0
   950  8ca4 af14fc1b           	lda IO_CON_CURSORH		; 0 = the first column, like LOCATE
   951  8ca8 4c6785             	jmp fu_setb
   952                          
   953                          fn_lomem:
   954  8cab a5388504a53a8506   	+MOV32 a6,d1
   955  8cb3 4c6e85             	jmp fu_setd1
   956                          fn_himem:
   957  8cb6 a00800b7388504c8...	+LDD32 D_HIMEM,d1
   958  8cc3 4c6e85             	jmp fu_setd1
   959                          
   960                          ; ---------------------------------------------------------------- CALL
   961                          
   962                          ; CALL address [, A [, X [, Y]]]    (a statement)
   963                          ; CALL(address [, A ...])           (a function: X:A when it returns, X the high word)
   964                          ; JSL to the address in native mode, A/X/Y 16 bits, D = 0, DB = its bank. It returns with RTL
   965                          docall:
   966  8cc6 a90000             	lda #0
   967  8cc9 800b               	bra callcore
   968                          fn_call:
   969  8ccb a92800850020fe0f   	+EXPECT '('
   970  8cd3 a90100             	lda #1
   971                          callcore:
   972  8cd6 48                 	pha				; the form
   973  8cd7 20e683             	jsr evaladdr
   974  8cda d406d404           	+PUSH32 d1			; the address
   975  8cde f40000             	pea 0				; the count (in bytes)
   976  8ce1 f40000             	pea 0				; Y
   977  8ce4 f40000             	pea 0				; X
   978  8ce7 f40000             	pea 0				; A: the frame is S+1: A, X, Y, count, address, form
   979                          @l:
   980  8cea a92c00             	lda #','
   981  8ced 203b85             	jsr fu_take
   982  8cf0 d020               	bne @e
   983  8cf2 20d183             	jsr evalint
   984  8cf5 a307               	lda 7,s
   985  8cf7 c90600             	cmp #6
   986  8cfa 9003               	bcc +
   987  8cfc 4ceb84             	jmp fcerr			; more than three
   988  8cff 3b                 +	tsc
   989  8d00 18                 	clc
   990  8d01 6307               	adc 7,s
   991  8d03 aa                 	tax
   992  8d04 a504               	lda d1
   993  8d06 9f010000           	sta+3 1,x			; bank 0: the frame
   994  8d0a a307               	lda 7,s
   995  8d0c 1a                 	inc
   996  8d0d 1a                 	inc
   997  8d0e 8307               	sta 7,s
   998  8d10 80d8               	bra @l
   999                          @e:
  1000  8d12 a30d               	lda 13,s
  1001  8d14 f008               	beq @go
  1002  8d16 a92900850020fe0f   	+EXPECT ')'
  1003                          @go:
  1004  8d1e d436d434           	+PUSH32 a5			; (the frame is now at S+9)
  1005  8d22 d43ad438           	+PUSH32 a6
  1006  8d26 4b                 	phk				; the return address (S+12)
  1007  8d27 f4498d             	pea @ret-1
  1008  8d2a e220               	+A8
  1009  8d2c a316               	lda 22,s			; the bank of the routine, for the RTL (S+13)
  1010  8d2e 48                 	pha
  1011  8d2f c220               	+A16
  1012  8d31 a315               	lda 21,s			; the address - 1 (S+15)
  1013  8d33 3a                 	dec
  1014  8d34 48                 	pha
  1015  8d35 e220               	+A8
  1016  8d37 a319               	lda 25,s			; DB = the routine's bank
  1017  8d39 48                 	pha
  1018  8d3a ab                 	plb
  1019  8d3b c220               	+A16
  1020  8d3d a90000             	lda #0
  1021  8d40 5b                 	tcd
  1022  8d41 a313               	lda 19,s			; Y
  1023  8d43 a8                 	tay
  1024  8d44 a311               	lda 17,s			; X
  1025  8d46 aa                 	tax
  1026  8d47 a30f               	lda 15,s			; A
  1027  8d49 6b                 	rtl				; "JSL" to the routine
  1028                          @ret:
  1029  8d4a c238               	rep #$38			; back: 16 bits, binary
  1030  8d4c 4b                 	phk
  1031  8d4d ab                 	plb
  1032  8d4e 48                 	pha
  1033  8d4f a90002             	lda #BDP
  1034  8d52 5b                 	tcd
  1035  8d53 68                 	pla
  1036  8d54 8504               	sta d1
  1037  8d56 8606               	stx d1+2
  1038  8d58 68853868853a       	+POP32 a6
  1039  8d5e 688534688536       	+POP32 a5
  1040  8d64 3b                 	tsc
  1041  8d65 18                 	clc
  1042  8d66 690e00             	adc #14
  1043  8d69 1b                 	tcs
  1044  8d6a 4c5785             	jmp fu_set32s
  1045                          
  1046                          ; ---------------------------------------------------------------- string functions
  1047                          
  1048                          fn_len:
  1049  8d6d 205484             	jsr pstrarg
  1050  8d70 a08800b7388504c8...	+LDD32 D_VA+8,d1
  1051  8d7d 4c6e85             	jmp fu_setd1
  1052                          
  1053                          fn_asc:
  1054  8d80 205484             	jsr pstrarg
  1055  8d83 a08800b738c8c817...	+TSTD32 D_VA+8
  1056  8d8c d003               	bne +
  1057  8d8e 4ceb84             	jmp fcerr
  1058  8d91 201585             +	jsr fu_vastr
  1059  8d94 a720               	lda [a0]
  1060  8d96 4c6785             	jmp fu_setb
  1061                          
  1062                          ; VAL(string): the number at the start of it (0 if none)
  1063                          fn_val:
  1064  8d99 205484             	jsr pstrarg
  1065  8d9c 201585             	jsr fu_vastr
  1066  8d9f 4c5b7e             	jmp strnum
  1067                          
  1068                          fn_chr:
  1069  8da2 204784             	jsr pnum
  1070  8da5 200385             	jsr fu_vaint
  1071  8da8 20db84             	jsr fu_u8
  1072  8dab a504               	lda d1
  1073  8dad 8508               	sta d2
  1074  8daf a90100             	lda #1
  1075  8db2 4ccd91             	jmp fu_fill
  1076                          
  1077                          fn_str:
  1078  8db5 204784             	jsr pnum
  1079  8db8 20b37b             	jsr numtext
  1080  8dbb 6408               	stz d2				; add a space?
  1081  8dbd a720               	lda [a0]
  1082  8dbf 29ff00             	and #$00ff
  1083  8dc2 c92d00             	cmp #'-'
  1084  8dc5 f002               	beq +
  1085  8dc7 e608               	inc d2
  1086  8dc9 a00000             +	ldy #0
  1087  8dcc b720               -	lda [a0],y
  1088  8dce 29ff00             	and #$00ff
  1089  8dd1 f003               	beq +
  1090  8dd3 c8                 	iny
  1091  8dd4 80f6               	bra -
  1092  8dd6 98                 +	tya				; (the digits are copied without the 68000's extra zero)
  1093  8dd7 18                 	clc
  1094  8dd8 6508               	adc d2
  1095  8dda 8500               	sta d0
  1096  8ddc 6402               	stz d0+2
  1097  8dde a5208528a522852a   	+MOV32 a0,a2
  1098  8de6 20a37f             	jsr mkstr
  1099  8de9 a5208524a5228526   	+MOV32 a0,a1
  1100  8df1 a508               	lda d2
  1101  8df3 f00e               	beq +
  1102  8df5 a92000             	lda #' '
  1103  8df8 205c8a             	jsr fu_put1
  1104  8dfb a500d002c602c600   	+DEC32 d0
  1105  8e03 a5288520a52a8522   +	+MOV32 a2,a0
  1106  8e0b 4c5d7f             	jmp copyb
  1107                          
  1108                          ; ( string , n ) -> VA = the string, D1 = n (0-65535)
  1109                          strn:
  1110  8e0e a92800850020fe0f   	+EXPECT '('
  1111  8e16 20c083             	jsr evalstr
  1112  8e19 a08e00b738488888...	+PUSHVA
  1113  8e26 a92c00850020fe0f   	+EXPECT ','
  1114  8e2e 20d183             	jsr evalint
  1115  8e31 20e284             	jsr fu_u16
  1116  8e34 d404               	pei (d1)
  1117  8e36 a92900850020fe0f   	+EXPECT ')'
  1118  8e3e fa                 	plx
  1119  8e3f a08000             	ldy #D_VA			; the string back into VA (the 68000 also leaves it in VB)
  1120  8e42 68                 -	pla
  1121  8e43 9738               	sta [a6],y
  1122  8e45 c8                 	iny
  1123  8e46 c8                 	iny
  1124  8e47 c09000             	cpy #D_VA+16
  1125  8e4a d0f6               	bne -
  1126  8e4c 8604               	stx d1
  1127  8e4e 6406               	stz d1+2
  1128  8e50 60                 	rts
  1129                          
  1130                          fn_left:
  1131  8e51 200e8e             	jsr strn
  1132  8e54 a08800             	ldy #D_VA+8
  1133  8e57 a504               	lda d1
  1134  8e59 d738               	cmp [a6],y
  1135  8e5b b002               	bcs +
  1136  8e5d 9738               	sta [a6],y
  1137  8e5f 60                 +	rts
  1138                          
  1139                          fn_right:
  1140  8e60 200e8e             	jsr strn
  1141  8e63 a08800             	ldy #D_VA+8
  1142  8e66 a504               	lda d1
  1143  8e68 d738               	cmp [a6],y
  1144  8e6a b00d               	bcs +
  1145  8e6c b738               	lda [a6],y
  1146  8e6e 38                 	sec
  1147  8e6f e504               	sbc d1
  1148  8e71 48                 	pha
  1149  8e72 a504               	lda d1
  1150  8e74 9738               	sta [a6],y
  1151  8e76 68                 	pla
  1152  8e77 8001               	bra fu_vaadd
  1153  8e79 60                 +	rts
  1154                          
  1155                          ; D_VA+4 (the string pointer) + A
  1156                          fu_vaadd:
  1157  8e7a 18                 	clc
  1158  8e7b a08400             	ldy #D_VA+4
  1159  8e7e 7738               	adc [a6],y
  1160  8e80 9738               	sta [a6],y
  1161  8e82 c8                 	iny
  1162  8e83 c8                 	iny
  1163  8e84 b738               	lda [a6],y
  1164  8e86 690000             	adc #0
  1165  8e89 9738               	sta [a6],y
  1166  8e8b 60                 	rts
  1167                          
  1168                          ; MID$(string, start [, length])
  1169                          fn_mid:
  1170  8e8c a92800850020fe0f   	+EXPECT '('
  1171  8e94 20c083             	jsr evalstr
  1172  8e97 a08e00b738488888...	+PUSHVA
  1173  8ea4 a92c00850020fe0f   	+EXPECT ','
  1174  8eac 20d183             	jsr evalint
  1175  8eaf 20e284             	jsr fu_u16
  1176  8eb2 a504               	lda d1
  1177  8eb4 d003               	bne +
  1178  8eb6 4ceb84             	jmp fcerr
  1179  8eb9 d404               +	pei (d1)			; start
  1180  8ebb a9ffff             	lda #65535			; the length if none is given
  1181  8ebe 8504               	sta d1
  1182  8ec0 a92c00             	lda #','
  1183  8ec3 203b85             	jsr fu_take
  1184  8ec6 d006               	bne @nl
  1185  8ec8 20d183             	jsr evalint
  1186  8ecb 20e284             	jsr fu_u16
  1187                          @nl:
  1188  8ece d404               	pei (d1)
  1189  8ed0 a92900850020fe0f   	+EXPECT ')'
  1190  8ed8 68                 	pla
  1191  8ed9 8514               	sta d5				; length
  1192  8edb 68                 	pla
  1193  8edc 8518               	sta d6				; start
  1194  8ede a08000             	ldy #D_VA
  1195  8ee1 68                 -	pla
  1196  8ee2 9738               	sta [a6],y
  1197  8ee4 c8                 	iny
  1198  8ee5 c8                 	iny
  1199  8ee6 c09000             	cpy #D_VA+16
  1200  8ee9 d0f6               	bne -
  1201  8eeb a08800             	ldy #D_VA+8
  1202  8eee a518               	lda d6
  1203  8ef0 3a                 	dec
  1204  8ef1 d738               	cmp [a6],y
  1205  8ef3 9006               	bcc @in
  1206  8ef5 a90000             	lda #0				; past the end
  1207  8ef8 9738               	sta [a6],y
  1208  8efa 60                 	rts
  1209                          @in:
  1210  8efb 8504               	sta d1
  1211  8efd 207a8e             	jsr fu_vaadd
  1212  8f00 a08800             	ldy #D_VA+8
  1213  8f03 b738               	lda [a6],y
  1214  8f05 38                 	sec
  1215  8f06 e504               	sbc d1				; what's left
  1216  8f08 c514               	cmp d5
  1217  8f0a 9002               	bcc +
  1218  8f0c a514               	lda d5
  1219  8f0e 9738               +	sta [a6],y
  1220  8f10 60                 	rts
  1221                          
  1222                          ; D0:D1 as hex digits (at least D2.W of them) -> A0 text, D0 length
  1223                          hextext:
  1224  8f11 a02801             	ldy #D_NUMBUF+40
  1225  8f14 a90000             	lda #0
  1226  8f17 e220               	+A8
  1227  8f19 9738               	sta [a6],y
  1228  8f1b c220               	+A16
  1229  8f1d 640c               	stz d3				; digits
  1230                          @l:
  1231  8f1f 88                 	dey
  1232  8f20 a504               	lda d1
  1233  8f22 290f00             	and #15
  1234  8f25 aa                 	tax
  1235  8f26 bd638f             	lda fu_hexdig,x
  1236  8f29 e220               	+A8
  1237  8f2b 9738               	sta [a6],y
  1238  8f2d c220               	+A16
  1239  8f2f e60c               	inc d3
  1240  8f31 a20400             	ldx #4
  1241  8f34 4602               -	lsr d0+2
  1242  8f36 6600               	ror d0
  1243  8f38 6606               	ror d1+2
  1244  8f3a 6604               	ror d1
  1245  8f3c ca                 	dex
  1246  8f3d d0f5               	bne -
  1247  8f3f a50c               	lda d3
  1248  8f41 c508               	cmp d2
  1249  8f43 90da               	bcc @l
  1250  8f45 a500               	lda d0
  1251  8f47 0502               	ora d0+2
  1252  8f49 0504               	ora d1
  1253  8f4b 0506               	ora d1+2
  1254  8f4d d0d0               	bne @l
  1255  8f4f 98                 	tya
  1256  8f50 18                 	clc
  1257  8f51 6538               	adc a6
  1258  8f53 8520               	sta a0
  1259  8f55 a53a               	lda a6+2
  1260  8f57 690000             	adc #0
  1261  8f5a 8522               	sta a0+2
  1262  8f5c a50c               	lda d3
  1263  8f5e 8500               	sta d0
  1264  8f60 6402               	stz d0+2
  1265  8f62 60                 	rts
  1266                          fu_hexdig:
  1267  8f63 3031323334353637...	!tx "0123456789ABCDEF"
  1268                          
  1269                          ; VA = a temporary copy of D0 bytes at A0
  1270                          copystr:
  1271  8f73 a5208528a522852a   	+MOV32 a0,a2
  1272  8f7b 20a37f             	jsr mkstr
  1273  8f7e a5208524a5228526   	+MOV32 a0,a1
  1274  8f86 a5288520a52a8522   	+MOV32 a2,a0
  1275  8f8e 4c5d7f             	jmp copyb
  1276                          
  1277                          ; HEX$(n): hex digits without leading zeros. A negative number is shown as its 64 bit
  1278                          ; two's complement (HEX$(-1) = "FFFFFFFFFFFFFFFF")
  1279                          fn_hex:
  1280  8f91 204784             	jsr pnum
  1281  8f94 200385             	jsr fu_vaint
  1282  8f97 a90100             	lda #1
  1283  8f9a 8508               	sta d2
  1284  8f9c 20118f             	jsr hextext
  1285  8f9f 80d2               	bra copystr
  1286                          
  1287                          ; DEC(hex string): its value. A $, 0x or &H in front or an h after are allowed. Anything
  1288                          ; else that isn't hex gives 0
  1289                          fn_dec:
  1290  8fa1 205484             	jsr pstrarg
  1291  8fa4 201585             	jsr fu_vastr
  1292  8fa7 a500               	lda d0				; (a string is 65535 bytes at most)
  1293  8fa9 c93f00             	cmp #63
  1294  8fac 9003               	bcc +
  1295  8fae a93f00             	lda #63
  1296  8fb1 8540               +	sta t0
  1297  8fb3 18a5386940018524...	+LEAD D_SCRATCH,a1
  1298  8fc2 a00000             	ldy #0
  1299  8fc5 e220               	+A8
  1300  8fc7 c440               -	cpy t0
  1301  8fc9 f007               	beq +
  1302  8fcb b720               	lda [a0],y
  1303  8fcd 9724               	sta [a1],y
  1304  8fcf c8                 	iny
  1305  8fd0 80f5               	bra -
  1306  8fd2 a900               +	lda #0
  1307  8fd4 9724               	sta [a1],y
  1308  8fd6 c220               	+A16
  1309  8fd8 a5248520a5268522   	+MOV32 a1,a0
  1310  8fe0 20ed10             	jsr peeka0
  1311  8fe3 a500               	lda d0
  1312  8fe5 29ff00             	and #$00ff
  1313  8fe8 c92400             	cmp #'$'
  1314  8feb f02c               	beq @p1
  1315  8fed c92600             	cmp #'&'
  1316  8ff0 f014               	beq @amp
  1317  8ff2 c93000             	cmp #'0'
  1318  8ff5 d028               	bne @num
  1319  8ff7 205f90             	jsr fu_dec1
  1320  8ffa c97800             	cmp #'x'
  1321  8ffd f014               	beq @p2
  1322  8fff c95800             	cmp #'X'
  1323  9002 f00f               	beq @p2
  1324  9004 8019               	bra @num
  1325                          @amp:
  1326  9006 205f90             	jsr fu_dec1
  1327  9009 c94800             	cmp #'H'
  1328  900c f005               	beq @p2
  1329  900e c96800             	cmp #'h'
  1330  9011 d049               	bne @zero
  1331                          @p2:
  1332  9013 e620d002e622       	+INC32 a0
  1333                          @p1:
  1334  9019 e620d002e622       	+INC32 a0
  1335                          @num:
  1336  901f 20637c             	jsr hexnum
  1337  9022 a508               	lda d2
  1338  9024 f036               	beq @zero
  1339  9026 a720               	lda [a0]
  1340  9028 29ff00             	and #$00ff
  1341  902b c96800             	cmp #'h'
  1342  902e f005               	beq @h
  1343  9030 c94800             	cmp #'H'
  1344  9033 d006               	bne @e
  1345                          @h:
  1346  9035 e620d002e622       	+INC32 a0
  1347                          @e:
  1348  903b d402d400           	+PUSH32 d0
  1349  903f d406d404           	+PUSH32 d1
  1350  9043 20ed10             	jsr peeka0
  1351  9046 688504688506       	+POP32 d1
  1352  904c 688500688502       	+POP32 d0
  1353  9052 a720               	lda [a0]
  1354  9054 29ff00             	and #$00ff
  1355  9057 d003               	bne @zero
  1356  9059 4c6884             	jmp setint
  1357                          @zero:
  1358  905c 4c6285             	jmp fu_zero
  1359                          ; A = the byte at 1(A0)
  1360                          fu_dec1:
  1361  905f a00100             	ldy #1
  1362  9062 b720               	lda [a0],y
  1363  9064 29ff00             	and #$00ff
  1364  9067 60                 	rts
  1365                          
  1366                          ; INSTR([start,] string, find): where find is in string (1 = the first character), or 0
  1367                          fn_instr:
  1368  9068 a92800850020fe0f   	+EXPECT '('
  1369  9070 f40000             	pea 0
  1370  9073 f40100             	pea 1				; start
  1371  9076 207a3f             	jsr eval
  1372  9079 a08000b738         	+LDD D_VA
  1373  907e c90300             	cmp #T_STR
  1374  9081 f026               	beq @s
  1375  9083 200385             	jsr fu_vaint
  1376  9086 a500               	lda d0
  1377  9088 0502               	ora d0+2
  1378  908a f003               	beq +
  1379  908c 4ceb84             	jmp fcerr
  1380                          +
  1381  908f a504               	lda d1
  1382  9091 0506               	ora d1+2
  1383  9093 d003               	bne +
  1384  9095 4ceb84             	jmp fcerr
  1385                          +
  1386  9098 68                 	pla
  1387  9099 68                 	pla
  1388  909a d406d404           	+PUSH32 d1
  1389  909e a92c00850020fe0f   	+EXPECT ','
  1390  90a6 20c083             	jsr evalstr
  1391                          @s:
  1392  90a9 a08e00b738488888...	+PUSHVA
  1393  90b6 a92c00850020fe0f   	+EXPECT ','
  1394  90be 20c083             	jsr evalstr
  1395  90c1 a92900850020fe0f   	+EXPECT ')'
  1396  90c9 a09000689738c8c8...	+POPVB
  1397  90d6 688514688516       	+POP32 d5			; start
  1398  90dc a09400b7388520c8...	+LDD32 D_VB+4,a0		; string
  1399  90e9 a09800b7388500c8...	+LDD32 D_VB+8,d0
  1400  90f6 a08400b7388524c8...	+LDD32 D_VA+4,a1		; find
  1401  9103 a08800b7388504c8...	+LDD32 D_VA+8,d1
  1402  9110 38                 	sec				; last place it could start (0 based)
  1403  9111 a500               	lda d0
  1404  9113 e504               	sbc d1
  1405  9115 8508               	sta d2
  1406  9117 a502               	lda d0+2
  1407  9119 e506               	sbc d1+2
  1408  911b 850a               	sta d2+2
  1409  911d 9056               	bcc @no
  1410  911f a514850ca516850e   	+MOV32 d5,d3
  1411  9127 a50cd002c60ec60c   	+DEC32 d3			; place (0 based)
  1412                          @l:
  1413  912f a50ac50ed004a508...	+CMP32 d3,d2
  1414  9139 903a               	bcc @no
  1415  913b 18                 	clc
  1416  913c a520               	lda a0
  1417  913e 650c               	adc d3
  1418  9140 8528               	sta a2
  1419  9142 a522               	lda a0+2
  1420  9144 650e               	adc d3+2
  1421  9146 852a               	sta a2+2
  1422  9148 a00000             	ldy #0
  1423                          @c:
  1424  914b c404               	cpy d1
  1425  914d f00d               	beq @yes
  1426  914f e220               	+A8
  1427  9151 b728               	lda [a2],y
  1428  9153 d724               	cmp [a1],y
  1429  9155 c220               	+A16
  1430  9157 d014               	bne @n
  1431  9159 c8                 	iny
  1432  915a 80ef               	bra @c
  1433                          @yes:
  1434  915c a50c8504a50e8506   	+MOV32 d3,d1
  1435  9164 e604d002e606       	+INC32 d1
  1436  916a 4c6e85             	jmp fu_setd1
  1437                          @n:
  1438  916d e60cd002e60e       	+INC32 d3
  1439  9173 80ba               	bra @l
  1440                          @no:
  1441  9175 4c6285             	jmp fu_zero
  1442                          @fc:
  1443  9178 4ceb84             	jmp fcerr
  1444                          
  1445                          ; STRING$(n, character code or string)
  1446                          fn_string:
  1447  917b a92800850020fe0f   	+EXPECT '('
  1448  9183 20d183             	jsr evalint
  1449  9186 20e284             	jsr fu_u16
  1450  9189 d404               	pei (d1)
  1451  918b a92c00850020fe0f   	+EXPECT ','
  1452  9193 207a3f             	jsr eval
  1453  9196 a92900850020fe0f   	+EXPECT ')'
  1454  919e a08000b738         	+LDD D_VA
  1455  91a3 c90300             	cmp #T_STR
  1456  91a6 d01a               	bne @n
  1457  91a8 a08800b738c8c817...	+TSTD32 D_VA+8
  1458  91b1 d003               	bne +
  1459  91b3 4ceb84             	jmp fcerr
  1460  91b6 201585             +	jsr fu_vastr
  1461  91b9 a720               	lda [a0]
  1462  91bb 29ff00             	and #$00ff
  1463  91be 8508               	sta d2
  1464  91c0 800a               	bra @m
  1465                          @n:
  1466  91c2 200385             	jsr fu_vaint
  1467  91c5 20db84             	jsr fu_u8
  1468  91c8 a504               	lda d1
  1469  91ca 8508               	sta d2
  1470                          @m:
  1471  91cc 68                 	pla
  1472                          ; VA = A copies of the byte D2
  1473                          fu_fill:
  1474  91cd 8500               	sta d0
  1475  91cf 6402               	stz d0+2
  1476                          ; VA = D0 copies of the byte D2
  1477                          fillstr:
  1478  91d1 20a37f             	jsr mkstr
  1479  91d4 a5000502           	+TST32 d0
  1480  91d8 f010               	beq @r
  1481  91da a00000             	ldy #0
  1482  91dd a508               	lda d2
  1483  91df e220               	+A8
  1484  91e1 9720               -	sta [a0],y
  1485  91e3 c8                 	iny
  1486  91e4 c400               	cpy d0
  1487  91e6 d0f9               	bne -
  1488  91e8 c220               	+A16
  1489                          @r:
  1490  91ea 60                 	rts
  1491                          
  1492                          fn_space:
  1493  91eb 204784             	jsr pnum
  1494  91ee 200385             	jsr fu_vaint
  1495  91f1 20e284             	jsr fu_u16
  1496  91f4 a92000             	lda #' '
  1497  91f7 8508               	sta d2
  1498  91f9 a504               	lda d1
  1499  91fb 80d0               	bra fu_fill
  1500                          
  1501                          ; (casestr: D5 = 'a' to make capitals, 'A' for small letters)
  1502                          fn_ucase:
  1503  91fd a96100             	lda #'a'
  1504  9200 8003               	bra casestr
  1505                          fn_lcase:
  1506  9202 a94100             	lda #'A'
  1507                          casestr:
  1508  9205 48                 	pha
  1509  9206 205484             	jsr pstrarg
  1510  9209 68                 	pla
  1511  920a 8514               	sta d5
  1512  920c 201585             	jsr fu_vastr
  1513  920f a5208528a522852a   	+MOV32 a0,a2
  1514  9217 20a37f             	jsr mkstr
  1515  921a a5000502           	+TST32 d0
  1516  921e f020               	beq @r
  1517  9220 a00000             	ldy #0
  1518                          @l:
  1519  9223 b728               	lda [a2],y
  1520  9225 29ff00             	and #$00ff
  1521  9228 aa                 	tax
  1522  9229 38                 	sec
  1523  922a e514               	sbc d5
  1524  922c c91a00             	cmp #26
  1525  922f 8a                 	txa
  1526  9230 b003               	bcs +
  1527  9232 492000             	eor #$20
  1528  9235 e220               +	+A8
  1529  9237 9720               	sta [a0],y
  1530  9239 c220               	+A16
  1531  923b c8                 	iny
  1532  923c c400               	cpy d0
  1533  923e d0e3               	bne @l
  1534                          @r:
  1535  9240 60                 	rts
  1536                          
  1537                          ; INKEY$: the key waiting, or "" if there's none
  1538                          fn_inkey:
  1539  9241 64006402           	+CLR32 d0
  1540  9245 e220               	+A8
  1541  9247 af00fc1b           	lda IO_KEYQ_SIZE
  1542  924b c220               	+A16
  1543  924d 29ff00             	and #$00ff
  1544  9250 d003               	bne +
  1545  9252 4ca37f             	jmp mkstr
  1546  9255 af01fc1b           +	lda IO_KEYQ_WAITING
  1547  9259 29ff00             	and #$00ff
  1548  925c 8508               	sta d2
  1549  925e e220               	+A8
  1550  9260 8f02fc1b           	sta IO_KEYQ_DEQUEUE
  1551  9264 c220               	+A16
  1552  9266 a90100             	lda #1
  1553  9269 4ccd91             	jmp fu_fill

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
    24  926c 09982c996e99069c...	!word st_open,st_close,st_write,st_kill,st_name,st_prefix,st_catalog,st_filer
    25  927c b89cd99c           	!word st_mkdir,st_rmdir
    26                          
    27                          ; call the MLI: A = the call number, the table at FT -> D0 = the ProDOS error, Z set if
    28                          ; none (A = it too). Keeps the other pseudo registers
    29                          mli:
    30  9280 e220               	+A8
    31  9282 8ff40f00           	sta+3 FTRAMP+4
    32  9286 c220               	+A16
    33  9288 a92210             	lda #$1022			; JSL $001010
    34  928b 8ff00f00           	sta+3 FTRAMP
    35  928f a91000             	lda #(MLI_ENTRY >> 8) & $ffff
    36  9292 8ff20f00           	sta+3 FTRAMP+2
    37  9296 a9000f             	lda #FT & $ffff
    38  9299 8ff50f00           	sta+3 FTRAMP+5
    39  929d a9006b             	lda #$6b00 | (FT >> 16)		; the bank, RTL
    40  92a0 8ff70f00           	sta+3 FTRAMP+7
    41  92a4 22f00f00           	jsl FTRAMP
    42  92a8 29ff00             	and #$00ff
    43  92ab 8500               	sta d0
    44  92ad 6402               	stz d0+2
    45  92af 60                 	rts
    46                          
    47                          ; CLOSE with ref_num 0: every file the MLI has open (a cold start: files left open before
    48                          ; a reset). Keeps all but D0
    49                          mliclose0:
    50  92b0 a90100             	lda #1				; +0 1, +1 ref_num 0
    51  92b3 8f000f00           	sta+3 FT
    52  92b7 a9cc00             	lda #$cc
    53  92ba 80c4               	bra mli
    54                          
    55                          ; store A1 as a 3 byte little endian pointer at FT+X (a parameter table field). Keeps all
    56                          ; but A
    57                          put24:
    58  92bc a524               	lda a1
    59  92be 9f000f00           	sta+3 FT,x
    60  92c2 a525               	lda a1+1
    61  92c4 9f010f00           	sta+3 FT+1,x
    62  92c8 60                 	rts
    63                          
    64                          ; the ProDOS error D0.B as a BASIC error (doesn't return; ON ERROR can trap it)
    65                          ferr:
    66  92c9 a20000             	ldx #0
    67                          @l:
    68  92cc bdeb92             	lda fi_etab,x
    69  92cf 29ff00             	and #$00ff
    70  92d2 f011               	beq @io
    71  92d4 c500               	cmp d0
    72  92d6 f004               	beq @f
    73  92d8 e8                 	inx
    74  92d9 e8                 	inx
    75  92da 80f0               	bra @l
    76                          @f:
    77  92dc bdec92             	lda fi_etab+1,x
    78  92df 29ff00             	and #$00ff
    79  92e2 4c721f             	jmp error
    80                          @io:
    81  92e5 a924004c721f       	+ERROR E_IO			; $27, $52 and anything else
    82                          fi_etab:
    83  92eb 4320462150234725...	!byte $43,E_BN,$46,E_FNF,$50,E_AO,$47,E_FE,$48,E_DK,$4c,E_IE,$40,E_NM,$4b,E_NM
    84  92fb 42294929282a452a...	!byte $42,E_TF,$49,E_TF,$28,E_DU,$45,E_DU,$2b,E_PD,$4e,E_PD,$44,E_PN,$4d,E_FC
    85  930b 00                 	!byte 0
    86                          
    87                          ; Y = A + D3 (the file's byte in one of the D_F... arrays), A = that byte (Z set if 0)
    88                          fi_at:
    89  930c 18                 	clc
    90  930d 650c               	adc d3
    91  930f a8                 	tay
    92  9310 b738               	lda [a6],y
    93  9312 29ff00             	and #$00ff
    94  9315 60                 	rts
    95                          
    96                          ; the byte at D_x+D3 (fi_at's Y) = A
    97                          fi_st:
    98  9316 e220               	+A8
    99  9318 9738               	sta [a6],y
   100  931a c220               	+A16
   101  931c 60                 	rts
   102                          
   103                          ; A = the ref_num of file index D3 in the high byte, A in the low (+0 pcount, +1 ref_num)
   104                          fi_pref:
   105  931d 48                 	pha
   106  931e a9e007             	lda #D_FREF
   107  9321 200c93             	jsr fi_at
   108  9324 eb                 	xba
   109  9325 0301               	ora 1,s
   110  9327 7a                 	ply
   111  9328 60                 	rts
   112                          
   113                          ; a file number D0:D1 (from evalint) -> D3.L = its index (0-7); Bad file number if it isn't
   114                          ; 1-8. Keeps all but D3
   115                          fnum:
   116  9329 a500               	lda d0
   117  932b 0502               	ora d0+2
   118  932d 0506               	ora d1+2
   119  932f d00d               	bne fi_bn
   120  9331 a504               	lda d1
   121  9333 3a                 	dec
   122  9334 c90800             	cmp #8
   123  9337 b005               	bcs fi_bn
   124  9339 850c               	sta d3
   125  933b 640e               	stz d3+2
   126  933d 60                 	rts
   127                          fi_bn:
   128  933e a920004c721f       	+ERROR E_BN
   129                          
   130                          ; [#]n at A5 -> D3 = the index of file n (not checked for being open)
   131                          fi_hashn:
   132  9344 20ed0f             	jsr peek
   133  9347 c92300             	cmp #'#'
   134  934a d006               	bne @n
   135  934c e634d002e636       	+INC32 a5
   136                          @n:
   137  9352 20d183             	jsr evalint
   138  9355 80d2               	bra fnum
   139                          
   140                          ; [#]n at A5 -> D3 = the index of file n, which must be open (else Bad file number), and
   141                          ; D2.L = its mode (1 INPUT, 2 OUTPUT)
   142                          fileno:
   143  9357 204493             	jsr fi_hashn
   144                          	; fall into fmode
   145                          
   146                          ; file index D3 -> D2.L = its mode (1 INPUT, 2 OUTPUT); Bad file number if it isn't open.
   147                          ; Keeps all but D2
   148                          fmode:
   149  935a a9e007             	lda #D_FREF
   150  935d 200c93             	jsr fi_at
   151  9360 f0dc               	beq fi_bn
   152  9362 a9e807             	lda #D_FMODE
   153  9365 200c93             	jsr fi_at
   154  9368 290300             	and #3
   155  936b 8508               	sta d2
   156  936d 640a               	stz d2+2
   157  936f 60                 	rts
   158                          
   159                          ; the "#n," of PRINT # and WRITE # at A5: D_FOUT = n (a file open for output, else Bad file
   160                          ; number / Bad file mode). No # there: D_FOUT = 0 (the screen)
   161                          pfile:
   162  9370 a0f807e220a90097...	+CLRDB D_FOUT
   163  937b 20ed0f             	jsr peek
   164  937e c92300             	cmp #'#'
   165  9381 d023               	bne @r
   166  9383 205793             	jsr fileno
   167  9386 a508               	lda d2
   168  9388 c90200             	cmp #2
   169  938b d01a               	bne fi_bm
   170  938d a50c               	lda d3
   171  938f 1a                 	inc
   172  9390 a0f807e2209738c2...	+STDB D_FOUT
   173  9399 207894             	jsr stmtend			; a comma, or nothing (PRINT #1: a new line)
   174  939c f008               	beq @r
   175  939e a92c00850020fe0f   	+EXPECT ','
   176                          @r:
   177  93a6 60                 	rts
   178                          fi_bm:
   179  93a7 a922004c721f       	+ERROR E_BM
   180                          
   181                          ; the column the output is at (D_FOUT's file, or the screen's cursor) -> D0.L. Keeps the rest
   182                          outcol:
   183  93ad a0f807b73829ff00   	+LDDB D_FOUT
   184  93b5 f009               	beq @s
   185  93b7 18                 	clc
   186  93b8 69ef07             	adc #D_FCOL-1
   187  93bb a8                 	tay
   188  93bc b738               	lda [a6],y
   189  93be 8004               	bra @r
   190                          @s:
   191  93c0 af14fc1b           	lda IO_CON_CURSORH
   192                          @r:
   193  93c4 29ff00             	and #$00ff
   194  93c7 8500               	sta d0
   195  93c9 6402               	stz d0+2
   196  93cb 60                 	rts
   197                          
   198                          ; is the word at X (code bank, upper case, zero terminated) next at A5 (after spaces), as a
   199                          ; whole word? If so A5 goes past it and Z is set, else Z is clear. For AS, OUTPUT and
   200                          ; APPEND, which aren't keywords. Keeps D1-D7/A0-A4
   201                          isword:
   202  93cc da                 	phx
   203  93cd 20ed0f             	jsr peek
   204  93d0 fa                 	plx
   205  93d1 a00000             	ldy #0
   206                          @l:
   207  93d4 bd0000             	lda+2 0,x
   208  93d7 29ff00             	and #$00ff
   209  93da f00f               	beq @e
   210  93dc 8540               	sta t0
   211  93de b734               	lda [a5],y
   212  93e0 29ff00             	and #$00ff
   213  93e3 c540               	cmp t0
   214  93e5 d02b               	bne @no
   215  93e7 e8                 	inx
   216  93e8 c8                 	iny
   217  93e9 80e9               	bra @l
   218                          @e:
   219  93eb b734               	lda [a5],y			; it mustn't go on as a longer name
   220  93ed 29ff00             	and #$00ff
   221  93f0 205210             	jsr cr_islab
   222  93f3 901d               	bcc @no
   223  93f5 c92400             	cmp #'$'
   224  93f8 f018               	beq @no
   225  93fa c92500             	cmp #'%'
   226  93fd f013               	beq @no
   227  93ff c92600             	cmp #'&'
   228  9402 f00e               	beq @no
   229  9404 98                 	tya
   230  9405 18                 	clc
   231  9406 6534               	adc a5
   232  9408 8534               	sta a5
   233  940a 9002               	bcc +
   234  940c e636               	inc a5+2
   235  940e a90000             +	lda #0
   236  9411 60                 	rts
   237                          @no:
   238  9412 a90100             	lda #1
   239  9415 60                 	rts
   240                          
   241                          w_as:
   242  9416 415300             	!tx "AS",0
   243                          w_output:
   244  9419 4f555450555400     	!tx "OUTPUT",0
   245                          w_append:
   246  9420 415050454e4400     	!tx "APPEND",0
   247                          
   248                          ; a string expression at A5 -> a counted path (up to 64 characters, else Bad file name) at
   249                          ; A1 (65 bytes). Keeps A1
   250                          getpath:
   251  9427 d426d424           	+PUSH32 a1
   252  942b 20c083             	jsr evalstr
   253  942e 688524688526       	+POP32 a1
   254  9434 a08800b7388500c8...	+LDD32 D_VA+8, d0
   255  9441 a502               	lda d0+2
   256  9443 d02d               	bne @nm
   257  9445 a500               	lda d0
   258  9447 c94100             	cmp #65
   259  944a b026               	bcs @nm
   260  944c a08400b7388520c8...	+LDD32 D_VA+4, a0
   261  9459 a600               	ldx d0
   262  945b a00000             	ldy #0
   263  945e e220               	+A8
   264  9460 a500               	lda d0
   265  9462 8724               	sta [a1]
   266  9464 8a                 	txa
   267  9465 f008               	beq @r
   268                          @l:
   269  9467 b720               	lda [a0],y
   270  9469 c8                 	iny
   271  946a 9724               	sta [a1],y
   272  946c ca                 	dex
   273  946d d0f8               	bne @l
   274                          @r:
   275  946f c220               	+A16
   276  9471 60                 	rts
   277                          @nm:
   278  9472 a928004c721f       	+ERROR E_NM
   279                          
   280                          ; at the end of a statement (nothing, : or ELSE)? Z set if so. D0 = A = the next character
   281                          stmtend:
   282  9478 20ed0f             	jsr peek
   283  947b f008               	beq @r
   284  947d c93a00             	cmp #':'
   285  9480 f003               	beq @r
   286  9482 c9a200             	cmp #TK_ELSE
   287                          @r:
   288  9485 60                 	rts
   289                          
   290                          ; MLI call A with a 2 parameter table: +1 the ref_num of file index D3, +2 a 3 byte value
   291                          ; D1 -> D1.L = that value after the call (GET_MARK, SET_MARK, GET_EOF, SET_EOF), D0.B = the
   292                          ; ProDOS error, Z set if none. Keeps all but D0-D1
   293                          fcall2:
   294  9486 48                 	pha
   295  9487 a90200             	lda #2
   296  948a 201d93             	jsr fi_pref
   297  948d 8f000f00           	sta+3 FT
   298  9491 a504               	lda d1
   299  9493 8f020f00           	sta+3 FT+2
   300  9497 a505               	lda d1+1
   301  9499 8f030f00           	sta+3 FT+3
   302  949d 68                 	pla
   303  949e 208092             	jsr mli
   304  94a1 af020f00           	lda+3 FT+2
   305  94a5 8504               	sta d1
   306  94a7 af040f00           	lda+3 FT+4
   307  94ab 29ff00             	and #$00ff
   308  94ae 8506               	sta d1+2
   309  94b0 a500               	lda d0
   310  94b2 60                 	rts
   311                          
   312                          ; CREATE the path at A1 (counted) with file type D1.B and storage type D2.B ($01 a file, $0D
   313                          ; a directory), access $C3, dated now -> D0.B = the ProDOS error, Z set if none. Keeps all
   314                          ; but D0
   315                          create:
   316  94b3 a90700             	lda #7
   317  94b6 8f000f00           	sta+3 FT
   318  94ba a20100             	ldx #1
   319  94bd 20bc92             	jsr put24
   320  94c0 a504               	lda d1
   321  94c2 eb                 	xba
   322  94c3 2900ff             	and #$ff00
   323  94c6 09c300             	ora #$c3
   324  94c9 8f040f00           	sta+3 FT+4			; +4 access, +5 file_type
   325  94cd a90000             	lda #0
   326  94d0 8f060f00           	sta+3 FT+6			; aux_type
   327  94d4 8f0a0f00           	sta+3 FT+10
   328  94d8 8f0b0f00           	sta+3 FT+11			; the dates
   329  94dc a508               	lda d2
   330  94de 29ff00             	and #$00ff
   331  94e1 8f080f00           	sta+3 FT+8			; storage_type, +9 0
   332  94e5 a9c000             	lda #$c0
   333  94e8 4c8092             	jmp mli
   334                          
   335                          ; close file index D3 (if it's open) -> D0.B = the ProDOS error, Z set if none. The number
   336                          ; is free afterwards even if the CLOSE failed. Keeps all but D0
   337                          closef:
   338  94eb 6400               	stz d0
   339  94ed 6402               	stz d0+2
   340  94ef a9e807             	lda #D_FMODE
   341  94f2 200c93             	jsr fi_at
   342  94f5 a90000             	lda #0
   343  94f8 201693             	jsr fi_st
   344  94fb a9e007             	lda #D_FREF
   345  94fe 200c93             	jsr fi_at
   346  9501 f016               	beq @r
   347  9503 48                 	pha
   348  9504 a90000             	lda #0
   349  9507 201693             	jsr fi_st
   350  950a 68                 	pla
   351  950b eb                 	xba
   352  950c 090100             	ora #1
   353  950f 8f000f00           	sta+3 FT
   354  9513 a9cc00             	lda #$cc
   355  9516 208092             	jsr mli
   356                          @r:
   357  9519 a500               	lda d0
   358  951b 60                 	rts
   359                          
   360                          ; close every file (RUN, NEW, CLEAR, END, LOMEM, editing the program); errors are ignored.
   361                          ; Keeps all registers
   362                          closeall:
   363  951c d402d400           	+PUSH32 d0
   364  9520 d40ed40c           	+PUSH32 d3
   365  9524 a0f807e220a90097...	+CLRDB D_FOUT
   366  952f a90700             	lda #7
   367  9532 850c               	sta d3
   368  9534 640e               	stz d3+2
   369                          @l:
   370  9536 20eb94             	jsr closef
   371  9539 c60c               	dec d3
   372  953b 10f9               	bpl @l
   373  953d 68850c68850e       	+POP32 d3
   374  9543 688500688502       	+POP32 d0
   375  9549 60                 	rts
   376                          
   377                          ; write D2.L bytes at A0 to file index D3 (open for output), counting its column (a CR
   378                          ; makes it 0; it stops at 255). ProDOS errors are BASIC errors. Keeps all but D0
   379                          fwrite:
   380  954a d40ad408           	+PUSH32 d2
   381  954e d412d410           	+PUSH32 d4
   382  9552 d422d420           	+PUSH32 a0
   383                          @l:
   384  9556 a508               	lda d2
   385  9558 050a               	ora d2+2
   386  955a f07c               	beq @x
   387  955c a50a               	lda d2+2			; at most 32K at a time
   388  955e d007               	bne @big
   389  9560 a508               	lda d2
   390  9562 c90180             	cmp #$8001
   391  9565 9003               	bcc @c
   392                          @big:
   393  9567 a90080             	lda #$8000
   394                          @c:
   395  956a 8510               	sta d4
   396  956c 8f050f00           	sta+3 FT+5
   397  9570 a90400             	lda #4
   398  9573 201d93             	jsr fi_pref
   399  9576 8f000f00           	sta+3 FT
   400  957a a520               	lda a0
   401  957c 8f020f00           	sta+3 FT+2
   402  9580 a521               	lda a0+1
   403  9582 8f030f00           	sta+3 FT+3
   404  9586 a9cb00             	lda #$cb
   405  9589 208092             	jsr mli
   406  958c f003               	beq @ok
   407  958e 4cc992             	jmp ferr
   408                          @ok:
   409  9591 a9f007             	lda #D_FCOL			; the column
   410  9594 200c93             	jsr fi_at
   411  9597 5a                 	phy
   412  9598 8540               	sta t0
   413  959a a00000             	ldy #0
   414                          @cl:
   415  959d b720               	lda [a0],y
   416  959f 29ff00             	and #$00ff
   417  95a2 c90d00             	cmp #13
   418  95a5 d004               	bne @cn
   419  95a7 6440               	stz t0
   420  95a9 8009               	bra @ce
   421                          @cn:
   422  95ab a540               	lda t0
   423  95ad c9ff00             	cmp #$ff
   424  95b0 f002               	beq @ce
   425  95b2 e640               	inc t0
   426                          @ce:
   427  95b4 c8                 	iny
   428  95b5 c410               	cpy d4
   429  95b7 d0e4               	bne @cl
   430  95b9 7a                 	ply
   431  95ba a540               	lda t0
   432  95bc 201693             	jsr fi_st
   433  95bf 18                 	clc
   434  95c0 a520               	lda a0
   435  95c2 6510               	adc d4
   436  95c4 8520               	sta a0
   437  95c6 9002               	bcc +
   438  95c8 e622               	inc a0+2
   439  95ca 38                 +	sec
   440  95cb a508               	lda d2
   441  95cd e510               	sbc d4
   442  95cf 8508               	sta d2
   443  95d1 b083               	bcs @l
   444  95d3 c60a               	dec d2+2
   445  95d5 827eff             	brl @l
   446                          @x:
   447  95d8 688520688522       	+POP32 a0
   448  95de 688510688512       	+POP32 d4
   449  95e4 68850868850a       	+POP32 d2
   450  95ea 60                 	rts
   451                          
   452                          ; go back D0.L bytes in file index D3 (INPUT # read further than it used), and forget the
   453                          ; CR at the end of the last line (D_FMODE bit 7) -> D0.B = the ProDOS error, Z set if none.
   454                          ; Keeps all but D0-D1
   455                          fback:
   456  95eb d402d400           	+PUSH32 d0
   457  95ef a9cf00             	lda #$cf			; GET_MARK
   458  95f2 208694             	jsr fcall2
   459  95f5 d018               	bne @r
   460  95f7 38                 	sec
   461  95f8 a504               	lda d1
   462  95fa e301               	sbc 1,s
   463  95fc 8504               	sta d1
   464  95fe a506               	lda d1+2
   465  9600 e303               	sbc 3,s
   466  9602 8506               	sta d1+2
   467  9604 a9ce00             	lda #$ce			; SET_MARK
   468  9607 208694             	jsr fcall2
   469  960a d003               	bne @r
   470  960c 201496             	jsr fi_nocr
   471                          @r:
   472  960f 68                 	pla
   473  9610 68                 	pla
   474  9611 a500               	lda d0
   475  9613 60                 	rts
   476                          
   477                          ; clear D_FMODE bit 7 of file index D3
   478                          fi_nocr:
   479  9614 a9e807             	lda #D_FMODE
   480  9617 200c93             	jsr fi_at
   481  961a 297f00             	and #$7f
   482  961d 4c1693             	jmp fi_st
   483                          
   484                          ; read the next line of file index D3 (open for INPUT: NEWLINE stops a READ at a CR) into a
   485                          ; temporary string -> A0 = the text (a zero after it), D1.L = its length, D2.L = how many
   486                          ; bytes ended it (1: a CR or a LF; 0: the end of the file). Carry set (D1 = 0) if the file
   487                          ; was already at its end. A LF right after a CR is skipped (D_FMODE bit 7 says the last line
   488                          ; ended with a CR); if a READ went past a LF, the mark goes back to just after it. Lines
   489                          ; can be up to 65535 characters (else String too long). Keeps D3-D7/A1-A4
   490                          ;   D4 the bytes in the buffer, D5 its size, D6 the bytes read, D7 the request, A4 the buffer
   491                          frdline:
   492  9620 d412d410           	+PUSH32 d4
   493  9624 d416d414           	+PUSH32 d5
   494  9628 d41ad418           	+PUSH32 d6
   495  962c d41ed41c           	+PUSH32 d7
   496  9630 d426d424           	+PUSH32 a1
   497  9634 d432d430           	+PUSH32 a4
   498  9638 a90001             	lda #256
   499  963b 8514               	sta d5
   500  963d 6416               	stz d5+2
   501  963f 1a                 	inc
   502  9640 8500               	sta d0
   503  9642 6402               	stz d0+2
   504  9644 201d7f             	jsr talloc
   505  9647 a5208530a5228532   	+MOV32 a0, a4
   506  964f 6410               	stz d4
   507  9651 6412               	stz d4+2
   508  9653 641a               	stz d6+2
   509  9655 641e               	stz d7+2
   510                          @rd:
   511  9657 a90400             	lda #4
   512  965a 201d93             	jsr fi_pref
   513  965d 8f000f00           	sta+3 FT
   514  9661 18                 	clc
   515  9662 a530               	lda a4
   516  9664 6510               	adc d4
   517  9666 8f020f00           	sta+3 FT+2
   518  966a a532               	lda a4+2
   519  966c 690000             	adc #0
   520  966f e220               	+A8
   521  9671 8f040f00           	sta+3 FT+4
   522  9675 c220               	+A16
   523  9677 38                 	sec
   524  9678 a514               	lda d5
   525  967a e510               	sbc d4
   526  967c 851c               	sta d7				; the request
   527  967e 8f050f00           	sta+3 FT+5
   528  9682 a9ca00             	lda #$ca
   529  9685 208092             	jsr mli
   530  9688 f01c               	beq @got
   531  968a c94c00             	cmp #$4c
   532  968d f003               	beq @eof
   533  968f 4cc992             	jmp ferr
   534                          @eof:
   535  9692 6408               	stz d2				; the end of the file
   536  9694 640a               	stz d2+2
   537  9696 a510               	lda d4
   538  9698 f003               	beq +
   539  969a 820c01             	brl @fin
   540  969d 6404               +	stz d1				; nothing at all
   541  969f 6406               	stz d1+2
   542  96a1 20cd97             	jsr fi_pop
   543  96a4 38                 	sec
   544  96a5 60                 	rts
   545                          @got:
   546  96a6 af070f00           	lda+3 FT+7
   547  96aa 8518               	sta d6				; the bytes read
   548  96ac a9e807             	lda #D_FMODE
   549  96af 200c93             	jsr fi_at
   550  96b2 898000             	bit #$80
   551  96b5 f037               	beq @nsk
   552  96b7 201496             	jsr fi_nocr
   553  96ba a730               	lda [a4]
   554  96bc 29ff00             	and #$00ff
   555  96bf c90a00             	cmp #10				; the LF of a CR LF: drop it
   556  96c2 d02a               	bne @nsk
   557  96c4 c618               	dec d6
   558  96c6 c61c               	dec d7
   559  96c8 a5308524a5328526   	+MOV32 a4, a1
   560  96d0 a5308520a5328522   	+MOV32 a4, a0
   561  96d8 e620d002e622       	+INC32 a0
   562  96de a518               	lda d6
   563  96e0 8500               	sta d0
   564  96e2 6402               	stz d0+2
   565  96e4 205d7f             	jsr copyb
   566  96e7 a518               	lda d6
   567  96e9 d003               	bne @nsk
   568  96eb 8269ff             	brl @rd
   569                          @nsk:
   570  96ee 18                 	clc				; a LF in what was read?
   571  96ef a530               	lda a4
   572  96f1 6510               	adc d4
   573  96f3 8520               	sta a0
   574  96f5 a532               	lda a4+2
   575  96f7 690000             	adc #0
   576  96fa 8522               	sta a0+2
   577  96fc a00000             	ldy #0
   578                          @lf:
   579  96ff c418               	cpy d6
   580  9701 b029               	bcs @nolf
   581  9703 b720               	lda [a0],y
   582  9705 29ff00             	and #$00ff
   583  9708 c90a00             	cmp #10
   584  970b f003               	beq @islf
   585  970d c8                 	iny
   586  970e 80ef               	bra @lf
   587                          @islf:
   588  9710 98                 	tya				; the line ends there
   589  9711 18                 	clc
   590  9712 6510               	adc d4
   591  9714 8510               	sta d4
   592  9716 8440               	sty t0
   593  9718 a518               	lda d6
   594  971a 38                 	sec
   595  971b e540               	sbc t0
   596  971d 3a                 	dec				; the bytes read after the LF: go back
   597  971e f02f               	beq @one
   598  9720 8500               	sta d0
   599  9722 6402               	stz d0+2
   600  9724 20eb95             	jsr fback
   601  9727 f026               	beq @one
   602  9729 4cc992             	jmp ferr
   603                          @nolf:
   604  972c a518               	lda d6
   605  972e f075               	beq @short
   606  9730 a418               	ldy d6
   607  9732 88                 	dey
   608  9733 b720               	lda [a0],y
   609  9735 29ff00             	and #$00ff
   610  9738 c90d00             	cmp #13
   611  973b d01b               	bne @nocr
   612  973d 98                 	tya				; a CR (the NEWLINE stop)
   613  973e 18                 	clc
   614  973f 6510               	adc d4
   615  9741 8510               	sta d4
   616  9743 a9e807             	lda #D_FMODE
   617  9746 200c93             	jsr fi_at
   618  9749 098000             	ora #$80
   619  974c 201693             	jsr fi_st
   620                          @one:
   621  974f a90100             	lda #1
   622  9752 8508               	sta d2
   623  9754 640a               	stz d2+2
   624  9756 8051               	bra @fin
   625                          @nocr:
   626  9758 a510               	lda d4
   627  975a 18                 	clc
   628  975b 6518               	adc d6
   629  975d 8510               	sta d4
   630  975f a518               	lda d6
   631  9761 c51c               	cmp d7
   632  9763 9040               	bcc @short			; less than asked for: the end of the file
   633  9765 a514               	lda d5				; the buffer is full: twice the size
   634  9767 c9ffff             	cmp #$ffff
   635  976a b05b               	bcs @ls
   636  976c 0a                 	asl
   637  976d 9003               	bcc +
   638  976f a9ffff             	lda #$ffff
   639  9772 8514               +	sta d5
   640  9774 8500               	sta d0
   641  9776 6402               	stz d0+2
   642  9778 e600d002e602       	+INC32 d0
   643  977e 201d7f             	jsr talloc
   644  9781 a5208524a5228526   	+MOV32 a0, a1
   645  9789 a5308520a5328522   	+MOV32 a4, a0
   646  9791 a5248530a5268532   	+MOV32 a1, a4
   647  9799 a510               	lda d4
   648  979b 8500               	sta d0
   649  979d 6402               	stz d0+2
   650  979f 205d7f             	jsr copyb
   651  97a2 82b2fe             	brl @rd
   652                          @short:
   653  97a5 6408               	stz d2
   654  97a7 640a               	stz d2+2
   655                          @fin:
   656  97a9 a410               	ldy d4
   657  97ab a90000             	lda #0
   658  97ae e220               	+A8
   659  97b0 9730               	sta [a4],y
   660  97b2 c220               	+A16
   661  97b4 a5308520a5328522   	+MOV32 a4, a0
   662  97bc a510               	lda d4
   663  97be 8504               	sta d1
   664  97c0 6406               	stz d1+2
   665  97c2 20cd97             	jsr fi_pop
   666  97c5 18                 	clc
   667  97c6 60                 	rts
   668                          @ls:
   669  97c7 a90c004c721f       	+ERROR E_LS
   670                          
   671                          ; frdline's end: pull what it kept (the return address is under them)
   672                          fi_pop:
   673  97cd fa                 	plx				; (this routine's return address)
   674  97ce 688530688532       	+POP32 a4
   675  97d4 688524688526       	+POP32 a1
   676  97da 68851c68851e       	+POP32 d7
   677  97e0 68851868851a       	+POP32 d6
   678  97e6 688514688516       	+POP32 d5
   679  97ec 688510688512       	+POP32 d4
   680  97f2 da                 	phx
   681  97f3 60                 	rts
   682                          
   683                          ; S -> A1 (bank 0): the space a statement just took on the stack (tsc, sbc, tcs)
   684                          fi_sa1:
   685  97f4 3b                 	tsc
   686  97f5 1a                 	inc
   687  97f6 1a                 	inc
   688  97f7 1a                 	inc				; (above this call's return address)
   689  97f8 8524               	sta a1
   690  97fa 6426               	stz a1+2
   691  97fc 60                 	rts
   692                          
   693                          fi_sn:
   694  97fd a900004c721f       	+ERROR E_SN
   695                          fi_ao:
   696  9803 a923004c721f       	+ERROR E_AO
   697                          
   698                          ; OPEN path$ FOR INPUT|OUTPUT|APPEND AS [#]n
   699                          ;   INPUT: the file must be there. OUTPUT: made if it isn't (TXT), emptied if it is.
   700                          ;   APPEND: made if it isn't, written at its end
   701                          st_open:
   702  9809 3b                 	tsc				; 66 bytes: the path
   703  980a 38                 	sec
   704  980b e94200             	sbc #66
   705  980e 1b                 	tcs
   706  980f 20f497             	jsr fi_sa1
   707  9812 202794             	jsr getpath
   708  9815 a98100850020fe0f   	+EXPECT TK_FOR
   709  981d a90100             	lda #1				; the mode: 1 INPUT, 2 OUTPUT, 3 APPEND
   710  9820 8510               	sta d4
   711  9822 6412               	stz d4+2
   712  9824 20ed0f             	jsr peek
   713  9827 c98400             	cmp #TK_INPUT
   714  982a d008               	bne @o
   715  982c e634d002e636       	+INC32 a5
   716  9832 8014               	bra @as
   717                          @o:
   718  9834 e610               	inc d4
   719  9836 a21994             	ldx #w_output
   720  9839 20cc93             	jsr isword
   721  983c f00a               	beq @as
   722  983e e610               	inc d4
   723  9840 a22094             	ldx #w_append
   724  9843 20cc93             	jsr isword
   725  9846 d0b5               	bne fi_sn
   726                          @as:
   727  9848 a21694             	ldx #w_as
   728  984b 20cc93             	jsr isword
   729  984e d0ad               	bne fi_sn
   730  9850 d410               	pei (d4)
   731  9852 204493             	jsr fi_hashn
   732  9855 68                 	pla
   733  9856 8510               	sta d4
   734  9858 a9e007             	lda #D_FREF
   735  985b 200c93             	jsr fi_at
   736  985e d0a3               	bne fi_ao
   737  9860 20f497             	jsr fi_sa1
   738  9863 a510               	lda d4
   739  9865 c90100             	cmp #1
   740  9868 f017               	beq @open
   741  986a a90400             	lda #$04			; OUTPUT, APPEND: make it if it isn't there (TXT)
   742  986d 8504               	sta d1
   743  986f a90100             	lda #$01
   744  9872 8508               	sta d2
   745  9874 20b394             	jsr create
   746  9877 f008               	beq @open
   747  9879 c94700             	cmp #$47			; (it's there already)
   748  987c f003               	beq @open
   749  987e 4cc992             	jmp ferr
   750                          @open:
   751  9881 a90300             	lda #3
   752  9884 8f000f00           	sta+3 FT
   753  9888 a20100             	ldx #1
   754  988b 20bc92             	jsr put24			; +1 the path
   755  988e a90000             	lda #0
   756  9891 8f030f00           	sta+3 FT+3
   757  9895 a50c               	lda d3				; +4 the I/O buffer
   758  9897 0a                 	asl
   759  9898 0a                 	asl
   760  9899 698017             	adc #(MLI_FBUFS >> 8) & $ffff
   761  989c 8f050f00           	sta+3 FT+5
   762  98a0 a9c800             	lda #$c8
   763  98a3 208092             	jsr mli
   764  98a6 f003               	beq +
   765  98a8 4cc992             	jmp ferr
   766  98ab af070f00           +	lda+3 FT+7			; +7 the ref_num
   767  98af 29ff00             	and #$00ff
   768  98b2 8514               	sta d5
   769  98b4 a9e007             	lda #D_FREF
   770  98b7 200c93             	jsr fi_at
   771  98ba a514               	lda d5
   772  98bc 201693             	jsr fi_st
   773  98bf a9f007             	lda #D_FCOL
   774  98c2 200c93             	jsr fi_at
   775  98c5 a90000             	lda #0
   776  98c8 201693             	jsr fi_st
   777  98cb a9e807             	lda #D_FMODE
   778  98ce 200c93             	jsr fi_at
   779  98d1 a510               	lda d4
   780  98d3 c90100             	cmp #1
   781  98d6 f026               	beq @in
   782  98d8 a90200             	lda #2
   783  98db 201693             	jsr fi_st
   784  98de 6404               	stz d1
   785  98e0 6406               	stz d1+2
   786  98e2 a9d000             	lda #$d0			; OUTPUT: SET_EOF 0
   787  98e5 a610               	ldx d4
   788  98e7 e00200             	cpx #2
   789  98ea f00b               	beq @set
   790  98ec a9d100             	lda #$d1			; APPEND: GET_EOF, then SET_MARK there
   791  98ef 208694             	jsr fcall2
   792  98f2 d02d               	bne @cerr
   793  98f4 a9ce00             	lda #$ce
   794                          @set:
   795  98f7 208694             	jsr fcall2
   796  98fa d025               	bne @cerr
   797  98fc 801c               	bra @done
   798                          @in:
   799  98fe 201693             	jsr fi_st			; INPUT: NEWLINE on, at a CR
   800  9901 a90300             	lda #3
   801  9904 201d93             	jsr fi_pref
   802  9907 8f000f00           	sta+3 FT
   803  990b a9ff0d             	lda #$0dff
   804  990e 8f020f00           	sta+3 FT+2
   805  9912 a9c900             	lda #$c9
   806  9915 208092             	jsr mli
   807  9918 d007               	bne @cerr
   808                          @done:
   809  991a 3b                 	tsc
   810  991b 18                 	clc
   811  991c 694200             	adc #66
   812  991f 1b                 	tcs
   813  9920 60                 	rts
   814                          @cerr:
   815  9921 d400               	pei (d0)			; close it again
   816  9923 20eb94             	jsr closef
   817  9926 68                 	pla
   818  9927 8500               	sta d0
   819  9929 4cc992             	jmp ferr
   820                          
   821                          ; CLOSE [[#]n [, [#]n ...]]: no numbers, every file. Closing a number that isn't open is
   822                          ; nothing
   823                          st_close:
   824  992c 207894             	jsr stmtend
   825  992f f01b               	beq @all
   826                          @l:
   827  9931 204493             	jsr fi_hashn
   828  9934 20eb94             	jsr closef
   829  9937 f003               	beq +
   830  9939 4cc992             	jmp ferr
   831  993c 20ed0f             +	jsr peek
   832  993f c92c00             	cmp #','
   833  9942 d029               	bne @r
   834  9944 e634d002e636       	+INC32 a5
   835  994a 80e5               	bra @l
   836                          @all:
   837  994c 6410               	stz d4				; the first error
   838  994e a90700             	lda #7
   839  9951 850c               	sta d3
   840  9953 640e               	stz d3+2
   841                          @a:
   842  9955 20eb94             	jsr closef
   843  9958 f006               	beq @an
   844  995a a610               	ldx d4
   845  995c d002               	bne @an
   846  995e 8510               	sta d4
   847                          @an:
   848  9960 c60c               	dec d3
   849  9962 10f1               	bpl @a
   850  9964 a510               	lda d4
   851  9966 f005               	beq @r
   852  9968 8500               	sta d0
   853  996a 4cc992             	jmp ferr
   854                          @r:
   855  996d 60                 	rts
   856                          
   857                          ; WRITE [#n,] items: strings in quotes, numbers without spaces, commas between them, then
   858                          ; a CR (to file n, or the screen)
   859                          st_write:
   860  996e 207093             	jsr pfile
   861                          @l:
   862  9971 207894             	jsr stmtend
   863  9974 f059               	beq @end
   864  9976 20c032             	jsr evalp
   865  9979 a08000b738         	+LDD D_VA
   866  997e c90300             	cmp #T_STR
   867  9981 d02b               	bne @num
   868  9983 a92200             	lda #'"'
   869  9986 203b0e             	jsr cr_putca
   870  9989 a08400b7388520c8...	+LDD32 D_VA+4, a0
   871  9996 a08800b7388504c8...	+LDD32 D_VA+8, d1
   872  99a3 20ca0e             	jsr putn
   873  99a6 a92200             	lda #'"'
   874  99a9 203b0e             	jsr cr_putca
   875  99ac 8006               	bra @sep
   876                          @num:
   877  99ae 20b37b             	jsr numtext
   878  99b1 207f0e             	jsr puts
   879                          @sep:
   880  99b4 20ed0f             	jsr peek
   881  99b7 c92c00             	cmp #','
   882  99ba f005               	beq @c
   883  99bc c93b00             	cmp #';'
   884  99bf d00e               	bne @end
   885                          @c:
   886  99c1 e634d002e636       	+INC32 a5
   887  99c7 a92c00             	lda #','
   888  99ca 203b0e             	jsr cr_putca
   889  99cd 80a2               	bra @l
   890                          @end:
   891  99cf 20330e             	jsr crlf
   892  99d2 a0f807e220a90097...	+CLRDB D_FOUT
   893  99dd 60                 	rts
   894                          
   895                          ; [#]n of INPUT #/LINE INPUT # -> D3: a file open for INPUT (else Bad file mode), then the
   896                          ; comma
   897                          fi_infile:
   898  99de 205793             	jsr fileno
   899  99e1 a508               	lda d2
   900  99e3 c90100             	cmp #1
   901  99e6 f003               	beq +
   902  99e8 4ca793             	jmp fi_bm
   903  99eb a92c00850020fe0f   +	+EXPECT ','
   904  99f3 60                 	rts
   905                          
   906                          fi_ie:
   907  99f4 a927004c721f       	+ERROR E_IE
   908                          
   909                          ; INPUT #n, var [, var ...]: fields as INPUT reads them (a quoted string, or text up to a
   910                          ; comma), from as many lines as it takes: a field that ends a line without a comma after
   911                          ; it makes the next one start on a new line, and empty lines are skipped there. An empty
   912                          ; field is "" or 0; one that isn't a number for a numeric variable is a Type mismatch.
   913                          ; What's left of the last line is read by the next INPUT # (the file goes back to it)
   914                          ;   on the stack: 1,s where it is in the line (0: no line yet), 5,s the line's end,
   915                          ;   9,s the bytes that ended it, 13,s the index
   916                          st_finput:
   917  99fa 20de99             	jsr fi_infile
   918  99fd d40e               	pei (d3+2)
   919  99ff d40c               	pei (d3)
   920  9a01 a20600             	ldx #6
   921  9a04 f40000             -	pea 0
   922  9a07 ca                 	dex
   923  9a08 d0fa               	bne -
   924                          @var:
   925  9a0a 20e23c             	jsr target			; -> A1, D7
   926  9a0d a301               	lda 1,s
   927  9a0f 0303               	ora 3,s
   928  9a11 f01d               	beq @rl
   929  9a13 20e49a             	jsr fi_posa0
   930  9a16 20ed10             	jsr peeka0
   931  9a19 d04b               	bne @fld
   932  9a1b 20e49a             	jsr fi_posa0			; the end of the line: after a comma, an empty field
   933  9a1e a520d002c622c620   	+DEC32 a0
   934  9a26 a72029ff00         	+GETC a0
   935  9a2b c92c00             	cmp #','
   936  9a2e f036               	beq @fld
   937                          @rl:
   938  9a30 a30d               	lda 13,s
   939  9a32 850c               	sta d3
   940  9a34 a30f               	lda 15,s
   941  9a36 850e               	sta d3+2
   942  9a38 202096             	jsr frdline			; (keeps A1, D7)
   943  9a3b b0b7               	bcs fi_ie
   944  9a3d a520               	lda a0
   945  9a3f 8301               	sta 1,s
   946  9a41 a522               	lda a0+2
   947  9a43 8303               	sta 3,s
   948  9a45 18a52065048520a5...	+ADD32 d1, a0
   949  9a52 a520               	lda a0
   950  9a54 8305               	sta 5,s
   951  9a56 a522               	lda a0+2
   952  9a58 8307               	sta 7,s
   953  9a5a a508               	lda d2
   954  9a5c 8309               	sta 9,s
   955  9a5e 20e49a             	jsr fi_posa0
   956  9a61 20ed10             	jsr peeka0
   957  9a64 f0ca               	beq @rl				; an empty line
   958                          @fld:
   959  9a66 20e49a             	jsr fi_posa0
   960  9a69 209334             	jsr field			; -> A0, D1, A3 after it
   961  9a6c a52c               	lda a3
   962  9a6e 8301               	sta 1,s
   963  9a70 a52e               	lda a3+2
   964  9a72 8303               	sta 3,s
   965  9a74 a51c               	lda d7
   966  9a76 c90400             	cmp #K_STR
   967  9a79 f00f               	beq @val
   968  9a7b a504               	lda d1
   969  9a7d 0506               	ora d1+2
   970  9a7f d009               	bne @val
   971  9a81 6400               	stz d0				; an empty field: 0
   972  9a83 6402               	stz d0+2
   973  9a85 206884             	jsr setint
   974  9a88 8005               	bra @set
   975                          @val:
   976  9a8a 203e34             	jsr io_val
   977  9a8d d04f               	bne @tm
   978                          @set:
   979  9a8f 207d3e             	jsr assign
   980  9a92 20ed0f             	jsr peek
   981  9a95 c92c00             	cmp #','
   982  9a98 d009               	bne @done
   983  9a9a e634d002e636       	+INC32 a5
   984  9aa0 8267ff             	brl @var
   985                          @done:
   986  9aa3 a301               	lda 1,s				; anything left on the line? the file goes back to it
   987  9aa5 0303               	ora 3,s
   988  9aa7 f02e               	beq @x
   989  9aa9 20e49a             	jsr fi_posa0
   990  9aac 20ed10             	jsr peeka0
   991  9aaf f026               	beq @x
   992  9ab1 38                 	sec
   993  9ab2 a305               	lda 5,s
   994  9ab4 e301               	sbc 1,s
   995  9ab6 8500               	sta d0
   996  9ab8 a307               	lda 7,s
   997  9aba e303               	sbc 3,s
   998  9abc 8502               	sta d0+2
   999  9abe 18                 	clc
  1000  9abf a500               	lda d0
  1001  9ac1 6309               	adc 9,s
  1002  9ac3 8500               	sta d0
  1003  9ac5 9002               	bcc +
  1004  9ac7 e602               	inc d0+2
  1005  9ac9 a30d               +	lda 13,s
  1006  9acb 850c               	sta d3
  1007  9acd 640e               	stz d3+2
  1008  9acf 20eb95             	jsr fback
  1009  9ad2 f003               	beq @x
  1010  9ad4 4cc992             	jmp ferr
  1011                          @x:
  1012  9ad7 3b                 	tsc
  1013  9ad8 18                 	clc
  1014  9ad9 691000             	adc #16
  1015  9adc 1b                 	tcs
  1016  9add 60                 	rts
  1017                          @tm:
  1018  9ade a903004c721f       	+ERROR E_TM
  1019                          
  1020                          ; A0 = st_finput's position in the line (3,s after this call's return address)
  1021                          fi_posa0:
  1022  9ae4 a303               	lda 3,s
  1023  9ae6 8520               	sta a0
  1024  9ae8 a305               	lda 5,s
  1025  9aea 8522               	sta a0+2
  1026  9aec 60                 	rts
  1027                          
  1028                          ; LINE INPUT #n, var$: the next line, as it is
  1029                          st_flinput:
  1030  9aed 20de99             	jsr fi_infile
  1031  9af0 d40c               	pei (d3)
  1032  9af2 20e23c             	jsr target
  1033  9af5 68                 	pla
  1034  9af6 850c               	sta d3
  1035  9af8 640e               	stz d3+2
  1036  9afa a51c               	lda d7
  1037  9afc c90400             	cmp #K_STR
  1038  9aff d00e               	bne @tm
  1039  9b01 202096             	jsr frdline			; (keeps A1, D7)
  1040  9b04 9003               	bcc +
  1041  9b06 4cf499             	jmp fi_ie
  1042                          +
  1043  9b09 206e34             	jsr io_vstr
  1044  9b0c 4c7d3e             	jmp assign
  1045                          @tm:
  1046  9b0f a903004c721f       	+ERROR E_TM
  1047                          
  1048                          ; ( [#]n ) -> D3 = the index of open file n, D2 = its mode
  1049                          fparen:
  1050  9b15 a92800850020fe0f   	+EXPECT '('
  1051  9b1d 205793             	jsr fileno
  1052  9b20 a92900850020fe0f   	+EXPECT ')'
  1053  9b28 60                 	rts
  1054                          
  1055                          fi_ferr:
  1056  9b29 4cc992             	jmp ferr
  1057                          
  1058                          ; EOF(n): -1 if file n is at its end (nothing more to read), else 0
  1059                          fn_eof:
  1060  9b2c 20159b             	jsr fparen
  1061  9b2f a9d100             	lda #$d1			; GET_EOF
  1062  9b32 208694             	jsr fcall2
  1063  9b35 d0f2               	bne fi_ferr
  1064  9b37 a5048510a5068512   	+MOV32 d1, d4
  1065  9b3f a9cf00             	lda #$cf			; GET_MARK
  1066  9b42 208694             	jsr fcall2
  1067  9b45 d0e2               	bne fi_ferr
  1068  9b47 a506c512d004a504...	+CMP32 d4, d1
  1069  9b51 b075               	bcs @yes
  1070  9b53 a9e807             	lda #D_FMODE			; one byte left after a line that ended with a CR: the
  1071  9b56 200c93             	jsr fi_at			; end, if it's the LF of a CR LF
  1072  9b59 298000             	and #$80
  1073  9b5c f065               	beq @no
  1074  9b5e a5048514a5068516   	+MOV32 d1, d5
  1075  9b66 e604d002e606       	+INC32 d1
  1076  9b6c a506c512d004a504...	+CMP32 d4, d1
  1077  9b76 d04b               	bne @no
  1078  9b78 a90400             	lda #4				; READ it (into FBYTE)
  1079  9b7b 201d93             	jsr fi_pref
  1080  9b7e 8f000f00           	sta+3 FT
  1081  9b82 a9e00f             	lda #FBYTE & $ffff
  1082  9b85 8f020f00           	sta+3 FT+2
  1083  9b89 a90000             	lda #FBYTE >> 16
  1084  9b8c 8f040f00           	sta+3 FT+4
  1085  9b90 a90100             	lda #1
  1086  9b93 8f050f00           	sta+3 FT+5
  1087  9b97 a9ca00             	lda #$ca
  1088  9b9a 208092             	jsr mli
  1089  9b9d d08a               	bne fi_ferr
  1090  9b9f afe00f00           	lda+3 FBYTE
  1091  9ba3 29ff00             	and #$00ff
  1092  9ba6 c90a00             	cmp #10
  1093  9ba9 d005               	bne @back
  1094  9bab 201496             	jsr fi_nocr
  1095  9bae 8018               	bra @yes
  1096                          @back:
  1097  9bb0 a5148504a5168506   	+MOV32 d5, d1			; not a LF: back to it
  1098  9bb8 a9ce00             	lda #$ce
  1099  9bbb 208694             	jsr fcall2
  1100  9bbe f003               	beq +
  1101  9bc0 4cc992             	jmp ferr
  1102                          +
  1103                          @no:
  1104  9bc3 a90000             	lda #0
  1105  9bc6 8003               	bra @set
  1106                          @yes:
  1107  9bc8 a9ffff             	lda #$ffff
  1108                          @set:
  1109  9bcb 8500               	sta d0
  1110  9bcd 8502               	sta d0+2
  1111  9bcf 8504               	sta d1
  1112  9bd1 8506               	sta d1+2
  1113  9bd3 4c6884             	jmp setint
  1114                          
  1115                          ; LOF(n): the length of file n in bytes
  1116                          fn_lof:
  1117  9bd6 20159b             	jsr fparen
  1118  9bd9 a9d100             	lda #$d1			; GET_EOF
  1119  9bdc 208694             	jsr fcall2
  1120  9bdf f003               	beq +
  1121  9be1 4cc992             	jmp ferr
  1122  9be4 6400               +	stz d0
  1123  9be6 6402               	stz d0+2
  1124  9be8 4c6884             	jmp setint
  1125                          
  1126                          ; MLI call D4 with a path from A5 and a 1 parameter table: +1 the path (KILL, PREFIX)
  1127                          pathop:
  1128  9beb 3b                 	tsc				; 66 bytes: the path
  1129  9bec 38                 	sec
  1130  9bed e94200             	sbc #66
  1131  9bf0 1b                 	tcs
  1132  9bf1 20f497             	jsr fi_sa1
  1133  9bf4 d410               	pei (d4)
  1134  9bf6 202794             	jsr getpath
  1135  9bf9 68                 	pla
  1136  9bfa 8510               	sta d4
  1137  9bfc 20539c             	jsr fi_call1x
  1138                          	; fall into fi_drop
  1139                          
  1140                          ; a statement's end: drop the 66 bytes it took on the stack (reached with a branch)
  1141                          fi_drop:
  1142  9bff 3b                 	tsc
  1143  9c00 18                 	clc
  1144  9c01 694200             	adc #66
  1145  9c04 1b                 	tcs
  1146  9c05 60                 	rts
  1147                          
  1148                          ; KILL path$: delete a file (or an empty directory)
  1149                          st_kill:
  1150  9c06 a9c100             	lda #$c1			; DESTROY
  1151  9c09 8510               	sta d4
  1152  9c0b 80de               	bra pathop
  1153                          
  1154                          ; PREFIX [path$]: set the prefix (a full path, or partial: from the prefix). Alone: print it
  1155                          st_prefix:
  1156  9c0d 207894             	jsr stmtend
  1157  9c10 f007               	beq @show
  1158  9c12 a9c600             	lda #$c6			; SET_PREFIX
  1159  9c15 8510               	sta d4
  1160  9c17 80d2               	bra pathop
  1161                          @show:
  1162  9c19 3b                 	tsc				; 66 bytes: the prefix
  1163  9c1a 38                 	sec
  1164  9c1b e94200             	sbc #66
  1165  9c1e 1b                 	tcs
  1166  9c1f 20f497             	jsr fi_sa1
  1167  9c22 a90000             	lda #0
  1168  9c25 e220               	+A8
  1169  9c27 8724               	sta [a1]
  1170  9c29 c220               	+A16
  1171  9c2b a9c700             	lda #$c7			; GET_PREFIX
  1172  9c2e 8510               	sta d4
  1173  9c30 20539c             	jsr fi_call1x
  1174  9c33 a724               	lda [a1]
  1175  9c35 29ff00             	and #$00ff
  1176  9c38 8504               	sta d1
  1177  9c3a 6406               	stz d1+2
  1178  9c3c a5248520a5268522   	+MOV32 a1, a0
  1179  9c44 e620d002e622       	+INC32 a0
  1180  9c4a 20ca0e             	jsr putn
  1181  9c4d 20330e             	jsr crlf
  1182  9c50 4cff9b             	jmp fi_drop
  1183                          
  1184                          ; the 1 parameter table with A1, MLI call D4 (errors: ferr)
  1185                          fi_call1x:
  1186  9c53 a90100             	lda #1
  1187  9c56 8f000f00           	sta+3 FT
  1188  9c5a a20100             	ldx #1
  1189  9c5d 20bc92             	jsr put24
  1190  9c60 a510               	lda d4
  1191  9c62 208092             	jsr mli
  1192  9c65 f003               	beq +
  1193  9c67 4cc992             	jmp ferr
  1194  9c6a 60                 +	rts
  1195                          
  1196                          ; NAME old$ AS new$: rename a file or directory (in the same directory)
  1197                          st_name:
  1198  9c6b 3b                 	tsc				; 132 bytes: the old path, the new one (+66)
  1199  9c6c 38                 	sec
  1200  9c6d e98400             	sbc #132
  1201  9c70 1b                 	tcs
  1202  9c71 20f497             	jsr fi_sa1
  1203  9c74 202794             	jsr getpath
  1204  9c77 a21694             	ldx #w_as
  1205  9c7a 20cc93             	jsr isword
  1206  9c7d f003               	beq +
  1207  9c7f 4cfd97             	jmp fi_sn
  1208                          +
  1209  9c82 20f497             	jsr fi_sa1
  1210  9c85 a524               	lda a1
  1211  9c87 18                 	clc
  1212  9c88 694200             	adc #66
  1213  9c8b 8524               	sta a1
  1214  9c8d 202794             	jsr getpath
  1215  9c90 a90200             	lda #2
  1216  9c93 8f000f00           	sta+3 FT
  1217  9c97 a20400             	ldx #4
  1218  9c9a 20bc92             	jsr put24			; +4 the new path
  1219  9c9d 20f497             	jsr fi_sa1
  1220  9ca0 a20100             	ldx #1
  1221  9ca3 20bc92             	jsr put24			; +1 the old one
  1222  9ca6 a9c200             	lda #$c2			; RENAME
  1223  9ca9 208092             	jsr mli
  1224  9cac f003               	beq +
  1225  9cae 4cc992             	jmp ferr
  1226  9cb1 3b                 +	tsc
  1227  9cb2 18                 	clc
  1228  9cb3 698400             	adc #132
  1229  9cb6 1b                 	tcs
  1230  9cb7 60                 	rts
  1231                          
  1232                          ; MKDIR path$: make a directory
  1233                          st_mkdir:
  1234  9cb8 3b                 	tsc				; 66 bytes: the path
  1235  9cb9 38                 	sec
  1236  9cba e94200             	sbc #66
  1237  9cbd 1b                 	tcs
  1238  9cbe 20f497             	jsr fi_sa1
  1239  9cc1 202794             	jsr getpath
  1240  9cc4 a90f00             	lda #$0f			; DIR
  1241  9cc7 8504               	sta d1
  1242  9cc9 a90d00             	lda #$0d
  1243  9ccc 8508               	sta d2
  1244  9cce 20b394             	jsr create
  1245  9cd1 d003               	bne +
  1246  9cd3 4cff9b             	jmp fi_drop
  1247  9cd6 4cc992             +	jmp ferr
  1248                          
  1249                          ; RMDIR path$: delete an empty directory (Path not found if it isn't a directory)
  1250                          st_rmdir:
  1251  9cd9 3b                 	tsc				; 66 bytes: the path
  1252  9cda 38                 	sec
  1253  9cdb e94200             	sbc #66
  1254  9cde 1b                 	tcs
  1255  9cdf 20f497             	jsr fi_sa1
  1256  9ce2 202794             	jsr getpath
  1257  9ce5 a90a00             	lda #$0a
  1258  9ce8 8f000f00           	sta+3 FT
  1259  9cec a20100             	ldx #1
  1260  9cef 20bc92             	jsr put24
  1261  9cf2 a9c400             	lda #$c4			; GET_FILE_INFO
  1262  9cf5 208092             	jsr mli
  1263  9cf8 f003               	beq +
  1264  9cfa 4cc992             	jmp ferr
  1265  9cfd af080f00           +	lda+3 FT+8			; the storage type
  1266  9d01 29ff00             	and #$00ff
  1267  9d04 c90d00             	cmp #$0d
  1268  9d07 d00b               	bne @pn
  1269  9d09 a9c100             	lda #$c1			; DESTROY
  1270  9d0c 8510               	sta d4
  1271  9d0e 20539c             	jsr fi_call1x
  1272  9d11 4cff9b             	jmp fi_drop
  1273                          @pn:
  1274  9d14 a92c004c721f       	+ERROR E_PN
  1275                          
  1276                          ; CATALOG [path$]: as the filer's C command (the prefix's directory if no path)
  1277                          st_catalog:
  1278  9d1a 3b                 	tsc				; 66 bytes: the path
  1279  9d1b 38                 	sec
  1280  9d1c e94200             	sbc #66
  1281  9d1f 1b                 	tcs
  1282  9d20 6424               	stz a1
  1283  9d22 6426               	stz a1+2
  1284  9d24 207894             	jsr stmtend
  1285  9d27 f006               	beq @p
  1286  9d29 20f497             	jsr fi_sa1
  1287  9d2c 202794             	jsr getpath
  1288                          @p:
  1289  9d2f 20460e             	jsr col0
  1290  9d32 a524               	lda a1
  1291  9d34 a626               	ldx a1+2
  1292  9d36 22201000           	jsl MLI_CATALOG
  1293  9d3a 29ff00             	and #$00ff
  1294  9d3d 8500               	sta d0
  1295  9d3f 6402               	stz d0+2
  1296  9d41 d003               	bne +
  1297  9d43 4cff9b             	jmp fi_drop
  1298  9d46 4cc992             +	jmp ferr
  1299                          
  1300                          ; FILER: the ROM filer's command line; back here when it quits
  1301                          st_filer:
  1302  9d49 20460e             	jsr col0
  1303  9d4c a01c00b7388540c8...	+LDD32 D_STRTOP,t0		; the filer's E edits in the free memory
  1304  9d59 a02000b7388544c8...	+LDD32 D_TMPPTR,t1
  1305  9d66 a540               	lda t0
  1306  9d68 8f881200           	sta+3 MLI_EBUF
  1307  9d6c a542               	lda t0+2
  1308  9d6e 8f8a1200           	sta+3 MLI_EBUF+2
  1309  9d72 38a544e5408544a5...	+SUB32 t0,t1
  1310  9d7f a544               	lda t1
  1311  9d81 8f8c1200           	sta+3 MLI_ESIZE
  1312  9d85 a546               	lda t1+2
  1313  9d87 8f8e1200           	sta+3 MLI_ESIZE+2
  1314  9d8b a94544             	lda #$4445			; "EDBF"
  1315  9d8e 8f841200           	sta+3 MLI_EMAGIC
  1316  9d92 a94246             	lda #$4642
  1317  9d95 8f861200           	sta+3 MLI_EMAGIC+2
  1318  9d99 22181000           	jsl MLI_FILER
  1319  9d9d a90000             	lda #0
  1320  9da0 8f841200           	sta+3 MLI_EMAGIC
  1321  9da4 8f861200           	sta+3 MLI_EMAGIC+2
  1322  9da8 60                 	rts
  1323                          
  1324                          ; TYPE path$: show a file as text, a screenful at a time (space for more, another key
  1325                          ; stops). Lines may end with a CR, a LF or a CR then a LF; a tab goes on to the next
  1326                          ; multiple of 8 columns; other control characters aren't shown. A line wider than the
  1327                          ; screen goes on on the next row. The file is read 512 bytes at a time into the free
  1328                          ; memory (D_STRTOP), with the LOAD/SAVE I/O buffer. D3 = the column, D4 the screen's
  1329                          ; width, D5 the ref_num, D6 bit 0: the last byte was a CR, bit 1: the console has just
  1330                          ; gone on to the next row by itself (a full row), D7 the bytes left in the buffer, A2
  1331                          ; the next one
  1332                          st_type:
  1333  9da9 3b                 	tsc				; 66 bytes: the path
  1334  9daa 38                 	sec
  1335  9dab e94200             	sbc #66
  1336  9dae 1b                 	tcs
  1337  9daf 20f497             	jsr fi_sa1
  1338  9db2 202794             	jsr getpath
  1339  9db5 a900028510a90000...	+LDI32 512,d4
  1340  9dbf 20eda6             	jsr lsroom
  1341  9dc2 204646             	jsr textback			; (in a graphics mode the text wouldn't show)
  1342  9dc5 20460e             	jsr col0
  1343  9dc8 2032ab             	jsr pgstart
  1344  9dcb 20f497             	jsr fi_sa1
  1345  9dce 2027a7             	jsr lsopen
  1346  9dd1 f003               	beq +
  1347  9dd3 4cc992             	jmp ferr
  1348  9dd6 a95000             +	lda #80
  1349  9dd9 8510               	sta d4
  1350  9ddb 20e9aa             	jsr hp_vm9
  1351  9dde f005               	beq +
  1352  9de0 a92800             	lda #40
  1353  9de3 8510               	sta d4
  1354  9de5 640c               +	stz d3
  1355  9de7 6418               	stz d6
  1356                          @rd:
  1357  9de9 a90400             	lda #4				; READ up to 512 bytes
  1358  9dec 8f000f00           	sta+3 FT
  1359  9df0 a514               	lda d5
  1360  9df2 e220               	+A8
  1361  9df4 8f010f00           	sta+3 FT+1
  1362  9df8 c220               	+A16
  1363  9dfa a01c00b7388524c8...	+LDD32 D_STRTOP,a1
  1364  9e07 a20200             	ldx #2
  1365  9e0a 20bc92             	jsr put24
  1366  9e0d a90002             	lda #512
  1367  9e10 8f050f00           	sta+3 FT+5
  1368  9e14 a9ca00             	lda #$ca
  1369  9e17 208092             	jsr mli
  1370  9e1a f015               	beq @got
  1371  9e1c c94c00             	cmp #$4c			; the end of the file
  1372  9e1f f03f               	beq @end
  1373  9e21 d402d400           	+PUSH32 d0			; another error: close the file first
  1374  9e25 20ffa7             	jsr lsclose
  1375  9e28 688500688502       	+POP32 d0
  1376  9e2e 4cc992             	jmp ferr
  1377                          @got:
  1378  9e31 af070f00           	lda+3 FT+7
  1379  9e35 851c               	sta d7
  1380  9e37 f027               	beq @end
  1381  9e39 a01c00b7388528c8...	+LDD32 D_STRTOP,a2
  1382                          @c:
  1383  9e46 a728               	lda [a2]
  1384  9e48 29ff00             	and #$00ff
  1385  9e4b 8500               	sta d0
  1386  9e4d 6402               	stz d0+2
  1387  9e4f e628d002e62a       	+INC32 a2
  1388  9e55 20729e             	jsr ty_ch
  1389  9e58 300d               	bmi @stop			; (the reader stopped it)
  1390  9e5a c61c               	dec d7
  1391  9e5c d0e8               	bne @c
  1392  9e5e 8089               	bra @rd
  1393                          @end:
  1394  9e60 a50c               	lda d3				; a last line without a line end
  1395  9e62 f003               	beq @stop
  1396  9e64 20330e             	jsr crlf
  1397                          @stop:
  1398  9e67 20ffa7             	jsr lsclose
  1399  9e6a f003               	beq +
  1400  9e6c 4cc992             	jmp ferr
  1401  9e6f 4cff9b             +	jmp fi_drop
  1402                          
  1403                          ; (TYPE) show byte D0: N set (D0 = -1) if the reader wants to stop
  1404                          ty_ch:
  1405  9e72 a500               	lda d0
  1406  9e74 c90a00             	cmp #10
  1407  9e77 d00e               	bne @nlf
  1408  9e79 a518               	lda d6				; a LF: right after a CR, nothing more
  1409  9e7b 890100             	bit #1
  1410  9e7e f01c               	beq @eol
  1411  9e80 29feff             	and #$fffe
  1412  9e83 8518               	sta d6
  1413  9e85 805e               	bra @ok
  1414                          @nlf:
  1415  9e87 a518               	lda d6
  1416  9e89 29feff             	and #$fffe
  1417  9e8c 8518               	sta d6
  1418  9e8e a500               	lda d0
  1419  9e90 c90d00             	cmp #13
  1420  9e93 d01c               	bne @ncr
  1421  9e95 a518               	lda d6
  1422  9e97 090100             	ora #1
  1423  9e9a 8518               	sta d6
  1424                          @eol:
  1425  9e9c a518               	lda d6				; after a full row the console is on the next row already
  1426  9e9e 890200             	bit #2
  1427  9ea1 f007               	beq @nl
  1428  9ea3 29fdff             	and #$fffd
  1429  9ea6 8518               	sta d6
  1430  9ea8 803b               	bra @ok
  1431                          @nl:
  1432  9eaa 640c               	stz d3
  1433  9eac 20330e             	jsr crlf
  1434  9eaf 802a               	bra @row
  1435                          @ncr:
  1436  9eb1 c90900             	cmp #9
  1437  9eb4 f033               	beq @tab
  1438  9eb6 c92000             	cmp #' '
  1439  9eb9 902a               	bcc @ok				; other control characters aren't shown
  1440  9ebb c97f00             	cmp #127
  1441  9ebe f025               	beq @ok
  1442  9ec0 a518               	lda d6
  1443  9ec2 29fdff             	and #$fffd
  1444  9ec5 8518               	sta d6
  1445  9ec7 20960d             	jsr putc
  1446  9eca e60c               	inc d3
  1447  9ecc a50c               	lda d3
  1448  9ece c510               	cmp d4
  1449  9ed0 9013               	bcc @ok
  1450  9ed2 640c               	stz d3				; a full row: the console goes on to the next one itself
  1451  9ed4 a518               	lda d6
  1452  9ed6 090200             	ora #2
  1453  9ed9 8518               	sta d6
  1454                          @row:
  1455  9edb a90100             	lda #1
  1456  9ede 8500               	sta d0
  1457  9ee0 6402               	stz d0+2
  1458  9ee2 4c2aac             	jmp pgrows
  1459                          @ok:
  1460  9ee5 a90000             	lda #0
  1461  9ee8 60                 	rts
  1462                          @tab:
  1463  9ee9 a92000             	lda #' '
  1464  9eec 8500               	sta d0
  1465  9eee 20729e             	jsr ty_ch
  1466  9ef1 3007               	bmi @tr
  1467  9ef3 a50c               	lda d3
  1468  9ef5 290700             	and #7
  1469  9ef8 d0ef               	bne @tab
  1470                          @tr:
  1471  9efa 60                 	rts
  1472                          
  1473                          ; ---------------------------------------------------------------- SAVE, LOAD
  1474                          
  1475                          ; SAVE path$: the program, packed as PACK makes it, as a BAS file ($FC). A file that's
  1476                          ; already there with that name is replaced, safely: the program goes into a new file
  1477                          ; SAVETEMP in the same directory first, and only when that's written and closed is the
  1478                          ; old file deleted and SAVETEMP renamed to the name. If anything goes wrong before that,
  1479                          ; SAVETEMP is deleted and the old file is left as it was. A directory (or volume) of that
  1480                          ; name is File already exists
  1481                          st_save:
  1482  9efb 3b                 	tsc				; 132 bytes: SAVETEMP's path, then the path
  1483  9efc 38                 	sec
  1484  9efd e98400             	sbc #132
  1485  9f00 1b                 	tcs
  1486  9f01 20f497             	jsr fi_sa1
  1487  9f04 20bba0             	jsr sv_a1p
  1488  9f07 202794             	jsr getpath
  1489  9f0a 20f497             	jsr fi_sa1			; a final / is allowed
  1490  9f0d 20bba0             	jsr sv_a1p
  1491  9f10 a724               	lda [a1]
  1492  9f12 29ff00             	and #$00ff
  1493  9f15 c90200             	cmp #2
  1494  9f18 9014               	bcc +
  1495  9f1a a8                 	tay
  1496  9f1b b724               	lda [a1],y
  1497  9f1d 29ff00             	and #$00ff
  1498  9f20 c92f00             	cmp #'/'
  1499  9f23 d009               	bne +
  1500  9f25 e220               	+A8
  1501  9f27 a724               	lda [a1]
  1502  9f29 3a                 	dec
  1503  9f2a 8724               	sta [a1]
  1504  9f2c c220               	+A16
  1505  9f2e 20446f             +	jsr pklen			; D3 = the lines' length, D4 the pack's
  1506  9f31 20eda6             	jsr lsroom
  1507  9f34 a01c00b7388524c8...	+LDD32 D_STRTOP,a1		; the pack goes in the free memory
  1508  9f41 20856f             	jsr packto
  1509  9f44 a9fc00851ca90000...	+LDI32 $fc,d7			; BAS
  1510                          	; fall into savecommon
  1511                          
  1512                          ; (SAVE, SAVETEXT, in their 132 byte frame: SAVETEMP's path, then the path) write the D4
  1513                          ; bytes at D_STRTOP as the file, type D7: through SAVETEMP in the same directory, which
  1514                          ; is then renamed to the name (a file there before is replaced; a directory: File
  1515                          ; already exists)
  1516                          savecommon:
  1517  9f4e a90a00             	lda #$0a			; GET_FILE_INFO: not a directory
  1518  9f51 8f000f00           	sta+3 FT
  1519  9f55 20f497             	jsr fi_sa1
  1520  9f58 20bba0             	jsr sv_a1p
  1521  9f5b a20100             	ldx #1
  1522  9f5e 20bc92             	jsr put24
  1523  9f61 a9c400             	lda #$c4
  1524  9f64 208092             	jsr mli
  1525  9f67 f008               	beq @gi
  1526  9f69 c94600             	cmp #$46			; (not there is fine)
  1527  9f6c f01e               	beq @tp
  1528  9f6e 4cc992             	jmp ferr
  1529                          @gi:
  1530  9f71 af080f00           	lda+3 FT+8
  1531  9f75 29ff00             	and #$00ff
  1532  9f78 c90d00             	cmp #$0d
  1533  9f7b f005               	beq @fe
  1534  9f7d c90f00             	cmp #$0f
  1535  9f80 d00a               	bne @tp
  1536                          @fe:
  1537  9f82 a94700             	lda #$47			; a directory: File already exists
  1538  9f85 8500               	sta d0
  1539  9f87 6402               	stz d0+2
  1540  9f89 4cc992             	jmp ferr
  1541                          @tp:
  1542  9f8c 20f497             	jsr fi_sa1			; SAVETEMP's path: the path's directory (up to its
  1543  9f8f a524               	lda a1				; last /), then the name
  1544  9f91 18                 	clc
  1545  9f92 694200             	adc #66
  1546  9f95 8520               	sta a0
  1547  9f97 6422               	stz a0+2
  1548  9f99 a720               	lda [a0]
  1549  9f9b 29ff00             	and #$00ff
  1550  9f9e a8                 	tay
  1551                          @ld:
  1552  9f9f c00000             	cpy #0
  1553  9fa2 f00d               	beq @ld2
  1554  9fa4 b720               	lda [a0],y
  1555  9fa6 29ff00             	and #$00ff
  1556  9fa9 c92f00             	cmp #'/'
  1557  9fac f003               	beq @ld2
  1558  9fae 88                 	dey
  1559  9faf 80ee               	bra @ld
  1560                          @ld2:
  1561  9fb1 8404               	sty d1
  1562  9fb3 98                 	tya
  1563  9fb4 18                 	clc
  1564  9fb5 690800             	adc #8
  1565  9fb8 c94100             	cmp #65
  1566  9fbb 900a               	bcc +
  1567  9fbd a94000             	lda #$40			; too long: Bad file name
  1568  9fc0 8500               	sta d0
  1569  9fc2 6402               	stz d0+2
  1570  9fc4 4cc992             	jmp ferr
  1571  9fc7 8508               +	sta d2
  1572  9fc9 a00000             	ldy #0
  1573                          @c0:
  1574  9fcc c404               	cpy d1
  1575  9fce f00b               	beq @c1
  1576  9fd0 c8                 	iny
  1577  9fd1 e220               	+A8
  1578  9fd3 b720               	lda [a0],y
  1579  9fd5 9724               	sta [a1],y
  1580  9fd7 c220               	+A16
  1581  9fd9 80f1               	bra @c0
  1582                          @c1:
  1583  9fdb a20000             	ldx #0
  1584                          @c2:
  1585  9fde e00800             	cpx #8
  1586  9fe1 f00d               	beq @c3
  1587  9fe3 c8                 	iny
  1588  9fe4 e220               	+A8
  1589  9fe6 bdc4a0             	lda savetemp,x
  1590  9fe9 9724               	sta [a1],y
  1591  9feb c220               	+A16
  1592  9fed e8                 	inx
  1593  9fee 80ee               	bra @c2
  1594                          @c3:
  1595  9ff0 e220               	+A8
  1596  9ff2 a508               	lda d2
  1597  9ff4 8724               	sta [a1]
  1598  9ff6 c220               	+A16
  1599  9ff8 a90100             	lda #1				; DESTROY one left behind (not there is fine)
  1600  9ffb 8f000f00           	sta+3 FT
  1601  9fff a20100             	ldx #1
  1602  a002 20bc92             	jsr put24
  1603  a005 a9c100             	lda #$c1
  1604  a008 208092             	jsr mli
  1605  a00b f008               	beq +
  1606  a00d c94600             	cmp #$46
  1607  a010 f003               	beq +
  1608  a012 4cc992             	jmp ferr
  1609  a015 20f497             +	jsr fi_sa1
  1610  a018 a51c               	lda d7				; the file type
  1611  a01a 8504               	sta d1
  1612  a01c 6406               	stz d1+2
  1613  a01e a901008508a90000...	+LDI32 1,d2
  1614  a028 20b394             	jsr create
  1615  a02b f003               	beq +
  1616  a02d 4cc992             	jmp ferr
  1617  a030 20f497             +	jsr fi_sa1
  1618  a033 2027a7             	jsr lsopen
  1619  a036 d060               	bne @fail
  1620  a038 a01c00b7388528c8...	+LDD32 D_STRTOP,a2
  1621  a045 a9cb01             	lda #$1cb			; WRITE (and CLOSE), errors back here
  1622  a048 205ba7             	jsr lsxfer
  1623  a04b d04b               	bne @fail
  1624  a04d a90100             	lda #1				; DESTROY the old file (not there is fine)
  1625  a050 8f000f00           	sta+3 FT
  1626  a054 20f497             	jsr fi_sa1
  1627  a057 20bba0             	jsr sv_a1p
  1628  a05a a20100             	ldx #1
  1629  a05d 20bc92             	jsr put24
  1630  a060 a9c100             	lda #$c1
  1631  a063 208092             	jsr mli
  1632  a066 f005               	beq +
  1633  a068 c94600             	cmp #$46
  1634  a06b d02b               	bne @fail
  1635  a06d a90200             +	lda #2				; RENAME SAVETEMP to the name (if that fails, the
  1636  a070 8f000f00           	sta+3 FT			; program is in SAVETEMP)
  1637  a074 20f497             	jsr fi_sa1
  1638  a077 a20100             	ldx #1
  1639  a07a 20bc92             	jsr put24
  1640  a07d 20bba0             	jsr sv_a1p
  1641  a080 a20400             	ldx #4
  1642  a083 20bc92             	jsr put24
  1643  a086 a9c200             	lda #$c2
  1644  a089 208092             	jsr mli
  1645  a08c f003               	beq +
  1646  a08e 4cc992             	jmp ferr
  1647  a091 3b                 +	tsc
  1648  a092 18                 	clc
  1649  a093 698400             	adc #132
  1650  a096 1b                 	tcs
  1651  a097 60                 	rts
  1652                          @fail:
  1653  a098 20f497             	jsr fi_sa1			; DESTROY SAVETEMP, then the error
  1654  a09b d402d400           	+PUSH32 d0
  1655  a09f a90100             	lda #1
  1656  a0a2 8f000f00           	sta+3 FT
  1657  a0a6 a20100             	ldx #1
  1658  a0a9 20bc92             	jsr put24
  1659  a0ac a9c100             	lda #$c1
  1660  a0af 208092             	jsr mli
  1661  a0b2 688500688502       	+POP32 d0
  1662  a0b8 4cc992             	jmp ferr
  1663                          
  1664                          ; A1 += 66: from SAVETEMP's path to the path (st_save's stack frame)
  1665                          sv_a1p:
  1666  a0bb a524               	lda a1
  1667  a0bd 18                 	clc
  1668  a0be 694200             	adc #66
  1669  a0c1 8524               	sta a1
  1670  a0c3 60                 	rts
  1671                          savetemp:
  1672  a0c4 5341564554454d50   	!tx "SAVETEMP"
  1673                          
  1674                          ; SAVETEXT path$: the program as a text file (TXT): as LIST shows it, each line ending
  1675                          ; with a return. Saved as SAVE does (through SAVETEMP)
  1676                          st_savetext:
  1677  a0cc 3b                 	tsc				; (the same frame as SAVE's)
  1678  a0cd 38                 	sec
  1679  a0ce e98400             	sbc #132
  1680  a0d1 1b                 	tcs
  1681  a0d2 20f497             	jsr fi_sa1
  1682  a0d5 20bba0             	jsr sv_a1p
  1683  a0d8 202794             	jsr getpath
  1684  a0db 20f497             	jsr fi_sa1			; a final / is allowed
  1685  a0de 20bba0             	jsr sv_a1p
  1686  a0e1 a724               	lda [a1]
  1687  a0e3 29ff00             	and #$00ff
  1688  a0e6 c90200             	cmp #2
  1689  a0e9 9014               	bcc +
  1690  a0eb a8                 	tay
  1691  a0ec b724               	lda [a1],y
  1692  a0ee 29ff00             	and #$00ff
  1693  a0f1 c92f00             	cmp #'/'
  1694  a0f4 d009               	bne +
  1695  a0f6 e220               	+A8
  1696  a0f8 a724               	lda [a1]
  1697  a0fa 3a                 	dec
  1698  a0fb 8724               	sta [a1]
  1699  a0fd c220               	+A16
  1700  a0ff 20ff6a             +	jsr mltlen			; D4 = the listing's length, with its zero
  1701  a102 20eda6             	jsr lsroom
  1702  a105 a01c00b7388524c8...	+LDD32 D_STRTOP,a1		; the listing goes in the free memory
  1703  a112 20236b             	jsr mlistto
  1704  a115 a510d002c612c610   	+DEC32 d4			; (not the zero)
  1705  a11d a01c00b7388520c8...	+LDD32 D_STRTOP,a0		; line feeds become returns
  1706  a12a a5108540a5128542   	+MOV32 d4,t0
  1707  a132 a5400542           -	+TST32 t0
  1708  a136 f022               	beq +
  1709  a138 a720               	lda [a0]
  1710  a13a 29ff00             	and #$00ff
  1711  a13d c90a00             	cmp #10
  1712  a140 d008               	bne ++
  1713  a142 e220               	+A8
  1714  a144 a90d               	lda #13
  1715  a146 8720               	sta [a0]
  1716  a148 c220               	+A16
  1717  a14a e620d002e622       ++	+INC32 a0
  1718  a150 a540d002c642c640   	+DEC32 t0
  1719  a158 80d8               	bra -
  1720  a15a a90400851ca90000...+	+LDI32 $04,d7			; TXT
  1721  a164 4c4e9f             	jmp savecommon
  1722                          
  1723                          ; LOADTEXT path$: replace the program with a text file (TXT; SAVETEXT's, or any): it's
  1724                          ; taken in a line at a time as INGEST does (numbered lines go in, blank lines are skipped;
  1725                          ; lines end with a return, a line feed or both). The variables are cleared and the files
  1726                          ; closed; a running program stops. Lines can be up to LTMAX characters (else Line too
  1727                          ; long). A file that isn't TXT: Bad file mode
  1728                          st_loadtext:
  1729  a167 3b                 	tsc				; 68 bytes: the path, then (67,s) the last line ended
  1730  a168 38                 	sec				; with a return
  1731  a169 e94400             	sbc #68
  1732  a16c 1b                 	tcs
  1733  a16d 20f497             	jsr fi_sa1
  1734  a170 202794             	jsr getpath
  1735  a173 a90a00             	lda #$0a			; GET_FILE_INFO: is it a text file?
  1736  a176 8f000f00           	sta+3 FT
  1737  a17a a20100             	ldx #1
  1738  a17d 20bc92             	jsr put24
  1739  a180 a9c400             	lda #$c4
  1740  a183 208092             	jsr mli
  1741  a186 f003               	beq +
  1742  a188 4cc992             	jmp ferr
  1743  a18b af050f00           +	lda+3 FT+5
  1744  a18f 29ff00             	and #$00ff
  1745  a192 c90400             	cmp #$04
  1746  a195 d00c               	bne @bm
  1747  a197 af080f00           	lda+3 FT+8
  1748  a19b 29ff00             	and #$00ff
  1749  a19e c90d00             	cmp #$0d
  1750  a1a1 9006               	bcc +
  1751                          @bm:
  1752  a1a3 a922004c721f       	+ERROR E_BM
  1753  a1a9 20f497             +	jsr fi_sa1
  1754  a1ac 2027a7             	jsr lsopen
  1755  a1af f003               	beq +
  1756  a1b1 4cc992             	jmp ferr
  1757  a1b4 a514               +	lda d5
  1758  a1b6 a0f907e2209738c2...	+STDB D_LSREF			; (an error now closes it: lsabort)
  1759  a1bf a90300             	lda #3				; NEWLINE: a READ stops at $08-$0F (CR, LF ... tab)
  1760  a1c2 8f000f00           	sta+3 FT
  1761  a1c6 e220               	+A8
  1762  a1c8 a514               	lda d5
  1763  a1ca 8f010f00           	sta+3 FT+1
  1764  a1ce a9f8               	lda #$f8
  1765  a1d0 8f020f00           	sta+3 FT+2
  1766  a1d4 a908               	lda #$08
  1767  a1d6 8f030f00           	sta+3 FT+3
  1768  a1da c220               	+A16
  1769  a1dc a9c900             	lda #$c9
  1770  a1df 208092             	jsr mli
  1771  a1e2 f003               	beq +
  1772  a1e4 4cc992             	jmp ferr
  1773  a1e7 20ec0c             +	jsr do_new			; the old program goes
  1774  a1ea a0d807a900009738...	+CLRD32 D_INGN
  1775  a1f6 a0dc07a900009738...	+CLRD32 D_INGL
  1776  a202 a90000             	lda #0
  1777  a205 8343               	sta 67,s
  1778                          @line:
  1779  a207 640c               	stz d3				; a line into MLI_LTBUF: its length
  1780                          @rd:
  1781  a209 a9ff07             	lda #LTMAX
  1782  a20c 38                 	sec
  1783  a20d e50c               	sbc d3
  1784  a20f d006               	bne +
  1785  a211 a914004c721f       	+ERROR E_LL			; full, and no end yet
  1786  a217 8508               +	sta d2
  1787  a219 a90400             	lda #4				; READ (ingline changes D5: the ref is in D_LSREF)
  1788  a21c 8f000f00           	sta+3 FT
  1789  a220 a0f907b73829ff00   	+LDDB D_LSREF
  1790  a228 e220               	+A8
  1791  a22a 8f010f00           	sta+3 FT+1
  1792  a22e a917               	lda #MLI_LTBUF >> 16
  1793  a230 8f040f00           	sta+3 FT+4
  1794  a234 c220               	+A16
  1795  a236 a900a8             	lda #MLI_LTBUF & $ffff
  1796  a239 18                 	clc
  1797  a23a 650c               	adc d3
  1798  a23c 8f020f00           	sta+3 FT+2
  1799  a240 a508               	lda d2
  1800  a242 8f050f00           	sta+3 FT+5
  1801  a246 a9ca00             	lda #$ca
  1802  a249 208092             	jsr mli
  1803  a24c f00e               	beq @got
  1804  a24e c94c00             	cmp #$4c
  1805  a251 f003               	beq +
  1806  a253 4cc992             	jmp ferr
  1807  a256 a50c               +	lda d3
  1808  a258 f05f               	beq @eof			; the end, after a whole line
  1809  a25a 8036               	bra @end			; the last line, without an end
  1810                          @got:
  1811  a25c af070f00           	lda+3 FT+7
  1812  a260 18                 	clc
  1813  a261 650c               	adc d3
  1814  a263 850c               	sta d3
  1815  a265 aa                 	tax
  1816  a266 ca                 	dex
  1817  a267 bf00a817           	lda+3 MLI_LTBUF,x		; what it stopped at
  1818  a26b 29ff00             	and #$00ff
  1819  a26e c90d00             	cmp #13
  1820  a271 f016               	beq @cr
  1821  a273 c90a00             	cmp #10
  1822  a276 d091               	bne @rd				; a tab or the like (or the end of the file): read on
  1823  a278 c60c               	dec d3				; a line feed: right after a return it ends nothing
  1824  a27a a343               	lda 67,s
  1825  a27c f014               	beq @end
  1826  a27e a90000             	lda #0
  1827  a281 8343               	sta 67,s
  1828  a283 a50c               	lda d3
  1829  a285 f080               	beq @line
  1830  a287 8009               	bra @end
  1831                          @cr:
  1832  a289 c60c               	dec d3
  1833  a28b a90100             	lda #1
  1834  a28e 8343               	sta 67,s
  1835  a290 8005               	bra @end1
  1836                          @end:
  1837  a292 a90000             	lda #0
  1838  a295 8343               	sta 67,s
  1839                          @end1:
  1840  a297 a60c               	ldx d3
  1841  a299 e220               	+A8
  1842  a29b a900               	lda #0
  1843  a29d 9f00a817           	sta+3 MLI_LTBUF,x
  1844  a2a1 c220               	+A16
  1845  a2a3 a0dc07             	ldy #D_INGL
  1846  a2a6 200d6e             	jsr pk_incd
  1847  a2a9 a900a88528a91700...	+LDI32 MLI_LTBUF,a2
  1848  a2b3 20976c             	jsr ingline
  1849  a2b6 824eff             	brl @line
  1850                          @eof:
  1851  a2b9 a0f907b73829ff00   	+LDDB D_LSREF
  1852  a2c1 8514               	sta d5
  1853  a2c3 6416               	stz d5+2
  1854  a2c5 a90000             	lda #0
  1855  a2c8 a0f907e2209738c2...	+STDB D_LSREF
  1856  a2d1 20ffa7             	jsr lsclose
  1857  a2d4 f003               	beq +
  1858  a2d6 4cc992             	jmp ferr
  1859  a2d9 201c6e             +	jsr pk_clr
  1860  a2dc 3b                 	tsc
  1861  a2dd 18                 	clc
  1862  a2de 694400             	adc #68
  1863  a2e1 1b                 	tcs
  1864  a2e2 4c9104             	jmp ready
  1865                          
  1866                          ; EDIT: the program in the screen editor (docs/editor.md), as LIST shows it; when the
  1867                          ; editor ends, the text becomes the program, a line at a time as INGEST takes it (a line
  1868                          ; that has an error: the error is shown, and the next line goes on). The variables are
  1869                          ; cleared and the files closed; a running program stops. The text is in the free memory
  1870                          ; while it's edited (the editor can use all of it), and at the top of memory while it's
  1871                          ; taken in (MEMTOP is lowered below it, so the new program can't reach it)
  1872                          st_edit:
  1873  a2e5 af281000           	lda+3 EDVEC			; is there an editor? (JML to "IMLEDITR" at +8)
  1874  a2e9 29ff00             	and #$00ff
  1875  a2ec c95c00             	cmp #$5c
  1876  a2ef d068               	bne @du
  1877  a2f1 af291000           	lda+3 EDVEC+1
  1878  a2f5 8520               	sta a0
  1879  a2f7 af2b1000           	lda+3 EDVEC+3
  1880  a2fb 29ff00             	and #$00ff
  1881  a2fe 8522               	sta a0+2
  1882  a300 a00800             	ldy #8
  1883  a303 a20000             	ldx #0
  1884  a306 e220               	+A8
  1885  a308 b720               -	lda [a0],y
  1886  a30a ddbea4             	cmp edsig,x
  1887  a30d d048               	bne @du8
  1888  a30f c8                 	iny
  1889  a310 e8                 	inx
  1890  a311 e00800             	cpx #8
  1891  a314 90f2               	bcc -
  1892  a316 c220               	+A16
  1893  a318 200c0d             	jsr clear_all
  1894  a31b 20ff6a             	jsr mltlen			; D4 = the listing's length, with its zero
  1895  a31e a01c00b7388524c8...	+LDD32 D_STRTOP,a1		; the free memory: the editor's buffer
  1896  a32b a00c00b7388514c8...	+LDD32 D_MEMTOP,d5
  1897  a338 38a514e5248514a5...	+SUB32 a1,d5			; its size
  1898  a345 a516c512d004a514...	+CMP32 d4,d5
  1899  a34f b00e               	bcs +
  1900  a351 a901004c721f       	+ERROR E_OM
  1901                          @du8:
  1902  a357 c220               	+A16
  1903                          @du:
  1904  a359 a92a004c721f       	+ERROR E_DU
  1905  a35f d426d424           +	+PUSH32 a1
  1906  a363 20236b             	jsr mlistto
  1907  a366 688520688522       	+POP32 a0
  1908  a36c d422d420           	+PUSH32 a0
  1909  a370 a720               -	lda [a0]			; line feeds become returns
  1910  a372 29ff00             	and #$00ff
  1911  a375 f015               	beq +
  1912  a377 c90a00             	cmp #10
  1913  a37a d008               	bne ++
  1914  a37c e220               	+A8
  1915  a37e a90d               	lda #13
  1916  a380 8720               	sta [a0]
  1917  a382 c220               	+A16
  1918  a384 e620d002e622       ++	+INC32 a0
  1919  a38a 80e4               	bra -
  1920  a38c 68852868852a       +	+POP32 a2			; the table (at FT): the buffer, its size, the length
  1921  a392 a528               	lda a2
  1922  a394 8f000f00           	sta+3 FT
  1923  a398 e220               	+A8
  1924  a39a a52a               	lda a2+2
  1925  a39c 8f020f00           	sta+3 FT+2
  1926  a3a0 c220               	+A16
  1927  a3a2 a514               	lda d5
  1928  a3a4 8f030f00           	sta+3 FT+3
  1929  a3a8 e220               	+A8
  1930  a3aa a516               	lda d5+2
  1931  a3ac 8f050f00           	sta+3 FT+5
  1932  a3b0 c220               	+A16
  1933  a3b2 d42ad428           	+PUSH32 a2
  1934  a3b6 22281000           	jsl EDVEC
  1935  a3ba 000f00             	!24 FT
  1936  a3bd af060f00           	lda+3 FT+6			; the length
  1937  a3c1 8510               	sta d4
  1938  a3c3 af080f00           	lda+3 FT+8
  1939  a3c7 29ff00             	and #$00ff
  1940  a3ca 8512               	sta d4+2
  1941  a3cc 68852868852a       	+POP32 a2			; the text
  1942  a3d2 20ec0c             	jsr do_new
  1943  a3d5 a00c00b738852cc8...	+LDD32 D_MEMTOP,a3		; the text (and its zero) to the top of memory
  1944  a3e2 38a52ce510852ca5...	+SUB32 d4,a3
  1945  a3ef a52cd002c62ec62c   	+DEC32 a3
  1946  a3f7 a52c               	lda a3
  1947  a3f9 29feff             	and #$fffe
  1948  a3fc 852c               	sta a3
  1949  a3fe a52c8524a52e8526   	+MOV32 a3,a1
  1950  a406 a5108504a5128506   	+MOV32 d4,d1
  1951  a40e e604d002e606       	+INC32 d1
  1952  a414 a526c52ad004a524...	+CMP32 a2,a1
  1953  a41e f002               	beq @dn
  1954  a420 b024               	bcs @up
  1955                          @dn:
  1956  a422 e220               	+A8
  1957  a424 a728               	lda [a2]
  1958  a426 8724               	sta [a1]
  1959  a428 c220               	+A16
  1960  a42a e628d002e62a       	+INC32 a2
  1961  a430 e624d002e626       	+INC32 a1
  1962  a436 a504d002c606c604   	+DEC32 d1
  1963  a43e a5040506           	+TST32 d1
  1964  a442 d0de               	bne @dn
  1965  a444 8040               	bra @moved
  1966                          @up:
  1967  a446 18a52865048528a5...	+ADD32 d1,a2
  1968  a453 18a52465048524a5...	+ADD32 d1,a1
  1969  a460 a528d002c62ac628   -	+DEC32 a2
  1970  a468 a524d002c626c624   	+DEC32 a1
  1971  a470 e220               	+A8
  1972  a472 a728               	lda [a2]
  1973  a474 8724               	sta [a1]
  1974  a476 c220               	+A16
  1975  a478 a504d002c606c604   	+DEC32 d1
  1976  a480 a5040506           	+TST32 d1
  1977  a484 d0da               	bne -
  1978                          @moved:
  1979  a486 a0fa07a52c9738c8...	+STD32 a3,D_EDP
  1980  a493 a00c00a52c9738c8...	+STD32 a3,D_MEMTOP		; (the variables and temporaries stay under it)
  1981  a4a0 200c0d             	jsr clear_all
  1982  a4a3 a0d807a900009738...	+CLRD32 D_INGN
  1983  a4af a0dc07a900009738...	+CLRD32 D_INGL
  1984  a4bb 4cc6a4             	jmp edline
  1985                          edsig:
  1986  a4be 494d4c4544495452   	!tx "IMLEDITR"
  1987                          
  1988                          ; take in the edited text's lines from D_EDP (an error comes back here, at ederr)
  1989                          edline:
  1990  a4c6 a0fa07b7388528c8...	+LDD32 D_EDP,a2
  1991  a4d3 a728               	lda [a2]
  1992  a4d5 29ff00             	and #$00ff
  1993  a4d8 f00e               	beq @done
  1994  a4da a0dc07             	ldy #D_INGL
  1995  a4dd 200d6e             	jsr pk_incd
  1996  a4e0 20976c             	jsr ingline			; -> A2 at the line's end
  1997  a4e3 2025a5             	jsr edeol
  1998  a4e6 80de               	bra edline
  1999                          @done:
  2000  a4e8 a0fa07a900009738...	+CLRD32 D_EDP			; memory as it was
  2001  a4f4 20fda4             	jsr edmemtop
  2002  a4f7 201c6e             	jsr pk_clr
  2003  a4fa 4c9104             	jmp ready
  2004                          
  2005                          ; D_MEMTOP from HIMEM again (HIMEM+1, even)
  2006                          edmemtop:
  2007  a4fd a00800b7388500c8...	+LDD32 D_HIMEM,d0
  2008  a50a e600d002e602       	+INC32 d0
  2009  a510 a500               	lda d0
  2010  a512 29feff             	and #$fffe
  2011  a515 8500               	sta d0
  2012  a517 a00c00a5009738c8...	+STD32 d0,D_MEMTOP
  2013  a524 60                 	rts
  2014                          
  2015                          ; past the line's end at A2 (a return, a line feed, or both) -> D_EDP
  2016                          edeol:
  2017  a525 a728               	lda [a2]
  2018  a527 29ff00             	and #$00ff
  2019  a52a f01b               	beq @s
  2020  a52c e628d002e62a       	+INC32 a2
  2021  a532 c90d00             	cmp #13
  2022  a535 d010               	bne @s
  2023  a537 a728               	lda [a2]
  2024  a539 29ff00             	and #$00ff
  2025  a53c c90a00             	cmp #10
  2026  a53f d006               	bne @s
  2027  a541 e628d002e62a       	+INC32 a2
  2028                          @s:
  2029  a547 a0fa07a5289738c8...	+STD32 a2,D_EDP
  2030  a554 60                 	rts
  2031                          
  2032                          ; an error (A) in the line of the edited text at D_EDP: shown with the line's number in
  2033                          ; the text, and on to the next line
  2034                          ederr:
  2035  a555 851c               	sta d7
  2036  a557 207d05             	jsr toplevel
  2037  a55a 20460e             	jsr col0
  2038  a55d a93f00             	lda #'?'
  2039  a560 20fa1b             	jsr tk_putc
  2040  a563 a51c               	lda d7
  2041  a565 a21b21             	ldx #errmsgs
  2042  a568 20c413             	jsr tk_putn
  2043  a56b 20500e             	jsr pstr
  2044  a56e 206572726f722069...	!tx " error in line ",0
  2045  a57e 64006402           	+CLR32 d0
  2046  a582 a0dc07b7388504c8...	+LDD32 D_INGL,d1
  2047  a58f 20290f             	jsr pint
  2048  a592 20500e             	jsr pstr
  2049  a595 206f662074686520...	!tx " of the text",0
  2050  a5a2 20330e             	jsr crlf
  2051  a5a5 a0fa07b7388528c8...	+LDD32 D_EDP,a2			; the rest of the line
  2052  a5b2 a728               -	lda [a2]
  2053  a5b4 29ff00             	and #$00ff
  2054  a5b7 f012               	beq +
  2055  a5b9 c90d00             	cmp #13
  2056  a5bc f00d               	beq +
  2057  a5be c90a00             	cmp #10
  2058  a5c1 f008               	beq +
  2059  a5c3 e628d002e62a       	+INC32 a2
  2060  a5c9 80e7               	bra -
  2061  a5cb 2025a5             +	jsr edeol
  2062  a5ce 4cc6a4             	jmp edline
  2063                          
  2064                          ; an error stopped LOADTEXT while it had its file open: close it
  2065                          lsabort:
  2066  a5d1 a0f907b73829ff00   	+LDDB D_LSREF
  2067  a5d9 f013               	beq +
  2068  a5db 8514               	sta d5
  2069  a5dd 6416               	stz d5+2
  2070  a5df a90000             	lda #0
  2071  a5e2 a0f907e2209738c2...	+STDB D_LSREF
  2072  a5eb 20ffa7             	jsr lsclose
  2073  a5ee 60                 +	rts
  2074                          
  2075                          ; LOAD path$: replace the program with a BAS file SAVE made (as UNPACK: the variables are
  2076                          ; cleared and the files closed; a running program stops). A file of another type is a Bad
  2077                          ; file mode
  2078                          st_load:
  2079  a5ef 3b                 	tsc				; 66 bytes: the path
  2080  a5f0 38                 	sec
  2081  a5f1 e94200             	sbc #66
  2082  a5f4 1b                 	tcs
  2083  a5f5 20f497             	jsr fi_sa1
  2084  a5f8 202794             	jsr getpath
  2085  a5fb a90a00             	lda #$0a			; GET_FILE_INFO: is it a BAS file?
  2086  a5fe 8f000f00           	sta+3 FT
  2087  a602 a20100             	ldx #1
  2088  a605 20bc92             	jsr put24
  2089  a608 a9c400             	lda #$c4
  2090  a60b 208092             	jsr mli
  2091  a60e f003               	beq +
  2092  a610 4cc992             	jmp ferr
  2093  a613 af050f00           +	lda+3 FT+5
  2094  a617 29ff00             	and #$00ff
  2095  a61a c9fc00             	cmp #$fc
  2096  a61d f006               	beq +
  2097  a61f a922004c721f       	+ERROR E_BM
  2098  a625 20f497             +	jsr fi_sa1
  2099  a628 2027a7             	jsr lsopen
  2100  a62b f003               	beq +
  2101  a62d 4cc992             	jmp ferr
  2102  a630 a90200             +	lda #2				; GET_EOF: its length -> D4
  2103  a633 8f000f00           	sta+3 FT
  2104  a637 a514               	lda d5
  2105  a639 e220               	+A8
  2106  a63b 8f010f00           	sta+3 FT+1
  2107  a63f c220               	+A16
  2108  a641 a9d100             	lda #$d1
  2109  a644 208092             	jsr mli
  2110  a647 f003               	beq +
  2111  a649 828800             	brl @ce
  2112  a64c af020f00           +	lda+3 FT+2
  2113  a650 8510               	sta d4
  2114  a652 af040f00           	lda+3 FT+4
  2115  a656 29ff00             	and #$00ff
  2116  a659 8512               	sta d4+2
  2117  a65b a02000b7388540c8...	+LDD32 D_TMPPTR,t0		; room for it in the free memory?
  2118  a668 a01c00b7388544c8...	+LDD32 D_STRTOP,t1
  2119  a675 38a540e5448540a5...	+SUB32 t1,t0
  2120  a682 a542c512d004a540...	+CMP32 d4,t0
  2121  a68c 9056               	bcc @om
  2122  a68e a01c00b7388528c8...	+LDD32 D_STRTOP,a2
  2123  a69b a9ca00             	lda #$ca			; READ
  2124  a69e 205ba7             	jsr lsxfer
  2125  a6a1 f003               	beq +
  2126  a6a3 4cc992             	jmp ferr
  2127  a6a6 a01c00b7388528c8...+	+LDD32 D_STRTOP,a2
  2128  a6b3 a528851ca52a851e   	+MOV32 a2,d7
  2129  a6bb 18a51c6510851ca5...	+ADD32 d4,d7			; (the pack can't go past what was read)
  2130  a6c8 3b                 	tsc
  2131  a6c9 18                 	clc
  2132  a6ca 694200             	adc #66
  2133  a6cd 1b                 	tcs
  2134  a6ce 202c70             	jsr unpackfrom
  2135  a6d1 4c9104             	jmp ready
  2136                          @ce:
  2137  a6d4 d402d400           	+PUSH32 d0			; an error with the file open: close it first
  2138  a6d8 20ffa7             	jsr lsclose
  2139  a6db 688500688502       	+POP32 d0
  2140  a6e1 4cc992             	jmp ferr
  2141                          @om:
  2142  a6e4 20ffa7             	jsr lsclose
  2143  a6e7 a901004c721f       	+ERROR E_OM
  2144                          
  2145                          ; is there room for D4.L bytes in the free memory (from D_STRTOP up to the temporary
  2146                          ; strings)? Out of memory if not
  2147                          lsroom:
  2148  a6ed a02000b7388540c8...	+LDD32 D_TMPPTR,t0
  2149  a6fa a01c00b7388544c8...	+LDD32 D_STRTOP,t1
  2150  a707 38a540e5448540a5...	+SUB32 t1,t0
  2151  a714 a542c512d004a540...	+CMP32 d4,t0
  2152  a71e b006               	bcs +
  2153  a720 a901004c721f       	+ERROR E_OM
  2154  a726 60                 +	rts
  2155                          
  2156                          ; OPEN the counted path at A1 with the LOAD/SAVE I/O buffer -> D5 = the ref_num, D0 = the
  2157                          ; error (Z set if none)
  2158                          lsopen:
  2159  a727 a90300             	lda #3
  2160  a72a 8f000f00           	sta+3 FT
  2161  a72e a20100             	ldx #1
  2162  a731 20bc92             	jsr put24
  2163  a734 a900a48524a91700...	+LDI32 MLI_LSBUF,a1
  2164  a73e a20400             	ldx #4
  2165  a741 20bc92             	jsr put24
  2166  a744 a9c800             	lda #$c8
  2167  a747 208092             	jsr mli
  2168  a74a d00e               	bne +
  2169  a74c af070f00           	lda+3 FT+7
  2170  a750 29ff00             	and #$00ff
  2171  a753 8514               	sta d5
  2172  a755 6416               	stz d5+2
  2173  a757 a90000             	lda #0
  2174  a75a 60                 +	rts
  2175                          
  2176                          ; READ (A = $CA) or WRITE ($CB) D4.L bytes at A2 with ref_num D5, 32K at a time, then CLOSE
  2177                          ; -> D0 = the CLOSE's error, Z set if none. Another ProDOS error (or a READ that comes up
  2178                          ; short) closes the file and is a BASIC error, or with bit 8 of A set, comes back in D0 (Z
  2179                          ; clear). Keeps D4/D5/A2
  2180                          lsxfer:
  2181  a75b 8518               	sta d6
  2182  a75d d412d410           	+PUSH32 d4
  2183  a761 a528852ca52a852e   	+MOV32 a2,a3
  2184                          @l:
  2185  a769 a5100512           	+TST32 d4
  2186  a76d d003               	bne +
  2187  a76f 828700             	brl @c
  2188  a772 a512               +	lda d4+2
  2189  a774 d007               	bne @big
  2190  a776 a510               	lda d4
  2191  a778 c90080             	cmp #$8000
  2192  a77b 9003               	bcc @n
  2193                          @big:
  2194  a77d a90080             	lda #$8000
  2195                          @n:
  2196  a780 8508               	sta d2				; this piece
  2197  a782 a90400             	lda #4
  2198  a785 8f000f00           	sta+3 FT
  2199  a789 a514               	lda d5
  2200  a78b e220               	+A8
  2201  a78d 8f010f00           	sta+3 FT+1
  2202  a791 c220               	+A16
  2203  a793 a52c8524a52e8526   	+MOV32 a3,a1
  2204  a79b a20200             	ldx #2
  2205  a79e 20bc92             	jsr put24
  2206  a7a1 a508               	lda d2
  2207  a7a3 8f050f00           	sta+3 FT+5
  2208  a7a7 a518               	lda d6
  2209  a7a9 208092             	jsr mli
  2210  a7ac d02b               	bne @e
  2211  a7ae af070f00           	lda+3 FT+7
  2212  a7b2 f01e               	beq @eof
  2213  a7b4 8508               	sta d2
  2214  a7b6 18                 	clc
  2215  a7b7 652c               	adc a3
  2216  a7b9 852c               	sta a3
  2217  a7bb a52e               	lda a3+2
  2218  a7bd 690000             	adc #0
  2219  a7c0 852e               	sta a3+2
  2220  a7c2 38                 	sec
  2221  a7c3 a510               	lda d4
  2222  a7c5 e508               	sbc d2
  2223  a7c7 8510               	sta d4
  2224  a7c9 a512               	lda d4+2
  2225  a7cb e90000             	sbc #0
  2226  a7ce 8512               	sta d4+2
  2227  a7d0 8097               	bra @l
  2228                          @eof:
  2229  a7d2 a94c00             	lda #$4c			; (shorter than it said)
  2230  a7d5 8500               	sta d0
  2231  a7d7 6402               	stz d0+2
  2232                          @e:
  2233  a7d9 d402d400           	+PUSH32 d0
  2234  a7dd 20ffa7             	jsr lsclose
  2235  a7e0 688500688502       	+POP32 d0
  2236  a7e6 a518               	lda d6
  2237  a7e8 290001             	and #$0100
  2238  a7eb d003               	bne +
  2239  a7ed 4cc992             	jmp ferr
  2240  a7f0 688510688512       +	+POP32 d4
  2241  a7f6 a500               	lda d0
  2242  a7f8 60                 	rts
  2243                          @c:
  2244  a7f9 688510688512       	+POP32 d4
  2245                          	; fall into lsclose
  2246                          
  2247                          ; CLOSE ref_num D5 -> D0 = the error, Z set if none
  2248                          lsclose:
  2249  a7ff a90100             	lda #1
  2250  a802 8f000f00           	sta+3 FT
  2251  a806 a514               	lda d5
  2252  a808 e220               	+A8
  2253  a80a 8f010f00           	sta+3 FT+1
  2254  a80e c220               	+A16
  2255  a810 a9cc00             	lda #$cc
  2256  a813 4c8092             	jmp mli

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
    11  a816 204646             	jsr textback			; (in a graphics mode the text wouldn't show)
    12  a819 2032ab             	jsr pgstart
    13  a81c 20ed0f             	jsr peek
    14  a81f f00f               	beq @manual
    15  a821 a500               	lda d0
    16  a823 29ff00             	and #$00ff
    17  a826 c93a00             	cmp #':'
    18  a829 f005               	beq @manual
    19  a82b c9a200             	cmp #TK_ELSE
    20  a82e d03c               	bne @topic
    21                          @manual:
    22  a830 200bad             	jsr sx_hman			; A2 = the manual (b816man.bin), Z set if it isn't there
    23  a833 d02c               	bne +
    24  a835 20500e             	jsr pstr
    25  a838 546865206d616e75...	!tx "The manual isn't loaded (b816man.bin).",13,0
    26  a860 60                 	rts
    27  a861 a5288520a52a8522   +	+MOV32 a2, a0
    28  a869 4c3bab             	jmp pager
    29                          @topic:
    30                          	; the topic: a keyword (a token) or a word
    31  a86c 18a5386980018524...	+LEAD D_WORD, a1
    32  a87b a500               	lda d0
    33  a87d 29ff00             	and #$00ff
    34  a880 c98000             	cmp #$80
    35  a883 9032               	bcc @word
    36  a885 e634d002e636       	+INC32 a5
    37  a88b c9ff00             	cmp #TK_EXT
    38  a88e d012               	bne @tk
    39  a890 a73429ff00         	+GETC a5
    40  a895 8500               	sta d0
    41  a897 e634d002e636       	+INC32 a5
    42  a89d 2012ab             	jsr kwname2
    43  a8a0 8003               	bra @cp
    44                          @tk:
    45  a8a2 2007ab             	jsr kwname
    46                          @cp:
    47  a8a5 a00000             	ldy #0
    48  a8a8 e220               	+A8
    49                          @cpl:
    50  a8aa b720               	lda [a0],y
    51  a8ac 9724               	sta [a1],y
    52  a8ae f003               	beq @cpe
    53  a8b0 c8                 	iny
    54  a8b1 80f7               	bra @cpl
    55                          @cpe:
    56  a8b3 c220               	+A16
    57  a8b5 8062               	bra @find
    58                          @word:
    59  a8b7 a73429ff00         	+GETC a5
    60  a8bc 8500               	sta d0
    61  a8be c92400             	cmp #'$'
    62  a8c1 f014               	beq @wc
    63  a8c3 c92500             	cmp #'%'
    64  a8c6 f00f               	beq @wc
    65  a8c8 c92600             	cmp #'&'
    66  a8cb f00a               	beq @wc
    67  a8cd 204d10             	jsr islabel
    68  a8d0 b03f               	bcs @we
    69  a8d2 a500               	lda d0
    70  a8d4 29ff00             	and #$00ff
    71                          @wc:
    72  a8d7 c96100             	cmp #'a'
    73  a8da 9008               	bcc @wu
    74  a8dc c97b00             	cmp #'z'+1
    75  a8df b003               	bcs @wu
    76  a8e1 e91f00             	sbc #$20-1			; (carry clear)
    77                          @wu:
    78  a8e4 e220               	+A8
    79  a8e6 8724               	sta [a1]
    80  a8e8 c220               	+A16
    81  a8ea e624d002e626       	+INC32 a1
    82  a8f0 e634d002e636       	+INC32 a5
    83  a8f6 18a53869a8018520...	+LEAD D_WORD+40, a0
    84  a905 a526c522d004a524...	+CMP32 a0, a1
    85  a90f 90a6               	bcc @word
    86                          @we:
    87  a911 e220               	+A8
    88  a913 a900               	lda #0
    89  a915 8724               	sta [a1]
    90  a917 c220               	+A16
    91                          @find:
    92  a919 a5348520a5368522   	+MOV32 a5, a0			; whatever else is on the statement (HELP FNX: FN)
    93  a921 205e10             	jsr skipstmt
    94  a924 a5208534a5228536   	+MOV32 a0, a5
    95  a92c 18a5386980018520...	+LEAD D_WORD, a0
    96  a93b a72029ff00         	+GETC a0
    97  a940 f064               	beq @none
    98  a942 a9a2aa8524a91d00...	+LEAC hp_kws, a1
    99  a94c 20f4aa             	jsr strsame
   100  a94f d003               	bne +
   101  a951 82af00             	brl @list
   102                          +
   103                          	; the help table: names, an empty name, the text
   104  a954 2020ad             	jsr sx_htab			; A2 = the help table (b816man.bin)
   105                          @l:
   106  a957 20bbaa             	jsr hp_seg
   107  a95a 20b5aa             	jsr hp_a2b
   108  a95d f047               	beq @none			; the end of the table
   109  a95f 640c               	stz d3				; matched
   110                          @n:
   111  a961 20b5aa             	jsr hp_a2b
   112  a964 f026               	beq @ne
   113  a966 18a5386980018520...	+LEAD D_WORD, a0
   114  a975 a5288524a52a8526   	+MOV32 a2, a1
   115  a97d 20f4aa             	jsr strsame
   116  a980 d005               	bne @ns
   117  a982 a90100             	lda #1
   118  a985 850c               	sta d3
   119                          @ns:
   120  a987 20dbaa             	jsr hp_skip
   121  a98a 80d5               	bra @n
   122                          @ne:
   123  a98c e628d002e62a       	+INC32 a2			; the text
   124  a992 a50c               	lda d3
   125  a994 d005               	bne @show
   126  a996 20dbaa             	jsr hp_skip
   127  a999 80bc               	bra @l
   128                          @show:
   129  a99b a5288520a52a8522   	+MOV32 a2, a0
   130  a9a3 4c3bab             	jmp pager
   131                          @none:
   132  a9a6 20500e             	jsr pstr
   133  a9a9 4e6f2068656c7020...	!tx "No help for ",0
   134  a9b6 18a5386980018520...	+LEAD D_WORD, a0
   135  a9c5 207f0e             	jsr puts
   136  a9c8 20500e             	jsr pstr
   137  a9cb 2e2048454c50204b...	!tx ". HELP KEYWORDS lists what there is, HELP the manual.",13,0
   138  aa02 60                 	rts
   139                          @list:
   140                          	; HELP KEYWORDS: every name in the help table, in columns
   141  aa03 20500e             	jsr pstr
   142  aa06 48454c5020697320...	!tx "HELP is there for these (HELP name):",13,0
   143  aa2c 20abaa             	jsr hp_row			; (a row, for the pager)
   144  aa2f 1001               	bpl +
   145  aa31 60                 	rts
   146  aa32 2020ad             +	jsr sx_htab			; A2 = the help table (b816man.bin)
   147  aa35 6410               	stz d4				; column
   148  aa37 a24200             	ldx #66				; the last column a name can start in
   149  aa3a 20e9aa             	jsr hp_vm9
   150  aa3d f003               	beq +
   151  aa3f a21a00             	ldx #26
   152  aa42 861c               +	stx d7
   153                          @ll:
   154  aa44 20bbaa             	jsr hp_seg
   155  aa47 20b5aa             	jsr hp_a2b
   156  aa4a f053               	beq @le
   157                          @ln:
   158  aa4c 20b5aa             	jsr hp_a2b
   159  aa4f f043               	beq @lt
   160  aa51 a5288520a52a8522   	+MOV32 a2, a0
   161  aa59 a51c               	lda d7				; a new row?
   162  aa5b c510               	cmp d4
   163  aa5d b00b               	bcs @lp
   164  aa5f 20330e             	jsr crlf
   165  aa62 20abaa             	jsr hp_row			; a pause when the screen is full
   166  aa65 1001               	bpl +
   167  aa67 60                 	rts				; (the reader stopped it)
   168  aa68 6410               +	stz d4
   169                          @lp:
   170  aa6a 207f0e             	jsr puts
   171                          @lsk:
   172  aa6d e610               	inc d4
   173  aa6f 20b5aa             	jsr hp_a2b
   174  aa72 08                 	php
   175  aa73 e628d002e62a       	+INC32 a2
   176  aa79 28                 	plp
   177  aa7a d0f1               	bne @lsk
   178                          @lpad:
   179  aa7c a510               	lda d4				; to the next 13 column stop
   180                          @lm:
   181  aa7e c90d00             	cmp #13
   182  aa81 9005               	bcc @lr
   183  aa83 e90d00             	sbc #13
   184  aa86 80f6               	bra @lm
   185                          @lr:
   186  aa88 c90000             	cmp #0
   187  aa8b f0bf               	beq @ln
   188  aa8d 20380e             	jsr space
   189  aa90 e610               	inc d4
   190  aa92 80e8               	bra @lpad
   191                          @lt:
   192  aa94 e628d002e62a       	+INC32 a2			; skip the text
   193  aa9a 20dbaa             	jsr hp_skip
   194  aa9d 80a5               	bra @ll
   195                          @le:
   196  aa9f 4c330e             	jmp crlf
   197                          
   198                          hp_kws:
   199  aaa2 4b4559574f524453...	!tx "KEYWORDS",0
   200                          
   201                          ; one more row printed (pgrows): N set if the reader wants to stop
   202                          hp_row:
   203  aaab a90100             	lda #1
   204  aaae 8500               	sta d0
   205  aab0 6402               	stz d0+2
   206  aab2 4c2aac             	jmp pgrows
   207                          
   208                          ; A = the byte at A2 (Z set if it's 0)
   209                          hp_a2b:
   210  aab5 a728               	lda [a2]
   211  aab7 29ff00             	and #$00ff
   212  aaba 60                 	rts
   213                          
   214                          ; the help text is in segments (b816gen.py): at the start of a table entry or a manual
   215                          ; line, $01 and a 3 byte address say it goes on there. Moves A2 there if so. Changes A, Y
   216                          hp_seg:
   217  aabb a728               	lda [a2]
   218  aabd 29ff00             	and #$00ff
   219  aac0 c90100             	cmp #1
   220  aac3 d015               	bne @r
   221  aac5 a00300             	ldy #3
   222  aac8 b728               	lda [a2],y
   223  aaca 29ff00             	and #$00ff
   224  aacd 48                 	pha
   225  aace a00100             	ldy #1
   226  aad1 b728               	lda [a2],y
   227  aad3 8528               	sta a2
   228  aad5 68                 	pla
   229  aad6 852a               	sta a2+2
   230  aad8 80e1               	bra hp_seg
   231                          @r:
   232  aada 60                 	rts
   233                          
   234                          ; move A2 past the zero that ends the string at A2
   235                          hp_skip:
   236  aadb a728               	lda [a2]
   237  aadd e628d002e62a       	+INC32 a2
   238  aae3 29ff00             	and #$00ff
   239  aae6 d0f3               	bne hp_skip
   240  aae8 60                 	rts
   241                          
   242                          ; Z set if IO_VIDMODE is 9 (80 columns)
   243                          hp_vm9:
   244  aae9 e220               	+A8
   245  aaeb af20fc1b           	lda IO_VIDMODE
   246  aaef c909               	cmp #9
   247  aaf1 c220               	+A16
   248  aaf3 60                 	rts
   249                          
   250                          ; are the zero terminated strings at A0 and A1 the same? Z set if so. keeps A2
   251                          ; (A0 and A1 are kept too)
   252                          strsame:
   253  aaf4 a00000             	ldy #0
   254  aaf7 e220               	+A8
   255                          @l:
   256  aaf9 b720               	lda [a0],y
   257  aafb d724               	cmp [a1],y
   258  aafd d005               	bne @r
   259  aaff c8                 	iny
   260  ab00 c900               	cmp #0
   261  ab02 d0f5               	bne @l
   262                          @r:
   263  ab04 c220               	+A16
   264  ab06 60                 	rts
   265                          
   266                          ; the name of token D0 -> A0
   267                          kwname:
   268  ab07 a500               	lda d0
   269  ab09 297f00             	and #$7f
   270  ab0c aa                 	tax
   271  ab0d a00517             	ldy #kwtab
   272  ab10 800a               	bra hp_kwn
   273                          ; the name of two byte token D0 (the TX_ number) -> A0
   274                          kwname2:
   275  ab12 a500               	lda d0
   276  ab14 29ff00             	and #$ff
   277  ab17 3a                 	dec
   278  ab18 aa                 	tax
   279  ab19 a0dc13             	ldy #kwtab2
   280                          ; A0 = the address of string X (from 0) of the table at Y (in the code bank)
   281                          hp_kwn:
   282  ab1c ca                 	dex
   283  ab1d 300b               	bmi @d
   284                          @s:
   285  ab1f b90000             	lda+2 0,y
   286  ab22 c8                 	iny
   287  ab23 29ff00             	and #$00ff
   288  ab26 d0f7               	bne @s
   289  ab28 80f2               	bra hp_kwn
   290                          @d:
   291  ab2a 8420               	sty a0
   292  ab2c a91d00             	lda #CB >> 16
   293  ab2f 8522               	sta a0+2
   294  ab31 60                 	rts
   295                          
   296                          ; the pager: start counting rows (D_PGROW) for a new piece of text
   297                          pgstart:
   298  ab32 a90000             	lda #0
   299  ab35 a064079738         	+STD D_PGROW
   300  ab3a 60                 	rts
   301                          
   302                          ; print the text at A0 (lines end with 10, the text with 0), word wrapped to the screen
   303                          ; width (a long line's next lines keep its indent), stopping every screenful for a key:
   304                          ; space goes on, anything else stops
   305                          pager:
   306  ab3b a5208528a522852a   	+MOV32 a0, a2
   307  ab43 a24f00             	ldx #79				; the width we fill (one less than the screen's)
   308  ab46 20e9aa             	jsr hp_vm9
   309  ab49 f003               	beq +
   310  ab4b a22700             	ldx #39
   311  ab4e 8614               +	stx d5
   312                          @line:
   313  ab50 20bbaa             	jsr hp_seg
   314  ab53 20b5aa             	jsr hp_a2b
   315  ab56 d001               	bne +
   316  ab58 60                 	rts
   317                          +
   318                          	; the indent
   319  ab59 6410               	stz d4
   320                          @in:
   321  ab5b 20b5aa             	jsr hp_a2b
   322  ab5e c92000             	cmp #' '
   323  ab61 d00a               	bne @ie
   324  ab63 e628d002e62a       	+INC32 a2
   325  ab69 e610               	inc d4
   326  ab6b 80ee               	bra @in
   327                          @ie:
   328  ab6d a514               	lda d5
   329  ab6f 4a                 	lsr
   330  ab70 c510               	cmp d4				; at most half the width
   331  ab72 b002               	bcs @is
   332  ab74 8510               	sta d4
   333                          @is:
   334  ab76 a510               	lda d4
   335  ab78 850c               	sta d3				; column
   336  ab7a 2010ac             	jsr @indent
   337                          @w:
   338                          	; spaces before the next word
   339  ab7d 6404               	stz d1
   340                          @sp:
   341  ab7f 20b5aa             	jsr hp_a2b
   342  ab82 c92000             	cmp #' '
   343  ab85 d00a               	bne @wl
   344  ab87 e628d002e62a       	+INC32 a2
   345  ab8d e604               	inc d1
   346  ab8f 80ee               	bra @sp
   347                          @wl:
   348                          	; the word's length
   349  ab91 a00000             	ldy #0
   350                          @wlc:
   351  ab94 b728               	lda [a2],y
   352  ab96 29ff00             	and #$00ff
   353  ab99 f00d               	beq @wle
   354  ab9b c90a00             	cmp #10
   355  ab9e f008               	beq @wle
   356  aba0 c92000             	cmp #' '
   357  aba3 f003               	beq @wle
   358  aba5 c8                 	iny
   359  aba6 80ec               	bra @wlc
   360                          @wle:
   361  aba8 8408               	sty d2
   362  abaa 98                 	tya
   363  abab f04c               	beq @eol			; the end of the line
   364  abad 18                 	clc
   365  abae 650c               	adc d3
   366  abb0 6504               	adc d1
   367  abb2 c514               	cmp d5
   368  abb4 f016               	beq @fit
   369  abb6 9014               	bcc @fit
   370  abb8 a50c               	lda d3				; doesn't fit: on the next line (unless it's the first word)
   371  abba c510               	cmp d4
   372  abbc f00e               	beq @fit
   373  abbe 2020ac             	jsr @nl
   374  abc1 304c               	bmi @stop
   375  abc3 a510               	lda d4
   376  abc5 850c               	sta d3
   377  abc7 2010ac             	jsr @indent
   378  abca 6404               	stz d1
   379                          @fit:
   380  abcc a50c               	lda d3
   381  abce 18                 	clc
   382  abcf 6504               	adc d1
   383  abd1 850c               	sta d3
   384                          @fs:
   385  abd3 a504               	lda d1
   386  abd5 f007               	beq @fw
   387  abd7 c604               	dec d1
   388  abd9 20380e             	jsr space
   389  abdc 80f5               	bra @fs
   390                          @fw:
   391  abde a50c               	lda d3
   392  abe0 18                 	clc
   393  abe1 6508               	adc d2
   394  abe3 850c               	sta d3
   395                          @fc:
   396  abe5 20b5aa             	jsr hp_a2b
   397  abe8 8500               	sta d0
   398  abea e628d002e62a       	+INC32 a2
   399  abf0 20960d             	jsr putc
   400  abf3 c608               	dec d2
   401  abf5 d0ee               	bne @fc
   402  abf7 8084               	bra @w
   403                          @eol:
   404  abf9 20b5aa             	jsr hp_a2b
   405  abfc c90a00             	cmp #10
   406  abff d006               	bne @el
   407  ac01 e628d002e62a       	+INC32 a2
   408                          @el:
   409  ac07 2020ac             	jsr @nl
   410  ac0a 3003               	bmi @stop
   411  ac0c 8241ff             	brl @line
   412                          @stop:
   413  ac0f 60                 	rts
   414                          ; the indent: D4 spaces
   415                          @indent:
   416  ac10 a510               	lda d4
   417  ac12 8500               	sta d0
   418                          @ii:
   419  ac14 a500               	lda d0
   420  ac16 f007               	beq @ir
   421  ac18 c600               	dec d0
   422  ac1a 20380e             	jsr space
   423  ac1d 80f5               	bra @ii
   424                          @ir:
   425  ac1f 60                 	rts
   426                          ; a new line, and a pause when the screen is full. N set if the reader wants to stop
   427                          @nl:
   428  ac20 20330e             	jsr crlf
   429  ac23 a90100             	lda #1
   430  ac26 8500               	sta d0
   431  ac28 6402               	stz d0+2
   432                          	; (falls into pgrows)
   433                          
   434                          ; D0 more rows have been printed: pause if that fills the screen. N set (D0 = -1) if
   435                          ; the reader wants to stop. keeps D1-D7/A0-A6
   436                          pgrows:
   437  ac2a a06407b738         	+LDD D_PGROW
   438  ac2f 18                 	clc
   439  ac30 6500               	adc d0
   440  ac32 9738               	sta [a6],y
   441  ac34 a22100             	ldx #33				; rows before a pause
   442  ac37 20e9aa             	jsr hp_vm9
   443  ac3a f003               	beq +
   444  ac3c a21000             	ldx #16
   445  ac3f a06407b738         +	+LDD D_PGROW			; (doesn't change X)
   446  ac44 8600               	stx d0
   447  ac46 c500               	cmp d0
   448  ac48 9047               	bcc pg_ok
   449  ac4a a90000             	lda #0
   450  ac4d 9738               	sta [a6],y
   451                          ; "-- press space for more --": N set (D0 = -1) if a key other than space was pressed
   452                          pgpause:
   453  ac4f d422d420           	+PUSH32 a0
   454  ac53 a9a1ac8520a91d00...	+LEAC pg_more, a0
   455  ac5d 207f0e             	jsr puts
   456  ac60 202f0f             	jsr getkey
   457  ac63 d400               	pei (d0)
   458  ac65 a9a1ac8520a91d00...	+LEAC pg_more, a0		; rub the prompt out
   459                          @rub:
   460  ac6f a72029ff00         	+GETC a0
   461  ac74 f00b               	beq @rd
   462  ac76 20500e             	jsr pstr
   463  ac79 08200800           	!tx 8," ",8,0
   464  ac7d e620               	inc a0
   465  ac7f 80ee               	bra @rub
   466                          @rd:
   467  ac81 fa                 	plx
   468  ac82 688520688522       	+POP32 a0
   469  ac88 8a                 	txa
   470  ac89 29ff00             	and #$00ff
   471  ac8c c92000             	cmp #' '
   472  ac8f d008               	bne pg_no
   473                          pg_ok:
   474  ac91 6400               	stz d0
   475  ac93 6402               	stz d0+2
   476  ac95 a90000             	lda #0
   477  ac98 60                 	rts
   478                          pg_no:
   479  ac99 a9ffff             	lda #$ffff
   480  ac9c 8500               	sta d0
   481  ac9e 8502               	sta d0+2
   482  aca0 60                 	rts
   483                          pg_more:
   484  aca1 2d2d207072657373...	!tx "-- press space for more --",0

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
    29  acbc af08401e           	lda+3 SW+8
    30  acc0 c9494d             	cmp #$4d49
    31  acc3 d019               	bne @r
    32  acc5 af0a401e           	lda+3 SW+10
    33  acc9 c94c53             	cmp #$534c
    34  accc d010               	bne @r
    35  acce af0c401e           	lda+3 SW+12
    36  acd2 c95052             	cmp #$5250
    37  acd5 d007               	bne @r
    38  acd7 af0e401e           	lda+3 SW+14
    39  acdb c9574b             	cmp #$4b57
    40                          @r:
    41  acde 60                 	rts
    42                          
    43                          ; HELP's text (b816man.bin, made by b816gen.py): its header at HELPHDR is "IMLHELPD", the
    44                          ; manual's address, the table's address
    45                          HELPHDR		= $1f4000
    46                          ; is it there? Z clear if so
    47                          sx_hthere:
    48  acdf af00401f           	lda+3 HELPHDR
    49  ace3 c9494d             	cmp #$4d49
    50  ace6 d01f               	bne @no
    51  ace8 af02401f           	lda+3 HELPHDR+2
    52  acec c94c48             	cmp #$484c
    53  acef d016               	bne @no
    54  acf1 af04401f           	lda+3 HELPHDR+4
    55  acf5 c9454c             	cmp #$4c45
    56  acf8 d00d               	bne @no
    57  acfa af06401f           	lda+3 HELPHDR+6
    58  acfe c95044             	cmp #$4450
    59  ad01 d004               	bne @no
    60  ad03 a90100             	lda #1
    61  ad06 60                 	rts
    62                          @no:
    63  ad07 a90000             	lda #0
    64  ad0a 60                 	rts
    65                          ; A2 = the manual, Z set if it isn't there
    66                          sx_hman:
    67  ad0b 20dfac             	jsr sx_hthere
    68  ad0e f00f               	beq @r
    69  ad10 af08401f           	lda+3 HELPHDR+8
    70  ad14 8528               	sta a2
    71  ad16 af0a401f           	lda+3 HELPHDR+10
    72  ad1a 852a               	sta a2+2
    73  ad1c a90100             	lda #1
    74                          @r:
    75  ad1f 60                 	rts
    76                          ; A2 = HELP's table; without b816man.bin, an empty one
    77                          sx_htab:
    78  ad20 20dfac             	jsr sx_hthere
    79  ad23 f00d               	beq @e
    80  ad25 af0c401f           	lda+3 HELPHDR+12
    81  ad29 8528               	sta a2
    82  ad2b af0e401f           	lda+3 HELPHDR+14
    83  ad2f 852a               	sta a2+2
    84  ad31 60                 	rts
    85                          @e:
    86  ad32 a93dad             	lda #@z
    87  ad35 8528               	sta a2
    88  ad37 a91d00             	lda #$1d
    89  ad3a 852a               	sta a2+2
    90  ad3c 60                 	rts
    91                          @z:
    92  ad3d 00                 	!byte 0
    93                          
    94                          ; the worker must be there (else Illegal function call)
    95                          sx_need:
    96  ad3e 20bcac             	jsr sx_there
    97  ad41 f006               	beq +
    98  ad43 a906004c721f       	+ERROR E_FC
    99  ad49 60                 +	rts
   100                          
   101                          ; a sprite statement: A = d0 = its TX number
   102                          sx_stmt:
   103  ad4a 203ead             	jsr sx_need
   104  ad4d a500               	lda d0
   105  ad4f 29ff00             	and #$00ff
   106  ad52 c92c00             	cmp #TX_LOADSHAPES
   107  ad55 d003               	bne +
   108  ad57 4ce3ad             	jmp sx_load
   109  ad5a c92d00             +	cmp #TX_SAVESHAPES
   110  ad5d d003               	bne +
   111  ad5f 4c87ae             	jmp sx_save
   112  ad62 c93900             +	cmp #TX_LOADTILES
   113  ad65 f005               	beq +
   114  ad67 c93e00             	cmp #TX_LOADMAP
   115  ad6a d003               	bne ++
   116  ad6c 4ca7ae             +	jmp sx_tload
   117  ad6f c93f00             ++	cmp #TX_SAVEMAP
   118  ad72 d003               	bne +
   119  ad74 4c5aaf             	jmp sx_tsave
   120  ad77 c94700             +	cmp #TX_LOADSOUND
   121  ad7a d003               	bne +
   122  ad7c 4c7aaf             	jmp sx_sload
   123  ad7f c94800             +	cmp #TX_SAVESOUND
   124  ad82 d003               	bne +
   125  ad84 4c23b0             	jmp sx_ssave
   126  ad87 2214401e           +	jsl SW_STMT
   127  ad8b 60                 	rts
   128                          
   129                          ; a sprite function: A = its TX number
   130                          sx_fn:
   131  ad8c 48                 	pha
   132  ad8d 203ead             	jsr sx_need
   133  ad90 68                 	pla
   134  ad91 2218401e           	jsl SW_FN
   135  ad95 60                 	rts
   136                          
   137                          ; RUN, NEW, CLEAR: the sprites hidden and off. Keeps the pseudo registers
   138                          sx_clear:
   139  ad96 20bcac             	jsr sx_there
   140  ad99 d005               	bne +
   141  ad9b 221c401e           	jsl SW_CLEAR
   142  ad9f 60                 	rts
   143  ada0 e220               +	+A8
   144  ada2 a900               	lda #0
   145  ada4 8f7efc1b           	sta IO_SPRON
   146  ada8 8f84fc1b           	sta IO_LAYER
   147  adac 8f85fc1b           	sta IO_LAYER+1
   148  adb0 8f86fc1b           	sta IO_LAYER+2
   149  adb4 8f87fc1b           	sta IO_LAYER+3
   150  adb8 c220               	+A16
   151  adba 60                 	rts
   152                          
   153                          ; a cold start: the sprite area empty, the sound off
   154                          sx_cold:
   155  adbb e220               	+A8
   156  adbd a900               	lda #0
   157  adbf 8f11fd1b           	sta IO_SND_ON
   158  adc3 c220               	+A16
   159  adc5 20bcac             	jsr sx_there
   160  adc8 d0cc               	bne sx_clear
   161  adca 2220401e           	jsl SW_COLD
   162  adce 60                 	rts
   163                          
   164                          ; HIMEM, LOMEM: may the block be D0..D1? (?Protected memory if not). Keeps the pseudo
   165                          ; registers
   166                          sx_block:
   167  adcf 20bcac             	jsr sx_there
   168  add2 d004               	bne +
   169  add4 2224401e           	jsl SW_BLOCK
   170  add8 60                 +	rts
   171                          
   172                          ; after ?Protected memory: what was in the way
   173                          sx_pmshow:
   174  add9 20bcac             	jsr sx_there
   175  addc d004               	bne +
   176  adde 2228401e           	jsl SW_PMSHOW
   177  ade2 60                 +	rts
   178                          
   179                          ; LOADSHAPES path$ [, address [, first]] (as st_load: 66 bytes for the path)
   180                          sx_load:
   181  ade3 3b                 	tsc
   182  ade4 38                 	sec
   183  ade5 e94200             	sbc #66
   184  ade8 1b                 	tcs
   185  ade9 20f497             	jsr fi_sa1
   186  adec 202794             	jsr getpath
   187  adef 222c401e           	jsl SW_LOAD1			; the rest of the arguments
   188  adf3 a90a00             	lda #$0a			; GET_FILE_INFO: is it a BIN file?
   189  adf6 8f000f00           	sta+3 FT
   190  adfa 20f497             	jsr fi_sa1
   191  adfd a20100             	ldx #1
   192  ae00 20bc92             	jsr put24
   193  ae03 a9c400             	lda #$c4
   194  ae06 208092             	jsr mli
   195  ae09 f003               	beq +
   196  ae0b 4cc992             	jmp ferr
   197  ae0e af050f00           +	lda+3 FT+5
   198  ae12 29ff00             	and #$00ff
   199  ae15 c90600             	cmp #$06
   200  ae18 f006               	beq +
   201  ae1a a922004c721f       	+ERROR E_BM
   202  ae20 20f497             +	jsr fi_sa1
   203  ae23 2027a7             	jsr lsopen
   204  ae26 f003               	beq +
   205  ae28 4cc992             	jmp ferr
   206  ae2b a514               +	lda d5
   207  ae2d a0f907e2209738c2...	+STDB D_LSREF			; (an error now closes it)
   208  ae36 a90200             	lda #2				; GET_EOF: its length -> D4
   209  ae39 8f000f00           	sta+3 FT
   210  ae3d a514               	lda d5
   211  ae3f e220               	+A8
   212  ae41 8f010f00           	sta+3 FT+1
   213  ae45 c220               	+A16
   214  ae47 a9d100             	lda #$d1
   215  ae4a 208092             	jsr mli
   216  ae4d f003               	beq +
   217  ae4f 4cc992             	jmp ferr
   218  ae52 af020f00           +	lda+3 FT+2
   219  ae56 8510               	sta d4
   220  ae58 af040f00           	lda+3 FT+4
   221  ae5c 29ff00             	and #$00ff
   222  ae5f 8512               	sta d4+2
   223  ae61 2230401e           	jsl SW_LOAD2			; -> A2 = where it goes
   224  ae65 a90000             	lda #0
   225  ae68 a0f907e2209738c2...	+STDB D_LSREF			; (lsxfer closes it)
   226  ae71 a9ca00             	lda #$ca			; READ
   227  ae74 205ba7             	jsr lsxfer
   228  ae77 f003               	beq +
   229  ae79 4cc992             	jmp ferr
   230  ae7c 2234401e           +	jsl SW_LOAD3			; check it, make the shapes
   231  ae80 3b                 	tsc
   232  ae81 18                 	clc
   233  ae82 694200             	adc #66
   234  ae85 1b                 	tcs
   235  ae86 60                 	rts
   236                          
   237                          ; SAVESHAPES path$ [, first [, count]] (as st_save: 132 bytes, SAVETEMP's path, the path)
   238                          sx_save:
   239  ae87 3b                 	tsc
   240  ae88 38                 	sec
   241  ae89 e98400             	sbc #132
   242  ae8c 1b                 	tcs
   243  ae8d 20f497             	jsr fi_sa1
   244  ae90 20bba0             	jsr sv_a1p
   245  ae93 202794             	jsr getpath
   246  ae96 2238401e           	jsl SW_SAVE			; the table at D_STRTOP, D4 long
   247  ae9a a90600851ca90000...	+LDI32 $06,d7			; BIN
   248  aea4 4c4e9f             	jmp savecommon
   249                          
   250                          ; LOADTILES path$ [, first] / LOADMAP path$ [, address]: A = the TX number (as st_load:
   251                          ; 66 bytes for the path). The file is read to the free memory, and the worker takes it
   252                          ; from there
   253                          sx_tload:
   254  aea7 48                 	pha
   255  aea8 3b                 	tsc
   256  aea9 38                 	sec
   257  aeaa e94200             	sbc #66
   258  aead 1b                 	tcs
   259  aeae 20f497             	jsr fi_sa1
   260  aeb1 202794             	jsr getpath
   261  aeb4 a343               	lda 67,s
   262  aeb6 2240401e           	jsl SW_TL1			; the rest of the arguments
   263  aeba a90a00             	lda #$0a			; GET_FILE_INFO: is it a BIN file?
   264  aebd 8f000f00           	sta+3 FT
   265  aec1 20f497             	jsr fi_sa1
   266  aec4 a20100             	ldx #1
   267  aec7 20bc92             	jsr put24
   268  aeca a9c400             	lda #$c4
   269  aecd 208092             	jsr mli
   270  aed0 f003               	beq +
   271  aed2 4cc992             	jmp ferr
   272  aed5 af050f00           +	lda+3 FT+5
   273  aed9 29ff00             	and #$00ff
   274  aedc c90600             	cmp #$06
   275  aedf f006               	beq +
   276  aee1 a922004c721f       	+ERROR E_BM
   277  aee7 20f497             +	jsr fi_sa1
   278  aeea 2027a7             	jsr lsopen
   279  aeed f003               	beq +
   280  aeef 4cc992             	jmp ferr
   281  aef2 a514               +	lda d5
   282  aef4 a0f907e2209738c2...	+STDB D_LSREF			; (an error now closes it)
   283  aefd a90200             	lda #2				; GET_EOF: its length -> D4
   284  af00 8f000f00           	sta+3 FT
   285  af04 a514               	lda d5
   286  af06 e220               	+A8
   287  af08 8f010f00           	sta+3 FT+1
   288  af0c c220               	+A16
   289  af0e a9d100             	lda #$d1
   290  af11 208092             	jsr mli
   291  af14 f003               	beq +
   292  af16 4cc992             	jmp ferr
   293  af19 af020f00           +	lda+3 FT+2
   294  af1d 8510               	sta d4
   295  af1f af040f00           	lda+3 FT+4
   296  af23 29ff00             	and #$00ff
   297  af26 8512               	sta d4+2
   298  af28 20eda6             	jsr lsroom
   299  af2b a01c00b7388528c8...	+LDD32 D_STRTOP,a2
   300  af38 a90000             	lda #0
   301  af3b a0f907e2209738c2...	+STDB D_LSREF			; (lsxfer closes it)
   302  af44 a9ca00             	lda #$ca			; READ
   303  af47 205ba7             	jsr lsxfer
   304  af4a f003               	beq +
   305  af4c 4cc992             	jmp ferr
   306  af4f 2244401e           +	jsl SW_TL2			; the tiles / the map from it
   307  af53 3b                 	tsc
   308  af54 18                 	clc
   309  af55 694400             	adc #68
   310  af58 1b                 	tcs
   311  af59 60                 	rts
   312                          
   313                          ; SAVEMAP path$ (as st_save: 132 bytes, SAVETEMP's path, the path)
   314                          sx_tsave:
   315  af5a 3b                 	tsc
   316  af5b 38                 	sec
   317  af5c e98400             	sbc #132
   318  af5f 1b                 	tcs
   319  af60 20f497             	jsr fi_sa1
   320  af63 20bba0             	jsr sv_a1p
   321  af66 202794             	jsr getpath
   322  af69 2248401e           	jsl SW_TSAVE			; the map file at D_STRTOP, D4 long
   323  af6d a90600851ca90000...	+LDI32 $06,d7			; BIN
   324  af77 4c4e9f             	jmp savecommon
   325                          
   326                          ; LOADSOUND path$, n [, address] (as st_load: 66 bytes for the path). An SND ($D8) or BIN
   327                          ; file, read where the worker says
   328                          sx_sload:
   329  af7a 3b                 	tsc
   330  af7b 38                 	sec
   331  af7c e94200             	sbc #66
   332  af7f 1b                 	tcs
   333  af80 20f497             	jsr fi_sa1
   334  af83 202794             	jsr getpath
   335  af86 224c401e           	jsl SW_SL1			; the rest of the arguments
   336  af8a a90a00             	lda #$0a			; GET_FILE_INFO: SND or BIN?
   337  af8d 8f000f00           	sta+3 FT
   338  af91 20f497             	jsr fi_sa1
   339  af94 a20100             	ldx #1
   340  af97 20bc92             	jsr put24
   341  af9a a9c400             	lda #$c4
   342  af9d 208092             	jsr mli
   343  afa0 f003               	beq +
   344  afa2 4cc992             	jmp ferr
   345  afa5 af050f00           +	lda+3 FT+5
   346  afa9 29ff00             	and #$00ff
   347  afac c9d800             	cmp #$d8
   348  afaf f00b               	beq +
   349  afb1 c90600             	cmp #$06
   350  afb4 f006               	beq +
   351  afb6 a922004c721f       	+ERROR E_BM
   352  afbc 20f497             +	jsr fi_sa1
   353  afbf 2027a7             	jsr lsopen
   354  afc2 f003               	beq +
   355  afc4 4cc992             	jmp ferr
   356  afc7 a514               +	lda d5
   357  afc9 a0f907e2209738c2...	+STDB D_LSREF			; (an error now closes it)
   358  afd2 a90200             	lda #2				; GET_EOF: its length -> D4
   359  afd5 8f000f00           	sta+3 FT
   360  afd9 a514               	lda d5
   361  afdb e220               	+A8
   362  afdd 8f010f00           	sta+3 FT+1
   363  afe1 c220               	+A16
   364  afe3 a9d100             	lda #$d1
   365  afe6 208092             	jsr mli
   366  afe9 f003               	beq +
   367  afeb 4cc992             	jmp ferr
   368  afee af020f00           +	lda+3 FT+2
   369  aff2 8510               	sta d4
   370  aff4 af040f00           	lda+3 FT+4
   371  aff8 29ff00             	and #$00ff
   372  affb 8512               	sta d4+2
   373  affd 2250401e           	jsl SW_SL2			; -> A2 = where it goes
   374  b001 a90000             	lda #0
   375  b004 a0f907e2209738c2...	+STDB D_LSREF			; (lsxfer closes it)
   376  b00d a9ca00             	lda #$ca			; READ
   377  b010 205ba7             	jsr lsxfer
   378  b013 f003               	beq +
   379  b015 4cc992             	jmp ferr
   380  b018 2254401e           +	jsl SW_SL3			; the sound from it
   381  b01c 3b                 	tsc
   382  b01d 18                 	clc
   383  b01e 694200             	adc #66
   384  b021 1b                 	tcs
   385  b022 60                 	rts
   386                          
   387                          ; SAVESOUND path$, n (as st_save: 132 bytes, SAVETEMP's path, the path)
   388                          sx_ssave:
   389  b023 3b                 	tsc
   390  b024 38                 	sec
   391  b025 e98400             	sbc #132
   392  b028 1b                 	tcs
   393  b029 20f497             	jsr fi_sa1
   394  b02c 20bba0             	jsr sv_a1p
   395  b02f 202794             	jsr getpath
   396  b032 2258401e           	jsl SW_SSAVE			; the file at D_STRTOP, D4 long
   397  b036 a9d800851ca90000...	+LDI32 $d8,d7			; SND
   398  b040 4c4e9f             	jmp savecommon
   399                          
   400                          ; FRE(D1), D1 = 1-5 -> D0:D1 (0 without the worker)
   401                          sx_fre:
   402  b043 20bcac             	jsr sx_there
   403  b046 d005               	bne +
   404  b048 225c401e           	jsl SW_FRE
   405  b04c 60                 	rts
   406  b04d 64006402           +	+CLR32 d0
   407  b051 64046406           	+CLR32 d1
   408  b055 60                 	rts
   409                          
   410                          ; ---- the sound's hooks (docs/basic-sound.md). They keep the pseudo registers, and work
   411                          ; without the worker
   412                          
   413                          ; every voice stops
   414                          sx_sndoff:
   415  b056 e220               	+A8
   416  b058 a900               	lda #0
   417  b05a 8f12fd1b           	sta IO_SND_ALLOFF
   418  b05e c220               	+A16
   419  b060 60                 	rts
   420                          
   421                          ; a program stopped (END, its end, an error): every voice stops, and an ON SOUND handler
   422                          ; that was running is over
   423                          sx_halt:
   424  b061 2056b0             	jsr sx_sndoff
   425  b064 a07307e220a90097...	+CLRDB D_SNDIN
   426  b06f 60                 	rts
   427                          
   428                          ; RUN, NEW, CLEAR: every voice stops, ON SOUND off
   429                          sx_sndclear:
   430  b070 2061b0             	jsr sx_halt
   431  b073 a07207e220a90097...	+CLRDB D_SNDF
   432  b07e a9ffff             	lda #$ffff
   433  b081 a070079738         	+STD D_SNDV
   434                          	; fall into sx_mask0
   435                          ; no end of sound events (the voices' mask bits clear, the waiting ones taken)
   436                          sx_mask0:
   437  b086 a90000             	lda #0
   438  b089 8003               	bra sx_mask
   439                          ; every voice's end an event
   440                          sx_mask1:
   441  b08b a9ffff             	lda #$ffff
   442                          sx_mask:
   443  b08e e220               	+A8
   444  b090 8f1cfd1b           	sta IO_SND_IMASK
   445  b094 8f1dfd1b           	sta IO_SND_IMASK+1
   446  b098 8f1efd1b           	sta IO_SND_IMASK+2
   447  b09c 8f1ffd1b           	sta IO_SND_IMASK+3
   448  b0a0 a22800             	ldx #40				; (at most 32 waiting)
   449  b0a3 af1afd1b           -	lda IO_SND_STROBE
   450  b0a7 1009               	bpl +
   451  b0a9 a900               	lda #0
   452  b0ab 8f1afd1b           	sta IO_SND_STROBE
   453  b0af ca                 	dex
   454  b0b0 d0f1               	bne -
   455  b0b2 c220               +	+A16
   456  b0b4 60                 	rts
   457                          
   458                          ; between statements, with ON SOUND set: a voice ended by itself? Then GOSUB the handler
   459                          ; (unless one is running), returning to this statement (A5). Only in a program
   460                          sx_poll:
   461  b0b5 a07307b73829ff00   	+LDDB D_SNDIN
   462  b0bd d060               	bne @r
   463  b0bf e220               	+A8
   464  b0c1 af1afd1b           	lda IO_SND_STROBE
   465  b0c5 c220               	+A16
   466  b0c7 298000             	and #$0080
   467  b0ca f053               	beq @r
   468  b0cc a02800b7388520c8...	+LDD32 D_CURLIN,a0
   469  b0d9 20161a             	jsr tk_lnum
   470  b0dc f041               	beq @r
   471  b0de e220               	+A8
   472  b0e0 af1bfd1b           	lda IO_SND_SOURCE
   473  b0e4 c220               	+A16
   474  b0e6 29ff00             	and #$00ff
   475  b0e9 a070079738         	+STD D_SNDV
   476  b0ee e220               	+A8
   477  b0f0 a900               	lda #0
   478  b0f2 8f1afd1b           	sta IO_SND_STROBE		; (taken: the next waiting one shows)
   479  b0f6 c220               	+A16
   480  b0f8 a9ff00             	lda #$ff
   481  b0fb a07307e2209738c2...	+STDB D_SNDIN
   482  b104 202a29             	jsr gosubframe
   483  b107 a00200             	ldy #FR_KIND			; (RETURN goes back to newstmt, not after_stmt)
   484  b10a a90100             	lda #1
   485  b10d 9720               	sta [a0],y
   486  b10f a06c07b7388500c8...	+LDD32 D_SNDLINE,d0
   487  b11c 4c5d1f             	jmp goline
   488                          @r:
   489  b11f 60                 	rts
   490                          
   491                          ; ON SOUND GOSUB line (0: off). A5 is at SOUND's TK_EXT
   492                          sx_onsound:
   493  b120 18a5346902008534...	+ADDI32 2,a5
   494  b12f 20ed0f             	jsr peek
   495  b132 a500               	lda d0
   496  b134 29ff00             	and #$00ff
   497  b137 c98c00             	cmp #TK_GOSUB
   498  b13a d039               	bne @sn
   499  b13c e634d002e636       	+INC32 a5
   500  b142 202e06             	jsr jumpline
   501  b145 a5000502           	+TST32 d0
   502  b149 f01c               	beq @off
   503  b14b a06c07a5009738c8...	+STD32 d0,D_SNDLINE
   504  b158 a9ff00             	lda #$ff
   505  b15b a07207e2209738c2...	+STDB D_SNDF
   506  b164 4c8bb0             	jmp sx_mask1
   507                          @off:
   508  b167 a07207e220a90097...	+CLRDB D_SNDF
   509  b172 4c86b0             	jmp sx_mask0
   510                          @sn:
   511  b175 a900004c721f       	+ERROR E_SN
   512                          
   513                          ; the worker's calls into this bank
   514                          fx_error = error
   515                          fx_break = do_break
   516                          fx_gargs:
   517  b17b 209145             	jsr gargs
   518  b17e 6b                 	rtl
   519                          fx_gsetup:
   520  b17f 209446             	jsr gsetup
   521  b182 6b                 	rtl
   522                          fx_peek:
   523  b183 20ed0f             	jsr peek
   524  b186 6b                 	rtl
   525                          fx_evalint:
   526  b187 20d183             	jsr evalint
   527  b18a 6b                 	rtl
   528                          fx_evaladdr:
   529  b18b 20e683             	jsr evaladdr
   530  b18e 6b                 	rtl
   531                          fx_evalstr:
   532  b18f 20c083             	jsr evalstr
   533  b192 6b                 	rtl
   534                          fx_expect:
   535  b193 20fe0f             	jsr expect
   536  b196 6b                 	rtl
   537                          fx_setint:
   538  b197 206884             	jsr setint
   539  b19a 6b                 	rtl
   540                          fx_stmtend:
   541  b19b 207894             	jsr stmtend
   542  b19e 6b                 	rtl
   543                          fx_puts:
   544  b19f 207f0e             	jsr puts
   545  b1a2 6b                 	rtl
   546                          fx_putc:
   547  b1a3 20960d             	jsr putc
   548  b1a6 6b                 	rtl
   549                          fx_lsroom:
   550  b1a7 20eda6             	jsr lsroom
   551  b1aa 6b                 	rtl
   552                          fx_pint:
   553  b1ab 20290f             	jsr pint
   554  b1ae 6b                 	rtl

; ******** Source: b816.a
    36                          	; the sprites' glue (the sprites are in bank $1E: b816spr.a)
    37                          
    38                          codeend
    39                          !if codeend > $10000 {
    40                          	!error "the code doesn't fit in bank $1D"
    41                          }
