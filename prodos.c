// prodos.c - a ProDOS 8 file system (see prodos.h). The MLIs in the 68000 and 65816 ROMs
// (mli68.s, mli816.a) are ports of this file, routine for routine: keep them in step.
//
// Layout (Beneath Apple ProDOS): blocks 0-1 boot code, 2-5 the volume directory, then the
// volume bitmap (a set bit = a free block, bit 7 of byte 0 = block 0). A directory block is
// prev.w, next.w, then 13 entries of 39 bytes; the first entry of a directory's key block is
// its header. Files are seedlings (one data block), saplings (an index block of up to 256
// data blocks) or trees (a master index of up to 128 index blocks); an index block has the
// low bytes of its pointers in its first half and the high bytes in its second.

#include <string.h>
#include "prodos.h"

// ---------------------------------------------------------------- state

typedef struct {
	uint8_t used;			// 1 if this FCB is open
	uint8_t dev;			// the device
	uint8_t storage;		// storage type (may grow while open)
	uint8_t access;
	uint8_t nl_mask, nl_char;	// NEWLINE: mask (0 = off) and character
	uint8_t dirty;			// bit 0: data buffer, bit 1: index buffer, bit 2: entry
	uint16_t key;			// key block
	uint16_t blocks_used;
	uint16_t dirblock;		// the directory block holding the entry,
	uint8_t entno;			// and its number in it (1-13)
	uint32_t eof, mark;
	uint8_t *iobuf;			// 1024 bytes: +0 the data block, +512 the index block
	uint32_t datafb;		// the file block in the data buffer ($FFFFFFFF = none)
	uint16_t datablk;		// its disk block (0 = sparse, not allocated yet)
	uint16_t idxblk;		// the index block in the index buffer (0 = none)
} fcb_t;

static pd_blockio_t g_io;
static uint16_t (*g_date)(void);
static uint16_t (*g_time)(void);
static uint8_t g_prefix[PD_MAXPATH + 2];	// counted: "/VOL/DIR/" or empty
static fcb_t g_fcb[PD_MAXFILES];
static uint8_t g_blk[PD_BLOCK];			// directory and general work block
static uint8_t g_blk2[PD_BLOCK];		// second work block (bitmap, master index)
static uint8_t g_vblk[PD_BLOCK];		// the volume directory key block (volinfo)
static uint8_t g_path[PD_MAXPATH + 2];		// the full path being worked on (counted)

// the result of looking a path up
typedef struct {
	uint8_t dev;
	uint8_t isvol;			// the path names the volume itself
	uint16_t dirkey;		// the key block of the directory holding the entry
	uint16_t block;			// the block holding the entry (or a free slot: 0 = none)
	uint8_t entno;			// its number in that block
	uint8_t ent[PD_ENTLEN];		// a copy of the entry
	uint8_t name[16];		// the last name in the path (counted)
} look_t;

static uint16_t no_date(void) { return 0; }

void pd_init(pd_blockio_t a_io)
{
	g_io = a_io;
	g_date = no_date;
	g_time = no_date;
	g_prefix[0] = 0;
	memset(g_fcb, 0, sizeof(g_fcb));
}

void pd_set_clock(uint16_t (*a_date)(void), uint16_t (*a_time)(void))
{
	g_date = a_date;
	g_time = a_time;
}

uint16_t pd_date(int a_year, int a_month, int a_day)
{
	return ((a_year % 100) << 9) | (a_month << 5) | a_day;
}

uint16_t pd_time(int a_hour, int a_minute)
{
	return (a_hour << 8) | a_minute;
}

// ---------------------------------------------------------------- little helpers

static uint16_t rd16(const uint8_t *a_p) { return a_p[0] | (a_p[1] << 8); }
static uint32_t rd24(const uint8_t *a_p) { return a_p[0] | (a_p[1] << 8) | (a_p[2] << 16); }
static void wr16(uint8_t *a_p, uint16_t a_v) { a_p[0] = a_v; a_p[1] = a_v >> 8; }
static void wr24(uint8_t *a_p, uint32_t a_v) { a_p[0] = a_v; a_p[1] = a_v >> 8; a_p[2] = a_v >> 16; }

static int rdblk(int a_dev, uint16_t a_block, uint8_t *a_buf) { return g_io(a_dev, a_block, a_buf, 0); }
static int wrblk(int a_dev, uint16_t a_block, uint8_t *a_buf) { return g_io(a_dev, a_block, a_buf, 1); }

// the entry a_entno (1-13) in a directory block
static uint8_t *entry(uint8_t *a_blk, int a_entno) { return a_blk + 4 + (a_entno - 1) * PD_ENTLEN; }

// is the counted name valid (1-15 characters, a letter, then letters, digits and dots)?
static int goodname(const uint8_t *a_name)
{
	if ((a_name[0] < 1) || (a_name[0] > 15))
		return 0;
	for (int i = 1; i <= a_name[0]; ++i) {
		uint8_t c = a_name[i];
		if ((c >= 'A') && (c <= 'Z'))
			continue;
		if ((i > 1) && (((c >= '0') && (c <= '9')) || (c == '.')))
			continue;
		return 0;
	}
	return 1;
}

// does the entry (storage/length byte, then the name) have the counted name a_name?
static int samename(const uint8_t *a_ent, const uint8_t *a_name)
{
	if ((a_ent[0] & 0x0f) != a_name[0])
		return 0;
	return memcmp(a_ent + 1, a_name + 1, a_name[0]) == 0;
}

// the time stamp for "now" into 4 bytes (date, time)
static void stamp(uint8_t *a_p)
{
	wr16(a_p, g_date());
	wr16(a_p + 2, g_time());
}

// ---------------------------------------------------------------- paths

