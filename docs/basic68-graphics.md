Proposal for graphics commands for 68k BASIC interpreter

GR(x) command, where x specifies the graphics mode. 0, 1, 2, 3, 4, 5, 6 are legal and any other number throws an error.
TEXT(x) command, where x specifies 8, 9 or 10. Anything else throws an error.
CLS - clear text screen and put cursor at home position
LOCATE(x,y) - Move the text cursor to column x, row y
LOCATE(y) - move the text cursor to column 0, row y
COLOR(x) - Set foreground color to x
COLOR(x,y) - set foreground color to x, background to y

Graphics routines:

GRCLS - Clear graphics screen
PLOT(x, y) - plot pixel with current color
PLOT(x, y, c) - plot pixel with specified color (0-15 on modes 0, 1, 2 and 3, 16 bit value on 4, 5, 6)
GRCOLOR(x) - set default color
LINE(x1, y1, x2, y2) - line from two anchors
LINE(x1, y1, x2, y2, c) - line with specified color
RECTANGLE(x1, y1, x2, y2) - rectangle from two anchors, which are opposite corners
RECTANGLE(x1, y1, x2, y2, c) - rectangle with specified color
CIRCLE() ... same as RECTANGLE except draws a circle
FILLRECTANGLE
FILLCIRCLE ... same as RECTANGLE and CIRCLE except filled with color


Later additions (both BASICs):

GRADRECTANGLE(x1, y1, x2, y2, start, end, angle) / GRADCIRCLE(...) - a blend from start to end color (modes 4-6)
DRAWTEXT(x, y, text$ [, color]) - text in the proportional font
VIEWPAGE n / DRAWPAGE n / PAGE n - the video page (0-3) shown / drawn on / both (docs/advanced-graphics.md); VIEWPAGE and DRAWPAGE are also functions
Colors in modes 4, 5, 6 are 16 bits: bit 12 set ($1RGB) is a fill mode pixel (docs/advanced-graphics.md, HELP FILL)
GR(3) - 960 x 544, 16 colors (the consoles' whole picture); TEXT(10) - 160 x 68 text. Text mode 9 (80 x 34) is the usual one
SCRW, SCRH - the width and height of the current mode (pixels, or characters in a text mode)
Sprites, STAMP, tiles (modes 4-6), the mouse (MOUSE ON/OFF, MOUSEX, MOUSEY, MOUSEB, MOUSEEVENT, ON MOUSE GOSUB) and sound: BASIC_README, docs/basic-sprites.md, docs/basic-tiles.md, docs/basic-sound.md
