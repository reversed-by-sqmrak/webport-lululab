#ifndef WK26_SFNT_H
#define WK26_SFNT_H

#include <stddef.h>
#include <stdint.h>
#include <sys/types.h>

/* fonts at least this big are kept out of mmap */
#define WK26_FONT_BIG_BYTES (4 * 1024 * 1024)

#define WK26_SFNT_HAS_SBIX 1u
#define WK26_SFNT_HAS_CBDT 2u

/* what the table directory of a font file holds, 1 when it parsed */
int wk26_sfnt_scan(int fd, unsigned *flags);

/* 1 when mmap of this font file must fail so CoreGraphics falls back to reads */
int wk26_font_deny_mmap(uint64_t size, unsigned flags, int sbix_hook_active);

/* position of one table in the file, 1 when found */
int wk26_sfnt_table(int fd, const char tag[4], uint32_t *offset, uint32_t *length);

typedef struct {
    void *base;
    size_t map_len;
    const uint8_t *table;
    size_t table_len;
} wk26_sbix_view;

/* sbix with only the first and the last strike, backed by private file maps */
int wk26_sbix_trim(int fd, size_t page, wk26_sbix_view *out);
void wk26_sbix_release(wk26_sbix_view *view);

#endif
