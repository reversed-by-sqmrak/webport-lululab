/*
 * WK26.dylib, a MobileSubstrate tweak filtered on com.apple.UIKit.
 * decides per app whether the replacement webkit goes in and sets up the
 * app side features: user agent, blocklist, touch behaviour, Safari zoom bar
 */
#import "wk26_block.h"
#import "wk26_displace.h"
#import "wk26_fonthook.h"
#import "wk26_images.h"
#import "wk26_swizzle.h"
#import "wk26_ua.h"
#import "wk26_zoom.h"

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <dispatch/dispatch.h>
#import <dlfcn.h>
#import <fcntl.h>
#import <objc/message.h>
#import <pthread.h>
#import <stdio.h>
#import <string.h>
#import <sys/stat.h>
#import <unistd.h>

#define WK26_OVERRIDES_DIR "/Library/WK26/Overrides"
#define WK26_PREFS_PATH @"/var/mobile/Library/Preferences/me.lululab.wk.plist"
#define WK26_PREFETCH_CHUNK (4 * 1024 * 1024)

/* libproc is private on iOS 6, only the pieces used here */
extern int proc_pidinfo(int pid, int flavor, uint64_t arg, void *buffer, int buffersize);
struct wk26_threadinfo {
    uint64_t user_time;
    uint64_t system_time;
    int32_t fields[8];
    char name[64];
};

static IMP g_orig_show_store_banner;
static IMP g_orig_set_double_tap;
static IMP g_orig_install_recognizers_doc;
static IMP g_orig_install_recognizers_browser;
static IMP g_orig_zoom_to_rect_form;
static IMP g_orig_zoom_to_rect;

static const char *const kPrefetchFiles[] = {
    WK26_WKD_WEBKIT, WK26_WKD_WEBCORE, WK26_WKD_JSC, "/var/wkd/libWK26Stubs.dylib",
    "/var/wkd/libWK26Compat.dylib", "/var/wkd/libWK26Interpose.dylib", "/var/wkd/libicu-wk26.dylib",
    "/var/wkd/libWK26Fix.dylib", "/var/wkd/libWK26Movie.dylib", "/var/wkd/libWK26Media.dylib",
};

static BOOL pref_bool(NSDictionary *prefs, NSString *key, BOOL fallback)
{
    id value = [prefs objectForKey:key];

    return [value respondsToSelector:@selector(boolValue)] ? [value boolValue] : fallback;
}

/*
 * Safari and the other system web hosts are on unless an override file exists,
 * every other app is off unless one exists. the file name is the bundle id
 */
static BOOL injection_wanted(const char *bundle_id)
{
    BOOL on_by_default = strcmp(bundle_id, "com.apple.mobilesafari") == 0 ||
                         strcmp(bundle_id, "com.apple.WebSheet") == 0 ||
                         strcmp(bundle_id, "com.apple.webapp") == 0;
    char path[1024];
    struct stat st;
    BOOL overridden = NO;

    if (strchr(bundle_id, '/') == NULL && strcmp(bundle_id, ".") != 0 && strcmp(bundle_id, "..") != 0) {
        int n = snprintf(path, sizeof(path), "%s/%s", WK26_OVERRIDES_DIR, bundle_id);
        overridden = n > 0 && (size_t)n < sizeof(path) && stat(path, &st) == 0 && S_ISREG(st.st_mode);
    }
    return on_by_default != overridden;
}

/* iOS 6 Safari calls showStoreBannerIfNecessary without a banner view and crashes */
static void wk26_show_store_banner(id self, SEL _cmd)
{
    Ivar banner = class_getInstanceVariable(object_getClass(self), "_storeBanner");

    if (banner && object_getIvar(self, banner)) {
        ((void (*)(id, SEL))g_orig_show_store_banner)(self, _cmd);
    }
}

static void disable_double_tap(id view)
{
    SEL sel = sel_registerName("_doubleTapGestureRecognizer");
    id recognizer;

    if (![view respondsToSelector:sel]) {
        return;
    }
    recognizer = [view performSelector:sel];
    if ([recognizer isKindOfClass:[UIGestureRecognizer class]] && [recognizer isEnabled]) {
        [recognizer setEnabled:NO];
    }
}