// make g_path the full path for a_path: the prefix in front of a partial path, upper case.
// Checks every name. E_BADPATH if it's no good
static int fullpath(const uint8_t *a_path)
{
	int n = a_path[0], len = 0;
	if (n == 0)
		return E_BADPATH;
	if (a_path[1] != '/') {
		if (g_prefix[0] == 0)
			return E_BADPATH;
		memcpy(g_path + 1, g_prefix + 1, g_prefix[0]);
		len = g_prefix[0];
	}
	if (len + n > PD_MAXPATH)
		return E_BADPATH;
	for (int i = 1; i <= n; ++i) {
		uint8_t c = a_path[i] & 0x7f;
		if ((c >= 'a') && (c <= 'z'))
			c -= 0x20;
		g_path[++len] = c;
	}
	if ((len > 1) && (g_path[len] == '/'))
		--len;				// a final / is allowed
	g_path[0] = len;
	// check the names: /NAME/NAME...
	int i = 1;
	while (i <= len) {
		if (g_path[i] != '/')
			return E_BADPATH;
		uint8_t name[16];
		int k = 0;
		++i;
		while ((i <= len) && (g_path[i] != '/')) {
			if (k == 15)
				return E_BADPATH;
			name[++k] = g_path[i++];
		}
		name[0] = k;
		if (!goodname(name))
			return E_BADPATH;
	}
	return E_NONE;
}

// take the next name of g_path from position *a_pos (at a '/') into a_name. 0 at the end
static int nextname(int *a_pos, uint8_t *a_name)
{
	int i = *a_pos, k = 0;
	if (i > g_path[0])
		return 0;
	++i;					// the '/'
	while ((i <= g_path[0]) && (g_path[i] != '/'))
		a_name[++k] = g_path[i++];
	a_name[0] = k;
	*a_pos = i;
	return 1;
}

// is the volume directory key block in a_blk a ProDOS one?
static int isvolhdr(const uint8_t *a_blk)
{
	const uint8_t *h = entry((uint8_t *)a_blk, 1);
	return (rd16(a_blk) == 0) && ((h[0] >> 4) == ST_VOLHDR) && ((h[0] & 0x0f) != 0) &&
		(h[0x1f] == PD_ENTLEN) && (h[0x20] == PD_ENTPB);
}

// the device with the volume named a_name (counted): -1 = none. Reads block 2 into g_blk
static int findvol(const uint8_t *a_name)
{
	for (int d = 0; d < PD_DEVICES; ++d) {
		if (rdblk(d, 2, g_blk) != 0)
			continue;
		if (isvolhdr(g_blk) && samename(entry(g_blk, 1), a_name))
			return d;
	}
	return -1;
}

// can a directory's chain go to block a_b? (not a boot block, not past the end, not the
// bitmap)
static int dirblk_ok(uint16_t a_b, uint16_t a_bm, uint16_t a_total)
{
	return (a_b >= 2) && (a_b < a_total) &&
		!((a_b >= a_bm) && (a_b < a_bm + (a_total + 4095) / 4096));
}

// read block a_b of a directory's chain, which comes after a_prev (0: the key block), into
// g_blk. E_BADBLK for a damaged chain: a block that can't be a directory's, or one whose
// previous pointer isn't a_prev (so a chain that loops back is caught at once)
static int dirread(int a_dev, uint16_t a_b, uint16_t a_prev, uint16_t a_bm, uint16_t a_total)
{
	if (!dirblk_ok(a_b, a_bm, a_total))
		return E_BADBLK;
	int err = rdblk(a_dev, a_b, g_blk);
	if (err)
		return err;
	return (rd16(g_blk) == a_prev) ? E_NONE : E_BADBLK;
}

// look g_path up. On E_NONE the entry was found (or the path is the volume: isvol). On
// E_FILENF the last name isn't there, but its directory is: dirkey, name, and block/entno
// is the first free slot (block 0 if the directory has none)
static int lookup(look_t *a_r)
{
	uint8_t name[16];
	int pos = 1;
	memset(a_r, 0, sizeof(*a_r));
	nextname(&pos, name);
	int d = findvol(name);
	if (d < 0)
		return E_VOLNF;
	a_r->dev = d;
	a_r->dirkey = 2;
	memcpy(a_r->name, name, 16);
	uint16_t bm = rd16(entry(g_blk, 1) + 0x23), total = rd16(entry(g_blk, 1) + 0x25);
	if (!nextname(&pos, name)) {
		a_r->isvol = 1;
		memcpy(a_r->ent, entry(g_blk, 1), PD_ENTLEN);
		return E_NONE;
	}
	for (;;) {
		memcpy(a_r->name, name, 16);
		// search the directory a_r->dirkey for name
		uint16_t b = a_r->dirkey, prev = 0;
		int e = 2, found = 0;
		a_r->block = 0;
		while (b != 0) {
			int err = dirread(d, b, prev, bm, total);
			if (err)
				return err;
			for (; e <= PD_ENTPB; ++e) {
				uint8_t *p = entry(g_blk, e);
				if ((p[0] >> 4) == ST_DELETED) {
					if (a_r->block == 0) {
						a_r->block = b;
						a_r->entno = e;
					}
					continue;
				}
				if (samename(p, name)) {
					a_r->block = b;
					a_r->entno = e;
					memcpy(a_r->ent, p, PD_ENTLEN);
					found = 1;
					break;
				}
			}
			if (found)
				break;
			prev = b;
			b = rd16(g_blk + 2);
			e = 1;
		}
		int more = nextname(&pos, name);
		if (!found)
			return more ? E_PATHNF : E_FILENF;
		if (!more)
			return E_NONE;
		if ((a_r->ent[0] >> 4) != ST_DIR)
			return E_PATHNF;	// a file in the middle of the path
		a_r->dirkey = rd16(a_r->ent + 0x11);
	}
}

// is the entry at device a_dev, block a_block, number a_entno open? (E_OPEN if so)
static int isopen(int a_dev, uint16_t a_block, uint8_t a_entno)
{
	for (int i = 0; i < PD_MAXFILES; ++i)
		if (g_fcb[i].used && (g_fcb[i].dev == a_dev) && (g_fcb[i].dirblock == a_block) &&
			(g_fcb[i].entno == a_entno))
			return E_OPEN;
	return E_NONE;
}

// ---------------------------------------------------------------- the bitmap

// the volume's bitmap block and size: reads block 2 into g_vblk (its own buffer: the
// bitmap is worked on while g_blk holds a directory or an index block)
static int volinfo(int a_dev, uint16_t *a_bitmap, uint16_t *a_total)
{
	int err = rdblk(a_dev, 2, g_vblk);
	if (err)
		return err;
	if (!isvolhdr(g_vblk))
		return E_NOTPRODOS;
	*a_bitmap = rd16(entry(g_vblk, 1) + 0x23);
	*a_total = rd16(entry(g_vblk, 1) + 0x25);
	return E_NONE;
}

