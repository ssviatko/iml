// filer - work on an IML volume file (vol0-volf: a ProDOS 8 volume, see docs/filer.md), or
// a ProDOS order 2IMG disk image (.2mg, from an Apple II emulator)
//
//   filer VOLFILE [options]
//     -c, --create          make a new, empty volume file (65535 blocks)
//     -f, --format          format it as a ProDOS volume (-n names it)
//     -n, --name NAME       the volume name for --format (default: the file's name)
//     -p, --prefix PATH     the directory to work in (/VOL/DIR, or DIR/SUB from the root)
//     -l, --list            catalog the directory
//     -s, --source NAME     what to --extract or --emplace
//     -d, --dest NAME       where it goes
//     -x, --extract         copy ProDOS file --source (in the prefix) to Linux file --dest
//     -e, --emplace         copy Linux file --source into the prefix as --dest
//     -t, --type TYPE       file type for --emplace: TXT, BIN, ... or a hex number (BIN)
//     -a, --aux AUX         aux type for --emplace (hex, 0)
//         --text            text: Linux line feeds become ProDOS returns (and back)
//     -m, --mkdir NAME      make a directory in the prefix
//     -r, --remove NAME     delete a file (or an empty directory) in the prefix
//     -k, --check           check the volume for damage (like Mr. Fixit)

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <getopt.h>
#include <errno.h>
#include <time.h>
#include <unistd.h>
#include <sys/types.h>
#include "prodos.h"

static FILE *g_vol;
static const char *g_volname;
static long g_dataoff = 0;		// where block 0 starts in the file (a 2IMG file: its header's offset)
static uint32_t g_nblocks = 0;		// a 2IMG file: how many blocks it has (0: no limit)
static int g_locked = 0;		// a 2IMG file marked write protected

static int blockio(int a_dev, uint16_t a_block, uint8_t *a_buf, int a_write)
{
	if ((a_dev != 0) || (g_vol == NULL))
		return E_NODEV;
	if (g_nblocks && (a_block >= g_nblocks))
		return E_IO;
	if (a_write && g_locked)
		return E_WRPROT;
	if (fseek(g_vol, g_dataoff + (long)a_block * PD_BLOCK, SEEK_SET) != 0)
		return E_IO;
	if (a_write) {
		if (fwrite(a_buf, 1, PD_BLOCK, g_vol) != PD_BLOCK)
			return E_IO;
	} else if (fread(a_buf, 1, PD_BLOCK, g_vol) != PD_BLOCK)
		return E_IO;
	return E_NONE;
}

static uint16_t now_date(void)
{
	time_t t = time(NULL);
	struct tm *l = localtime(&t);
	return pd_date(l->tm_year + 1900, l->tm_mon + 1, l->tm_mday);
}

static uint16_t now_time(void)
{
	time_t t = time(NULL);
	struct tm *l = localtime(&t);
	return pd_time(l->tm_hour, l->tm_min);
}

static const char *errname(int a_err)
{
	switch (a_err) {
	case E_IO: return "I/O error";
	case E_NODEV: return "no device";
	case E_WRPROT: return "write protected";
	case E_BADPATH: return "invalid pathname";
	case E_FCBFULL: return "too many files open";
	case E_BADREF: return "invalid reference number";
	case E_PATHNF: return "path not found";
	case E_VOLNF: return "volume not found";
	case E_FILENF: return "file not found";
	case E_DUPNAME: return "duplicate file name";
	case E_DISKFULL: return "disk full";
	case E_VOLFULL: return "volume directory full";
	case E_BADSTYPE: return "unsupported storage type";
	case E_EOF: return "end of file";
	case E_RANGE: return "position out of range";
	case E_ACCESS: return "access error";
	case E_OPEN: return "file is open";
	case E_NOTPRODOS: return "not a ProDOS volume";
	case E_BADBLK: return "damaged volume";
	default: return "error";
	}
}

static void fail(const char *a_what, int a_err)
{
	fprintf(stderr, "filer: %s: %s ($%02X)\n", a_what, errname(a_err), a_err);
	exit(1);
}

