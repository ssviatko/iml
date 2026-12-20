// vcpack.c - packs one of Vinecrown's data files (VINECOMMON, VINESND, PHASEn) for the VC volume.
// The game unpacks it as it loads (unpack in vinecrown68.s and vinecrown816.a), in place: it
// reads the 16 byte header, loads the packed bytes GAP bytes past where the file goes, and
// unpacks them down to there; GAP is chosen so the bytes written never overtake those not
// yet read.
//
//   vcpack in out base limit      (base, limit: hex; the file goes at base, nothing may reach limit)
//
// The header (little-endian): "VCZ1", the unpacked size, the packed size, GAP. Then the
// packed bytes, in sequences as LZ4's blocks are: a token (its high nibble the literals'
// count, its low the match's length less 4; 15 in either: more bytes follow, added on, each
// 255 meaning another follows), the literals, then (unless the output is complete) the
// match's offset back (2 bytes, 1-65535) and the bytes copied from there.
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <string.h>

#define MINM 4
#define MAXOFF 65535
#define HBITS 17
#define CHAIN 192

static uint8_t *in, *out;
static long n, op;
static long gapmax;             // the most the output runs ahead of the input read so far

static void put(uint8_t b) { out[op++] = b; }

static void putlen(long v)
{
	while (v >= 255) {
		put(255);
		v -= 255;
	}
	put((uint8_t)v);
}

static uint32_t h4(long i)
{
	uint32_t v = in[i] | in[i + 1] << 8 | in[i + 2] << 16 | (uint32_t)in[i + 3] << 24;
	return (v * 2654435761u) >> (32 - HBITS);
}

static long *head, *prev;

static void insert(long i)
{
	if (i + MINM > n)
		return;
	uint32_t h = h4(i);
	prev[i] = head[h];
	head[h] = i;
}

static long best(long i, long *off)
{
	long bl = 0;
	if (i + MINM > n)
		return 0;
	long c = head[h4(i)];
	for (int k = 0; k < CHAIN && c >= 0 && i - c <= MAXOFF; ++k, c = prev[c]) {
		if (in[c + bl] != in[i + bl])
			continue;
		long l = 0;
		while (i + l < n && in[c + l] == in[i + l])
			++l;
		if (l > bl) {
			bl = l;
			*off = i - c;
			if (l > 4096)
				break;
		}
	}
	return bl >= MINM ? bl : 0;
}

// a sequence: literals in[lit..lit+nl), then a match of ml (0: none, the end) at off;
// o is the output's position at its start
static void emit(long lit, long nl, long ml, long off, long o)
{
	long m = ml ? ml - MINM : 0;
	put((uint8_t)((nl < 15 ? nl : 15) << 4 | (m < 15 ? m : 15)));
	if (nl >= 15)
		putlen(nl - 15);
	for (long k = 0; k < nl; ++k)
		put(in[lit + k]);
	if (nl && o + nl - 1 - op > gapmax)          // (the last literal written, the input read to op)
		gapmax = o + nl - 1 - op;
	if (!ml)
		return;
	put((uint8_t)off);
	put((uint8_t)(off >> 8));
	if (m >= 15)
		putlen(m - 15);
	if (o + nl + ml - 1 - op > gapmax)
		gapmax = o + nl + ml - 1 - op;
}

int main(int argc, char **argv)
{
	if (argc != 5) {
		fprintf(stderr, "usage: vcpack in out base limit (hex)\n");
		return 2;
	}
	long base = strtol(argv[3], 0, 16), limit = strtol(argv[4], 0, 16);
	FILE *f = fopen(argv[1], "rb");
	if (!f) {
		perror(argv[1]);
		return 1;
	}
	fseek(f, 0, SEEK_END);
	n = ftell(f);
	fseek(f, 0, SEEK_SET);
	in = malloc(n + 8);
	out = malloc(n + n / 128 + 64);
	head = malloc(sizeof(long) << HBITS);
	prev = malloc(sizeof(long) * (n + 1));
	if (!in || !out || !head || !prev || fread(in, 1, n, f) != (size_t)n) {
		fprintf(stderr, "vcpack: can't read %s\n", argv[1]);
		return 1;
	}
	fclose(f);
	memset(in + n, 0, 8);
	for (long k = 0; k < (1L << HBITS); ++k)
		head[k] = -1;
	op = 0;
	gapmax = 0;
	long i = 0, lit = 0, ins = 0;
	while (i < n) {
		while (ins < i)                 // (every position before i in the hash chains)
			insert(ins++);
		long off = 0, ml = best(i, &off);
		if (ml) {
			insert(ins++);          // (lazy: a longer match one on wins)
			long off2 = 0, ml2 = best(i + 1, &off2);
			if (ml2 > ml + 1) {
				++i;
				ml = ml2;
				off = off2;
			}
			emit(lit, i - lit, ml, off, lit);
			i += ml;
			lit = i;
		} else
			++i;
	}
	emit(lit, n - lit, 0, 0, lit);
	long gap = gapmax + 1;
	if (gap < 16)
		gap = 16;
	gap = (gap + 1) & ~1L;
	long top = base + (n > gap + op ? n : gap + op);
	if (top > limit) {
		fprintf(stderr, "vcpack: %s unpacked at $%lX reaches $%lX, past $%lX\n", argv[1], base, top, limit);
		return 1;
	}
	f = fopen(argv[2], "wb");
	if (!f) {
		perror(argv[2]);
		return 1;
	}
	uint8_t h[16] = { 'V', 'C', 'Z', '1' };
	for (int k = 0; k < 4; ++k) {
		h[4 + k] = (uint8_t)(n >> (8 * k));
		h[8 + k] = (uint8_t)(op >> (8 * k));
		h[12 + k] = (uint8_t)(gap >> (8 * k));
	}
	fwrite(h, 1, 16, f);
	fwrite(out, 1, op, f);
	fclose(f);
	printf("vcpack: %s %ld -> %ld (%.1f%%), gap %ld\n", argv[1], n, op + 16, 100.0 * (op + 16) / n, gap);
	return 0;
}