// allocate a block (zeroed on the disk) -> *a_block. E_DISKFULL if there's none,
// E_BADBLK if the bitmap says a block past the end of the volume, a boot block, a volume
// directory block (2-5) or a bitmap block is free (so it never hands out block 0, which
// means "none" in an index)
static int alloc(int a_dev, uint16_t *a_block)
{
	uint16_t bm, total;
	int err = volinfo(a_dev, &bm, &total);
	if (err)
		return err;
	for (uint32_t base = 0; base < total; base += 4096) {
		err = rdblk(a_dev, bm + base / 4096, g_blk2);
		if (err)
			return err;
		for (int i = 0; i < 512; ++i) {
			if (g_blk2[i] == 0)
				continue;
			int bit = 0;
			while (!(g_blk2[i] & (0x80 >> bit)))
				++bit;
			uint32_t b = base + i * 8 + bit;
			if ((b >= total) || (b < 6) || ((b >= bm) && (b < bm + (total + 4095) / 4096)))
				return E_BADBLK;	// a free bit past the end, or for a boot, volume
						// directory or bitmap block: a damaged bitmap
			g_blk2[i] &= ~(0x80 >> bit);
			err = wrblk(a_dev, bm + base / 4096, g_blk2);
			if (err)
				return err;
			memset(g_blk2, 0, PD_BLOCK);
			err = wrblk(a_dev, b, g_blk2);
			if (err)
				return err;
			*a_block = b;
			return E_NONE;
		}
	}
	return E_DISKFULL;
}

// free a block (0 is ignored: a sparse pointer). E_BADBLK (a damaged volume) for a block
// past the end of the volume, or one of the boot blocks, the volume directory (2-5) or
// the bitmap
static int release(int a_dev, uint16_t a_block)
{
	uint16_t bm, total;
	if (a_block == 0)
		return E_NONE;
	int err = volinfo(a_dev, &bm, &total);
	if (err)
		return err;
	if ((a_block >= total) || (a_block < 6) ||
		((a_block >= bm) && (a_block < bm + (total + 4095) / 4096)))
		return E_BADBLK;
	err = rdblk(a_dev, bm + a_block / 4096, g_blk2);
	if (err)
		return err;
	g_blk2[(a_block % 4096) / 8] |= 0x80 >> (a_block % 8);
	return wrblk(a_dev, bm + a_block / 4096, g_blk2);
}

// the number of free blocks -> *a_free
static int freecount(int a_dev, uint16_t *a_free)
{
	uint16_t bm, total;
	int err = volinfo(a_dev, &bm, &total);
	if (err)
		return err;
	uint32_t n = 0;
	for (uint32_t base = 0; base < total; base += 4096) {
		err = rdblk(a_dev, bm + base / 4096, g_blk2);
		if (err)
			return err;
		for (int i = 0; i < 4096 && base + i < total; ++i)
			if (g_blk2[i / 8] & (0x80 >> (i % 8)))
				++n;
	}
	*a_free = n;
	return E_NONE;
}

// ---------------------------------------------------------------- directories

// the directory header's file count (+a_delta). Reads the key block into g_blk
static int dircount(int a_dev, uint16_t a_key, int a_delta)
{
	int err = rdblk(a_dev, a_key, g_blk);
	if (err)
		return err;
	uint8_t *h = entry(g_blk, 1);
	wr16(h + 0x21, rd16(h + 0x21) + a_delta);
	return wrblk(a_dev, a_key, g_blk);
}

// a free entry slot in directory a_r->dirkey, adding a block to it if it's full (not the
// volume directory). -> a_r->block/entno
static int freeslot(look_t *a_r)
{
	if (a_r->block != 0)
		return E_NONE;
	if (a_r->dirkey == 2)
		return E_VOLFULL;
	// the last block of the directory
	uint16_t last = a_r->dirkey, prev = 0, nb, bm, total;
	int err;
	if ((err = volinfo(a_r->dev, &bm, &total)) != 0)
		return err;
	for (;;) {
		if ((err = dirread(a_r->dev, last, prev, bm, total)) != 0)
			return err;
		if (rd16(g_blk + 2) == 0)
			break;
		prev = last;
		last = rd16(g_blk + 2);
	}
	if ((err = alloc(a_r->dev, &nb)) != 0)
		return err;
	if ((err = rdblk(a_r->dev, last, g_blk)) != 0)
		return err;
	wr16(g_blk + 2, nb);
	if ((err = wrblk(a_r->dev, last, g_blk)) != 0)
		return err;
	memset(g_blk, 0, PD_BLOCK);
	wr16(g_blk, last);
	if ((err = wrblk(a_r->dev, nb, g_blk)) != 0)
		return err;
	// the directory grew: its entry in its parent (the header says where)
	if ((err = rdblk(a_r->dev, a_r->dirkey, g_blk)) != 0)
		return err;
	uint8_t *h = entry(g_blk, 1);
	uint16_t pblock = rd16(h + 0x23);
	uint8_t pent = h[0x25];
	if (!dirblk_ok(pblock, bm, total) || (pent < 1) || (pent > PD_ENTPB))
		return E_BADBLK;		// (where the header says its entry is)
	if ((err = rdblk(a_r->dev, pblock, g_blk)) != 0)
		return err;
	uint8_t *p = entry(g_blk, pent);
	wr16(p + 0x13, rd16(p + 0x13) + 1);
	wr24(p + 0x15, rd24(p + 0x15) + PD_BLOCK);
	if ((err = wrblk(a_r->dev, pblock, g_blk)) != 0)
		return err;
	a_r->block = nb;
	a_r->entno = 1;
	return E_NONE;
}

// ---------------------------------------------------------------- CREATE, DESTROY, RENAME

