/*
 * keeps big font files out of the address space of a webkit process.
 * recovered from WK26.dylib, see README for what was read and what was inferred
 */
#include "wk26_fonthook.h"
#include "wk26_sfnt.h"

#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CoreGraphics.h>
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <libkern/OSAtomic.h>
#include <malloc/malloc.h>
#include <pthread.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

#define TRACK_SLOTS 16
#define SBIX_CACHE_SLOTS 4
#define PATH_CAP 512

extern CFURLRef CGFontCopyURL(CGFontRef font);

typedef struct {
    int fd;
    dev_t dev;
    ino_t ino;
    off_t size;
} tracked_font;

static tracked_font g_track[TRACK_SLOTS];
static int g_track_count;
static OSSpinLock g_track_lock = OS_SPINLOCK_INIT;
static int g_track_active = 1;
static int g_sbix_active = 1;

static int (*real_open)(const char *, int, int);
static int (*real_open_nocancel)(const char *, int, int);
static int (*real_close)(int);
static int (*real_close_nocancel)(int);
static void *(*real_mmap)(void *, size_t, int, int, int, off_t);
static CFDataRef (*real_copy_table)(CGFontRef, uint32_t);
static malloc_zone_t *(*real_create_zone)(vm_size_t, unsigned);
static void (*real_destroy_zone)(malloc_zone_t *);
static malloc_zone_t *volatile g_shared_zone;

static struct {
    char path[PATH_CAP];
    CFDataRef data;
} g_sbix_cache[SBIX_CACHE_SLOTS];
static pthread_mutex_t g_sbix_lock = PTHREAD_MUTEX_INITIALIZER;

static int is_font_path(const char *path)
{
    return strncmp(path, "/System/Library/Fonts/", 22) == 0 ||
           strncmp(path, "/var/mobile/Library/Fonts/", 26) == 0;
}

static void untrack(int fd)
{
    int i;

    if (fd < 0 || g_track_count < 1) {
        return;
    }
    OSSpinLockLock(&g_track_lock);
    for (i = 0; i < TRACK_SLOTS; i++) {
        if (g_track[i].fd == fd) {
            g_track[i].fd = -1;
            g_track_count--;
            break;
        }
    }
    OSSpinLockUnlock(&g_track_lock);
}

static void track(int fd)
{
    struct stat st;
    unsigned flags;
    int i;

    if (fd < 0 || fstat(fd, &st) != 0 || st.st_size < WK26_FONT_BIG_BYTES) {
        return;
    }
    if (!wk26_sfnt_scan(fd, &flags) || !wk26_font_deny_mmap((uint64_t)st.st_size, flags, g_sbix_active)) {
        return;
    }
    OSSpinLockLock(&g_track_lock);
    for (i = 0; i < TRACK_SLOTS; i++) {
        if (g_track[i].fd == fd) {
            break;
        }
    }
    if (i == TRACK_SLOTS) {
        for (i = 0; i < TRACK_SLOTS; i++) {
            if (g_track[i].fd == -1) {
                g_track_count++;
                break;
            }
        }
    }
    if (i < TRACK_SLOTS) {
        g_track[i].fd = fd;
        g_track[i].dev = st.st_dev;
        g_track[i].ino = st.st_ino;
        g_track[i].size = st.st_size;
    }
    OSSpinLockUnlock(&g_track_lock);
}

static int tracked_still_same(int fd)
{
    tracked_font snap;
    struct stat st;
    int i;
    int found = 0;

    OSSpinLockLock(&g_track_lock);
    for (i = 0; i < TRACK_SLOTS; i++) {
        if (g_track[i].fd == fd) {
            snap = g_track[i];
            found = 1;
            break;
        }
    }
    OSSpinLockUnlock(&g_track_lock);
    if (!found) {
        return 0;
    }
    /* the descriptor number was reused for another file, forget the old entry */
    if (fstat(fd, &st) != 0 || st.st_dev != snap.dev || st.st_ino != snap.ino || st.st_size != snap.size) {
        untrack(fd);
        return 0;
    }
    return 1;
}

static void *hook_mmap(void *addr, size_t len, int prot, int flags, int fd, off_t off)
{
    if (!(flags & MAP_ANON) && fd >= 0 && g_track_count >= 1 && tracked_still_same(fd)) {
        /* CoreGraphics reads the file with pread when the map fails */
        errno = ENOMEM;
        return MAP_FAILED;
    }
    return real_mmap(addr, len, prot, flags, fd, off);
}

static int hook_open(const char *path, int flags, int mode)
{
    int fd = real_open(path, flags, mode);

    if (fd >= 0 && path && g_track_active && is_font_path(path)) {
        track(fd);
    }
    return fd;
}

static int hook_open_nocancel(const char *path, int flags, int mode)
{
    int fd = real_open_nocancel(path, flags, mode);

    if (fd >= 0 && path && g_track_active && is_font_path(path)) {
        track(fd);
    }
    return fd;
}

static int hook_close(int fd)
{
    untrack(fd);
    return real_close(fd);
}

static int hook_close_nocancel(int fd)
{
    untrack(fd);
    return real_close_nocancel(fd);
}

static int plain_close(int fd)
{
    return real_close ? real_close(fd) : close(fd);
}

static void sbix_release(void *ptr, void *info)
{
    wk26_sbix_view *view = info;

    (void)ptr;
    wk26_sbix_release(view);
    free(view);
}

