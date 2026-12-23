GConvert utility

gconvert takes an existing image file (BMP, Targa, JPEG or PNG) and converts it to an IML 4096 color screen image. It makes screens for three modes:

Mode 4: 120x68, 4096 colors (16,320 bytes)
Mode 5: 240x136, 4096 colors (65,280 bytes)
Mode 6: 480x272, 4096 colors (261,120 bytes)

The 16 color modes (0-3, including mode 3's 960x544) are not supported, and there is no 4096 color mode at 960x544.

The pixels for the 4096 color modes are arranged linearly going horizontally through the pixels of one line, then wrapping to the next line, starting at the page's start ($E00000 for video page 0). Each pixel is 16 bits wide, stored low byte first (the way the consoles read video memory), with the red channel occupying bits 8-11, green on bits 4-7, and blue on bits 0-3. Bit 12 (fill mode, docs/advanced-graphics.md) is always 0 in gconvert's output.

The structure of the command is as follows:

gconvert -i input_file.(bmp/tga/jpg/png) -o screendump.scr -m (4/5/6) [optional: -s]

long argument correlations:

-i --input
-o --output
-m --mode
-s --scale
-h --help

The --input file can be any bitmap, targa, jpeg or png file that can be processed (the kind is found from the file's contents, not its name):

- BMP: 1/4/8 bit palette, RLE4/RLE8, 16/24/32 bit, bitfields
- Targa: palette, truecolor or grayscale, plain or RLE
- JPEG: baseline only (grayscale or color, any chroma subsampling, restart markers). Progressive JPEGs aren't supported; "magick in.jpg -interlace none out.jpg" makes a baseline one.
- PNG: every standard color type and bit depth, interlaced or not. Transparent pixels are blended onto black. gconvert needs zlib (zlib1g-dev) to build.

Images can be at most 4096x4096.

Without --scale, the image must not be bigger than the selected mode, or an error is thrown reminding the user to specify -s or --scale. An image smaller than the screen is centered on black.

The --output file is the screen image: the raw video memory for the mode, to be loaded at $E00000 (video page 0), or at another page's start ($E40000, $E80000, $EC0000) to show it with IO_VIEWPAGE.

The --mode specifier selects modes 4, 5, or 6, which correspond to 120x68, 240x136, and 480x272.

The --scale specifier scales the image up or down to the target resolution, keeping its aspect ratio: the image is fitted to the screen, centered, and the unused portions of the screen are black. Shrinking averages the source pixels each screen pixel covers; enlarging is bilinear.

Example:

./gconvert -i photo.jpg -o photo.scr -m 6 -s
./bload -a e00000h photo.scr   (with a server running in mode 6)

On success gconvert prints what it read and wrote, and the bload address.

Errors (each is a message and an exit status of 1; a partly written output file is removed):

- no input file, no output file specified, no mode specified
- unable to open input file
- unable to write to output file
- mode specifier not 4, 5, or 6
- input file not a BMP, Targa, JPEG or PNG
- image bigger than the mode without -s
- image larger than 4096x4096
- Any other errors that arise from processing an image (a damaged file, a progressive JPEG, ...)