int pd_create(const uint8_t *a_path, uint8_t a_access, uint8_t a_type, uint16_t a_aux,
	uint8_t a_storage, uint16_t a_cdate, uint16_t a_ctime)
{
	look_t r;
	int err = fullpath(a_path);
	if (err)
		return err;
	err = lookup(&r);
	if (err == E_NONE)
		return E_DUPNAME;		// (the volume itself too)
	if (err != E_FILENF)
		return err;
	if ((a_storage != ST_SEED) && (a_storage != ST_DIR))
		return E_BADSTYPE;
	if ((err = freeslot(&r)) != 0)
		return err;
	uint16_t key;
	if ((err = alloc(r.dev, &key)) != 0)
		return err;
	uint8_t when[4];
	if (a_cdate == 0) {
		stamp(when);
	} else {
		wr16(when, a_cdate);
		wr16(when + 2, a_ctime);
	}
	if (a_storage == ST_DIR) {
		// the new directory's key block: its header
		memset(g_blk, 0, PD_BLOCK);
		uint8_t *h = entry(g_blk, 1);
		h[0] = (ST_SUBHDR << 4) | r.name[0];
		memcpy(h + 1, r.name + 1, r.name[0]);
		h[0x10] = 0x75;
		memcpy(h + 0x18, when, 4);
		h[0x1e] = AC_DEFAULT;
		h[0x1f] = PD_ENTLEN;
		h[0x20] = PD_ENTPB;
		wr16(h + 0x23, r.block);
		h[0x25] = r.entno;
		h[0x26] = PD_ENTLEN;
		if ((err = wrblk(r.dev, key, g_blk)) != 0)
			return err;
	}
	// the entry
	if ((err = rdblk(r.dev, r.block, g_blk)) != 0)
		return err;
	uint8_t *p = entry(g_blk, r.entno);
	memset(p, 0, PD_ENTLEN);
	p[0] = (a_storage << 4) | r.name[0];
	memcpy(p + 1, r.name + 1, r.name[0]);
	p[0x10] = (a_storage == ST_DIR) ? 0x0f : a_type;
	wr16(p + 0x11, key);
	wr16(p + 0x13, 1);
	wr24(p + 0x15, (a_storage == ST_DIR) ? PD_BLOCK : 0);
	memcpy(p + 0x18, when, 4);
	p[0x1e] = a_access;
	wr16(p + 0x1f, a_aux);
	memcpy(p + 0x21, when, 4);
	wr16(p + 0x25, r.dirkey);
	if ((err = wrblk(r.dev, r.block, g_blk)) != 0)
		return err;
	return dircount(r.dev, r.dirkey, 1);
}

// free every block of a file (or directory) whose entry is a_ent
static int freefile(int a_dev, const uint8_t *a_ent)
{
	int st = a_ent[0] >> 4, err;
	uint16_t key = rd16(a_ent + 0x11), bm, total;
	if ((err = volinfo(a_dev, &bm, &total)) != 0)
		return err;
	if (st == ST_DIR) {
		uint16_t prev = 0;
		while (key != 0) {
			if ((err = dirread(a_dev, key, prev, bm, total)) != 0)
				return err;
			uint16_t next = rd16(g_blk + 2);
			if ((err = release(a_dev, key)) != 0)
				return err;
			prev = key;
			key = next;
		}
		return E_NONE;
	}
	if (st == ST_SEED)
		return release(a_dev, key);
	// sapling or tree: the index blocks (just the one for a sapling)
	uint8_t master[PD_BLOCK];
	int nidx = 1;
	if (key >= total)
		return E_BADBLK;
	if (st == ST_TREE) {
		if ((err = rdblk(a_dev, key, master)) != 0)
			return err;
		nidx = 128;
	}
	for (int i = 0; i < nidx; ++i) {
		uint16_t ib = (st == ST_TREE) ? (master[i] | (master[256 + i] << 8)) : key;
		if (ib == 0)
			continue;
		if (ib >= total)
			return E_BADBLK;
		if ((err = rdblk(a_dev, ib, g_blk)) != 0)
			return err;
		for (int j = 0; j < 256; ++j)
			if ((err = release(a_dev, g_blk[j] | (g_blk[256 + j] << 8))) != 0)
				return err;
		if ((err = release(a_dev, ib)) != 0)
			return err;
	}
	return (st == ST_TREE) ? release(a_dev, key) : E_NONE;
}

int pd_destroy(const uint8_t *a_path)
{
	look_t r;
	int err = fullpath(a_path);
	if (err == E_NONE)
		err = lookup(&r);
	if (err)
		return err;
	if (r.isvol || !(r.ent[0x1e] & AC_DESTROY))
		return E_ACCESS;
	if ((err = isopen(r.dev, r.block, r.entno)) != 0)
		return err;
	int st = r.ent[0] >> 4;
	if (st == ST_DIR) {
		if ((err = rdblk(r.dev, rd16(r.ent + 0x11), g_blk)) != 0)
			return err;
		if (rd16(entry(g_blk, 1) + 0x21) != 0)
			return E_ACCESS;		// not empty
	} else if ((st < ST_SEED) || (st > ST_TREE))
		return E_BADSTYPE;
	if ((err = freefile(r.dev, r.ent)) != 0)
		return err;
	if ((err = rdblk(r.dev, r.block, g_blk)) != 0)
		return err;
	entry(g_blk, r.entno)[0] = 0;
	if ((err = wrblk(r.dev, r.block, g_blk)) != 0)
		return err;
	return dircount(r.dev, r.dirkey, -1);
}