static void wk26_set_double_tap(id self, SEL _cmd, BOOL enabled)
{
    if (g_orig_set_double_tap) {
        ((void (*)(id, SEL, BOOL))g_orig_set_double_tap)(self, _cmd, NO);
    }
    disable_double_tap(self);
}

static BOOL wk26_is_double_tap_enabled(id self, SEL _cmd)
{
    return NO;
}

static void wk26_install_recognizers_doc(id self, SEL _cmd)
{
    if (g_orig_install_recognizers_doc) {
        ((void (*)(id, SEL))g_orig_install_recognizers_doc)(self, _cmd);
    }
    disable_double_tap(self);
}

static void wk26_install_recognizers_browser(id self, SEL _cmd)
{
    if (g_orig_install_recognizers_browser) {
        ((void (*)(id, SEL))g_orig_install_recognizers_browser)(self, _cmd);
    }
    disable_double_tap(self);
}

/* zoom scale of the scroll view that holds the view, or the scale that was asked for */
static float current_zoom_scale(id view, float requested)
{
    UIView *parent = [view superview];

    while (parent) {
        if ([parent isKindOfClass:[UIScrollView class]]) {
            return [(UIScrollView *)parent zoomScale];
        }
        parent = [parent superview];
    }
    return requested;
}

/* focusing a field asks the view to zoom onto it, keep the scale the user has */
static void wk26_zoom_to_rect_form(id self, SEL _cmd, CGRect rect, CGRect visible, float scale, BOOL force,
                                   CGRect assistant, double duration)
{
    ((void (*)(id, SEL, CGRect, CGRect, float, BOOL, CGRect, double))g_orig_zoom_to_rect_form)(
        self, _cmd, rect, visible, current_zoom_scale(self, scale), force, assistant, duration);
}

static void wk26_zoom_to_rect(id self, SEL _cmd, CGRect rect, CGRect visible, float scale, BOOL force, double duration)
{
    ((void (*)(id, SEL, CGRect, CGRect, float, BOOL, double))g_orig_zoom_to_rect)(
        self, _cmd, rect, visible, current_zoom_scale(self, scale), force, duration);
}

static void install_instant_taps(void)
{
    Class doc = objc_getClass("UIWebDocumentView");
    Class browser = objc_getClass("UIWebBrowserView");

    g_orig_set_double_tap = wk26_swizzle_own(doc, "setDoubleTapEnabled:", (IMP)wk26_set_double_tap);
    wk26_swizzle_own(doc, "isDoubleTapEnabled", (IMP)wk26_is_double_tap_enabled);
    g_orig_install_recognizers_doc = wk26_swizzle_own(doc, "installGestureRecognizers", (IMP)wk26_install_recognizers_doc);
    g_orig_install_recognizers_browser =
        wk26_swizzle_own(browser, "installGestureRecognizers", (IMP)wk26_install_recognizers_browser);
}

static void install_no_input_zoom(void)
{
    Class browser = objc_getClass("UIWebBrowserView");
    Method form;
    Method plain;

    if (!browser) {
        return;
    }
    form = class_getInstanceMethod(browser, sel_registerName("_zoomToRect:ensuringVisibilityOfRect:withScale:forceScroll:formAssistantFrame:animationDuration:"));
    plain = class_getInstanceMethod(browser, sel_registerName("_zoomToRect:ensuringVisibilityOfRect:withScale:forceScroll:"));
    if (form) {
        g_orig_zoom_to_rect_form = method_setImplementation(form, (IMP)wk26_zoom_to_rect_form);
    }
    if (plain) {
        g_orig_zoom_to_rect = method_setImplementation(plain, (IMP)wk26_zoom_to_rect);
    }
}

