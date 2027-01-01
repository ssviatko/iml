\ term.fs - a serial terminal written in IML Forth: an example of the SER- words, with
\ minicom's keys and a little of VT100 (the same file on the 68000, the 65816 and the
\ Z80). The machine's own terminal, with VT100 and PC ANSI emulation, is in ROM: TE in
\ the monitor (docs/serial.md).
\
\   FO /FORTH/TERM.FS, then TERM
\
\ Start the console with the device: ./fconsole -e ./m68k -S /dev/ttyUSB0
\ Ctrl-A Z lists the keys. The screen is 80 x 34 (on the other end: stty rows 34
\ cols 80). docs/serial.md has more.

decimal

\ ---- the soft switches (the Z80 sees them at $E000)
here $10000 u< [if] $e000 [else] $dffc00 [then] constant io
: io@ ( off -- b ) io + c@ ;
: io! ( b off -- ) io + c! ;
: cursor ( flag -- ) if $80 else 0 then $16 io! ;
: page! ( n -- ) dup $19 io! $18 io! ;          \ draw on page n and show it

80 constant cols   34 constant rows

\ ---- the settings
0 value port
12 value baud      \ the code: 9600
8 value databits   0 value parity   1 value stops    \ parity: 0 N, 1 odd, 2 even
0 value flow       \ 0 none, 1 RTS/CTS, 2 XON/XOFF
false value echo   false value addlf   false value addcr   true value wrap
true value bsdel   \ Backspace sends DEL (else Ctrl-H)
false value done
0 value capfile    false value capturing

: frame ( -- code ) databits 5 -  stops 2 = 4 and or  parity 8 * or ;
: setup ( -- ) baud frame flow port ser-setup ;
: getup ( -- )          \ what the port is set to now
  port $170 io!  $172 io@ to baud  $174 io@ to flow
  $173 io@  dup 3 and 5 + to databits  dup 4 and if 2 else 1 then to stops
  8 / 3 and to parity ;

: .baud ( -- )
  baud case
    0 of ." 50" endof    1 of ." 75" endof     2 of ." 110" endof    3 of ." 134" endof
    4 of ." 150" endof   5 of ." 200" endof    6 of ." 300" endof    7 of ." 600" endof
    8 of ." 1200" endof  9 of ." 1800" endof   10 of ." 2400" endof  11 of ." 4800" endof
    12 of ." 9600" endof 13 of ." 19200" endof 14 of ." 38400" endof 15 of ." 57600" endof
    16 of ." 115200" endof 17 of ." 230400" endof 18 of ." 460800" endof 19 of ." 921600" endof
  endcase ;
: .format ( -- )
  databits 48 + emit  parity case 0 of ." N" endof 1 of ." O" endof ." E" endcase
  stops 48 + emit ;

create name 40 allot
: .port ( -- )          \ the port and its device
  ." Port " port .
  port $170 io!
  32 $17a io!  0 $17b io!
  name $17c io!  name 8 rshift $17d io!  name 16 rshift $17e io!  0 $17f io!
  7 $178 io!
  name c@ 0= if ." (no device)" else
    32 0 do name i + c@ ?dup if emit else leave then loop
  then ;

\ ---- the screen: our own cursor, as the console's scrolls at the right edge
0 value cx   0 value cy
false value wrapped     \ the next character goes on the next line
false value scrolled    \ the bottom right corner scrolled the screen already
15 value fg   0 value bg   false value bold   false value inverse

: ink ( -- ) inverse if bg fg else fg bg then 16 * + color ;
: home! ( -- ) cx cy at-xy ;
: clip ( -- ) cx 0 max cols 1- min to cx  cy 0 max rows 1- min to cy ;
: goto ( x y -- ) to cy to cx clip false to wrapped false to scrolled home! ;

: lf ( -- )
  false to wrapped
  scrolled if false to scrolled exit then
  cy rows 1- < if cy 1+ to cy home! else home! 10 emit home! then ;
: cr! ( -- ) 0 to cx false to wrapped home! ;

