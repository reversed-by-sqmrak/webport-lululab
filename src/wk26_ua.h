#ifndef WK26_UA_H
#define WK26_UA_H

#include <stddef.h>

typedef struct {
    const char *id;
    const char *label;
    const char *detail;
    /* NULL means the built in default, "" means report nothing */
    const char *ua;
} wk26_ua_entry;

#define WK26_UA_COUNT 10
#define WK26_UA_PATH "/Library/WK26/UserAgent"
#define WK26_UA_MAX 0x4b0

extern const wk26_ua_entry wk26_ua_table[WK26_UA_COUNT];
extern const char wk26_ua_default[];

const wk26_ua_entry *wk26_ua_find(const char *mode);

/* value of key in a key=value file, 1 when found and it fits in cap */
int wk26_kv_read(const char *path, const char *key, char *out, size_t cap);

/* user agent to register, 0 when the engine should keep its own */
int wk26_ua_resolve(const char *path, char *out, size_t cap);

#endif