// a C string -> a counted ProDOS path
static void cpath(uint8_t *a_out, const char *a_in)
{
	size_t n = strlen(a_in);
	if (n > PD_MAXPATH)
		n = PD_MAXPATH + 1;		// (too long: an invalid path)
	a_out[0] = n;
	memcpy(a_out + 1, a_in, n);
}

// the volume's name (counted, from block 2)
static void volname(char *a_out)
{
	uint8_t b[PD_BLOCK];
	if (blockio(0, 2, b, 0) != E_NONE) {
		a_out[0] = 0;
		return;
	}
	int n = b[4] & 0x0f;
	memcpy(a_out, b + 5, n);
	a_out[n] = 0;
}

// ---------------------------------------------------------------- the catalog
// the same format as CATALOG in BASIC and the ROM filer (docs/mli.md)

static const char *typename(uint8_t a_type, char *a_buf)
{
	static const struct { uint8_t t; const char *n; } tab[] = {
		{0x04, "TXT"}, {0x06, "BIN"}, {0x0f, "DIR"}, {0x19, "ADB"}, {0x1a, "AWP"},
		{0x1b, "ASP"}, {0xef, "PAS"}, {0xf0, "CMD"}, {0xfa, "INT"}, {0xfb, "IVR"},
		{0xfc, "BAS"}, {0xfd, "VAR"}, {0xfe, "REL"}, {0xff, "SYS"}};
	for (size_t i = 0; i < sizeof(tab) / sizeof(tab[0]); ++i)
		if (tab[i].t == a_type)
			return tab[i].n;
	sprintf(a_buf, "$%02X", a_type);
	return a_buf;
}

static void datetext(uint16_t a_date, uint16_t a_time, char *a_buf)
{
	static const char *mon[] = {"JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG",
		"SEP", "OCT", "NOV", "DEC"};
	int m = (a_date >> 5) & 0x0f;
	if ((a_date == 0) || (m < 1) || (m > 12)) {
		strcpy(a_buf, "<NO DATE>      ");
		return;
	}
	sprintf(a_buf, "%02d-%s-%02d %02d:%02d", a_date & 0x1f, mon[m - 1], (a_date >> 9) % 100,
		(a_time >> 8) % 24, (a_time & 0xff) % 60);
}

static void catalog(void)
{
	uint8_t path[PD_MAXPATH + 2], iobuf[2 * PD_BLOCK], ref, blk[PD_BLOCK];
	uint16_t n;
	char name[16], tb[8], d1[20], d2[20];
	pd_get_prefix(path);
	printf("%.*s\n\n", path[0] > 1 ? path[0] - 1 : path[0], path + 1);
	printf(" NAME            TYPE  BLOCKS  MODIFIED         CREATED          ENDFILE SUBTYPE\n\n");
	int err = pd_open(path, iobuf, &ref);
	if (err)
		fail("catalog", err);
	int first = 1, rerr;
	while ((rerr = pd_read(ref, blk, PD_BLOCK, &n)) == E_NONE && n == PD_BLOCK) {
		for (int e = first ? 2 : 1; e <= PD_ENTPB; ++e) {
			uint8_t *p = blk + 4 + (e - 1) * PD_ENTLEN;
			if ((p[0] >> 4) == 0)
				continue;
			memcpy(name, p + 1, p[0] & 0x0f);
			name[p[0] & 0x0f] = 0;
			uint16_t aux = p[0x1f] | (p[0x20] << 8);
			uint32_t eof = p[0x15] | (p[0x16] << 8) | (p[0x17] << 16);
			datetext(p[0x21] | (p[0x22] << 8), p[0x23] | (p[0x24] << 8), d1);
			datetext(p[0x18] | (p[0x19] << 8), p[0x1a] | (p[0x1b] << 8), d2);
			printf("%c%-15s %-4s%6u  %s  %s %8u", (p[0x1e] & AC_WRITE) ? ' ' : '*', name,
				typename(p[0x10], tb), p[0x13] | (p[0x14] << 8), d1, d2, eof);
			if (p[0x10] == 0x04)
				printf("  R=%5u", aux);
			else if (p[0x10] == 0x06)
				printf("  A=$%04X", aux);
			printf("\n");
		}
		first = 0;
	}
	pd_close(ref);
	if (rerr && (rerr != E_EOF))
		fail("catalog", rerr);		// (only the end of the directory ends it, as the ROMs)
	pd_info_t vi;
	char vp[20];
	volname(vp + 1);
	vp[0] = '/';
	cpath(path, vp);
	if ((err = pd_get_file_info(path, &vi)) != 0)
		fail("catalog", err);
	printf("\nBLOCKS FREE:%5u     BLOCKS USED:%5u     TOTAL BLOCKS:%5u\n",
		vi.aux_type - vi.blocks_used, vi.blocks_used, vi.aux_type);
}