/* number of threads in this process named WebThread */
static int web_thread_count(void)
{
    uint64_t ids[128];
    int bytes = proc_pidinfo(getpid(), 6, 0, ids, sizeof(ids));
    int count = 0;
    int i;

    for (i = 0; i < bytes / (int)sizeof(uint64_t); i++) {
        struct wk26_threadinfo info;

        memset(&info, 0, sizeof(info));
        if (proc_pidinfo(getpid(), 5, ids[i], &info, sizeof(info)) >= 1 && info.name[0] && strstr(info.name, "WebThread")) {
            count++;
        }
    }
    return count;
}

/* reads the new webkit binaries once so the page cache is warm when dyld maps them */
static void *prefetch_thread(void *unused)
{
    size_t i;

    (void)unused;
    for (i = 0; i < sizeof(kPrefetchFiles) / sizeof(kPrefetchFiles[0]); i++) {
        int fd = open(kPrefetchFiles[i], O_RDONLY);
        struct stat st;
        off_t done = 0;

        if (fd < 0) {
            continue;
        }
        if (fstat(fd, &st) == 0) {
            while (done < st.st_size) {
                struct radvisory advice;
                off_t left = st.st_size - done;

                advice.ra_offset = done;
                advice.ra_count = left < WK26_PREFETCH_CHUNK ? (int)left : WK26_PREFETCH_CHUNK;
                if (fcntl(fd, F_RDADVISE, &advice) != 0) {
                    break;
                }
                done += advice.ra_count;
            }
        }
        close(fd);
    }
    return NULL;
}

static void collect_web_views(UIView *view, NSMutableArray *out)
{
    SEL web_view = sel_registerName("webView");
    UIView *sub;

    if ([view respondsToSelector:web_view]) {
        id web = [view performSelector:web_view];
        if (web && ![out containsObject:web]) {
            [out addObject:web];
        }
    }
    for (sub in [view subviews]) {
        collect_web_views(sub, out);
    }
}

/*
 * UIKit on iOS 6 never tells the new WebKit that a page became visible, so
 * timers and animation frames stay throttled. every web view is marked visible
 * again on a one second beat, which also covers views created later
 */
static void mark_visible(NSArray *views)
{
    SEL state = sel_registerName("_setVisibilityState:isInitialState:");
    SEL visible = sel_registerName("_setIsVisible:");
    id web;

    for (web in views) {
        if ([web respondsToSelector:state]) {
            ((void (*)(id, SEL, int, BOOL))objc_msgSend)(web, state, 0, NO);
        }
        if ([web respondsToSelector:visible]) {
            ((void (*)(id, SEL, BOOL))objc_msgSend)(web, visible, YES);
        }
    }
}

static void enable_media_source(NSArray *views)
{
    static BOOL done;
    SEL enable = sel_registerName("setMediaSourceEnabled:");
    id web;

    if (done) {
        return;
    }
    done = YES;
    for (web in views) {
        id prefs = [web respondsToSelector:@selector(preferences)] ? [web performSelector:@selector(preferences)] : nil;
        if ([prefs respondsToSelector:enable]) {
            ((void (*)(id, SEL, BOOL))objc_msgSend)(prefs, enable, YES);
        }
    }
}

static void beat(void)
{
    NSMutableArray *views = [NSMutableArray array];
    UIWindow *window;
    BOOL (*thread_enabled)(void) = wk26_wkd_sym("WebThreadIsEnabled");
    BOOL (*thread_current)(void) = wk26_wkd_sym("WebThreadIsCurrent");
    void (*thread_run)(void (^)(void)) = wk26_wkd_sym("WebThreadRun");

    for (window in [[UIApplication sharedApplication] windows]) {
        collect_web_views(window, views);
    }
    if (thread_run && thread_enabled && thread_enabled() && !(thread_current && thread_current())) {
        thread_run(^{
            mark_visible(views);
        });
    } else {
        mark_visible(views);
    }
    enable_media_source(views);
}

static void *beat_thread(void *unused)
{
    (void)unused;
    for (;;) {
        usleep(1000000);
        if (objc_getClass("UIApplication") && [UIApplication sharedApplication]) {
            dispatch_async(dispatch_get_main_queue(), ^{
                beat();
            });
        }
    }
    return NULL;
}

