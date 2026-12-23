(Status: built as bsave.c and bload.c (with binio.h). Differences from the proposal:
hex numbers take an h suffix (fc0000h), not a "$" prefix; anything else is decimal.
Run them from the IML directory, while a server runs (they find the shared memory
through the "token" file there). bload loads the whole file (it must not be empty, and
must end below 16MB) and reads it first, so a read error leaves memory alone. Addresses
are physical: on the Z80 machine, $6000-$DFFF is at the same addresses at power on (the
windows map onto themselves), so "bload --address 6000h FILE" puts a program where the
Z80 sees it at $6000.)

Proposal for binary load/save commands

There shall be two command for binary loading/saving directly to shared memory:

Saving:

bsave --address <24 bit address> --length <24 bit length> filename-to-output

Loading:

bload --address <24 bit address> filename-to-load

24 bit values for the address and length can be specified as hexadecimal numbers by prefixing the number with a "$", or else they are treated as decimal values.

These two programs, which will be named bsave.c and bload.c, will parse the command line and check for out of bounds values (greater than 16MB, less than zero, etc), file existence and sane length, and throw necessary errors. Then they will connect to the shared memory segment and load the data/save the data directly out of memory.

If the shared memory segment is not loaded, or if there is any other error accessing the shared memory segment, then the program(s) will gracefully notify the user and exit. There shall be no stray ipcs left over (as shown by the ipcs command) if the program(s) have to terminate abnormally.


