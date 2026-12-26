\ ricochet.fs - a paddle-and-bricks game for IML Forth (the same file on the
\ 68000, the 65816 and the Z80). Graphics mode 4 (120x68, 4096 colours); the
\ mouse moves the paddle (relative mode); the left button serves.
\
\   FO /FORTH/RICOCHET.FS, then MAIN
\
\ As a program (68000, 65816): TURNKEY RICOCHET.FS, LINK RICOCHET, then in the
\ filer RU RICOCHET 20000. It lives in $20000-$27FFF (the directives below; the
\ Z80 ignores them when the file is only loaded, but can't link it there).
\
\ Clear a wave of 48 bricks and the next one comes, the ball faster each time.
\ Three balls. Esc or Q quits.

decimal

\ ---- where it goes as a program: 32K at $20000-$27FFF
ORG $20000                      \ the start and the code (under 11K), from here
DATAORG $24000                  \ the variables and the colours
BSSORG $24400                   \ the tables (BUFFER:s, 0 when it starts)
HEAPTOP $27FFF                  \ the stacks under this (1K each), the heap below them

\ ---- the screen
62 constant pady                \ the paddle's top row (2 high, 16 wide)
16 constant padw
$9cf constant padcol
$fff constant ballcol
$567 constant wallcol

create rowcol  $f36 , $f73 , $fb2 , $8d3 , $3cc , $56f ,   \ the brick rows

\ ---- the state
48 buffer: bricks               \ 8 columns, 6 rows: 1 while the brick is there
variable left                   \ bricks left in this wave
variable score
variable balls
variable wave
variable quitting
variable lost

variable bx  variable by        \ the ball, in 1/256 pixels
variable vx  variable vy        \ its motion in each step: under 2 pixels (the ball
variable vmag                   \ is 2 high, so it can't skip a brick); vmag its size
variable obx variable oby       \ where it was drawn (-1: not drawn)
variable padq                   \ the paddle's x, in 1/32 pixels (32 mouse pixels: 1)
variable opad                   \ where the paddle was drawn
variable hit

\ ---- time: the ball moves sps steps of vmag/256 pixels a second, whatever the
\ frame rate. A faster wave makes the steps longer first, then more of them.
variable fps                    \ the console's frames a second (0: no counter)
variable lastf
variable acc
variable sps

: measure ( -- )  frames 250 ms frames swap - $ffff and 4 *  fps !  frames lastf ! ;
: frame ( -- n )                \ wait for the next frame: n frames passed (1-4)
  fps @ 0= if 10 ms 1 exit then
  begin frames lastf @ - $ffff and ?dup until
  frames lastf !  4 min ;
: rate ( -- n )  fps @ ?dup 0= if 100 then ;
: speed ( -- )
  wave @ 1-  dup 48 * 240 + 480 min vmag !  5 - 0 max 8 * 60 + 100 min sps ! ;

\ ---- drawing
: box ( x1 y1 x2 y2 c -- )  grcolor fillrectangle ;
: brickxy ( i -- x y )  dup 7 and 14 * 4 +  swap 3 rshift 3 * 17 + ;
: brick ( i -- )  brickxy over 12 + over 1+ fillrectangle ;
: drawbricks ( -- )
  48 0 do  i 3 rshift cells rowcol + @ grcolor  i brick  loop ;
: walls ( -- )
  0 10 119 11 wallcol box  0 10 1 67 wallcol box  118 10 119 67 wallcol box ;
: number ( x y n -- )  0 <# #s #> drawtext ;
: showscore ( -- )  0 0 40 8 0 box  $fff grcolor  2 0 score @ number ;
: status ( -- )
  0 0 119 8 0 box  showscore
  44 0 s" WAVE" drawtext  44 s" WAVE " textwidth + 0 wave @ number
  balls @ 0 ?do  116 i 4 * -  3 over 1+ 4 ballcol box  loop ;
: message ( c-addr u -- )
  $ff8 grcolor  2dup textwidth 120 swap - 2/ 44 2swap drawtext ;
: unmessage ( -- )  2 42 117 54 0 box ;

: padrect ( x -- )  pady over padw 1- + pady 1+ fillrectangle ;
: drawpad ( -- )
  padq @ 5 rshift  dup opad @ = if drop exit then
  0 grcolor opad @ padrect  opad !  padcol grcolor opad @ padrect ;
: ballrect ( x y -- )  over 1+ over 1+ fillrectangle ;
: unball ( -- )
  obx @ 0< if exit then
  0 grcolor obx @ oby @ ballrect  -1 obx ! ;
: drawball ( -- )
  bx @ 8 rshift  by @ 8 rshift
  2dup oby @ = swap obx @ = and if 2drop exit then
  unball  2dup oby ! obx !  ballcol grcolor ballrect ;

\ ---- the bricks: the row (1-6) for each y and the column (1-8) for each x, 0 for none
72 buffer: rowtab
120 buffer: coltab
: tables ( -- )                 \ (MAIN fills them)
  rowtab 72 erase   18 0 do  i 3 / 1+  rowtab 17 + i + c!  loop
  coltab 120 erase  112 0 do  i 14 / 1+  coltab 4 + i + c!  loop ;
: cell ( x y -- addr true | false )   \ the brick at pixel (x, y), if any
  dup 71 u> if 2drop false exit then  rowtab + c@ ?dup 0= if drop false exit then
  1- 3 lshift  swap dup 119 u> if 2drop false exit then
  coltab + c@ ?dup 0= if drop false exit then  1- + bricks + true ;
: kill ( i -- )
  0 grcolor dup brick
  3 rshift 6 swap - score +!  -1 left +!  showscore ;
: hitpt ( x y -- )
  cell if dup c@ if 0 over c! bricks - kill true hit ! else drop then then ;
: hitbox ( x y -- flag )              \ the ball's 4 pixels at (x, y)
  dup 16 35 within 0= if 2drop false exit then   \ (not level with the bricks)
  0 hit !  2dup hitpt  2dup swap 1+ swap hitpt  2dup 1+ hitpt
  swap 1+ swap 1+ hitpt  hit @ ;
: newwave ( -- )
  bricks 48 1 fill  48 left !  drawbricks  speed  status ;

\ ---- the ball
: bounce ( px -- )                    \ off the paddle: the angle from where it hit
  1+ opad @ 8 + -  dup vmag @ 11 */ vx !
  abs vmag @ 30 */  vmag @ swap - negate vy ! ;
: stepx ( -- )
  bx @ vx @ +  dup 8 rshift
  dup 2 < over 116 > or if 2drop vx @ negate vx ! exit then
  by @ 8 rshift hitbox if drop vx @ negate vx ! exit then
  bx ! ;
: stepy ( -- )
  by @ vy @ +  dup 8 rshift
  dup 12 < if 2drop vy @ negate vy ! exit then
  dup 66 > if 2drop true lost ! exit then
  bx @ 8 rshift over hitbox if drop drop vy @ negate vy ! exit then
  vy @ 0> over 61 63 within and if        \ the paddle's top?
    bx @ 8 rshift  dup 1+ opad @ <  over opad @ padw 1- + > or 0= if
      bounce 2drop exit
    then drop
  then
  drop by ! ;
: done? ( -- flag )  lost @ left @ 0= or quitting @ or ;
: moves ( n -- )                      \ n frames of motion
  sps @ * acc +!
  begin acc @ rate < 0=  done? 0= and while  rate negate acc +!  stepx stepy  repeat ;

\ ---- the player
: paddle ( -- )
  mouse-dxy drop padq +!  padq @ 2 32 * max 102 32 * min padq !  drawpad ;
: keys ( -- )
  key? if key dup 27 = over [char] q = or swap [char] Q = or if true quitting ! then then ;
: onpad ( -- )  opad @ 7 + 256 * bx !  60 256 * by ! ;

: serve ( -- )                        \ the ball waits on the paddle for a click
  s" CLICK TO SERVE" message  mouse-button drop  false lost !
  begin frame drop paddle onpad drawball keys
        mouse-button 1 =  quitting @ or until
  unmessage  true mouse-rel
  vmag @ 2/  2 random 0= if negate then vx !  vmag @ 5 6 */ negate vy !  0 acc ! ;
: playing ( -- )                      \ (a click takes the mouse back if the window lost it)
  begin frame moves paddle drawball keys  mouse-button 1 = if true mouse-rel then
  done? until ;
: after ( -- flag )                   \ true when the game is over
  quitting @ if true exit then
  unball
  left @ 0= if 1 wave +! newwave false exit then
  -100 opad ! drawpad                \ (the ball may have gone through it)
  -1 balls +! status  balls @ 0= ;

: newgame ( -- )
  grcls walls  0 score !  3 balls !  1 wave !  false quitting !
  -1 obx !  -100 opad !  60 32 * padq !  mouse-dxy 2drop  drawpad newwave ;
: game ( -- )  newgame  begin serve quitting @ 0= if playing then after until ;
: again? ( -- flag )                  \ after a game: a click plays again
  s" GAME OVER" message  mouse-button drop
  begin frame drop keys mouse-button 1 = quitting @ or until
  quitting @ 0= ;
: main ( -- )
  tables  4 gr  true mouse-rel  measure
  begin game  quitting @ if true else again? 0= then until
  false mouse-rel  9 text ;
