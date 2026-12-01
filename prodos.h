// prodos.h - a ProDOS 8 file system: the reference for the MLI in the 68000 and 65816 ROMs
// (mli68.s, mli816.a: routine for routine the same logic) and the engine of filer.
//
// The calls follow the ProDOS 8 MLI (see docs/mli.md): pathnames are counted strings,
// errors are the ProDOS error numbers.

#ifndef PRODOS_H
#define PRODOS_H

#include <stdint.h>

#define PD_BLOCK	512
#define PD_VOLBLOCKS	65535		// a volume file: the largest ProDOS volume
#define PD_DEVICES	16
#define PD_MAXFILES	8		// open files
#define PD_MAXPATH	64
#define PD_ENTLEN	0x27		// directory entry length
#define PD_ENTPB	13		// entries per directory block

// errors (ProDOS 8)
#define E_NONE		0x00
#define E_BADCALL	0x01
#define E_IO		0x27
#define E_NODEV		0x28
#define E_WRPROT	0x2b
#define E_BADPATH	0x40
#define E_FCBFULL	0x42
#define E_BADREF	0x43
#define E_PATHNF	0x44
#define E_VOLNF		0x45
#define E_FILENF	0x46
#define E_DUPNAME	0x47
#define E_DISKFULL	0x48
#define E_VOLFULL	0x49
#define E_BADFMT	0x4a
#define E_BADSTYPE	0x4b
#define E_EOF		0x4c
#define E_RANGE		0x4d
#define E_ACCESS	0x4e
#define E_OPEN		0x50
#define E_DIRCOUNT	0x51
#define E_NOTPRODOS	0x52
#define E_BADPARAM	0x53
#define E_BADBLK	0x5a		// bit map disk address impossible (a damaged volume)

// storage types
#define ST_DELETED	0x0
#define ST_SEED		0x1
#define ST_SAPLING	0x2
#define ST_TREE		0x3
#define ST_DIR		0xd
#define ST_SUBHDR	0xe
#define ST_VOLHDR	0xf

// access bits
#define AC_DESTROY	0x80
#define AC_RENAME	0x40
#define AC_BACKUP	0x20
#define AC_WRITE	0x02
#define AC_READ		0x01
#define AC_DEFAULT	0xc3

// the block device: read or write block a_block of device a_dev, 0 or an error
typedef int (*pd_blockio_t)(int a_dev, uint16_t a_block, uint8_t *a_buf, int a_write);
void pd_init(pd_blockio_t a_io);
// the date and time to stamp files with: ProDOS date and time words (0 = no date)
void pd_set_clock(uint16_t (*a_date)(void), uint16_t (*a_time)(void));

// file info (GET_FILE_INFO / SET_FILE_INFO)
typedef struct {
	uint8_t access, file_type, storage_type;
	uint16_t aux_type, blocks_used;
	uint16_t mod_date, mod_time, create_date, create_time;
} pd_info_t;

// the calls. Paths are counted strings (byte 0 = the length)
int pd_create(const uint8_t *a_path, uint8_t a_access, uint8_t a_type, uint16_t a_aux,
	uint8_t a_storage, uint16_t a_cdate, uint16_t a_ctime);
int pd_destroy(const uint8_t *a_path);
int pd_rename(const uint8_t *a_path, const uint8_t *a_newpath);
int pd_set_file_info(const uint8_t *a_path, const pd_info_t *a_info);
int pd_get_file_info(const uint8_t *a_path, pd_info_t *a_info);
// ON_LINE: a_unit 0 = every device (16 bytes for each, then two zero bytes), 1-16 =
// device 0-15 (16 bytes). Each record: (device << 4) | name length, then the name; a
// length of 0 means an error, whose number is in the next byte. The list ends with a
// record whose bytes 0 and 1 are both 0
int pd_on_line(uint8_t a_unit, uint8_t *a_buf);
// the boot prefix: the volume on the lowest numbered device that has one ("/NAME/"), or
// no prefix if there's none. The MLIs do this when they start
int pd_boot_prefix(void);
int pd_set_prefix(const uint8_t *a_path);
int pd_get_prefix(uint8_t *a_buf);
int pd_open(const uint8_t *a_path, uint8_t *a_iobuf, uint8_t *a_ref);
int pd_newline(uint8_t a_ref, uint8_t a_mask, uint8_t a_char);
int pd_read(uint8_t a_ref, uint8_t *a_buf, uint16_t a_count, uint16_t *a_trans);
int pd_write(uint8_t a_ref, const uint8_t *a_buf, uint16_t a_count, uint16_t *a_trans);
int pd_close(uint8_t a_ref);
int pd_flush(uint8_t a_ref);
int pd_set_mark(uint8_t a_ref, uint32_t a_mark);
int pd_get_mark(uint8_t a_ref, uint32_t *a_mark);
int pd_set_eof(uint8_t a_ref, uint32_t a_eof);
int pd_get_eof(uint8_t a_ref, uint32_t *a_eof);
int pd_set_buf(uint8_t a_ref, uint8_t *a_iobuf);
int pd_get_buf(uint8_t a_ref, uint8_t **a_iobuf);

// formatting a volume (filer): a_name is a C string
int pd_format(int a_dev, const char *a_name);

// date helpers
uint16_t pd_date(int a_year, int a_month, int a_day);	// month 1-12
uint16_t pd_time(int a_hour, int a_minute);

#endif