// ---------------------------------------------------------------- the checker

static uint8_t *g_seen;
static int g_errors;

static void problem(const char *a_fmt, ...)
	__attribute__((format(printf, 1, 2)));
#include <stdarg.h>
static void problem(const char *a_fmt, ...)
{
	va_list ap;
	va_start(ap, a_fmt);
	printf("  ");
	vprintf(a_fmt, ap);
	printf("\n");
	va_end(ap);
	++g_errors;
}

// count block a_b as used by a_who. Returns 0 if it can't be (out of range, or twice)
static int use(uint16_t a_b, uint16_t a_total, const char *a_who)
{
	if (a_b >= a_total) {
		problem("%s: block %u is past the end of the volume", a_who, a_b);
		return 0;
	}
	if (g_seen[a_b]) {
		problem("%s: block %u is used twice", a_who, a_b);
		return 0;
	}
	g_seen[a_b] = 1;
	return 1;
}

static void checkdir(uint16_t a_key, uint16_t a_total, const char *a_path, uint16_t a_pblock,
	uint8_t a_pent, uint16_t *a_blocks);

static void checkfile(const uint8_t *a_ent, uint16_t a_total, const char *a_path,
	uint16_t a_block, uint8_t a_entno)
{
	int st = a_ent[0] >> 4;
	uint16_t key = a_ent[0x11] | (a_ent[0x12] << 8);
	uint16_t used = a_ent[0x13] | (a_ent[0x14] << 8);
	uint32_t eof = a_ent[0x15] | (a_ent[0x16] << 8) | (a_ent[0x17] << 16);
	uint16_t count = 0;
	uint8_t idx[PD_BLOCK], mst[PD_BLOCK];
	if (st == ST_DIR) {
		checkdir(key, a_total, a_path, a_block, a_entno, &count);
		if (eof != (uint32_t)count * PD_BLOCK)
			problem("%s: end of file %u, but %u blocks", a_path, eof, count);
	} else if (st == ST_SEED) {
		// (an end of file past what the storage type can hold is fine: SET_EOF only
		// sets it, the blocks past the first are sparse until they're written)
		count += use(key, a_total, a_path);
	} else if ((st == ST_SAPLING) || (st == ST_TREE)) {
		int nidx = 1;
		if (st == ST_TREE) {
			if (!use(key, a_total, a_path))
				return;
			++count;
			blockio(0, key, mst, 0);
			nidx = 128;
			for (int i = 128; i < 256; ++i)
				if (mst[i] || mst[256 + i])
					problem("%s: master index entry %d isn't empty", a_path, i);
		}
		for (int i = 0; i < nidx; ++i) {
			uint16_t ib = (st == ST_TREE) ? (mst[i] | (mst[256 + i] << 8)) : key;
			if (ib == 0)
				continue;
			if (!use(ib, a_total, a_path))
				continue;
			++count;
			blockio(0, ib, idx, 0);
			for (int j = 0; j < 256; ++j) {
				uint16_t b = idx[j] | (idx[256 + j] << 8);
				if (b)
					count += use(b, a_total, a_path);
			}
		}
	} else {
		problem("%s: unknown storage type %X", a_path, st);
		return;
	}
	if (count != used)
		problem("%s: says %u blocks used, but has %u", a_path, used, count);
}

