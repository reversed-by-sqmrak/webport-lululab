#include "wk26_sfnt.h"

#include <string.h>
#include <sys/mman.h>
#include <unistd.h>

#define SFNT_MAX_TABLES 64
#define SBIX_MAX_STRIKES 16

static uint16_t be16(const uint8_t *p)
{
    return (uint16_t)((p[0] << 8) | p[1]);
}

static uint32_t be32(const uint8_t *p)
{
    return ((uint32_t)p[0] << 24) | ((uint32_t)p[1] << 16) | ((uint32_t)p[2] << 8) | p[3];
}

static void put_be32(uint8_t *p, uint32_t v)
{
    p[0] = (uint8_t)(v >> 24);
    p[1] = (uint8_t)(v >> 16);
    p[2] = (uint8_t)(v >> 8);
    p[3] = (uint8_t)v;
}

static int read_exact(int fd, void *buf, size_t len, off_t off)
{
    return pread(fd, buf, len, off) == (ssize_t)len;
}

/* directory of the first font, ttc files point at it from their header */
static int sfnt_directory(int fd, uint8_t records[][16], unsigned *count)
{
    uint8_t head[12];
    uint32_t base = 0;
    unsigned n;

    if (!read_exact(fd, head, sizeof(head), 0)) {
        return 0;
    }
    if (memcmp(head, "ttcf", 4) == 0) {
        uint8_t first[4];
        if (!read_exact(fd, first, sizeof(first), 12)) {
            return 0;
        }
        base = be32(first);
        if (!read_exact(fd, head, sizeof(head), base)) {
            return 0;
        }
    }
    n = be16(head + 4);
    if (n == 0) {
        return 0;
    }
    if (n > SFNT_MAX_TABLES) {
        n = SFNT_MAX_TABLES;
    }
    if (!read_exact(fd, records, (size_t)n * 16, (off_t)base + 12)) {
        return 0;
    }
    *count = n;
    return 1;
}

int wk26_sfnt_scan(int fd, unsigned *flags)
{
    uint8_t records[SFNT_MAX_TABLES][16];
    unsigned count = 0;
    unsigned i;

    *flags = 0;
    if (!sfnt_directory(fd, records, &count)) {
        return 0;
    }
    for (i = 0; i < count; i++) {
        if (memcmp(records[i], "sbix", 4) == 0) {
            *flags |= WK26_SFNT_HAS_SBIX;
        } else if (memcmp(records[i], "CBDT", 4) == 0 || memcmp(records[i], "CBLC", 4) == 0) {
            *flags |= WK26_SFNT_HAS_CBDT;
        }
    }
    return 1;
}

int wk26_font_deny_mmap(uint64_t size, unsigned flags, int sbix_hook_active)
{
    if (size < WK26_FONT_BIG_BYTES) {
        return 0;
    }
    if (flags & WK26_SFNT_HAS_CBDT) {
        return 0;
    }
    /* without the trim hook an sbix font has to stay mappable */
    if ((flags & WK26_SFNT_HAS_SBIX) && !sbix_hook_active) {
        return 0;
    }
    return 1;
}

int wk26_sfnt_table(int fd, const char tag[4], uint32_t *offset, uint32_t *length)
{
    uint8_t records[SFNT_MAX_TABLES][16];
    unsigned count = 0;
    unsigned i;

    if (!sfnt_directory(fd, records, &count)) {
        return 0;
    }
    for (i = 0; i < count; i++) {
        if (memcmp(records[i], tag, 4) == 0) {
            *offset = be32(records[i] + 8);
            *length = be32(records[i] + 12);
            return 1;
        }
    }
    return 0;
}

static size_t page_floor(size_t v, size_t page)
{
    return v & ~(page - 1);
}

static size_t page_ceil(size_t v, size_t page)
{
    return (v + page - 1) & ~(page - 1);
}

int wk26_sbix_trim(int fd, size_t page, wk26_sbix_view *out)
{
    uint8_t head[8];
    uint8_t raw[SBIX_MAX_STRIKES * 4];
    uint32_t offs[SBIX_MAX_STRIKES];
    uint32_t tbl_off;
    uint32_t tbl_len;
    uint32_t count;
    uint32_t i;
    size_t a1, b1, a2, b2;
    size_t first_end, last_start;
    uint8_t *base;
    uint8_t *table;
    uint32_t new_last;

    memset(out, 0, sizeof(*out));
    if (page == 0 || (page & (page - 1)) != 0) {
        return 0;
    }
    if (!wk26_sfnt_table(fd, "sbix", &tbl_off, &tbl_len) || tbl_len < 16) {
        return 0;
    }
    if (!read_exact(fd, head, sizeof(head), tbl_off)) {
        return 0;
    }
    count = be32(head + 4);
    /* two strikes or fewer leave nothing to drop */
    if (count < 3 || count > SBIX_MAX_STRIKES) {
        return 0;
    }
    if (!read_exact(fd, raw, (size_t)count * 4, (off_t)tbl_off + 8)) {
        return 0;
    }
    for (i = 0; i < count; i++) {
        offs[i] = be32(raw + i * 4);
        if (offs[i] >= tbl_len || (i > 0 && offs[i] <= offs[i - 1])) {
            return 0;
        }
    }
    /* the 16 byte header has to fit in front of the first strike */
    if (offs[0] < 16) {
        return 0;
    }

    first_end = (size_t)tbl_off + offs[1];
    last_start = (size_t)tbl_off + offs[count - 1];
    a1 = page_floor(tbl_off, page);
    b1 = page_ceil(first_end, page);
    a2 = page_floor(last_start, page);
    b2 = page_ceil((size_t)tbl_off + tbl_len, page);

    out->map_len = (b1 - a1) + (b2 - a2);
    base = mmap(NULL, out->map_len, PROT_NONE, MAP_PRIVATE | MAP_ANON, -1, 0);
    if (base == MAP_FAILED) {
        return 0;
    }
    if (mmap(base, b1 - a1, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_FIXED, fd, (off_t)a1) != base ||
        mmap(base + (b1 - a1), b2 - a2, PROT_READ, MAP_PRIVATE | MAP_FIXED, fd, (off_t)a2) !=
            base + (b1 - a1)) {
        munmap(base, out->map_len);
        return 0;
    }

    table = base + (tbl_off - a1);
    new_last = (uint32_t)((b1 - tbl_off) + (last_start - a2));
    put_be32(table + 4, 2);
    put_be32(table + 8, offs[0]);
    put_be32(table + 12, new_last);
    /* header is patched, drop write access again */
    if (mprotect(base, b1 - a1, PROT_READ) != 0) {
        munmap(base, out->map_len);
        return 0;
    }

    out->base = base;
    out->table = table;
    out->table_len = new_last + (tbl_len - offs[count - 1]);
    return 1;
}

void wk26_sbix_release(wk26_sbix_view *view)
{
    if (view->base) {
        munmap(view->base, view->map_len);
    }
    memset(view, 0, sizeof(*view));
}
