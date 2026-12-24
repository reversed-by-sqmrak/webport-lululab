#include "wk26_hosts.h"
#include "wk26_sfnt.h"
#include "wk26_ua.h"

#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static int failures;

#define CHECK(cond)                                                              \
    do {                                                                         \
        if (!(cond)) {                                                           \
            fprintf(stderr, "%s:%d: check failed: %s\n", __FILE__, __LINE__, #cond); \
            failures++;                                                          \
        }                                                                        \
    } while (0)

static void put32(uint8_t *p, uint32_t v)
{
    p[0] = (uint8_t)(v >> 24);
    p[1] = (uint8_t)(v >> 16);
    p[2] = (uint8_t)(v >> 8);
    p[3] = (uint8_t)v;
}

static void test_hosts(void)
{
    CHECK(wk26_host_in_list("googletagmanager.com", wk26_tracker_hosts));
    CHECK(wk26_host_in_list("www.googletagmanager.com", wk26_tracker_hosts));
    CHECK(wk26_host_in_list("A.B.Google-Analytics.com", wk26_tracker_hosts));
    CHECK(!wk26_host_in_list("notgoogle-analytics.com", wk26_tracker_hosts));
    CHECK(!wk26_host_in_list("com", wk26_tracker_hosts));
    CHECK(!wk26_host_in_list("", wk26_tracker_hosts));
    CHECK(!wk26_host_in_list(NULL, wk26_tracker_hosts));
    CHECK(wk26_host_in_list("x.doubleclick.net", wk26_ad_hosts));
    CHECK(wk26_host_in_list("x.doubleclick.net", wk26_tracker_hosts));
    CHECK(wk26_host_in_list("cdn.taboola.com", wk26_ad_hosts));
    CHECK(!wk26_host_in_list("cdn.taboola.com", wk26_tracker_hosts));
    CHECK(wk26_host_in_list("tr.snapchat.com", wk26_ad_hosts));
    CHECK(!wk26_host_in_list("snapchat.com", wk26_ad_hosts));
}

static void write_file(const char *path, const char *body)
{
    FILE *fp = fopen(path, "w");
    fputs(body, fp);
    fclose(fp);
}

static void test_ua(void)
{
    const char *path = "/tmp/wk26_test_ua";
    char out[WK26_UA_MAX];
    char value[64];

    unlink(path);
    CHECK(wk26_ua_resolve(path, out, sizeof(out)));
    CHECK(strcmp(out, wk26_ua_default) == 0);

    write_file(path, "mode=none\nset-by=Settings\n");
    CHECK(!wk26_ua_resolve(path, out, sizeof(out)));

    write_file(path, "mode=firefox\r\n");
    CHECK(wk26_ua_resolve(path, out, sizeof(out)));
    CHECK(strstr(out, "Firefox/143.0") != NULL);

    write_file(path, "mode=bogus\n");
    CHECK(wk26_ua_resolve(path, out, sizeof(out)));
    CHECK(strcmp(out, wk26_ua_default) == 0);

    write_file(path, "mode=custom\nua=Mozilla/5.0 test\n");
    CHECK(wk26_ua_resolve(path, out, sizeof(out)));
    CHECK(strcmp(out, "Mozilla/5.0 test") == 0);

    write_file(path, "mode=custom\nua=\n");
    CHECK(wk26_ua_resolve(path, out, sizeof(out)));
    CHECK(strcmp(out, wk26_ua_default) == 0);

    /* key must match whole, mode2 is not mode */
    write_file(path, "mode2=none\nmode=ios6\n");
    CHECK(wk26_kv_read(path, "mode", value, sizeof(value)));
    CHECK(strcmp(value, "ios6") == 0);

    /* value longer than the buffer is rejected, not cut */
    write_file(path, "mode=0123456789\n");
    CHECK(!wk26_kv_read(path, "mode", value, 5));
    unlink(path);
}

#define STRIKES 5
#define STRIKE_LEN 5000
#define PAGE ((size_t)sysconf(_SC_PAGESIZE))

/* one font with an sbix table of STRIKES strikes, each filled with its index */
static size_t build_font(uint8_t *buf, uint32_t *tbl_off_out, const char *extra_tag)
{
    uint32_t tables = extra_tag ? 2 : 1;
    uint32_t dir = 12 + 16 * tables;
    uint32_t tbl_off = 5000;
    uint32_t head = 8 + 4 * STRIKES;
    uint32_t len = head + STRIKES * STRIKE_LEN;
    uint32_t i;
    uint8_t *rec;

    memset(buf, 0xee, tbl_off + len);
    memset(buf, 0, dir);
    put32(buf, 0x00010000);
    buf[4] = 0;
    buf[5] = (uint8_t)tables;
    rec = buf + 12;
    memcpy(rec, "sbix", 4);
    put32(rec + 8, tbl_off);
    put32(rec + 12, len);
    if (extra_tag) {
        memcpy(rec + 16, extra_tag, 4);
        put32(rec + 24, 100);
        put32(rec + 28, 8);
    }
    buf[tbl_off] = 0;
    buf[tbl_off + 1] = 1;
    buf[tbl_off + 2] = 0;
    buf[tbl_off + 3] = 1;
    put32(buf + tbl_off + 4, STRIKES);
    for (i = 0; i < STRIKES; i++) {
        put32(buf + tbl_off + 8 + 4 * i, head + i * STRIKE_LEN);
        memset(buf + tbl_off + head + i * STRIKE_LEN, 0x10 + (int)i, STRIKE_LEN);
    }
    *tbl_off_out = tbl_off;
    return tbl_off + len;
}

static int open_font(const char *path, const uint8_t *buf, size_t len)
{
    FILE *fp = fopen(path, "wb");
    fwrite(buf, 1, len, fp);
    fclose(fp);
    return open(path, O_RDONLY);
}

static void test_sbix(void)
{
    static uint8_t buf[64 * 1024];
    const char *path = "/tmp/wk26_test_font";
    wk26_sbix_view view;
    uint32_t tbl_off;
    size_t len = build_font(buf, &tbl_off, NULL);
    int fd = open_font(path, buf, len);
    uint32_t off0, off1;

    CHECK(fd >= 0);
    CHECK(wk26_sbix_trim(fd, PAGE, &view));
    CHECK(view.table_len > 0);
    CHECK(view.table[1] == 1 && view.table[3] == 1);
    CHECK(view.table[7] == 2);
    off0 = (view.table[8] << 24) | (view.table[9] << 16) | (view.table[10] << 8) | view.table[11];
    off1 = (view.table[12] << 24) | (view.table[13] << 16) | (view.table[14] << 8) | view.table[15];
    CHECK(off0 == 8 + 4 * STRIKES);
    CHECK(off1 > off0 && off1 + STRIKE_LEN == view.table_len);
    CHECK(view.table[off0] == 0x10 && view.table[off0 + STRIKE_LEN - 1] == 0x10);
    CHECK(view.table[off1] == 0x10 + STRIKES - 1 && view.table[off1 + STRIKE_LEN - 1] == 0x10 + STRIKES - 1);
    wk26_sbix_release(&view);
    CHECK(view.base == NULL);
    close(fd);

    /* a damaged strike order is refused instead of mapped */
    put32(buf + tbl_off + 8 + 4 * 2, 8 + 4 * STRIKES);
    fd = open_font(path, buf, len);
    CHECK(!wk26_sbix_trim(fd, PAGE, &view));
    close(fd);

    /* three strikes is the smallest table that can lose one */
    len = build_font(buf, &tbl_off, NULL);
    put32(buf + tbl_off + 4, 2);
    fd = open_font(path, buf, len);
    CHECK(!wk26_sbix_trim(fd, PAGE, &view));
    close(fd);

    CHECK(!wk26_sbix_trim(-1, PAGE, &view));
    CHECK(!wk26_sbix_trim(0, 3000, &view));
    unlink(path);
}

static void test_scan(void)
{
    static uint8_t buf[64 * 1024];
    const char *path = "/tmp/wk26_test_scan";
    uint32_t tbl_off;
    unsigned flags;
    size_t len;
    int fd;

    len = build_font(buf, &tbl_off, "CBDT");
    fd = open_font(path, buf, len);
    CHECK(wk26_sfnt_scan(fd, &flags));
    CHECK(flags == (WK26_SFNT_HAS_SBIX | WK26_SFNT_HAS_CBDT));
    close(fd);

    len = build_font(buf, &tbl_off, "cmap");
    fd = open_font(path, buf, len);
    CHECK(wk26_sfnt_scan(fd, &flags));
    CHECK(flags == WK26_SFNT_HAS_SBIX);
    close(fd);

    memset(buf, 0, 16);
    fd = open_font(path, buf, 16);
    CHECK(!wk26_sfnt_scan(fd, &flags));
    close(fd);
    unlink(path);

    CHECK(!wk26_font_deny_mmap(WK26_FONT_BIG_BYTES - 1, 0, 1));
    CHECK(wk26_font_deny_mmap(WK26_FONT_BIG_BYTES, 0, 1));
    CHECK(!wk26_font_deny_mmap(WK26_FONT_BIG_BYTES, WK26_SFNT_HAS_CBDT, 1));
    CHECK(wk26_font_deny_mmap(WK26_FONT_BIG_BYTES, WK26_SFNT_HAS_SBIX, 1));
    CHECK(!wk26_font_deny_mmap(WK26_FONT_BIG_BYTES, WK26_SFNT_HAS_SBIX, 0));
}

int main(void)
{
    test_hosts();
    test_ua();
    test_sbix();
    test_scan();
    if (failures) {
        fprintf(stderr, "%d checks failed\n", failures);
        return 1;
    }
    puts("ok");
    return 0;
}