int pd_rename(const uint8_t *a_path, const uint8_t *a_newpath)
{
	look_t r, n;
	uint8_t old[PD_MAXPATH + 2];
	int err = fullpath(a_path);
	if (err)
		return err;
	memcpy(old, g_path, sizeof(old));
	if ((err = fullpath(a_newpath)) != 0)
		return err;
	// the same directory: everything up to the last '/' must match
	int lo = old[0], ln = g_path[0];
	while (old[lo] != '/')
		--lo;
	while (g_path[ln] != '/')
		--ln;
	if ((lo != ln) || memcmp(old + 1, g_path + 1, lo))
		return E_BADPATH;
	err = lookup(&n);
	if (err == E_NONE)
		return E_DUPNAME;
	if ((err != E_FILENF) && !((lo == 1) && (err == E_VOLNF)))
		return err;
	uint8_t newname[16];
	memcpy(newname, g_path + ln, g_path[0] - ln + 1);
	newname[0] = g_path[0] - ln;
	memcpy(g_path, old, sizeof(old));
	if ((err = lookup(&r)) != 0)
		return err;
	if (r.isvol) {
		// the volume's name. If the prefix is on this volume, it gets the new name (E_BADPATH
		// if that would make it too long)
		int on = old[0] - 1, inpfx = 0, plen = 0;
		if ((g_prefix[0] >= on + 2) && (memcmp(g_prefix + 1, old + 1, on + 1) == 0) &&
			(g_prefix[on + 2] == '/')) {
			inpfx = 1;
			plen = g_prefix[0] - on + newname[0];
			if (plen > PD_MAXPATH)
				return E_BADPATH;
		}
		if ((err = rdblk(r.dev, 2, g_blk)) != 0)
			return err;
		uint8_t *h = entry(g_blk, 1);
		memset(h + 1, 0, 15);
		h[0] = (ST_VOLHDR << 4) | newname[0];
		memcpy(h + 1, newname + 1, newname[0]);
		if ((err = wrblk(r.dev, 2, g_blk)) != 0)
			return err;
		if (inpfx) {
			memmove(g_prefix + 2 + newname[0], g_prefix + 2 + on, g_prefix[0] - on - 1);
			memcpy(g_prefix + 2, newname + 1, newname[0]);
			g_prefix[0] = plen;
		}
		return E_NONE;
	}
	if (!(r.ent[0x1e] & AC_RENAME))
		return E_ACCESS;
	if ((err = isopen(r.dev, r.block, r.entno)) != 0)
		return err;
	if ((err = rdblk(r.dev, r.block, g_blk)) != 0)
		return err;
	uint8_t *p = entry(g_blk, r.entno);
	memset(p + 1, 0, 15);
	p[0] = (p[0] & 0xf0) | newname[0];
	memcpy(p + 1, newname + 1, newname[0]);
	if ((err = wrblk(r.dev, r.block, g_blk)) != 0)
		return err;
	if ((r.ent[0] >> 4) == ST_DIR) {
		// a directory's header carries its name too
		uint16_t key = rd16(r.ent + 0x11);
		if ((err = rdblk(r.dev, key, g_blk)) != 0)
			return err;
		uint8_t *h = entry(g_blk, 1);
		memset(h + 1, 0, 15);
		h[0] = (ST_SUBHDR << 4) | newname[0];
		memcpy(h + 1, newname + 1, newname[0]);
		return wrblk(r.dev, key, g_blk);
	}
	return E_NONE;
}

// ---------------------------------------------------------------- file info

int pd_get_file_info(const uint8_t *a_path, pd_info_t *a_info)
{
	look_t r;
	int err = fullpath(a_path);
	if (err == E_NONE)
		err = lookup(&r);
	if (err)
		return err;
	memset(a_info, 0, sizeof(*a_info));
	a_info->access = r.ent[0x1e];
	a_info->storage_type = r.ent[0] >> 4;
	if (r.isvol) {
		// the volume: aux = its size, blocks used = what's in use
		uint16_t total = rd16(r.ent + 0x25), nfree;
		if ((err = freecount(r.dev, &nfree)) != 0)
			return err;
		a_info->file_type = 0x0f;
		a_info->aux_type = total;
		a_info->blocks_used = total - nfree;
		a_info->create_date = rd16(r.ent + 0x18);
		a_info->create_time = rd16(r.ent + 0x1a);
		return E_NONE;
	}
	a_info->file_type = r.ent[0x10];
	a_info->aux_type = rd16(r.ent + 0x1f);
	a_info->blocks_used = rd16(r.ent + 0x13);
	a_info->create_date = rd16(r.ent + 0x18);
	a_info->create_time = rd16(r.ent + 0x1a);
	a_info->mod_date = rd16(r.ent + 0x21);
	a_info->mod_time = rd16(r.ent + 0x23);
	return E_NONE;
}

int pd_set_file_info(const uint8_t *a_path, const pd_info_t *a_info)
{
	look_t r;
	int err = fullpath(a_path);
	if (err == E_NONE)
		err = lookup(&r);
	if (err)
		return err;
	if (r.isvol) {
		if ((err = rdblk(r.dev, 2, g_blk)) != 0)
			return err;
		entry(g_blk, 1)[0x1e] = a_info->access;
		return wrblk(r.dev, 2, g_blk);
	}
	if ((err = rdblk(r.dev, r.block, g_blk)) != 0)
		return err;
	uint8_t *p = entry(g_blk, r.entno);
	p[0x1e] = a_info->access;
	p[0x10] = a_info->file_type;
	wr16(p + 0x1f, a_info->aux_type);
	if (a_info->mod_date == 0) {
		stamp(p + 0x21);
	} else {
		wr16(p + 0x21, a_info->mod_date);
		wr16(p + 0x23, a_info->mod_time);
	}
	return wrblk(r.dev, r.block, g_blk);
}

// ---------------------------------------------------------------- ON_LINE, prefix

int pd_on_line(uint8_t a_unit, uint8_t *a_buf)
{
	if (a_unit > PD_DEVICES)
		return E_NODEV;
	int first = 0, last = PD_DEVICES - 1;
	if (a_unit != 0)
		first = last = a_unit - 1;
	uint8_t *o = a_buf;
	for (int d = first; d <= last; ++d) {
		int err = rdblk(d, 2, g_blk);
		memset(o, 0, 16);
		o[0] = d << 4;
		if (err == E_NONE && !isvolhdr(g_blk))
			err = E_NOTPRODOS;
		if (err) {
			if (a_unit == 0) {
				if (err == E_NODEV)
					continue;	// no volume file: nothing to say
				o[1] = err;
			} else {
				return err;
			}
		} else {
			uint8_t *h = entry(g_blk, 1);
			o[0] |= h[0] & 0x0f;
			memcpy(o + 1, h + 1, h[0] & 0x0f);
		}
		o += 16;
	}
	if (a_unit == 0) {
		o[0] = 0;			// the end: a record with bytes 0 and 1 both 0 (a
		o[1] = 0;			// device 0 error record has its error in byte 1)
	}
	return E_NONE;
}

