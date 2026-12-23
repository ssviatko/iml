Status: implemented (nconsole; see the README); kept as written. nconsole has since gained the graphics modes, mode 10 and the code page 437 characters.

NConsole - Ncurses-aware console with cursor positioning and color support

A new rendition of tconsole will be written called nconsole, which will establish an ncurses window that is 80x34 in size irrespective of what the user has set the size of the terminal window. When the program starts up, if the horizontal dimension is less than 80 or if the vertical dimension is less than 34, it should throw an error, close all ipcs, and quit.

The getopt arguments are the same as tconsole, -e to open the server program.

This new program will respect IO_CON_CLS, cursor positioning, and IO_CON_COLOR. Terminal colors will be rendered with RGB ANSI terminal colors. If the terminal doesn't support 24 bit colors then the program should gracefully exit and recommend tconsole instead.

The standard 16 colors as defined in fastconsole are the 16 colors that should be used.

nconsole should use the video memory itself and respect direct writes to the video memory, not the character forwarding mechanism that tconsole uses. A loop should check the video memory (in m9 mode) 60 times a second and update the screen accordingly if the data has been changed. If the data in the screen buffer hasn't changed, then there should be no update, to prevent constant flickering of the screen.

mode 8 should be respected, when there is a mode change the mode 9 portions of the screen should be cleared and the program should print to the 40x17 portion of the screen, until mode 9 is enabled again.

The purpose of this program is to enable color and enable use of the editor itself.

Special characters (the arrows and the bent arrows) should be substituted for a suitable similar unicode character that is printable in the Linux terminal.

NOTE: On terminals that don't support 24 bit color, attempt to fall back to 256 color and use colors from the 256 color pallette that are congruent with the 16 standard colors. If the terminal doesn't support 256 colors, then print an error as before, explaining that the terminal supports neither 24-bit nor 256 colors.