: put ( c -- )
  wrapped if
    false to wrapped  0 to cx
    scrolled if false to scrolled home! else lf then
  else false to scrolled then
  home!
  wrap 0=  cx cols 1- = and  cy rows 1- = and
  if drop else emit then        \ (with no wrap, writing the corner would scroll)
  cx cols 1- < if cx 1+ to cx else
    wrap if true to wrapped  cy rows 1- = if true to scrolled then then
  then
  wrapped 0= if home! then ;

: blanks ( x y n -- )   \ n spaces from x y (not as far as the corner, which scrolls)
  >r  2dup at-xy  r>
  ( x y n ) rot rot rows 1- = if ( n x ) cols 1- swap - min else drop then
  0 max 0 ?do bl emit loop ;
: erase-line ( n -- )
  case
    0 of cx cy cols cx - blanks endof
    1 of 0 cy cx 1+ blanks endof
    2 of 0 cy cols blanks endof
  endcase home! ;
: erase-rows ( from to -- ) swap ?do 0 i cols blanks loop ;
: erase-screen ( n -- )
  case
    0 of 0 erase-line  cy 1+ rows erase-rows endof
    1 of 1 erase-line  0 cy erase-rows endof
    2 of page endof
    3 of page endof
  endcase home! ;

\ ---- sending
: send ( c -- ) port ser-emit ;
: sends ( c-addr u -- ) port ser-type ;
: csi ( -- ) 27 send [char] [ send ;
: num>send ( u -- ) 0 <# #s #> sends ;

\ ---- VT100
0 value state           \ 0 text, 1 after ESC, 2 in CSI, 3 one more byte, 4 in OSC
create args 16 cells allot
0 value nargs  false value private  0 value savex  0 value savey
: arg ( i -- n ) cells args + @ ;
: arg1 ( -- n ) 0 arg 1 max ;

create ansi  0 c, 1 c, 12 c, 13 c, 6 c, 3 c, 14 c, 10 c,
create light 5 c, 11 c, 12 c, 13 c, 7 c, 3 c, 14 c, 15 c,
: pen ( n -- ) bold if light else ansi then + c@ to fg ;
: sgr1 ( n -- )
  dup 0= if 15 to fg 0 to bg false to bold false to inverse drop exit then
  dup 1 = if true to bold drop exit then
  dup 22 = if false to bold drop exit then
  dup 7 = if true to inverse drop exit then
  dup 27 = if false to inverse drop exit then
  dup 30 38 within if 30 - pen exit then
  dup 39 = if 15 to fg drop exit then
  dup 40 48 within if 40 - ansi + c@ to bg exit then
  dup 49 = if 0 to bg drop exit then
  dup 90 98 within if 90 - light + c@ to fg exit then
  dup 100 108 within if 100 - light + c@ to bg exit then
  drop ;
: sgr ( -- ) nargs 1+ 0 do i arg sgr1 loop ink ;

: report ( -- )         \ ESC [ row ; column R
  csi cy 1+ num>send [char] ; send cx 1+ num>send [char] R send ;

: do-csi ( c -- )
  private if drop exit then
  case
    [char] A of cx cy arg1 - goto endof
    [char] B of cx cy arg1 + goto endof
    [char] C of cx arg1 + cy goto endof
    [char] D of cx arg1 - cy goto endof
    [char] G of arg1 1- cy goto endof
    [char] d of cx arg1 1- goto endof
    [char] H of 1 arg 1 max 1-  arg1 1- goto endof
    [char] f of 1 arg 1 max 1-  arg1 1- goto endof
    [char] J of 0 arg erase-screen endof
    [char] K of 0 arg erase-line endof
    [char] X of cx cy arg1 cols cx - min blanks home! endof
    [char] m of sgr endof
    [char] n of 0 arg 6 = if report then endof
    [char] c of csi s" ?1;0c" sends endof
    [char] s of cx to savex cy to savey endof
    [char] u of savex savey goto endof
  endcase ;

: csi-byte ( c -- )
  dup 48 58 within if
    48 - nargs cells args + dup @ 10 * rot + 9999 min swap ! exit then
  dup [char] ; = if drop nargs 14 < if nargs 1+ to nargs then exit then
  dup [char] ? = over [char] > = or if drop true to private exit then
  dup 64 127 within if 0 to state do-csi exit then
  drop ;

: esc-byte ( c -- )
  0 to state
  case
    [char] [ of args 16 cells erase 0 to nargs false to private 2 to state endof
    [char] ] of 4 to state endof
    [char] ( of 3 to state endof
    [char] ) of 3 to state endof
    [char] # of 3 to state endof
    [char] 7 of cx to savex cy to savey endof
    [char] 8 of savex savey goto endof
    [char] D of lf endof
    [char] E of cr! lf endof
    [char] M of cy 0> if cx cy 1- goto then endof
    [char] c of 0 sgr1 ink page 0 0 goto endof
  endcase ;

: text-byte ( c -- )
  case
    13 of cr! addlf if lf then endof
    10 of addcr if cr! then lf endof
    11 of lf endof
    12 of page 0 0 goto endof
    8 of cx 0> if cx 1- cy goto then endof
    9 of cx 8 / 1+ 8 * cy goto endof
    27 of 1 to state endof
    dup 32 < over 127 = or 0= if dup put then
  endcase ;

: show ( c -- )
  state case
    0 of text-byte endof
    1 of esc-byte endof
    2 of csi-byte endof
    3 of drop 0 to state endof
    4 of dup 7 = if 0 to state then  27 = if 3 to state then endof
    ( default ) nip
  endcase ;

create inbuf 64 allot
: receive ( -- )
  inbuf 64 port ser-read  ( u )
  ?dup 0= if exit then
  capturing if inbuf over capfile write-file if false to capturing then then
  false cursor
  0 do inbuf i + c@ show loop
  home! true cursor ;

\ ---- menus: drawn on page 1, so the terminal's page stays as it is
: menu ( -- ) false cursor 1 page! 15 color page ;
: back ( -- ) 0 page! ink home! true cursor ;
: upkey ( -- c ) key dup [char] a [char] z 1+ within if 32 - then ;
: at. ( y -- ) 10 swap at-xy ;

: line-in ( c-addr1 u1 -- c-addr2 u2 )  \ a name typed (empty: the default given)
  name 39 accept ?dup if >r 2drop name r> then ;

: keys-help
  menu
  2 at. ." IML terminal - commands follow Ctrl-A (as minicom's)"
  4 at.  ." Z  this help                     O  configure"
  5 at.  ." P  speed and parity              C  clear the screen"
  6 at.  ." E  local echo on/off             W  line wrap on/off"
  7 at.  ." A  add a line feed on/off        U  add a carriage return on/off"
  8 at.  ." F  send a break                  H  hang up (drop DTR)"
  9 at.  ." S  send a file                   L  capture to a file on/off"
  10 at. ." X  exit (hangs up)               Q  quit (leaves the line as it is)"
  11 at. ." Ctrl-A Ctrl-A sends a Ctrl-A"
  13 at. .port ."   " .baud ."  " .format
  14 at. ." Local echo " echo if ." on" else ." off" then
         ."    capture " capturing if ." on" else ." off" then
  16 at. ." Press a key."
  key drop back ;

: params
  menu
  begin
    page
    2 at. ." Comm parameters - Current: " .baud ."  " .format
    4 at. ." Speed:    A next        B previous    C 9600"
    5 at. ."           D 38400       E 115200"
    7 at. ." Parity:   L None        M Even        N Odd"
    8 at. ." Data:     S 5    T 6    U 7    V 8"
    9 at. ." Stopbits: W 1    X 2"
    10 at. ." Q 8-N-1   R 7-E-1"
    12 at. ." Enter to leave."
    upkey dup case
      [char] A of baud 1+ 19 min to baud endof
      [char] B of baud 1- 0 max to baud endof
      [char] C of 12 to baud endof
      [char] D of 14 to baud endof
      [char] E of 16 to baud endof
      [char] L of 0 to parity endof
      [char] M of 2 to parity endof
      [char] N of 1 to parity endof
      [char] S of 5 to databits endof
      [char] T of 6 to databits endof
      [char] U of 7 to databits endof
      [char] V of 8 to databits endof
      [char] W of 1 to stops endof
      [char] X of 2 to stops endof
      [char] Q of 8 to databits 0 to parity 1 to stops endof
      [char] R of 7 to databits 2 to parity 1 to stops endof
    endcase
    setup getup
  dup 13 = swap 27 = or until
  back ;

: configure
  menu
  begin
    page
    2 at. ." Serial port setup"
    4 at. ." A  " .port
    5 at. ." F  Hardware flow control (RTS/CTS)   " flow 1 = if ." Yes" else ." No" then
    6 at. ." G  Software flow control (XON/XOFF)  " flow 2 = if ." Yes" else ." No" then
    7 at. ." T  Backspace sends                   " bsdel if ." DEL" else ." BS" then
    9 at. ." Enter to leave."
    upkey dup case
      [char] A of port 1+ 3 and to port getup endof
      [char] F of flow 1 = if 0 else 1 then to flow setup endof
      [char] G of flow 2 = if 0 else 2 then to flow setup endof
      [char] T of bsdel 0= to bsdel endof
    endcase
  dup 13 = swap 27 = or until
  back ;

: say ( c-addr u -- ) menu 2 at. type  4 at. ." Press a key." key drop back ;

: capture
  capturing if
    false to capturing capfile close-file drop s" Capture closed." say exit then
  menu 2 at. ." Capture to which file? (Enter: CAPTURE.TXT) " true cursor
  s" CAPTURE.TXT" line-in
  w/o create-file if drop s" That file can't be made." say
  else to capfile true to capturing back then ;

create fbuf 128 allot
0 value sfile
: send-file
  menu 2 at. ." Send which file? " true cursor
  s" " line-in  dup 0= if 2drop back exit then
  r/o open-file if drop s" That file can't be opened." say exit then
  to sfile back
  begin                 \ (Ctrl-A stops; what comes back is shown meanwhile)
    receive
    fbuf 128 sfile read-file if drop 0 then
    dup if fbuf over sends then
    key? if key 1 = if drop 0 then then
  0= until
  sfile close-file drop ;

: modem! ( b -- ) port $170 io!  $175 io! ;
: hangup ( -- ) 2 modem!  500 ms  3 modem! ;
: break! ( -- ) port $170 io!  3 $178 io! ;

: sure ( c-addr u -- flag )
  menu 2 at. type ."  (y/n)" upkey [char] Y =  back ;

: command
  upkey case
    1 of 1 send endof
    [char] Z of keys-help endof
    [char] O of configure endof
    [char] P of params endof
    [char] C of page 0 0 goto endof
    [char] E of echo 0= to echo endof
    [char] W of wrap 0= to wrap endof
    [char] A of addlf 0= to addlf endof
    [char] U of addcr 0= to addcr endof
    [char] F of break! endof
    [char] H of hangup endof
    [char] L of capture endof
    [char] S of send-file endof
    [char] X of s" Leave and hang up?" sure if hangup true to done then endof
    [char] Q of s" Quit without hanging up?" sure if true to done then endof
  endcase ;

: arrow ( c -- ) csi send ;
: local ( c -- ) echo if dup show home! then drop ;

: typed ( c -- )
  case
    1 of command endof
    8 of bsdel if 127 else 8 then send endof    \ Backspace (and Left: one code)
    9 of [char] A arrow endof           \ up
    10 of [char] B arrow endof          \ down
    11 of [char] C arrow endof          \ right
    21 of 9 send endof                  \ the Tab key comes as Ctrl-U
    127 of csi [char] 3 send [char] ~ send endof
    13 of 13 send 13 local endof
    dup send dup local
  endcase ;

: term
  9 mode  false to done  0 to state  0 sgr1 ink  0 0 goto
  port ser-open? 0= if
    4 0 do i ser-open? if i to port leave then loop then
  getup
  ." IML terminal.  Ctrl-A Z for help." 13 emit
  .port ."   " .baud ."  " .format 13 emit
  port ser-open? 0= if
    ." The port isn't open: start the console with -S device." 13 emit then
  0 2 port ser-open? 0= if 1+ then goto
  true cursor
  begin
    port ser-open? if receive then
    key? if key typed then
  done until
  capturing if capfile close-file drop false to capturing then
  false cursor  15 color  page ;
