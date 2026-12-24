#include "wk26_hosts.h"

#include <ctype.h>
#include <string.h>

#define WK26_HOST_MAX 256

int wk26_host_in_list(const char *host, const char *const *list)
{
    char buf[WK26_HOST_MAX];
    const char *p;
    size_t i;
    size_t len;

    if (!host || !list) {
        return 0;
    }
    len = strlen(host);
    if (len == 0 || len >= sizeof(buf)) {
        return 0;
    }
    for (i = 0; i < len; i++) {
        buf[i] = (char)tolower((unsigned char)host[i]);
    }
    buf[len] = '\0';

    p = buf;
    for (;;) {
        size_t k;
        for (k = 0; list[k]; k++) {
            if (strcmp(p, list[k]) == 0) {
                return 1;
            }
        }
        p = strchr(p, '.');
        if (!p) {
            return 0;
        }
        p++;
    }
}
