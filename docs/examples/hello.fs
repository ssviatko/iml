\ hello.fs - an IML Forth example (docs/forth.md)
\
\ Put it on a volume (--text gives it returns, so the screen editor can edit it too):
\   filer VOLFILE -e -s docs/examples/hello.fs -d HELLO.FS -t TXT --text
\ then on the Z80: FO HELLO.FS (or INCLUDE HELLO.FS in Forth), and MAIN runs it.
\ As a program: TURNKEY HELLO.FS, then LINK HELLO, then RU HELLO 10000 in the filer
\ (it runs MAIN, the file's last word; it's linked at $010000, the default ORG). On the
\ 65816 and Z80, until they're converted: $30000 LINK HELLO (65816) or $8000 LINK HELLO
\ (Z80), and RU at that address.

: greet ( -- )  ." Hello from IML Forth" cr ;

: squares ( -- )  6 1 do i dup * . loop cr ;     \ 1 4 9 16 25

variable total
: tally ( -- n )  0 total !  10 0 do 1 total +! loop  total @ ;

: countdown ( n -- )  begin dup . 1- dup 0= until drop cr ;

: kind ( n -- )
  case
    0 of ." zero" endof
    1 of ." one" endof
    ." many"
  endcase cr ;

\ a text file written and read back
create buf 80 allot
: write-it ( -- )
  s" HELLO.TXT" w/o create-file throw >r
  s" first line" r@ write-line throw
  s" second line" r@ write-line throw
  r> close-file throw ;
: read-it ( -- )
  s" HELLO.TXT" r/o open-file throw >r
  begin buf 80 r@ read-line throw while  buf swap type cr  repeat drop
  r> close-file throw ;

: main ( -- )
  greet squares
  ." tally: " tally . cr
  5 countdown
  0 kind 1 kind 7 kind
  write-it read-it ;