static void checkdir(uint16_t a_key, uint16_t a_total, const char *a_path, uint16_t a_pblock,
	uint8_t a_pent, uint16_t *a_blocks)
{
	uint8_t blk[PD_BLOCK];
	uint16_t b = a_key, prev = 0, files = 0, want = 0;
	char sub[PD_MAXPATH * 2];
	while (b) {
		if (!use(b, a_total, a_path))
			return;
		++*a_blocks;
		if (blockio(0, b, blk, 0) != E_NONE) {
			problem("%s: can't read block %u", a_path, b);
			return;
		}
		uint16_t bprev = blk[0] | (blk[1] << 8);
		if (bprev != prev)
			problem("%s: block %u's previous pointer is %u, not %u", a_path, b, bprev, prev);
		for (int e = 1; e <= PD_ENTPB; ++e) {
			uint8_t *p = blk + 4 + (e - 1) * PD_ENTLEN;
			int st = p[0] >> 4, nl = p[0] & 0x0f;
			if ((b == a_key) && (e == 1)) {
				// the header
				if (st != ((a_key == 2) ? ST_VOLHDR : ST_SUBHDR))
					problem("%s: the header's storage type is %X", a_path, st);
				if ((p[0x1f] != PD_ENTLEN) || (p[0x20] != PD_ENTPB))
					problem("%s: the header has entry length %u, %u per block",
						a_path, p[0x1f], p[0x20]);
				want = p[0x21] | (p[0x22] << 8);
				if (a_key != 2) {
					if (p[0x10] != 0x75)
						problem("%s: the header's byte $10 is $%02X, not $75", a_path, p[0x10]);
					uint16_t pb = p[0x23] | (p[0x24] << 8);
					if ((pb != a_pblock) || (p[0x25] != a_pent) || (p[0x26] != PD_ENTLEN))
						problem("%s: the header points at its parent block %u entry %u, not %u/%u",
							a_path, pb, p[0x25], a_pblock, a_pent);
				}
				continue;
			}
			if (st == 0)
				continue;
			++files;
			char nm[16];
			memcpy(nm, p + 1, nl);
			nm[nl] = 0;
			snprintf(sub, sizeof(sub), "%s/%s", a_path, nm);
			uint8_t cn[16];
			cn[0] = nl;
			memcpy(cn + 1, p + 1, nl);
			int ok = nl >= 1;
			for (int i = 1; i <= nl; ++i) {
				uint8_t c = cn[i];
				if (!(((c >= 'A') && (c <= 'Z')) || ((i > 1) && (((c >= '0') && (c <= '9')) || c == '.'))))
					ok = 0;
			}
			if (!ok)
				problem("%s: not a valid ProDOS name", sub);
			uint16_t hp = p[0x25] | (p[0x26] << 8);
			if (hp != a_key)
				problem("%s: its header pointer is %u, not %u", sub, hp, a_key);
			if ((st == ST_DIR) && (p[0x10] != 0x0f))
				problem("%s: a directory with file type $%02X", sub, p[0x10]);
			checkfile(p, a_total, sub, b, e);
		}
		prev = b;
		b = blk[2] | (blk[3] << 8);
	}
	if (files != want)
		problem("%s: the header says %u files, but there are %u", a_path, want, files);
}

