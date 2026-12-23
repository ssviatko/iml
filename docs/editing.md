(Status: built, as edit68.s, edit816.a and, for the Z80, zedit.z80: this is the original proposal; docs/editor.md describes the editor as it is.)

Editor/editing proposal

In the ROM on both 65816 and 68000 machines there will be a screen editor that can be invoked from the monitor and from BASIC.

The editor itself will take two arguments when invoked (from machine language): The address of the buffer to edit (or to use for editing), and the maximum length of the buffer. The editor will be invoked with a JSL or call instruction and will return to the caller with the buffer edited by the user.

The buffer will contain text with $0d as line separators, and a zero byte to indicate the end of the text. A buffer that begins with a $00 will be considered an empty buffer.

BASIC usage: The BASIC interpeter, upon the user entering the EDIT command, will MLIST the current program to a buffer placed in a location convenient for the BASIC interpreter (between the top of the program and the bottom of the variables) and then invoke the editor on the text at that location. Extra space in memory should be given so the editor can make changes/additions to the buffer. When the editor exits and returns, the BASIC interpeter should clear its program and INGEST the lines the editor left in the buffer. When a line can't be parsed, print an error and move on to the next line so that all valid lines in the buffer can be ingested.

For text highlighiting, the editor will invert the foreground and background colors of the text.

The editor itself should change the screen to mode 9 and print a highlighted status bar at the bottom that shows X and Y coordinates (column and line) in the buffer, text length in bytes, and remaining bytes in buffer. Keys allowed will be the common Wordstar editing keys, and the buffer must support text file loading/saving to disk, using a control key combination and then bringing up a prompt using the status bar to ask for the pathname of the file to load or save.

In addition to control-S/e/d/x keys for cursor navigation, the editor must also allow conventional arrow keys (control I etc) used by the monitor.

The editor will place an $0d character on screen to indicate where carriage returns are, and provide a control key combination to turn this feature on and off.

The editor can go in memory sequentially after all the other things on the 68000. On the 65816 it can go at the end of the $1d bank, or if there isn't room there, it can start using $1e.

