#include "wk26_ua.h"

#include <stdio.h>
#include <string.h>

const char wk26_ua_default[] =
    "Mozilla/5.0 (iPhone; CPU iPhone OS 16_6 like Mac OS X) AppleWebKit/605.1.15 "
    "(KHTML, like Gecko) Version/16.6 Mobile/15E148 Safari/604.1";

const wk26_ua_entry wk26_ua_table[WK26_UA_COUNT] = {
    {"auto", "Auto (Recommended)", "Web Port's iOS 16 Safari plus per-site rules", NULL},
    {"firefox", "Android Firefox", "Gecko, not WebKit; plainest mobile pages",
     "Mozilla/5.0 (Android 10; Mobile; rv:143.0) Gecko/143.0 Firefox/143.0"},
    {"none", "No Spoofing", "Reports iOS 6.1.3; many sites reject it", ""},
    {"ios18", "iPhone Safari (iOS 18)", "Current iPhone Safari",
     "Mozilla/5.0 (iPhone; CPU iPhone OS 18_7 like Mac OS X) AppleWebKit/605.1.15 "
     "(KHTML, like Gecko) Version/18.7 Mobile/15E148 Safari/604.1"},
    {"ipad18", "iPad Safari (iPadOS 18)", "Tablet layout",
     "Mozilla/5.0 (iPad; CPU OS 18_7 like Mac OS X) AppleWebKit/605.1.15 "
     "(KHTML, like Gecko) Version/18.7 Mobile/15E148 Safari/604.1"},
    {"ios10", "iPhone Safari (iOS 10)", "Often serves a lighter page",
     "Mozilla/5.0 (iPhone; CPU iPhone OS 10_0 like Mac OS X) AppleWebKit/602.1.38 "
     "(KHTML, like Gecko) Mobile/14A5297c"},
    {"ios6", "iPhone Safari (iOS 6)", "What this device really is",
     "Mozilla/5.0 (iPhone; CPU iPhone OS 6_0 like Mac OS X) AppleWebKit/536.26 "
     "(KHTML, like Gecko) Version/6.0 Mobile/10A5376e Safari/8536.25"},
    {"android", "Android Chrome 152", "Most common mobile UA",
     "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) "
     "Chrome/152.0.0.0 Mobile Safari/537.36"},
    {"desktop", "Desktop Safari (macOS)", "Desktop layout",
     "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 "
     "(KHTML, like Gecko) Version/18.7 Safari/605.1.15"},
    {"custom", "Custom", "Set below", NULL},
};

const wk26_ua_entry *wk26_ua_find(const char *mode)
{
    size_t i;

    if (mode) {
        for (i = 0; i < WK26_UA_COUNT; i++) {
            if (strcmp(wk26_ua_table[i].id, mode) == 0) {
                return &wk26_ua_table[i];
            }
        }
    }
    return &wk26_ua_table[0];
}

int wk26_kv_read(const char *path, const char *key, char *out, size_t cap)
{
    char line[WK26_UA_MAX];
    size_t klen;
    FILE *fp;
    int found = 0;

    if (!path || !key || !out || cap == 0) {
        return 0;
    }
    fp = fopen(path, "r");
    if (!fp) {
        return 0;
    }
    klen = strlen(key);
    while (fgets(line, sizeof(line), fp)) {
        size_t n = strlen(line);
        while (n > 0 && (line[n - 1] == '\n' || line[n - 1] == '\r')) {
            line[--n] = '\0';
        }
        if (strncmp(line, key, klen) == 0 && line[klen] == '=') {
            if (strlen(line + klen + 1) < cap) {
                strcpy(out, line + klen + 1);
                found = 1;
            }
            break;
        }
    }
    fclose(fp);
    return found;
}

int wk26_ua_resolve(const char *path, char *out, size_t cap)
{
    char mode[0x40];
    char custom[WK26_UA_MAX];
    const wk26_ua_entry *entry;
    const char *ua;

    if (!out || cap <= sizeof(wk26_ua_default)) {
        return 0;
    }
    if (!wk26_kv_read(path, "mode", mode, sizeof(mode)) || mode[0] == '\0') {
        strcpy(mode, "auto");
    }
    entry = wk26_ua_find(mode);
    if (strcmp(entry->id, "custom") == 0) {
        if (wk26_kv_read(path, "ua", custom, sizeof(custom)) && custom[0] != '\0') {
            ua = custom;
        } else {
            ua = wk26_ua_default;
        }
    } else {
        ua = entry->ua ? entry->ua : wk26_ua_default;
    }
    if (ua[0] == '\0' || strlen(ua) >= cap) {
        return 0;
    }
    strcpy(out, ua);
    return 1;
}