int pd_set_prefix(const uint8_t *a_path)
{
	look_t r;
	if (a_path[0] == 0) {
		g_prefix[0] = 0;
		return E_NONE;
	}
	int err = fullpath(a_path);
	if ((err == E_NONE) && (g_path[0] + 1 > PD_MAXPATH))
		err = E_BADPATH;		// (with its final '/', too long)
	if (err == E_NONE)
		err = lookup(&r);
	if (err)
		return err;
	if (!r.isvol && ((r.ent[0] >> 4) != ST_DIR))
		return E_BADSTYPE;
	memcpy(g_prefix, g_path, g_path[0] + 1);
	g_prefix[++g_prefix[0]] = '/';
	return E_NONE;
}

int pd_boot_prefix(void)
{
	g_prefix[0] = 0;
	for (int d = 0; d < PD_DEVICES; ++d) {
		if ((rdblk(d, 2, g_blk) != 0) || !isvolhdr(g_blk))
			continue;
		uint8_t *h = entry(g_blk, 1);
		int n = h[0] & 0x0f;
		g_prefix[0] = n + 2;
		g_prefix[1] = '/';
		memcpy(g_prefix + 2, h + 1, n);
		g_prefix[n + 2] = '/';
		break;
	}
	return E_NONE;
}

int pd_get_prefix(uint8_t *a_buf)
{
	memcpy(a_buf, g_prefix, g_prefix[0] + 1);
	return E_NONE;
}

// ---------------------------------------------------------------- open files

static fcb_t *getfcb(uint8_t a_ref)
{
	if ((a_ref < 1) || (a_ref > PD_MAXFILES) || !g_fcb[a_ref - 1].used)
		return NULL;
	return &g_fcb[a_ref - 1];
}

int pd_open(const uint8_t *a_path, uint8_t *a_iobuf, uint8_t *a_ref)
{
	look_t r;
	int err = fullpath(a_path);
	if (err == E_NONE)
		err = lookup(&r);
	if (err)
		return err;
	int st = r.ent[0] >> 4;
	if (r.isvol) {
		st = ST_DIR;			// the volume directory: read like a directory
		r.block = 0;
		r.entno = 0;
	} else if ((st != ST_SEED) && (st != ST_SAPLING) && (st != ST_TREE) && (st != ST_DIR))
		return E_BADSTYPE;
	if ((err = isopen(r.dev, r.block, r.entno)) != 0)
		return err;
	int i = 0;
	while ((i < PD_MAXFILES) && g_fcb[i].used)
		++i;
	if (i == PD_MAXFILES)
		return E_FCBFULL;
	fcb_t *f = &g_fcb[i];
	memset(f, 0, sizeof(*f));
	f->used = 1;
	f->dev = r.dev;
	f->storage = st;
	f->access = r.ent[0x1e];
	f->dirblock = r.block;
	f->entno = r.entno;
	if (r.isvol) {
		f->key = 2;
		f->eof = 4 * PD_BLOCK;
		f->access = AC_READ;
	} else {
		f->key = rd16(r.ent + 0x11);
		f->blocks_used = rd16(r.ent + 0x13);
		f->eof = rd24(r.ent + 0x15);
		if (st == ST_DIR)
			f->access &= ~AC_WRITE;	// directories are read only
	}
	f->iobuf = a_iobuf;
	f->datafb = 0xffffffff;
	*a_ref = i + 1;
	return E_NONE;
}

int pd_newline(uint8_t a_ref, uint8_t a_mask, uint8_t a_char)
{
	fcb_t *f = getfcb(a_ref);
	if (!f)
		return E_BADREF;
	f->nl_mask = a_mask;
	f->nl_char = a_char;
	return E_NONE;
}

// write the FCB's buffers and its directory entry back if they've changed
static int flushfcb(fcb_t *a_f)
{
	int err;
	if ((a_f->dirty & 1) && a_f->datablk) {
		if ((err = wrblk(a_f->dev, a_f->datablk, a_f->iobuf)) != 0)
			return err;
	}
	a_f->dirty &= ~1;
	if ((a_f->dirty & 2) && a_f->idxblk) {
		if ((err = wrblk(a_f->dev, a_f->idxblk, a_f->iobuf + PD_BLOCK)) != 0)
			return err;
	}
	a_f->dirty &= ~2;
	if (a_f->dirty & 4) {
		if ((err = rdblk(a_f->dev, a_f->dirblock, g_blk)) != 0)
			return err;
		uint8_t *p = entry(g_blk, a_f->entno);
		p[0] = (a_f->storage << 4) | (p[0] & 0x0f);
		wr16(p + 0x11, a_f->key);
		wr16(p + 0x13, a_f->blocks_used);
		wr24(p + 0x15, a_f->eof);
		stamp(p + 0x21);
		if ((err = wrblk(a_f->dev, a_f->dirblock, g_blk)) != 0)
			return err;
	}
	a_f->dirty &= ~4;
	return E_NONE;
}

// load index block a_ib into the FCB's index buffer (writing the old one back first)
static int loadidx(fcb_t *a_f, uint16_t a_ib)
{
	int err;
	if (a_f->idxblk == a_ib)
		return E_NONE;
	if ((a_f->dirty & 2) && a_f->idxblk) {
		if ((err = wrblk(a_f->dev, a_f->idxblk, a_f->iobuf + PD_BLOCK)) != 0)
			return err;
	}
	a_f->dirty &= ~2;
	if ((err = rdblk(a_f->dev, a_ib, a_f->iobuf + PD_BLOCK)) != 0)
		return err;
	a_f->idxblk = a_ib;
	return E_NONE;
}

// a new zeroed block for a file -> *a_b (counted in its blocks used)
static int fileblock(fcb_t *a_f, uint16_t *a_b)
{
	int err = alloc(a_f->dev, a_b);
	if (err)
		return err;
	++a_f->blocks_used;
	a_f->dirty |= 4;
	return E_NONE;
}