static int check(void)
{
	uint8_t blk[PD_BLOCK];
	char vp[20];
	if (blockio(0, 2, blk, 0) != E_NONE)
		fail("check", E_IO);
	uint8_t *h = blk + 4;
	if ((h[0] >> 4) != ST_VOLHDR || blk[0] || blk[1]) {
		printf("not a ProDOS volume\n");
		return 1;
	}
	uint16_t total = h[0x25] | (h[0x26] << 8), bm = h[0x23] | (h[0x24] << 8);
	g_seen = calloc(65536, 1);
	g_errors = 0;
	volname(vp + 1);
	vp[0] = '/';
	use(0, total, "boot block");
	use(1, total, "boot block");
	uint16_t nb = 0;
	for (int i = 0; i < (total + 4095) / 4096; ++i)
		use(bm + i, total, "volume bitmap");
	checkdir(2, total, vp, 0, 0, &nb);
	if (nb != 4)
		problem("%s: the volume directory has %u blocks, not 4", vp, nb);
	// the bitmap against what's in use
	int lost = 0, cross = 0;
	for (uint32_t b = 0; b < total; ++b) {
		if (blockio(0, bm + b / 4096, blk, 0) != E_NONE)
			fail("check", E_IO);
		int isfree = (blk[(b % 4096) / 8] & (0x80 >> (b % 8))) != 0;
		if (isfree && g_seen[b]) {
			if (cross++ < 10)
				problem("block %u is in use but marked free", b);
		} else if (!isfree && !g_seen[b]) {
			++lost;
		}
	}
	if (cross > 10)
		problem("... and %d more blocks in use but marked free", cross - 10);
	// bits past the end of the volume (the rest of the last bitmap block) must say in use
	int beyond = 0;
	for (uint32_t b = total; b < (uint32_t)((total + 4095) / 4096) * 4096; ++b) {
		if ((b % 4096 == 0) || (b == total))
			if (blockio(0, bm + b / 4096, blk, 0) != E_NONE)
				fail("check", E_IO);
		if (blk[(b % 4096) / 8] & (0x80 >> (b % 8)))
			++beyond;
	}
	if (beyond)
		problem("%d blocks past the end of the volume are marked free", beyond);
	if (lost)
		problem("%d blocks are marked in use but nothing uses them", lost);
	free(g_seen);
	if (g_errors == 0)
		printf("%s: no problems found\n", vp);
	return g_errors ? 1 : 0;
}

// ---------------------------------------------------------------- main

static void usage(void)
{
	fprintf(stderr,
		"usage: filer VOLFILE [options]\n"
		"  -c, --create          make a new, empty volume file (65535 blocks)\n"
		"  -f, --format          format it as a ProDOS volume (-n names it)\n"
		"  -n, --name NAME       the volume name for --format (default: the file's name)\n"
		"  -p, --prefix PATH     the directory to work in (/VOL/DIR, or DIR/SUB from the root)\n"
		"  -l, --list            catalog the directory\n"
		"  -s, --source NAME     what to --extract or --emplace\n"
		"  -d, --dest NAME       where it goes\n"
		"  -x, --extract         copy ProDOS file --source (in the prefix) to Linux file --dest\n"
		"  -e, --emplace         copy Linux file --source into the prefix as --dest\n"
		"  -t, --type TYPE       file type for --emplace: TXT, BIN, ... or hex (default BIN)\n"
		"  -a, --aux AUX         aux type for --emplace, hex (default 0)\n"
		"      --text            text: Linux line feeds become ProDOS returns (and back)\n"
		"  -m, --mkdir NAME      make a directory in the prefix\n"
		"  -r, --remove NAME     delete a file (or an empty directory) in the prefix\n"
		"  -k, --check           check the volume for damage\n");
	exit(2);
}

static int parsetype(const char *a_s)
{
	static const char *names[] = {"TXT", "BIN", "DIR", "BAS", "VAR", "REL", "SYS", "CMD", NULL};
	static const int types[] = {0x04, 0x06, 0x0f, 0xfc, 0xfd, 0xfe, 0xff, 0xf0};
	for (int i = 0; names[i]; ++i)
		if (strcasecmp(a_s, names[i]) == 0)
			return types[i];
	if (*a_s == '$')
		++a_s;
	char *e;
	long v = strtol(a_s, &e, 16);
	if (*e || v < 0 || v > 255) {
		fprintf(stderr, "filer: bad file type %s\n", a_s);
		exit(2);
	}
	return v;
}

