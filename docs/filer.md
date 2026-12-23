(Status: built, on all three CPUs. This is the original proposal; docs/mli.md describes
what was built (the block devices, the MLI, the ROM filer and BASIC's file statements),
docs/mli-asm.md how to call the MLI, and filer --help the Linux utility. Changes since
the proposal: the MLI and the filer are in banks $FC/$FD on the 65816 (mli816.a,
mli816c.a) and after BASIC on the 68000 (mli68.s); the Z80 has them too, in ROM banks
$78/$79 (zmli.z80, zfiler.z80); the MLI also has GET_EOF and GET_BUF; IO_BLOCK_ERROR can
also be $27 (no such block, or the buffer isn't RAM) and $2B (the volume file can't be
written); the ROM filer has many more commands (delete, rename, copy, save/load memory,
RU to load and run a program, file types, TYPE, HEXDUMP, E to edit a text file); and the
Linux filer has more options, such as --check.)

File Manager/Filer Proposal

We start with a bank of soft switches which emulate the Apple II "smartport" block devices. They consist of the following:

IO_BLOCK_READ       $dffc90
IO_BLOCK_WRITE      $dffc91
IO_BLOCK_DEVICE     $dffc92
IO_BLOCK_BLOCK      $dffc93 - $dffc94
IO_BLOCK_ADDRESS    $dffc95 - $dffc98
IO_BLOCK_ERROR      $dffc99

The system allows for 16 devices, numbered 0-F, which are addressed by IO_BLOCK_DEVICE. To use a particular device, write the device ID to this address in the low 4 bits of the byte.

Blocks number from 0-ffff and are stored in the IO_BLOck_BLOCK pair in little-endian format. To read or write a specific block on a device, first set the device number and then set the block number.

Address holds up to a 32 bit address (only 24 bits significant) in little-endian format. This is the address of a 512 byte buffer that the user wishes to read or write from.

16 bit block numbers * 512 byte block buffers means an entire device can hold up to 32MB of data. Block devices are backed up with files named vol(device hex number), e.g. vol0, vol1, vol2, etc. These are 32MB files stored in the root directory of the IML project and they are formatted in the same way as an Apple ProDOS 8 volume, as outlined in "Beneath Apple ProDOS" by Don Worth and Pieter Lechner.

If a volume file is offline, any read or write will return an error to IO_BLOCK_ERROR. If the read/write is successful, a $00 will be placed in IO_BLOCK ERROR. The defined error codes are as follows:

$e9 Volume file does not exist
$ea Some other error accessing file (permissions, etc)
$00 No error

External Filer utility

An external utility will be written in C which will preform common utility functions on a volx file. The utility will be named "filer" and will use common C getopt structure.

Example:

filer volx <options>

Options include:

-c, --create    Create a new volx file named according to the file name specified. This creates an empty 32MB file on the disk.
-f, --format    Format the 32MB file to ProDOS 8 format, with legal volume bitmap, pointer table, master directory, etc.
                Note: The formatted file MUST maintain compatibility with common Apple II emulators and be mountable
                in one of these programs as a valid ProDOS 8 volume.
-n, --name      Specifies the volume name for a --format operation.
-p, --prefix    Specify the prefix. If unspecified, assumes the root directory of the drive.
-l, --list      List the contents of the directory at specified prefix, similar to a CATALOG operation on an Apple II.
-s, --source    Source linux filename or ProDOS filename, used by --extract and --emplace
-d, --dest      Destination linux filename or ProDOS filename, used by --extract and --emplace
-x, --extract   Extract --source ProDOS file (at set prefix) to --dest linux filename
-e, --emplace   Emplace --source linux filename into ProDOS directory specified by --prefix, as ProDOS filename --dest

2IMG disk images. filer also works on Apple II emulator disk images in the 2IMG format (.2mg, .2img), such as IIgs 800K disks: it reads the 64 byte "2IMG" header and uses the blocks where the header says they start, so `./filer disk.2mg -l` catalogs it, and every other option works on it too. Only ProDOS order images can be used (DOS 3.3 order and nibble images are refused, with a message saying so). An image marked write protected in its header can be read but not changed. filer won't --create or --format a 2IMG image. --check may report "the header's byte $10 is $76, not $75" for directories made on a IIgs. ProDOS 8 always writes $75 there; filer reads such directories normally.

Filer must respect all the pointers and internal data structures of a ProDOS 8 volume and not cause any corruption. The volx file should be capable of running through Mr. Fixit on an Apple IIgs emulator and showing no errors after a filer operation.

MLI (both 65816 and 68000 versions)

A facsimile of the ProDOS 8 MLI will be written and will be placed in memory above the BASIC data area on the 65816 in bank 1C (bank FC since the 16MB memory map). It will be placed after the end of BASIC aligned $100 bytes on the 68000.

A main entry point for the MLI will be placed on a vector table in bank 0, and the vector will be accessed by a JSL on the 65816 and a conventional subroutine call on the 68000. A program will invoke the MLI with a JSL to the vector on the 65816, followed by a define byte statement of the function call number (e.g. $c0 for Create), and then a 24 but address pointer to the parameter table. On the 68000, the MLI will be accessed by loading D6.B with the function call number and A6 with the address of the parameter table.

The MLI will provide the following emulated ProDOS MLI functions: CREATE, DESTROY, RENAME, SET_FILE_INFO, GET_FILE_INFO, ON_LINE, SET_PREFIX, GET_PREFIX, OPEN, NEWLINE, READ, WRITE, CLOSE, FLUSH, SET_MARK, GET_MARK, SET_EOF, and SET_BUF. Block reads are handled directly by the softswitches and time functions have their own soft switches as well.

All errors generated by the actual ProDOS 8 MLI will be generated here and propagated back to the calling program (or BASIC).

Internal Filer Utility

Also placed in ROM, preferably right below the MLI, is an internal Filer utility. It can be invoked from the Monitor or from BASIC in either architecture, and when invoked it presents a UI similar to the monitor with a command line. It has options to report all volumes online by device number and volume name, specify a prefix, and present a catalog listing at any prefix. There might be other functions for the internal filer in the future, but this is all that's necessary right now.

BASIC functionality

BASIC PRINT and INPUT statements will be augmented to allow printing to a specific file number opened by an OPEN statemment. A CLOSE statement will also be provided. All augmentations for file printing and input that are common to Microsoft BASIC will be implemented in BASIC (both versions). Also a PREFIX keyword to set the prefix, and a CATALOG keyword to catalog the prefix, with an output similar to the internal filer utility's catalog command.

Common ProDOS 8 errors should also become BASIC errors so file operations can trap errors with ON ERR GOTO/GOSUB etc.