// the disk block of file block a_fb -> *a_b (0 = sparse). a_alloc: allocate it (and any
// index blocks, growing the file's storage type) if it isn't there. A block number past
// the end of the volume (in the entry or an index block) is E_BADBLK
static int mapblock(fcb_t *a_f, uint32_t a_fb, int a_alloc, uint16_t *a_b)
{
	int err;
	uint16_t nb, bm, total;
	*a_b = 0;
	if ((err = volinfo(a_f->dev, &bm, &total)) != 0)
		return err;
	if ((a_f->key == 0) || (a_f->key >= total))
		return E_BADBLK;
	if (a_f->storage == ST_DIR) {
		// a directory: follow the chain
		uint16_t b = a_f->key, prev = 0;
		if (!dirblk_ok(b, bm, total))
			return E_BADBLK;
		while (a_fb-- && b) {
			if ((err = dirread(a_f->dev, b, prev, bm, total)) != 0)
				return err;
			prev = b;
			b = rd16(g_blk + 2);
			if (b && !dirblk_ok(b, bm, total))
				return E_BADBLK;
		}
		*a_b = b;
		return E_NONE;
	}
	if (a_fb >= 128 * 256)
		return E_RANGE;
	if (a_f->storage == ST_SEED) {
		if (a_fb == 0) {
			*a_b = a_f->key;
			return E_NONE;
		}
		if (!a_alloc)
			return E_NONE;
		// becomes a sapling: an index block with the old block first
		if ((err = fileblock(a_f, &nb)) != 0)
			return err;
		if ((err = loadidx(a_f, nb)) != 0)
			return err;
		a_f->iobuf[PD_BLOCK] = a_f->key;
		a_f->iobuf[PD_BLOCK + 256] = a_f->key >> 8;
		a_f->dirty |= 2;
		a_f->key = nb;
		a_f->storage = ST_SAPLING;
	}
	uint16_t ib = a_f->key;
	if (a_f->storage == ST_SAPLING) {
		if (a_fb >= 256) {
			if (!a_alloc)
				return E_NONE;
			// becomes a tree: a master index with the old index block first
			if ((err = fileblock(a_f, &nb)) != 0)
				return err;
			if ((err = rdblk(a_f->dev, nb, g_blk2)) != 0)
				return err;
			g_blk2[0] = a_f->key;
			g_blk2[256] = a_f->key >> 8;
			if ((err = wrblk(a_f->dev, nb, g_blk2)) != 0)
				return err;
			a_f->key = nb;
			a_f->storage = ST_TREE;
		}
	}
	if (a_f->storage == ST_TREE) {
		int mi = a_fb >> 8;
		if ((err = rdblk(a_f->dev, a_f->key, g_blk2)) != 0)
			return err;
		ib = g_blk2[mi] | (g_blk2[256 + mi] << 8);
		if (ib >= total)
			return E_BADBLK;
		if (ib == 0) {
			if (!a_alloc)
				return E_NONE;
			if ((err = fileblock(a_f, &ib)) != 0)
				return err;
			if ((err = rdblk(a_f->dev, a_f->key, g_blk2)) != 0)
				return err;
			g_blk2[mi] = ib;
			g_blk2[256 + mi] = ib >> 8;
			if ((err = wrblk(a_f->dev, a_f->key, g_blk2)) != 0)
				return err;
		}
	}
	if ((err = loadidx(a_f, ib)) != 0)
		return err;
	int j = a_fb & 0xff;
	uint8_t *x = a_f->iobuf + PD_BLOCK;
	*a_b = x[j] | (x[256 + j] << 8);
	if (*a_b >= total)
		return E_BADBLK;
	if ((*a_b == 0) && a_alloc) {
		if ((err = fileblock(a_f, a_b)) != 0)
			return err;
		x[j] = *a_b;
		x[256 + j] = *a_b >> 8;
		a_f->dirty |= 2;
	}
	return E_NONE;
}

// get file block a_fb into the data buffer (a_alloc: allocated, for writing)
static int loaddata(fcb_t *a_f, uint32_t a_fb, int a_alloc)
{
	int err;
	if ((a_f->datafb == a_fb) && (a_f->datablk || !a_alloc))
		return E_NONE;
	if (a_f->datafb != a_fb) {
		if ((a_f->dirty & 1) && a_f->datablk) {
			if ((err = wrblk(a_f->dev, a_f->datablk, a_f->iobuf)) != 0)
				return err;
		}
		a_f->dirty &= ~1;
	}
	uint16_t b;
	if ((err = mapblock(a_f, a_fb, a_alloc, &b)) != 0)
		return err;
	if (a_f->datafb != a_fb) {
		if (b) {
			if ((err = rdblk(a_f->dev, b, a_f->iobuf)) != 0)
				return err;
		} else {
			memset(a_f->iobuf, 0, PD_BLOCK);
		}
	}
	a_f->datafb = a_fb;
	a_f->datablk = b;
	return E_NONE;
}

int pd_read(uint8_t a_ref, uint8_t *a_buf, uint16_t a_count, uint16_t *a_trans)
{
	fcb_t *f = getfcb(a_ref);
	*a_trans = 0;
	if (!f)
		return E_BADREF;
	if (!(f->access & AC_READ))
		return E_ACCESS;
	if (f->mark >= f->eof)
		return (a_count == 0) ? E_NONE : E_EOF;
	while (*a_trans < a_count && f->mark < f->eof) {
		int err = loaddata(f, f->mark / PD_BLOCK, 0);
		if (err)
			return err;
		uint8_t c = f->iobuf[f->mark % PD_BLOCK];
		a_buf[(*a_trans)++] = c;
		++f->mark;
		if (f->nl_mask && ((c & f->nl_mask) == f->nl_char))
			break;
	}
	return E_NONE;
}

int pd_write(uint8_t a_ref, const uint8_t *a_buf, uint16_t a_count, uint16_t *a_trans)
{
	fcb_t *f = getfcb(a_ref);
	*a_trans = 0;
	if (!f)
		return E_BADREF;
	if (!(f->access & AC_WRITE))
		return E_ACCESS;
	while (*a_trans < a_count) {
		if (f->mark >= 0xffffff)
			return E_RANGE;
		int err = loaddata(f, f->mark / PD_BLOCK, 1);
		if (err)
			return err;
		f->iobuf[f->mark % PD_BLOCK] = a_buf[(*a_trans)++];
		f->dirty |= 1;
		if (++f->mark > f->eof) {
			f->eof = f->mark;
			f->dirty |= 4;
		}
	}
	if (a_count)
		f->dirty |= 4;			// (the modification date)
	return E_NONE;
}