static void start_thread(void *(*fn)(void *))
{
    pthread_attr_t attr;
    pthread_t tid;

    pthread_attr_init(&attr);
    pthread_attr_setdetachstate(&attr, PTHREAD_CREATE_DETACHED);
    pthread_create(&tid, &attr, fn, NULL);
    pthread_attr_destroy(&attr);
}

static void register_user_agent(void)
{
    char ua[WK26_UA_MAX];

    if (wk26_ua_resolve(WK26_UA_PATH, ua, sizeof(ua))) {
        NSString *value = [NSString stringWithUTF8String:ua];
        [[NSUserDefaults standardUserDefaults] registerDefaults:[NSDictionary dictionaryWithObject:value forKey:@"UserAgent"]];
    }
}

/* the zoom panel asks for WebCore exports before the frameworks are loaded */
static void *load_wkd_symbol(const char *name)
{
    static void *handles[3];
    size_t i;

    if (!handles[0]) {
        handles[0] = dlopen(WK26_WKD_WEBCORE, RTLD_LAZY | RTLD_GLOBAL);
        handles[1] = dlopen(WK26_WKD_WEBKIT, RTLD_LAZY | RTLD_GLOBAL);
        handles[2] = dlopen(WK26_WKD_JSC, RTLD_LAZY | RTLD_GLOBAL);
    }
    for (i = 0; i < 3; i++) {
        void *symbol = handles[i] ? dlsym(handles[i], name) : NULL;

        if (symbol) {
            return symbol;
        }
    }
    return NULL;
}

__attribute__((constructor)) static void wk26_init(void)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSString *bundle = [[NSBundle mainBundle] bundleIdentifier];
    const char *bundle_id = [bundle UTF8String];
    NSDictionary *prefs;
    wk26_hook_fn hook;
    BOOL trackers;
    BOOL ads;
    BOOL websheet;

    if (!bundle_id || !*bundle_id || strcmp(bundle_id, "com.apple.springboard") == 0 || !injection_wanted(bundle_id)) {
        [pool drain];
        return;
    }
    websheet = strcmp(bundle_id, "com.apple.WebSheet") == 0;
    hook = (wk26_hook_fn)dlsym(RTLD_DEFAULT, "MSHookFunction");
    if (hook) {
        wk26_fonthook_install(hook);
    }
    if (!websheet && wk26_swizzle("TabDocument", "showStoreBannerIfNecessary", (IMP)wk26_show_store_banner,
                                  &g_orig_show_store_banner)) {
        /* installed */
    }

    register_user_agent();

    prefs = [NSDictionary dictionaryWithContentsOfFile:WK26_PREFS_PATH];
    setenv("WK26_FILTER_BLUR", pref_bool(prefs, @"RenderBlur", NO) ? "1" : "0", 1);
    trackers = pref_bool(prefs, @"BlockTrackers", NO);
    ads = pref_bool(prefs, @"BlockAds", NO);
    wk26_block_configure(trackers, ads);
    if (trackers || ads) {
        [NSURLProtocol registerClass:[WK26BlockProtocol class]];
    }
    if (pref_bool(prefs, @"InstantTaps", NO)) {
        install_instant_taps();
    }
    if (pref_bool(prefs, @"NoInputZoom", YES)) {
        install_no_input_zoom();
    }
    if (strcmp(bundle_id, "com.apple.mobilesafari") == 0) {
        wk26_install_page_zoom(load_wkd_symbol);
    }

    /* only before UIApplicationMain: once the app runs, the old webkit is already in use */
    {
        BOOL (*thread_enabled)(void) = dlsym(RTLD_DEFAULT, "WebThreadIsEnabled");
        BOOL no_app = !objc_getClass("UIApplication") || ![UIApplication sharedApplication];
        BOOL no_web_thread = web_thread_count() < 1;
        BOOL thread_off = thread_enabled ? !thread_enabled() : YES;

        if (no_app && no_web_thread && thread_off) {
            start_thread(prefetch_thread);
            if (wkd_displace(hook) == 0 && !websheet) {
                start_thread(beat_thread);
            }
        }
    }
    [pool drain];
}
