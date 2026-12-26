\ Mandelbrot: docs/mandelc.txt in Forth, step by step, with the C names.
\ Graphics mode 6 (480x272, 4096 colours); the reals go through the FPU.
\ It doesn't zoom: each of the popular zooms is drawn once, at its deepest
\ (frac_size shrunk by 0.9 run_count-1 times), first in 4x4 blocks, then
\ pixel by pixel. Esc or Q quits. MAIN runs it (FO MANDEL.FS, then MAIN),
\ and it's the last word, so TURNKEY MANDEL.FS then LINK MANDEL makes it a
\ program: RU MANDEL 10000 (68000: at the default ORG, $010000). On the 65816 and
\ Z80, until they're converted: $30000 LINK MANDEL (65816) or $8000 LINK MANDEL (Z80).
\ The C loops are written as BEGIN WHILE REPEAT with the C loop
\ variables, so i is a variable here and DO LOOP's I isn't used.
decimal
1024 constant max_iterations
create mcolors max_iterations 2* allot   \ uint16_t mcolors[max_iterations]
480 constant WIDTH
272 constant HEIGHT

: mcolors! ( c n -- )  2* mcolors + w! ;     \ mcolors[n] = c
: mcolors@ ( n -- c )  2* mcolors + w@ ;     \ mcolors[n]

\ A random 12 bit RGB colour
: rand_color ( -- c )  $1000 random ;

\ fillRect with a relative width and height, made absolute
: fillRect ( x y w h color -- )
  grcolor  >r >r 2dup r> + 1- swap r> + 1- swap fillrectangle ;

\ Esc or Q stops the program (error -28, caught by main)
: escape? ( -- )
  key? if key dup 27 = over [char] q = or swap [char] Q = or
          if -28 throw then then ;

\ mandelzoom_gen's arguments
fvariable frac_centerx  fvariable frac_centery
fvariable frac_size     fvariable frac_aspectr
variable xsize  variable ysize  variable blocksize  variable run_count
\ and its variables
fvariable cxmax  fvariable cxmin  fvariable cymax  fvariable cymin
variable runc  variable i  variable x  variable y
fvariable zr  fvariable zi  fvariable cr  fvariable ci
variable run_xsize  variable run_ysize  variable run_blocksize
fvariable rr  fvariable ri

\ for (i = 0; i < max_iterations - 1; ++i) { ... }
: iterate ( -- )
  0 i !
  begin i @ max_iterations 1- < while
    \ square Z
    zr f@ zr f@ f*  zi f@ zi f@ f*  f-  rr f!
    zr f@ zi f@ f*  zr f@ zi f@ f*  f+  ri f!
    \ add the constant
    rr f@ cr f@ f+ rr f!
    ri f@ ci f@ f+ ri f!
    rr f@ zr f!
    ri f@ zi f!
    \ check for bailout
    rr f@ rr f@ f*  ri f@ ri f@ f*  f+  fsqrt  2e f> 0=
  while
    1 i +!
  repeat then ;

\ One point: (x, y) of the run_xsize by run_ysize picture
: point ( -- )
  escape?
  run_blocksize @ 1 = if
    x @ run_blocksize @ *  y @ run_blocksize @ *
    run_blocksize @ run_blocksize @ $0fff fillRect then
  frac_centerx f@  frac_size f@ frac_aspectr f@ f*  f+  cxmax f!
  frac_centerx f@  frac_size f@ frac_aspectr f@ f*  f-  cxmin f!
  frac_centery f@  frac_size f@  f+  cymax f!
  frac_centery f@  frac_size f@  f-  cymin f!
  cxmin f@  x @ g>f  run_xsize @ g>f 1e f-  f/  cxmax f@ cxmin f@ f-  f*  f+  cr f!
  cymin f@  y @ g>f  run_ysize @ g>f 1e f-  f/  cymax f@ cymin f@ f-  f*  f+  ci f!
  cr f@ zr f!
  ci f@ zi f!
  iterate
  x @ run_blocksize @ *  y @ run_blocksize @ *
  run_blocksize @ run_blocksize @  i @ mcolors@  fillRect ;

\ generate the fractal
: generate ( -- )
  0 y !
  begin y @ run_ysize @ < while
    0 x !
    begin x @ run_xsize @ < while
      point
      1 x +!
    repeat
    1 y +!
  repeat ;

\ while ((runc < run_count - 1) ? (run_blocksize >= 4) : (run_blocksize >= 1))
: again? ( -- flag )
  runc @ run_count @ 1- <
  if run_blocksize @ 4 < 0= else run_blocksize @ 1 < 0= then ;

\ ( frac_centerx frac_centery frac_size frac_aspectr
\   xsize ysize blocksize run_count -- )
: mandelzoom_gen
  run_count ! blocksize ! ysize ! xsize !
  frac_aspectr f! frac_size f! frac_centery f! frac_centerx f!
  \ generate color map
  $0000 0 mcolors!          \ black
  rand_color 1 mcolors!
  2 i !
  begin i @ max_iterations < while
    i @ 1- mcolors@ nearcolor  i @ mcolors!   \ the hardware colour stepper
    1 i +!
  repeat
  0 0 WIDTH HEIGHT $0000 fillRect   \ fill screen completely black
  \ no zoom: go straight to the last run's frac_size ...
  0 runc !
  begin runc @ run_count @ 1- < while
    frac_size f@ 0.9e f* frac_size f!
    1 runc +!
  repeat
  \ ... and draw only that run (runc = run_count - 1), all block sizes
  xsize @ run_xsize !
  ysize @ run_ysize !
  blocksize @ run_blocksize !
  begin
    generate
    run_blocksize @ 4 / run_blocksize !
    run_xsize @ 4 * run_xsize !
    run_ysize @ 4 * run_ysize !
  again? 0= until ;

\ delay(5 secs), stopped by Esc or Q too
: delay5 ( -- )  50 0 do escape? 100 ms loop ;

variable mz_blocksize  variable mz_xsize  variable mz_ysize
fvariable mz_aspectr

\ The C passes xsize = WIDTH with blocksize 4, which draws a picture 4
\ times the screen's size; the 4x4 blocks must cover the screen, so
\ xsize is WIDTH / blocksize (and the pixel pass is WIDTH wide).
: zoom ( frac_centerx frac_centery frac_size run_count -- )
  >r mz_aspectr f@  mz_xsize @ mz_ysize @ mz_blocksize @  r>
  mandelzoom_gen ;

: zooms ( -- )
  \ Some popular zooms
  -0.746e      0.1e          1.25e      120 zoom delay5
  -0.738778e  -0.151493e     0.004892e   68 zoom delay5
   0.134313e  -0.6332e       0.015261e   70 zoom delay5
   0.268282e   0.00443294e   0.00963e    59 zoom delay5
  -1.632385e   0.0e          0.137e      95 zoom delay5
  -1.63035e   -0.000661521e  0.04e       85 zoom delay5
  -1.62368e    0.00083394e   0.000229e   29 zoom delay5 ;

: main ( -- )                  \ the C's mandelzoom()
  4 mz_blocksize !
  WIDTH mz_blocksize @ / mz_xsize !
  HEIGHT mz_blocksize @ / mz_ysize !
  WIDTH g>f HEIGHT g>f f/ mz_aspectr f!   \ (float)WIDTH / (float)HEIGHT
  6 gr
  ['] zooms catch  9 text
  ?dup if dup -28 = if drop else throw then then ;
