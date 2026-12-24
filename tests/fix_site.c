#include <stdio.h>
#include <string.h>

#include "wk26_fix_site.h"

struct site_case {
    const char *host;
    const char *path;
    const char *expected;
};

static int run_case(const struct site_case *test)
{
    char host[256] = { 0 };
    char path[64] = { 0 };
    const char *result;

    strncpy(host, test->host, sizeof(host) - 1);
    strncpy(path, test->path, sizeof(path) - 1);
    result = wk26_site_user_agent(host, path);
    if (result == test->expected)
        return 1;
    fprintf(stderr, "host %s path %s: got %s, want %s\n", test->host, test->path,
            result ? result : "(original)", test->expected ? test->expected : "(original)");
    return 0;
}

int main(void)
{
    static const struct site_case cases[] = {
        { "google.com", "/search", wk26_firefox_ua },
        { "google.com", "/search?q=x", NULL },
        { "www.google.com", "/search", wk26_firefox_ua },
        { "google.co.uk", "/search/foo", wk26_firefox_ua },
        { "www.google.co.uk", "/search", wk26_firefox_ua },
        { "google.com.au", "/search", wk26_firefox_ua },
        { "www.google.com.au", "/search", wk26_firefox_ua },
        { "GOOGLE.COM", "/search", wk26_firefox_ua },
        { "google.com", "/searchx", NULL },
        { "google.com", "/foo", NULL },
        { "google.co", "/search", wk26_firefox_ua },
        { "google.com.evil", "/search", NULL },
        { "youtube.com", "/watch", wk26_chrome_ua },
        { "www.youtube.com", "/", wk26_chrome_ua },
        { "youtu.be", "/abc", wk26_chrome_ua },
        { "youtube-nocookie.com", "/embed", wk26_chrome_ua },
        { "googlevideo.com", "/videoplayback", wk26_chrome_ua },
        { "ytimg.com", "/vi/x.jpg", wk26_chrome_ua },
        { "notyoutube.com", "/", NULL },
        { "youtube.com.evil", "/", NULL },
        { "example.com", "/search", NULL },
    };
    unsigned i;
    int failed = 0;

    if (sizeof(wk26_firefox_ua) - 1 != 68 || sizeof(wk26_chrome_ua) - 1 != 117) {
        fprintf(stderr, "user agent literals differ from the reference lengths\n");
        failed++;
    }
    for (i = 0; i < sizeof(cases) / sizeof(cases[0]); i++)
        failed += !run_case(&cases[i]);
    if (failed) {
        fprintf(stderr, "%d site cases failed\n", failed);
        return 1;
    }
    printf("%zu site cases passed\n", sizeof(cases) / sizeof(cases[0]));
    return 0;
}
