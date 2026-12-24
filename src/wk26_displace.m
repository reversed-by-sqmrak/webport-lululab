#import "wk26_displace.h"
#import "wk26_images.h"
#import "wk26_notify.h"
#import "wk26_rebind.h"

#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <mach-o/dyld.h>
#import <mach-o/getsect.h>
#import <mach-o/loader.h>
#import <objc/runtime.h>
#import <string.h>

#define MAX_HANDLES 6

typedef struct _NXMapTable NXMapTable;

typedef struct {
    SEL name;
    const char *types;
    IMP imp;
} method_entry;

typedef struct {
    uint32_t entsize_and_flags;
    uint32_t count;
    method_entry methods[1];
} method_list;

typedef struct {
    const char *name;
    Class cls;
    method_list *instance_methods;
    method_list *class_methods;
} category_t;

static NXMapTable *g_realized_classes;
static void *(*g_map_insert)(NXMapTable *, const void *, const void *);

/* system images the replacement stands in for, the jsc entry is fixed up to the path that loads */
static const char *g_sources[3] = {WK26_SYS_WEBCORE, WK26_SYS_WEBKIT, WK26_SYS_JSC_PRIVATE};
static void *g_handles[MAX_HANDLES];
static int g_handle_count;
static int g_rebind_ready;

static BOOL has_prefix(const char *s, const char *prefix)
{
    return strncmp(s, prefix, strlen(prefix)) == 0;
}

static BOOL is_source_image(const char *path)
{
    int i;

    for (i = 0; i < 3; i++) {
        if (strcmp(path, g_sources[i]) == 0) {
            return YES;
        }
    }
    return NO;
}

static BOOL load_class_map(void)
{
    NXMapTable **map = dlsym(RTLD_DEFAULT, "gdb_objc_realized_classes");

    g_map_insert = dlsym(RTLD_DEFAULT, "NXMapInsert");
    g_realized_classes = map ? *map : NULL;
    return g_realized_classes && g_map_insert;
}

/*
 * a class with the same name as one in the old image loses the name lookup to
 * the old one, so the new class is put into the runtime's name table directly
 */
static void displace_classes(const struct mach_header *mh, intptr_t slide)
{
    const struct section *sect = getsectbynamefromheader(mh, "__DATA", "__objc_classlist");
    Class *list;
    uint32_t i;

    if (!sect || !g_realized_classes) {
        return;
    }
    list = (Class *)(sect->addr + slide);
    for (i = 0; i < sect->size / sizeof(Class); i++) {
        Class cls = list[i];
        const char *name = cls ? class_getName(cls) : NULL;
        Class existing;
        Dl_info info;

        if (!name || !*name) {
            continue;
        }
        existing = objc_getClass(name);
        if (existing == cls) {
            continue;
        }
        if (existing && !(dladdr((void *)existing, &info) && info.dli_fname && is_source_image(info.dli_fname))) {
            continue;
        }
        g_map_insert(g_realized_classes, name, cls);
    }
}

static void add_missing_methods(Class cls, const method_list *list)
{
    unsigned int own_count = 0;
    Method *own;
    size_t stride;
    uint32_t i;

    if (!cls || !list) {
        return;
    }
    stride = list->entsize_and_flags & ~3u;
    if (stride < sizeof(method_entry)) {
        stride = sizeof(method_entry);
    }
    own = class_copyMethodList(cls, &own_count);
    for (i = 0; i < list->count; i++) {
        const method_entry *m = (const method_entry *)((const char *)list->methods + i * stride);
        /* a category that is not attached yet still holds the name as a plain c string */
        SEL sel = sel_registerName(sel_getName(m->name));
        BOOL present = NO;
        unsigned int k;

        for (k = 0; k < own_count; k++) {
            if (method_getName(own[k]) == sel) {
                present = YES;
                break;
            }
        }
        if (!present) {
            class_addMethod(cls, sel, m->imp, m->types);
        }
    }
    free(own);
}

/*
 * UIKit and other system images add categories to webkit classes. those
 * categories attached to the old class, so their methods are added again to
 * the class that took its name
 */
static void move_categories(const char *path, const struct mach_header *mh, intptr_t slide)
{
    const struct section *sect;
    category_t **list;
    uint32_t i;

    if (has_prefix(path, WK26_WKD_DIR) || is_source_image(path)) {
        return;
    }
    sect = getsectbynamefromheader(mh, "__DATA", "__objc_catlist");
    if (!sect) {
        return;
    }
    list = (category_t **)(sect->addr + slide);
    for (i = 0; i < sect->size / sizeof(category_t *); i++) {
        category_t *cat = list[i];
        Dl_info info;

        if (!cat || !cat->cls || !dladdr((void *)cat->cls, &info) || !info.dli_fname ||
            !has_prefix(info.dli_fname, WK26_WKD_DIR)) {
            continue;
        }
        add_missing_methods(cat->cls, cat->instance_methods);
        add_missing_methods(object_getClass((id)cat->cls), cat->class_methods);
    }
}

static void rebind_image(const char *path)
{
    static const char *skip[] = {WK26_WKD_DIR};
    wk26_rebind_config cfg;

    memset(&cfg, 0, sizeof(cfg));
    cfg.source_names = g_sources;
    cfg.source_count = 3;
    cfg.handles = g_handles;
    cfg.handle_count = g_handle_count;
    cfg.skip_substrings = skip;
    cfg.skip_count = 1;
    cfg.only_prefix = path;
    wkrb_rebind(&cfg);
}

