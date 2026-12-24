/*
 * per site user agent selection for google search and youtube family hosts
 */
#ifndef WK26_FIX_SITE_H
#define WK26_FIX_SITE_H

#include <ctype.h>
#include <stddef.h>
#include <string.h>
#include <strings.h>

static const char wk26_firefox_ua[] =
    "Mozilla/5.0 (Android 10; Mobile; rv:143.0) Gecko/143.0 Firefox/143.0";
static const char wk26_chrome_ua[] =
    "Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) "
    "Chrome/120.0.0.0 Mobile Safari/537.36";

static const char *const wk26_user_agent_suffixes[10] = {
    "youtube.com", wk26_chrome_ua,
    "youtu.be", wk26_chrome_ua,
    "youtube-nocookie.com", wk26_chrome_ua,
    "googlevideo.com", wk26_chrome_ua,
    "ytimg.com", wk26_chrome_ua,
};

static int wk26_is_two_letter_suffix(const char *text)
{
    return isalnum((signed char)text[0]) && isalnum((signed char)text[1]) && text[2] == '\0';
}

static const char *wk26_site_user_agent(const char *host, const char *path)
{
    size_t host_length;
    unsigned i;

    if (memcmp(path, "/search", 7) == 0 && (path[7] == '/' || path[7] == '\0')) {
        int has_www = strncasecmp(host, "www.", 4) == 0;
        const char *bare = has_www ? host + 4 : host;

        if (strncasecmp(bare, "google.", 7) == 0) {
            unsigned offset = has_www ? 11 : 7;

            if (strcasecmp(host + offset, "com") == 0 || wk26_is_two_letter_suffix(host + offset))
                return wk26_firefox_ua;
            if (strncasecmp(host + offset, "co.", 3) == 0 && wk26_is_two_letter_suffix(bare + 10))
                return wk26_firefox_ua;
            if (strncasecmp(host + offset, "com.", 4) == 0 && wk26_is_two_letter_suffix(bare + 11))
                return wk26_firefox_ua;
        }
    }

    host_length = strlen(host);
    for (i = 0; i < 5; i++) {
        const char *suffix = wk26_user_agent_suffixes[i * 2];
        size_t suffix_length = strlen(suffix);

        if (host_length < suffix_length)
            continue;
        if (strcasecmp(host + host_length - suffix_length, suffix) != 0)
            continue;
        if (host_length == suffix_length || host[host_length - suffix_length - 1] == '.')
            return wk26_user_agent_suffixes[i * 2 + 1];
    }
    return NULL;
}

#endif