int main(int argc, char **argv)
{
	static struct option opts[] = {
		{"create", no_argument, 0, 'c'}, {"format", no_argument, 0, 'f'},
		{"name", required_argument, 0, 'n'}, {"prefix", required_argument, 0, 'p'},
		{"list", no_argument, 0, 'l'}, {"source", required_argument, 0, 's'},
		{"dest", required_argument, 0, 'd'}, {"extract", no_argument, 0, 'x'},
		{"emplace", no_argument, 0, 'e'}, {"type", required_argument, 0, 't'},
		{"aux", required_argument, 0, 'a'}, {"text", no_argument, 0, 'T'},
		{"mkdir", required_argument, 0, 'm'}, {"remove", required_argument, 0, 'r'},
		{"check", no_argument, 0, 'k'}, {"help", no_argument, 0, 'h'}, {0, 0, 0, 0}};
	int create = 0, format = 0, list = 0, extract = 0, emplace = 0, text = 0, docheck = 0;
	const char *name = NULL, *prefix = NULL, *source = NULL, *dest = NULL;
	const char *mkdirname = NULL, *removename = NULL;
	int type = 0x06, aux = 0, c;
	while ((c = getopt_long(argc, argv, "cfn:p:ls:d:xet:a:m:r:kh", opts, NULL)) != -1) {
		switch (c) {
		case 'c': create = 1; break;
		case 'f': format = 1; break;
		case 'n': name = optarg; break;
		case 'p': prefix = optarg; break;
		case 'l': list = 1; break;
		case 's': source = optarg; break;
		case 'd': dest = optarg; break;
		case 'x': extract = 1; break;
		case 'e': emplace = 1; break;
		case 't': type = parsetype(optarg); break;
		case 'a': aux = strtol(optarg[0] == '$' ? optarg + 1 : optarg, NULL, 16); break;
		case 'T': text = 1; break;
		case 'm': mkdirname = optarg; break;
		case 'r': removename = optarg; break;
		case 'k': docheck = 1; break;
		default: usage();
		}
	}
	if (optind != argc - 1)
		usage();
	g_volname = argv[optind];
	if (create) {
		FILE *f = fopen(g_volname, "wb");
		if (!f || ftruncate(fileno(f), (off_t)PD_VOLBLOCKS * PD_BLOCK) != 0) {
			fprintf(stderr, "filer: can't create %s: %s\n", g_volname, strerror(errno));
			return 1;
		}
		fclose(f);
	}
	g_vol = fopen(g_volname, "r+b");
	if (!g_vol) {
		fprintf(stderr, "filer: can't open %s: %s\n", g_volname, strerror(errno));
		return 1;
	}
	// a 2IMG (.2mg, .2img) disk image: a 64 byte header, then the blocks. Only ProDOS
	// order images can be used (the format at +12: 0 DOS order, 1 ProDOS, 2 nibbles)
	uint8_t hdr[64];
	if (!create && (fread(hdr, 1, 64, g_vol) == 64) && (memcmp(hdr, "2IMG", 4) == 0)) {
		uint32_t fmt = hdr[12] | (hdr[13] << 8) | (hdr[14] << 16) | ((uint32_t)hdr[15] << 24);
		uint32_t flags = hdr[16] | (hdr[17] << 8) | (hdr[18] << 16) | ((uint32_t)hdr[19] << 24);
		uint32_t blocks = hdr[20] | (hdr[21] << 8) | (hdr[22] << 16) | ((uint32_t)hdr[23] << 24);
		uint32_t off = hdr[24] | (hdr[25] << 8) | (hdr[26] << 16) | ((uint32_t)hdr[27] << 24);
		uint32_t len = hdr[28] | (hdr[29] << 8) | (hdr[30] << 16) | ((uint32_t)hdr[31] << 24);
		if (fmt != 1) {
			fprintf(stderr, "filer: %s is a 2IMG image in %s order; only ProDOS order images can be used\n",
				g_volname, (fmt == 0) ? "DOS 3.3 sector" : "nibble");
			return 1;
		}
		if ((blocks == 0) && len)
			blocks = len / PD_BLOCK;
		g_dataoff = off;
		g_nblocks = blocks;
		g_locked = (flags & 0x80000000u) != 0;
		if (format) {
			fprintf(stderr, "filer: won't format a 2IMG image (%s)\n", g_volname);
			return 1;
		}
	}
	pd_init(blockio);
	pd_set_clock(now_date, now_time);
	if (format) {
		char def[16];
		if (!name) {
			const char *b = strrchr(g_volname, '/');
			b = b ? b + 1 : g_volname;
			snprintf(def, sizeof(def), "%s", b);
			name = def;
		}
		int err = pd_format(0, name);
		if (err)
			fail("format", err);
	}
	// the prefix: the volume's root unless -p says otherwise
	char vn[16], pre[PD_MAXPATH * 2];
	uint8_t cp[PD_MAXPATH + 2];
	int needvol = list || extract || emplace || mkdirname || removename;
	volname(vn);
	if (needvol) {
		if (prefix && prefix[0] == '/')
			snprintf(pre, sizeof(pre), "%s", prefix);
		else if (prefix)
			snprintf(pre, sizeof(pre), "/%s/%s", vn, prefix);
		else
			snprintf(pre, sizeof(pre), "/%s", vn);
		cpath(cp, pre);
		int err = pd_set_prefix(cp);
		if (err)
			fail(pre, err);
	}
	if (mkdirname) {
		cpath(cp, mkdirname);
		int err = pd_create(cp, AC_DEFAULT, 0x0f, 0, ST_DIR, 0, 0);
		if (err)
			fail(mkdirname, err);
	}
	if (removename) {
		cpath(cp, removename);
		int err = pd_destroy(cp);
		if (err)
			fail(removename, err);
	}
	if (emplace) {
		if (!source)
			usage();
		if (!dest) {
			const char *b = strrchr(source, '/');
			dest = b ? b + 1 : source;
		}
		FILE *in = fopen(source, "rb");
		if (!in) {
			fprintf(stderr, "filer: can't open %s: %s\n", source, strerror(errno));
			return 1;
		}
		cpath(cp, dest);
		int err = pd_create(cp, AC_DEFAULT, type, aux, ST_SEED, 0, 0);
		if (err)
			fail(dest, err);
		uint8_t iobuf[2 * PD_BLOCK], ref, buf[4096];
		uint16_t n;
		if ((err = pd_open(cp, iobuf, &ref)) != 0)
			fail(dest, err);
		size_t got;
		while ((got = fread(buf, 1, sizeof(buf), in)) > 0) {
			if (text)
				for (size_t i = 0; i < got; ++i)
					if (buf[i] == '\n')
						buf[i] = '\r';
			if ((err = pd_write(ref, buf, got, &n)) != 0)
				fail(dest, err);
		}
		fclose(in);
		if ((err = pd_close(ref)) != 0)
			fail(dest, err);
	}
	if (extract) {
		if (!source)
			usage();
		if (!dest)
			dest = source;
		uint8_t iobuf[2 * PD_BLOCK], ref, buf[4096];
		uint16_t n;
		cpath(cp, source);
		int err = pd_open(cp, iobuf, &ref);
		if (err)
			fail(source, err);
		FILE *out = fopen(dest, "wb");
		if (!out) {
			fprintf(stderr, "filer: can't create %s: %s\n", dest, strerror(errno));
			return 1;
		}
		while ((err = pd_read(ref, buf, sizeof(buf), &n)) == E_NONE && n) {
			if (text)
				for (int i = 0; i < n; ++i)
					if (buf[i] == '\r')
						buf[i] = '\n';
			fwrite(buf, 1, n, out);
		}
		if (err && err != E_EOF)
			fail(source, err);
		fclose(out);
		pd_close(ref);
	}
	if (list)
		catalog();
	int rc = 0;
	if (docheck)
		rc = check();
	fclose(g_vol);
	return rc;
}
