Advanced Graphics

(Started as a proposal; this is what was built. More graphics hardware is in docs/accelerators.md, and the 3D hardware in docs/3d.md.)

Video modes

    0   120x68    16 colors (4 bits a pixel, the left pixel in the high 4 bits)
    1   240x136   16 colors
    2   480x272   16 colors
    3   960x544   16 colors (261,120 bytes, so it fits a page)
    4   120x68    4096 colors (a 16 bit word a pixel, low byte first, $0RGB)
    5   240x136   4096 colors
    6   480x272   4096 colors
    8   40x17     text
    9   80x34     text (the default)
    10  160x68    text

There is no mode 7, and no 4096 color mode at 960x544. A text character is 2 bytes, the code then the colors (foreground in the low nibble, background in the high one), with the 6x8 font (ASCII, and the IBM PC's code page 437 characters at $80-$FF), so modes 3 and 10 are both 960x544 pixels. IO_VIDMODE is $DFFC20.

The Color Stepper

The color stepper makes a color near another one, for palettes that drift from color to color (Forth's NEARCOLOR word, BASIC's NEARCOLOR(c) function, and the Mandelbrot example docs/examples/mandel.fs):

    $6D IO_GR_NEARCOLOR - 2 bytes, little endian: the color, $0RGB
    $6F IO_GR_NEARCOLOR_LATCH - write any value: IO_GR_NEARCOLOR becomes a color near it

Each of red, green and blue stays the same half the time, or moves 1 up or down (a quarter of the time each), kept 0-15. The result is 12 bits ($DFFC6E's high nibble is cleared) and always differs from the color you wrote (its low 12 bits): a step that changes nothing is drawn again. Write the latch again to step again from the result. On the Z80 the switches are $E06D and $E06F.

Block Transfer

The blitter moves graphics around the screen. Its soft switches (offsets from $DFFC00, so IO_GR_BLIT is $DFFC70):


$70 IO_GR_BLIT - Write to this register to effect a blitter operation
$71 IO_GR_BLIT_MODE - Blitter mode
    $00 = Do nothing
    $01 = Straight Copy
    $02 = XOR the pixel data over the destination
$72-$73 IO_GR_BLIT_TOPLEFT_X - X coordinate of top left corner of region to move
$74-$75 IO_GR_BLIT_TOPLEFT_Y - Y coordinate (little endian used everywhere here)
$76-$77 IO_GR_BLIT_BOTTOMRIGHT_X - X coordinate of bottom right corner of region to move
$78-$79 IO_GR_BLIT_BOTTOMRIGHT_Y - Y coordinate
$7A-$7B IO_GR_BLIT_DEST_X - X coordinate of destination region to move to
$7c-$7D IO_GR_BLIT_DEST_Y - Y coordinate

Data is copied off screen and then copied back so regions can overlap with no consequences. The corners are included, and whatever falls outside the screen is left out.

Works in all the graphics modes (0, 1, 2, 3, 4, 5, 6), on the page IO_DRAWPAGE selects; not in the text modes. Blitter modes 3 (copy from memory), 4 (transparent copy from memory) and 5 (fill) are in docs/accelerators.md.

Sprites

$7e IO_GR_SPRITES_ON - Write a 0x80 here to enable sprites, &00 turns them off. Default is OFF.
$80-$83 IO_GR_SPRITE_TABLE - Location in memory of sprite table (24 bits significant; $DFFC80)

Sprite table:

Byte 00 - Number of Sprites (maximum of 64, if there are more sprites defined, video display will ignore sprite table and not display any of them)
Byte 01 - Empty (for alignment on 68000)

(Sprites start immediately after)

Byte 00 - Sprite size (8, 16 or 32: 8x8, 16x16 or 32x32 pixels; all other values illegal)
Byte 01 - Sprite enabled/disabled ($80 or $00; $C0: enabled, with the pixels elsewhere, see below)
Byte 02 - Sprite copy mode
    $01 - Straight copy to screen
    $02 - XOR with pixel data in the destination
Byte 03 - reserved (pad for alignment)
Byte 04-05 - X coordinate where sprite lives on screen (16 bit signed: it may be partly off the screen)
Byte 06-07 - Y coordinate where sprite lives on screen (signed)
Byte 08-0B - 32 bits reserved for 24 bit address of next sprite. Zero if this is the last sprite.
Byte 0C-0D - Transparency color (12 bits)
Bytes 0E-?
    Pixel data, 16 bit words that describe an 8x8, 16x16 or 32x32 graphic, row by row (32x32: 2048 bytes).
    With $C0 in byte 01, bytes 0E-11 instead hold the 24 bit address of the pixels, and the sprite takes 18 bytes (docs/accelerators.md).

Pixels of the transparency color aren't drawn. A sprite with another size or copy mode isn't shown.

Sprites only work in 4096 color modes 4, 5, 6.

The consoles that show graphics (fconsole, qconsole, nconsole) lay the sprites over the screen as they show it (video_compose in memio_driver.c): the video memory itself isn't changed. The order is the video memory (with fill mode applied), the tile layer (docs/accelerators.md), then the sprites.

Tank game

The tank game, Iron Warren (warren/, docs/warren.md), uses the blitter and the sprites, and the accelerators as well.

Video pages

Every video mode has 4 pages of video memory, 256K each:

    page 0   $E00000-$E3FFFF
    page 1   $E40000-$E7FFFF
    page 2   $E80000-$EBFFFF
    page 3   $EC0000-$EFFFFF

Two soft switches pick them (only bits 0-1 count, so a value reads back 0-3):

$DFFC18 IO_VIEWPAGE - the page the console shows. The sprites and the tile layer are shown over it.
$DFFC19 IO_DRAWPAGE - the page the machine draws on: the text output (IO_CON_CLS, IO_CON_REGISTER, IO_CON_CR and the scrolling), the blitter (all its modes) and the character plotter.

Both are 0 at power on. The monitors set both to 0 when they start, when a program run with G returns to them, and after an exception; the system ROM's fatal error screen does too, and the screen editor uses page 0 and puts both back when it quits. A program that only ever uses page 0 can ignore them.

For flicker free animation, draw the next frame on the page that isn't shown, then make it the shown page:

    view 0, draw 1: draw frame 1 on page 1, then IO_VIEWPAGE = 1, IO_DRAWPAGE = 0
    draw frame 2 on page 0, then IO_VIEWPAGE = 0, IO_DRAWPAGE = 1 ...

A program that writes the video memory itself works out the page's address: $E00000 + page x $40000. In BASIC: VIEWPAGE n, DRAWPAGE n, PAGE n (both), and the functions VIEWPAGE and DRAWPAGE.

Fill mode

In the 4096 color modes (4, 5, 6) a pixel is a 16 bit word, $0RGB. If bit 12 is set ($1RGB, e.g. $1FFF for white), the pixel starts fill mode: it is shown as $RGB, and so is every pixel after it on the same scan line that is $0000, up to the right edge. A pixel that isn't $0000 turns fill mode off and is shown as itself; another pixel with bit 12 set starts a new fill in its own color. Bits 13-15 are ignored (but a pixel that has only those set isn't $0000, so it ends a fill and shows black).

So a filled shape needs only its edges in video memory: on each row, the left edge pixel in $1RGB and a pixel just past the right edge in any color but $0000 (or nothing, to fill to the edge of the screen). The video memory itself doesn't change: the fill is done when the console shows the page, before the tile layer and the sprites are put over it (so the tile layer's overlay color is compared with the filled pixel).

The blitter keeps bit 12: its fill color, its transparent color and the pixels it copies from memory are whole 16 bit words in modes 4-6, and the character plotter's color and background are 13 bits (docs/accelerators.md). Sprite and tile pictures are 12 bits ($0RGB): fill mode is only for the video memory.

In BASIC every color argument of the drawing commands takes 16 bits (0-$FFFF): PLOT(10, 5, &H100F) ... PLOT(50, 5, &HFFF) shows a blue run from x 10 to 49. GRADRECTANGLE and GRADCIRCLE put the start color's bits 12-15 into every pixel. HELP FILL has a summary.