static CFDataRef sbix_make(const char *path)
{
    CFAllocatorContext ctx;
    CFAllocatorRef alloc;
    CFDataRef data;
    wk26_sbix_view *view;
    int fd = real_open(path, O_RDONLY, 0);

    if (fd < 0) {
        return NULL;
    }
    view = calloc(1, sizeof(*view));
    if (!view || !wk26_sbix_trim(fd, (size_t)getpagesize(), view)) {
        free(view);
        plain_close(fd);
        return NULL;
    }
    plain_close(fd);

    memset(&ctx, 0, sizeof(ctx));
    ctx.info = view;
    ctx.deallocate = sbix_release;
    alloc = CFAllocatorCreate(kCFAllocatorDefault, &ctx);
    data = alloc ? CFDataCreateWithBytesNoCopy(NULL, view->table, (CFIndex)view->table_len, alloc) : NULL;
    if (alloc) {
        CFRelease(alloc);
    }
    if (!data) {
        wk26_sbix_release(view);
        free(view);
    }
    return data;
}

static CFDataRef hook_copy_table(CGFontRef font, uint32_t tag)
{
    char path[PATH_CAP];
    CFURLRef url;
    CFDataRef data = NULL;
    int i;

    if (!font || tag != 0x73626978 || !g_sbix_active) {
        return real_copy_table(font, tag);
    }
    url = CGFontCopyURL(font);
    memset(path, 0, sizeof(path));
    if (url) {
        CFURLGetFileSystemRepresentation(url, 1, (UInt8 *)path, sizeof(path));
        CFRelease(url);
    }
    if (path[0] == '\0' || !is_font_path(path)) {
        return real_copy_table(font, tag);
    }

    pthread_mutex_lock(&g_sbix_lock);
    for (i = 0; i < SBIX_CACHE_SLOTS; i++) {
        if (!g_sbix_cache[i].data) {
            data = sbix_make(path);
            if (data) {
                strlcpy(g_sbix_cache[i].path, path, sizeof(g_sbix_cache[i].path));
                g_sbix_cache[i].data = CFRetain(data);
            }
            break;
        }
        if (strcmp(g_sbix_cache[i].path, path) == 0) {
            data = CFRetain(g_sbix_cache[i].data);
            break;
        }
    }
    pthread_mutex_unlock(&g_sbix_lock);
    return data ? data : real_copy_table(font, tag);
}

static malloc_zone_t *hook_create_zone(vm_size_t size, unsigned flags)
{
    Dl_info info;
    malloc_zone_t *zone;

    if (flags != 0) {
        return real_create_zone(size, flags);
    }
    if (dladdr(__builtin_return_address(0), &info) && info.dli_fname && strstr(info.dli_fname, "libsystem_c")) {
        return real_create_zone(size, flags);
    }
    if (g_shared_zone) {
        return g_shared_zone;
    }
    zone = real_create_zone(0, 0);
    if (!OSAtomicCompareAndSwapPtrBarrier(NULL, zone, (void *volatile *)&g_shared_zone) && zone) {
        real_destroy_zone(zone);
    }
    return g_shared_zone;
}

static void hook_destroy_zone(malloc_zone_t *zone)
{
    if (zone == malloc_default_zone()) {
        return;
    }
    if (zone && zone == g_shared_zone) {
        return;
    }
    real_destroy_zone(zone);
}

int wk26_fonthook_install(wk26_hook_fn hook)
{
    void *open_fn = dlsym(RTLD_DEFAULT, "open");
    void *open_nc = dlsym(RTLD_DEFAULT, "open$NOCANCEL");
    void *close_fn = dlsym(RTLD_DEFAULT, "close");
    void *close_nc = dlsym(RTLD_DEFAULT, "close$NOCANCEL");
    void *mmap_fn = dlsym(RTLD_DEFAULT, "mmap");
    void *copy_table = dlsym(RTLD_DEFAULT, "CGFontCopyTableForTag");
    void *create_zone = dlsym(RTLD_DEFAULT, "malloc_create_zone");
    void *destroy_zone = dlsym(RTLD_DEFAULT, "malloc_destroy_zone");
    int i;

    for (i = 0; i < TRACK_SLOTS; i++) {
        g_track[i].fd = -1;
    }
    if (create_zone && destroy_zone) {
        hook(create_zone, (void *)hook_create_zone, (void **)&real_create_zone);
        hook(destroy_zone, (void *)hook_destroy_zone, (void **)&real_destroy_zone);
    }
    if (!open_fn || !mmap_fn) {
        g_track_active = 0;
        return 0;
    }
    hook(mmap_fn, (void *)hook_mmap, (void **)&real_mmap);
    if (close_fn) {
        hook(close_fn, (void *)hook_close, (void **)&real_close);
    }
    if (close_nc) {
        hook(close_nc, (void *)hook_close_nocancel, (void **)&real_close_nocancel);
    }
    hook(open_fn, (void *)hook_open, (void **)&real_open);
    if (open_nc) {
        hook(open_nc, (void *)hook_open_nocancel, (void **)&real_open_nocancel);
    }
    if (g_sbix_active && copy_table && real_open) {
        hook(copy_table, (void *)hook_copy_table, (void **)&real_copy_table);
    } else {
        g_sbix_active = 0;
    }
    return 1;
}