/* images that load after the first pass get the same treatment */
static void on_add_image(const struct mach_header *mh, intptr_t slide)
{
    uint32_t count = _dyld_image_count();
    const char *path = NULL;
    uint32_t i;

    for (i = 0; i < count; i++) {
        if (_dyld_get_image_header(i) == mh) {
            path = _dyld_get_image_name(i);
            break;
        }
    }
    if (!path) {
        return;
    }
    if (has_prefix(path, WK26_WKD_DIR)) {
        displace_classes(mh, slide);
        return;
    }
    if (is_source_image(path) || !g_rebind_ready) {
        return;
    }
    rebind_image(path);
    move_categories(path, mh, slide);
}

static void *open_wkd(const char *path)
{
    return dlopen(path, RTLD_LAZY | RTLD_GLOBAL);
}

/* the system exports that the new WebKitLegacy takes over */
static void hook_webkit_exports(wk26_hook_fn hook, void *new_webkit)
{
    static const char *names[] = {
        "WebKitInitialize",
        "WebKitSetIsClassic",
        "WebKitSetBackgroundAndForegroundNotificationNames",
        "WebKitSetStartBackgroundTaskBlock",
        "WebKitSetEndBackgroundTaskBlock",
        "WebKitSetInvalidWebBackgroundTaskIdentifier",
    };
    void *system = dlopen(WK26_SYS_WEBKIT, RTLD_LAZY | RTLD_NOLOAD);
    size_t i;

    if (!hook || !system || !new_webkit) {
        return;
    }
    for (i = 0; i < sizeof(names) / sizeof(names[0]); i++) {
        void *old_fn = dlsym(system, names[i]);
        void *new_fn = dlsym(new_webkit, names[i]);
        Dl_info info;

        if (old_fn && new_fn && old_fn != new_fn && dladdr(old_fn, &info) && info.dli_fname &&
            strcmp(info.dli_fname, WK26_SYS_WEBKIT) == 0) {
            hook(old_fn, new_fn, NULL);
        }
    }
}

int wkd_displace(wk26_hook_fn hook)
{
    static const char *skip[] = {WK26_WKD_DIR};
    void *webkit, *webcore, *jsc, *stubs, *compat, *interpose, *media;
    wk26_rebind_config cfg;
    uint32_t count;
    uint32_t i;
    void (*compat_install)(void);
    void (*register_vlc)(void);

    /* iOS 6 ships jsc as a private framework, later systems as a public one */
    if (!dlopen(WK26_SYS_JSC_PRIVATE, RTLD_LAZY | RTLD_NOLOAD) && dlopen(WK26_SYS_JSC_PUBLIC, RTLD_LAZY | RTLD_NOLOAD)) {
        g_sources[2] = WK26_SYS_JSC_PUBLIC;
    }
    {
        int stats[6];

        (void)wkn_watch_registrations();
        (void)wkn_purge_old_observers(stats, 0);
    }

    /* jit is on for the armv7 build, ftl needs llvm and stays off */
    setenv("JSC_useJIT", "true", 1);
    setenv("JSC_useRegExpJIT", "true", 1);
    setenv("JSC_useDFGJIT", "true", 1);
    setenv("JSC_useFTLJIT", "false", 1);

    if (!load_class_map()) {
        return -1;
    }
    _dyld_register_func_for_add_image(on_add_image);

    webkit = open_wkd(WK26_WKD_WEBKIT);
    webcore = webkit ? open_wkd(WK26_WKD_WEBCORE) : NULL;
    jsc = webcore ? open_wkd(WK26_WKD_JSC) : NULL;
    if (!jsc) {
        return -1;
    }
    stubs = open_wkd("/var/wkd/libWK26Stubs.dylib");
    compat = open_wkd("/var/wkd/libWK26Compat.dylib");

    count = _dyld_image_count();
    for (i = 0; i < count; i++) {
        const char *name = _dyld_get_image_name(i);
        if (name && has_prefix(name, WK26_WKD_DIR)) {
            displace_classes(_dyld_get_image_header(i), _dyld_get_image_vmaddr_slide(i));
        }
    }

    interpose = open_wkd("/var/wkd/libWK26Interpose.dylib");
    g_handles[g_handle_count++] = webkit;
    g_handles[g_handle_count++] = webcore;
    g_handles[g_handle_count++] = jsc;
    if (stubs) {
        g_handles[g_handle_count++] = stubs;
    }
    if (interpose) {
        g_handles[g_handle_count++] = interpose;
    }
    if (compat) {
        g_handles[g_handle_count++] = compat;
    }

    memset(&cfg, 0, sizeof(cfg));
    cfg.source_names = g_sources;
    cfg.source_count = 3;
    cfg.handles = g_handles;
    cfg.handle_count = g_handle_count;
    cfg.skip_substrings = skip;
    cfg.skip_count = 1;
    if (wkrb_rebind(&cfg) < 0) {
        return -1;
    }
    g_rebind_ready = 1;

    hook_webkit_exports(hook, webkit);

    count = _dyld_image_count();
    for (i = 0; i < count; i++) {
        const char *name = _dyld_get_image_name(i);
        if (name) {
            move_categories(name, _dyld_get_image_header(i), _dyld_get_image_vmaddr_slide(i));
        }
    }

    compat_install = compat ? dlsym(compat, "wk26_compat_install") : NULL;
    if (compat_install) {
        compat_install();
    }
    /* the media engine calls into the movie host, so it loads first */
    if (!open_wkd("/var/wkd/libWK26Movie.dylib")) {
        NSLog(@"WK26: libWK26Movie did not load: %s", dlerror());
    }
    media = open_wkd("/var/wkd/libWK26Media.dylib");
    register_vlc = media ? dlsym(media, "WK26RegisterVLCMediaEngine") : NULL;
    if (register_vlc) {
        register_vlc();
    }
    {
        int stats[6];

        (void)wkn_purge_old_observers(stats, 0);
    }
    return 0;
}
