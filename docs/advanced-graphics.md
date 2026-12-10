Advanced Graphics updates proposal

Block Transfer

We are implementing block transfer utilites in the memio layer for programs who want to move graphic around the screen. In order to do this we are implementing the following soft switches:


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

Data is copied off screen and then copied back so regions can overlap with no consequences.

Works in all modes (0, 1, 2, 4, 5, 6).

Sprites

$7e IO_GR_SPRITES_ON - Write a 0x80 here to enable sprites, &00 turns them off. Default is OFF.
$80-$83 IO_GR_SPRITE_TABLE - Location in memory of sprite table (24 bits significant)

Sprite table:

Byte 00 - Number of Sprites (maximum of 64, if there are more sprites defined, video display will ignore sprite table and not display any of them)
Byte 01 - Empty (for alignment on 68000)

(Sprites start immediately after)

Byte 00 - Sprite size (8, 16 or 32: 8x8, 16x16 or 32x32 pixels; all other values illegal)
Byte 01 - Sprite enabled/disabled ($80 or $00)
Byte 02 - Sprite copy mode
    $01 - Straight copy to screen
    $02 - XOR with pixel data in the destination
Byte 03 - reserved (pad for alignment)
Byte 04-05 - X coordinate where sprite lives on screen
Byte 06-07 - Y coordinate where sprite lives on screen
Byte 08-0B - 32 bits reserved for 24 bit address of next sprite. Zero if this is the last sprite.
Byte 0C-0D - Transparency color (12 bits)
Bytes 0E-?
    Pixel data, 16 bit words that describe an 8x8, 16x16 or 32x32 graphic, row by row (32x32: 2048 bytes).

Sprites only work in 4096 color modes 4, 5, 6.

Sprites will be implemented in fconsole and nconsole. The "draw_gr" routine will check to see if sprites are on and if they are, then check the sprite table in memory for sprites to draw. The routine will then superimpose the sprites over the drawn image in the frame buffer before it can be copied to the screen.

Tank game

The tank game will be rewritten to take advantage of blitter and sprite capability.