int pd_flush(uint8_t a_ref)
{
	if (a_ref == 0) {
		for (int i = 0; i < PD_MAXFILES; ++i)
			if (g_fcb[i].used) {
				int err = flushfcb(&g_fcb[i]);
				if (err)
					return err;
			}
		return E_NONE;
	}
	fcb_t *f = getfcb(a_ref);
	if (!f)
		return E_BADREF;
	return flushfcb(f);
}

int pd_close(uint8_t a_ref)
{
	int err = E_NONE;
	if (a_ref == 0) {
		for (int i = 0; i < PD_MAXFILES; ++i)
			if (g_fcb[i].used) {
				int e = flushfcb(&g_fcb[i]);
				if (e && !err)
					err = e;
				g_fcb[i].used = 0;
			}
		return err;
	}
	fcb_t *f = getfcb(a_ref);
	if (!f)
		return E_BADREF;
	err = flushfcb(f);
	f->used = 0;
	return err;
}

int pd_set_mark(uint8_t a_ref, uint32_t a_mark)
{
	fcb_t *f = getfcb(a_ref);
	if (!f)
		return E_BADREF;
	if (a_mark > f->eof)
		return E_RANGE;
	f->mark = a_mark;
	return E_NONE;
}

int pd_get_mark(uint8_t a_ref, uint32_t *a_mark)
{
	fcb_t *f = getfcb(a_ref);
	if (!f)
		return E_BADREF;
	*a_mark = f->mark;
	return E_NONE;
}

int pd_set_eof(uint8_t a_ref, uint32_t a_eof)
{
	fcb_t *f = getfcb(a_ref);
	if (!f)
		return E_BADREF;
	if (!(f->access & AC_WRITE))
		return E_ACCESS;
	if (a_eof > 0xffffff)
		return E_RANGE;
	if (a_eof < f->eof) {
		// free the data blocks wholly past the new end (block 0 always stays)
		int err = flushfcb(f);
		if (err)
			return err;
		uint32_t keep = (a_eof + PD_BLOCK - 1) / PD_BLOCK;
		if (keep == 0)
			keep = 1;
		uint32_t have = (f->eof + PD_BLOCK - 1) / PD_BLOCK;
		for (uint32_t fb = keep; fb < have; ++fb) {
			uint16_t b;
			if ((err = mapblock(f, fb, 0, &b)) != 0)
				return err;
			if (b == 0)
				continue;
			if ((err = release(f->dev, b)) != 0)
				return err;
			uint8_t *x = f->iobuf + PD_BLOCK;
			x[fb & 0xff] = 0;
			x[256 + (fb & 0xff)] = 0;
			f->dirty |= 2;
			--f->blocks_used;
		}
		if ((err = flushfcb(f)) != 0)
			return err;
		f->datafb = 0xffffffff;		// (the data buffer may hold a freed block)
		f->datablk = 0;
	}
	f->eof = a_eof;
	if (f->mark > a_eof)
		f->mark = a_eof;
	f->dirty |= 4;
	return E_NONE;
}

int pd_get_eof(uint8_t a_ref, uint32_t *a_eof)
{
	fcb_t *f = getfcb(a_ref);
	if (!f)
		return E_BADREF;
	*a_eof = f->eof;
	return E_NONE;
}

int pd_set_buf(uint8_t a_ref, uint8_t *a_iobuf)
{
	fcb_t *f = getfcb(a_ref);
	if (!f)
		return E_BADREF;
	memcpy(a_iobuf, f->iobuf, 2 * PD_BLOCK);
	f->iobuf = a_iobuf;
	return E_NONE;
}

int pd_get_buf(uint8_t a_ref, uint8_t **a_iobuf)
{
	fcb_t *f = getfcb(a_ref);
	if (!f)
		return E_BADREF;
	*a_iobuf = f->iobuf;
	return E_NONE;
}

// ---------------------------------------------------------------- formatting

int pd_format(int a_dev, const char *a_name)
{
	uint8_t name[16];
	int n = strlen(a_name), err;
	if (n > 15)
		return E_BADPATH;
	name[0] = n;
	for (int i = 0; i < n; ++i) {
		uint8_t c = a_name[i];
		name[i + 1] = ((c >= 'a') && (c <= 'z')) ? c - 0x20 : c;
	}
	if (!goodname(name))
		return E_BADPATH;
	uint16_t total = PD_VOLBLOCKS;
	uint16_t nbitmap = (total + 4095) / 4096;
	uint16_t first = 6 + nbitmap;		// the first free block
	// boot blocks
	memset(g_blk, 0, PD_BLOCK);
	if ((err = wrblk(a_dev, 0, g_blk)) || (err = wrblk(a_dev, 1, g_blk)))
		return err;
	// the volume directory: blocks 2-5
	for (int b = 2; b <= 5; ++b) {
		memset(g_blk, 0, PD_BLOCK);
		wr16(g_blk, (b == 2) ? 0 : b - 1);
		wr16(g_blk + 2, (b == 5) ? 0 : b + 1);
		if (b == 2) {
			uint8_t *h = entry(g_blk, 1);
			h[0] = (ST_VOLHDR << 4) | name[0];
			memcpy(h + 1, name + 1, name[0]);
			stamp(h + 0x18);
			h[0x1e] = AC_DEFAULT;
			h[0x1f] = PD_ENTLEN;
			h[0x20] = PD_ENTPB;
			wr16(h + 0x23, 6);
			wr16(h + 0x25, total);
		}
		if ((err = wrblk(a_dev, b, g_blk)) != 0)
			return err;
	}
	// the bitmap: blocks 0 to first-1 in use, the rest free
	for (int i = 0; i < nbitmap; ++i) {
		memset(g_blk, 0, PD_BLOCK);
		for (int k = 0; k < 4096; ++k) {
			uint32_t b = i * 4096 + k;
			if ((b >= first) && (b < total))
				g_blk[k / 8] |= 0x80 >> (k % 8);
		}
		if ((err = wrblk(a_dev, 6 + i, g_blk)) != 0)
			return err;
	}
	return E_NONE;
}
