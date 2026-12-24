#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <CoreFoundation/CoreFoundation.h>
#import <mach/mach.h>
#import <mach/mach_host.h>
#import <mach/task.h>
#import <mach/task_info.h>
#import <mach-o/dyld.h>
#import <mach-o/loader.h>
#import <mach-o/nlist.h>
#import <dlfcn.h>
#import <fcntl.h>
#import <pthread.h>
#import <stdlib.h>
#import <string.h>
#import <stdio.h>
#import <sys/mman.h>
#import <sys/stat.h>
#import <sys/sysctl.h>
#import <unistd.h>
#import <dispatch/dispatch.h>
#import <objc/runtime.h>
#import <objc/message.h>

#import "wk26_compat.h"

#define WK26_TASK_VM_INFO 22
#define WK26_INDIRECT_SYMBOL_LOCAL 0x80000000u
#define WK26_INDIRECT_SYMBOL_ABS 0x40000000u

static BOOL wk26_memory_responds(id object, SEL selector)
{
    return ((BOOL (*)(id, SEL, SEL))objc_msgSend)(object,
                                                  sel_registerName("respondsToSelector:"),
                                                  selector);
}

typedef kern_return_t (*wk26_task_info_fn)(task_name_t, task_flavor_t, task_info_t,
                                           mach_msg_type_number_t *);
typedef void (*wk26_webthread_run_fn)(void (^)(void));
typedef int (*wk26_webthread_bool_fn)(void);
typedef void *(*wk26_webthread_runloop_fn)(void);
typedef void *(*wk26_singleton_fn)(void);
typedef void (*wk26_release_memory_fn)(void *, int, int);
typedef void (*wk26_set_status_fn)(void *, int);
typedef void (*wk26_set_max_size_fn)(void *, unsigned int);
typedef uint32_t (*wk26_ram_size_fn)(void);

typedef struct {
    uint64_t virtual_size;
    uint32_t region_count;
    uint32_t page_size;
    uint64_t resident_size;
    uint64_t resident_size_peak;
    uint64_t device;
    uint64_t device_peak;
    uint64_t internal;
    uint64_t internal_peak;
    uint64_t external;
    uint64_t external_peak;
    uint64_t reusable;
    uint64_t reusable_peak;
    uint64_t purgeable_volatile_pmap;
    uint64_t purgeable_volatile_resident;
    uint64_t purgeable_volatile_virtual;
    uint64_t compressed;
    uint64_t compressed_peak;
    uint64_t compressed_lifetime;
    uint64_t phys_footprint;
    uint64_t min_address;
    uint64_t max_address;
} wk26_task_vm_info;

static void *g_wk26_webcore_handle;
static void *g_wk26_webkitlegacy_handle;
static void *g_wk26_javascriptcore_handle;
static int g_wk26_handles_ready;

static wk26_task_info_fn g_real_task_info;
static void *g_wk26_wkd_handle;
static int g_mem_syms_done;
static wk26_ram_size_fn g_ram_size;
static wk26_singleton_fn g_mph_singleton;
static void *g_release_fast_malloc_free_memory;
static wk26_release_memory_fn g_mph_release_memory;
static wk26_set_status_fn g_mph_set_status;

static int g_bfc_syms_done;
static wk26_singleton_fn g_bfc_singleton;
static wk26_set_max_size_fn g_bfc_set_max_size;
static int g_bfc_want = -1;
static int g_bfc_pages = -1;
static int g_bfc_over;
static int g_scav_wanted;
static double g_scav_last;
static int g_mem_release_inflight;
static double g_mem_release_queued;
static int g_mem_status;
static int g_mse_applied;
static int g_mem_tick_queued;
static int g_mem_warning_installed;

static wk26_webthread_run_fn g_webthread_run;
static wk26_webthread_bool_fn g_webthread_is_current;
static wk26_webthread_bool_fn g_webthread_is_enabled;
static wk26_webthread_runloop_fn g_webthread_ns_runloop;
static int g_webthread_resolved;

static int g_autoplay_tick_resolved;
static void *g_autoplay_tick_walk;

static char g_evict_paths[16][96];
static int g_evict_fds[16];

static void *wk26_symbol_in_wkd(void *handle, const char *symbol)
{
    void *address;
    Dl_info info;

    address = dlsym(handle, symbol);
    if (address == NULL)
        return NULL;
    if (dladdr(address, &info) == 0 || info.dli_fname == NULL)
        return NULL;
    if (strstr(info.dli_fname, "/var/wkd/") == NULL)
        return NULL;
    return address;
}

void *wk26_dlsym_ours(const char *symbol)
{
    void *result;

    if (!g_wk26_handles_ready) {
        g_wk26_handles_ready = 1;
        g_wk26_webcore_handle = dlopen("/var/wkd/WebCore.framework/WebCore",
                                       RTLD_LAZY | RTLD_NOLOAD);
        g_wk26_webkitlegacy_handle = dlopen("/var/wkd/WebKitLegacy.framework/WebKitLegacy",
                                            RTLD_LAZY | RTLD_NOLOAD);
        g_wk26_javascriptcore_handle = dlopen(
            "/var/wkd/JavaScriptCore.framework/JavaScriptCore", RTLD_LAZY | RTLD_NOLOAD);
    }
    result = g_wk26_webcore_handle != NULL ? dlsym(g_wk26_webcore_handle, symbol) : NULL;
    if (result == NULL && g_wk26_webkitlegacy_handle != NULL)
        result = dlsym(g_wk26_webkitlegacy_handle, symbol);
    if (result == NULL && g_wk26_javascriptcore_handle != NULL)
        result = dlsym(g_wk26_javascriptcore_handle, symbol);
    return result;
}

static void wk26_resolve_webthread(void)
{
    if (g_webthread_resolved)
        return;
    g_webthread_resolved = 1;
    g_webthread_run = (wk26_webthread_run_fn)wk26_dlsym_ours("WebThreadRun");
    g_webthread_is_current = (wk26_webthread_bool_fn)wk26_dlsym_ours("WebThreadIsCurrent");
    g_webthread_is_enabled = (wk26_webthread_bool_fn)wk26_dlsym_ours("WebThreadIsEnabled");
    g_webthread_ns_runloop = (wk26_webthread_runloop_fn)wk26_dlsym_ours("WebThreadNSRunLoop");
}

int wk26_rebind_lazy(const struct mach_header *header, intptr_t slide, const char *symbol,
                     const void *replacement)
{
    const struct load_command *command;
    const struct symtab_command *symtab = NULL;
    const struct dysymtab_command *dysymtab = NULL;
    const struct section *sections[16];
    uint32_t sectionCount = 0;
    intptr_t linkeditBase = 0;
    uint32_t index;
    int rebound = 0;

    if (header == NULL || header->magic != MH_MAGIC || symbol == NULL)
        return 0;
    command = (const struct load_command *)(header + 1);
    for (index = 0; index < header->ncmds; ++index) {
        if (command->cmd == LC_SEGMENT) {
            const struct segment_command *segment = (const struct segment_command *)command;

            if (strcmp(segment->segname, "__LINKEDIT") == 0)
                linkeditBase = (intptr_t)segment->vmaddr + slide - (intptr_t)segment->fileoff;
            else {
                uint32_t sectionIndex;

                for (sectionIndex = 0; sectionIndex < segment->nsects; ++sectionIndex) {
                    const struct section *section = &((const struct section *)(segment + 1))[sectionIndex];
                    uint32_t type = section->flags & SECTION_TYPE;

                    if ((type == S_NON_LAZY_SYMBOL_POINTERS || type == S_LAZY_SYMBOL_POINTERS)
                        && sectionCount < 16)
                        sections[sectionCount++] = section;
                }
            }
        } else if (command->cmd == LC_SYMTAB) {
            symtab = (const struct symtab_command *)command;
        } else if (command->cmd == LC_DYSYMTAB) {
            dysymtab = (const struct dysymtab_command *)command;
        }
        command = (const struct load_command *)((const char *)command + command->cmdsize);
    }
    if (symtab == NULL || dysymtab == NULL || linkeditBase == 0)
        return 0;
    {
        const struct nlist *symbols = (const struct nlist *)(linkeditBase + symtab->symoff);
        const char *strings = (const char *)(linkeditBase + symtab->stroff);

        for (index = 0; index < sectionCount; ++index) {
            const struct section *section = sections[index];
            uint32_t *indirect = (uint32_t *)(linkeditBase + dysymtab->indirectsymoff
                                              + section->reserved1 * sizeof(uint32_t));
            uintptr_t *pointers = (uintptr_t *)(section->addr + slide);
            uint32_t pointerIndex;
            uint32_t pointerCount = (uint32_t)(section->size / sizeof(uintptr_t));

            for (pointerIndex = 0; pointerIndex < pointerCount; ++pointerIndex) {
                uint32_t symbolIndex = indirect[pointerIndex];

                if (symbolIndex == WK26_INDIRECT_SYMBOL_LOCAL
                    || symbolIndex == WK26_INDIRECT_SYMBOL_ABS
                    || symbolIndex == (WK26_INDIRECT_SYMBOL_LOCAL | WK26_INDIRECT_SYMBOL_ABS))
                    continue;
                if (symbolIndex < symtab->nsyms
                    && strcmp(strings + symbols[symbolIndex].n_un.n_strx, symbol) == 0) {
                    pointers[pointerIndex] = (uintptr_t)replacement;
                    ++rebound;
                }
            }
        }
    }
    return rebound;
}

static void *wk26_lookup_wkd_symbol(const char *symbol)
{
    if (g_wk26_wkd_handle == NULL)
        g_wk26_wkd_handle = dlopen("/var/wkd/JavaScriptCore.framework/JavaScriptCore",
                                   RTLD_LAZY | RTLD_NOLOAD);
    if (g_wk26_wkd_handle == NULL)
        return NULL;
    return wk26_symbol_in_wkd(g_wk26_wkd_handle, symbol);
}

void wk26_mem_resolve(void)
{
    if (g_mem_syms_done)
        return;
    g_mem_syms_done = 1;
    if (g_wk26_wkd_handle == NULL)
        g_wk26_wkd_handle = dlopen("/var/wkd/JavaScriptCore.framework/JavaScriptCore",
                                   RTLD_LAZY | RTLD_NOLOAD);
    if (g_wk26_wkd_handle == NULL)
        return;
    g_ram_size = (wk26_ram_size_fn)wk26_symbol_in_wkd(g_wk26_wkd_handle, "_ZN3WTF7ramSizeEv");
    g_mph_singleton = (wk26_singleton_fn)wk26_symbol_in_wkd(
        g_wk26_wkd_handle, "_ZN3WTF21MemoryPressureHandler9singletonEv");
    g_release_fast_malloc_free_memory = wk26_symbol_in_wkd(
        g_wk26_wkd_handle, "_ZN3WTF27releaseFastMallocFreeMemoryEv");
    g_mph_release_memory = (wk26_release_memory_fn)wk26_symbol_in_wkd(
        g_wk26_wkd_handle,
        "_ZN3WTF21MemoryPressureHandler13releaseMemoryENS_8CriticalENS_11SynchronousE");
    g_mph_set_status = (wk26_set_status_fn)wk26_symbol_in_wkd(
        g_wk26_wkd_handle,
        "_ZN3WTF21MemoryPressureHandler23setMemoryPressureStatusENS_26SystemMemoryPressureStatusE");
}

static void wk26_release_memory_now(int mode)
{
    wk26_mem_resolve();
    if (g_mph_singleton != NULL && g_mph_release_memory != NULL) {
        void *instance = g_mph_singleton();

        if (instance != NULL) {
            g_mph_release_memory(instance, mode, 1);
            g_scav_wanted = 1;
        }
    }
}

void wk26_mem_release(int mode)
{
    wk26_resolve_webthread();
    if (g_webthread_run != NULL
        && (g_webthread_is_current == NULL || g_webthread_is_current() == 0)
        && g_webthread_is_enabled != NULL && g_webthread_is_enabled() != 0
        && g_webthread_ns_runloop != NULL && g_webthread_ns_runloop() != NULL) {
        double now = [NSDate timeIntervalSinceReferenceDate];

        if (g_mem_release_inflight == 0 || now - g_mem_release_queued >= 30.0) {
            g_mem_release_inflight = 1;
            g_mem_release_queued = now;
            g_webthread_run(^{
                wk26_release_memory_now(mode);
                g_mem_release_inflight = 0;
            });
            return;
        }
    }
    wk26_release_memory_now(mode);
}

static void wk26_resolve_bfcache_symbols(void)
{
    if (g_bfc_syms_done)
        return;
    g_bfc_syms_done = 1;
    g_bfc_singleton = (wk26_singleton_fn)wk26_lookup_wkd_symbol(
        "_ZN7WebCore16BackForwardCache9singletonEv");
    g_bfc_set_max_size = (wk26_set_max_size_fn)wk26_lookup_wkd_symbol(
        "_ZN7WebCore16BackForwardCache10setMaxSizeEj");
}

static void wk26_apply_bfcache_size(void)
{
    if (g_bfc_singleton == NULL || g_bfc_set_max_size == NULL)
        return;
    {
        void *instance = g_bfc_singleton();

        if (instance != NULL)
            g_bfc_set_max_size(instance, (unsigned int)g_bfc_want);
    }
}

void wk26_bfcache_set(int maxSize)
{
    g_bfc_want = maxSize;
    wk26_resolve_webthread();
    if (g_webthread_run == NULL || g_webthread_is_enabled == NULL
        || g_webthread_ns_runloop == NULL)
        return;
    if (g_webthread_is_enabled() == 0 || g_webthread_ns_runloop() == NULL)
        return;
    if (g_webthread_is_current != NULL && g_webthread_is_current() != 0) {
        wk26_apply_bfcache_size();
        return;
    }
    g_webthread_run(^{
        wk26_apply_bfcache_size();
    });
}

static void wk26_mse_collect_webviews(id view, NSMutableArray *webViews)
{
    SEL webViewSelector = sel_registerName("webView");
    id subviews;
    NSUInteger index;

    if (view == nil)
        return;
    if (wk26_memory_responds(view, webViewSelector)) {
        id webView = ((id (*)(id, SEL))objc_msgSend)(view, webViewSelector);

        if (webView != nil && ![webViews containsObject:webView])
            [webViews addObject:webView];
    }
    subviews = ((id (*)(id, SEL))objc_msgSend)(view, sel_registerName("subviews"));
    for (index = 0; index < [subviews count]; ++index)
        wk26_mse_collect_webviews([subviews objectAtIndex:index], webViews);
}

static void wk26_mse_kick(void)
{
    NSAutoreleasePool *pool;
    NSMutableArray *webViews;
    NSMutableArray *preferences;
    NSArray *windows;
    Class preferencesClass;
    NSUInteger index;

    if (g_mse_applied)
        return;
    g_mse_applied = 1;
    pool = [[NSAutoreleasePool alloc] init];
    webViews = [NSMutableArray array];
    {
        Class applicationClass = objc_getClass("UIApplication");
        id application = applicationClass == Nil ? nil : ((id (*)(id, SEL))objc_msgSend)(
            (id)applicationClass, sel_registerName("sharedApplication"));

        windows = application == nil ? nil : ((id (*)(id, SEL))objc_msgSend)(
            application, sel_registerName("windows"));
    }
    for (index = 0; index < [windows count]; ++index)
        wk26_mse_collect_webviews([windows objectAtIndex:index], webViews);
    preferences = [NSMutableArray array];
    preferencesClass = objc_getClass("WebPreferences");
    if (preferencesClass != Nil) {
        id standard = ((id (*)(id, SEL))objc_msgSend)(
            (id)preferencesClass, sel_registerName("standardPreferences"));

        if (standard != nil)
            [preferences addObject:standard];
    }
    for (index = 0; index < [webViews count]; ++index) {
        id webView = [webViews objectAtIndex:index];

        if (wk26_memory_responds(webView, sel_registerName("preferences"))) {
            id viewPreferences = ((id (*)(id, SEL))objc_msgSend)(
                webView, sel_registerName("preferences"));

            if (viewPreferences != nil && ![preferences containsObject:viewPreferences])
                [preferences addObject:viewPreferences];
        }
    }
    for (index = 0; index < [preferences count]; ++index) {
        [[NSNotificationCenter defaultCenter]
            postNotificationName:@"WebPreferencesChangedInternalNotification"
                          object:[preferences objectAtIndex:index]
                        userInfo:nil];
    }
    [pool release];
}

static void wk26_set_memory_pressure_status(int mode)
{
    if (g_mem_status == 0) {
        wk26_mem_resolve();
        if (g_mph_singleton != NULL && g_mph_set_status != NULL) {
            g_mem_status = 1;
            g_mph_set_status(g_mph_singleton(), 2);
        }
    }
    wk26_mem_release(mode);
}

static void wk26_install_memory_warning_observers(void)
{
    NSNotificationCenter *center;

    if (g_mem_warning_installed)
        return;
    g_mem_warning_installed = 1;
    center = [NSNotificationCenter defaultCenter];
    [center addObserverForName:@"UIApplicationDidReceiveMemoryWarningNotification"
                        object:nil
                         queue:nil
                    usingBlock:^(NSNotification *notification) {
                        (void)notification;
                        wk26_set_memory_pressure_status(0);
                    }];
    [center addObserverForName:@"UIApplicationDidEnterBackgroundNotification"
                        object:nil
                         queue:nil
                    usingBlock:^(NSNotification *notification) {
                        (void)notification;
                        wk26_set_memory_pressure_status(1);
                    }];
}

void *wk26_mem_thread(void *unused)
{
    (void)unused;
    pthread_setname_np("wk26-mem");
    for (;;) {
        double now;
        mach_task_basic_info_data_t basic;
        mach_msg_type_number_t basicCount = 12;
        uint32_t resident = 0;

        usleep(500000);
        now = [NSDate timeIntervalSinceReferenceDate];
        if (g_scav_wanted && g_release_fast_malloc_free_memory != NULL
            && now - g_scav_last > 8.0) {
            g_scav_wanted = 0;
            g_scav_last = now;
            ((void (*)(void))g_release_fast_malloc_free_memory)();
        }
        if (!g_mse_applied)
            dispatch_async(dispatch_get_main_queue(), ^{
                wk26_mse_kick();
            });
        if (!g_autoplay_tick_resolved) {
            void *fixHandle = g_wk26_fix_handle != 0 ? (void *)(uintptr_t)g_wk26_fix_handle
                                                      : RTLD_DEFAULT;

            g_autoplay_tick_resolved = 1;
            g_autoplay_tick_walk = dlsym(fixHandle, "wk26_fix_autoplay_pages");
        }
        if (g_autoplay_tick_walk != NULL) {
            wk26_resolve_webthread();
            if (g_webthread_is_current != NULL && g_webthread_is_current() != 0) {
                ((void (*)(int))g_autoplay_tick_walk)(1);
            } else if (g_webthread_run != NULL && g_webthread_is_enabled != NULL
                       && g_webthread_is_enabled() != 0 && g_webthread_ns_runloop != NULL
                       && g_webthread_ns_runloop() != NULL) {
                g_webthread_run(^{
                    ((void (*)(int))g_autoplay_tick_walk)(1);
                });
            }
        }
        if (!g_bfc_syms_done)
            wk26_resolve_bfcache_symbols();
        if (g_bfc_singleton != NULL && g_bfc_set_max_size != NULL) {
            if (task_info(mach_task_self(), MACH_TASK_BASIC_INFO, (task_info_t)&basic,
                          &basicCount) == KERN_SUCCESS)
                resident = (uint32_t)basic.resident_size;
            if (resident >= 0xA000000u) {
                g_bfc_over = 1;
                wk26_bfcache_set(0);
            } else if ((resident >> 23) <= 0xE && g_bfc_over != 0) {
                if (g_bfc_pages == -1) {
                    wk26_mem_resolve();
                    if (g_ram_size != NULL) {
                        uint32_t ramSize = g_ram_size();

                        g_bfc_pages = ramSize >= 0x20000000u ? 2 : (ramSize >> 28) != 0 ? 1 : 0;
                    } else {
                        uint64_t memorySize = 0;
                        size_t size = sizeof(memorySize);

                        if (sysctlbyname("hw.memsize", &memorySize, &size, NULL, 0) == 0)
                            g_bfc_pages = memorySize >= 0x20000000u ? 2
                                : (memorySize >> 28) != 0 ? 1 : 0;
                        else
                            g_bfc_pages = 2;
                    }
                }
                g_bfc_over = 0;
                wk26_bfcache_set(g_bfc_pages);
            }
        }
        if (!g_mem_tick_queued) {
            g_mem_tick_queued = 1;
            dispatch_async(dispatch_get_main_queue(), ^{
                wk26_install_memory_warning_observers();
            });
        }
    }
    return NULL;
}

kern_return_t wk26_task_info(task_name_t task, task_flavor_t flavor, task_info_t info,
                             mach_msg_type_number_t *count)
{
    kern_return_t result;
    mach_task_basic_info_data_t basic;
    mach_msg_type_number_t basicCount = 12;
    wk26_task_vm_info fake;
    mach_msg_type_number_t bytes;

    if (g_real_task_info == NULL)
        return KERN_FAILURE;
    result = g_real_task_info(task, flavor, info, count);
    if (result == KERN_SUCCESS || count == NULL || info == NULL || flavor != WK26_TASK_VM_INFO
        || task != mach_task_self())
        return result;
    memset(&basic, 0, sizeof(basic));
    if (g_real_task_info(task, MACH_TASK_BASIC_INFO, (task_info_t)&basic, &basicCount)
        != KERN_SUCCESS)
        return result;
    memset(&fake, 0, sizeof(fake));
    fake.virtual_size = basic.virtual_size;
    fake.page_size = 4096;
    fake.resident_size = basic.resident_size;
    fake.resident_size_peak = basic.resident_size_max;
    memcpy(&fake.device, &basic.user_time, sizeof(fake.device));
    memcpy(&fake.device_peak, &basic.system_time, sizeof(fake.device_peak));
    fake.internal = basic.resident_size;
    fake.internal_peak = basic.resident_size_max;
    fake.phys_footprint = basic.resident_size;
    fake.min_address = basic.resident_size_max;
    bytes = *count * sizeof(integer_t);
    if (bytes > sizeof(fake))
        bytes = sizeof(fake);
    memcpy(info, &fake, bytes);
    *count = bytes / sizeof(integer_t);
    return KERN_SUCCESS;
}

static int wk26_find_evict_fd(const char *path)
{
    int index;

    for (index = 0; index < 16; ++index) {
        if (g_evict_paths[index][0] == '\0')
            return index;
        if (strcmp(g_evict_paths[index], path) == 0)
            return g_evict_fds[index] < 0 ? -1 : index;
    }
    return -1;
}

int *wk26_mem_fullscreen_begin(void)
{
    uint32_t imageCount;
    uint32_t imageIndex;
    long pageSize;
    unsigned char *residency = NULL;
    size_t residencyCapacity = 0;

    wk26_mem_release(1);
    imageCount = _dyld_image_count();
    pageSize = getpagesize();
    for (imageIndex = 0; imageIndex < imageCount; ++imageIndex) {
        const struct mach_header *header = _dyld_get_image_header(imageIndex);
        const char *name = _dyld_get_image_name(imageIndex);
        intptr_t slide = _dyld_get_image_vmaddr_slide(imageIndex);
        int cacheIndex;
        int fd;
        const struct load_command *command;
        uint32_t commandIndex;

        if (header == NULL || name == NULL || header->magic != MH_MAGIC
            || strncmp(name, "/var/wkd/", 9) != 0 || strstr(name, "libWK26Compat") != NULL)
            continue;
        cacheIndex = wk26_find_evict_fd(name);
        if (cacheIndex < 0) {
            int index;

            cacheIndex = -1;
            for (index = 0; index < 16; ++index) {
                if (g_evict_paths[index][0] == '\0') {
                    cacheIndex = index;
                    break;
                }
            }
            if (cacheIndex < 0)
                continue;
            fd = open(name, O_RDONLY);
            if (fd < 0)
                continue;
            strncpy(g_evict_paths[cacheIndex], name, sizeof(g_evict_paths[cacheIndex]) - 1);
            g_evict_fds[cacheIndex] = fd;
        }
        fd = g_evict_fds[cacheIndex];
        command = (const struct load_command *)(header + 1);
        for (commandIndex = 0; commandIndex < header->ncmds; ++commandIndex) {
            if (command->cmd == LC_SEGMENT) {
                const struct segment_command *segment = (const struct segment_command *)command;

                if (strcmp(segment->segname, "__TEXT") == 0 && segment->filesize != 0
                    && segment->filesize <= segment->vmsize) {
                    size_t rounded = (size_t)segment->filesize & ~((size_t)pageSize - 1);
                    size_t pageCount = rounded / (size_t)pageSize;

                    if (pageCount > residencyCapacity) {
                        unsigned char *newResidency = (unsigned char *)realloc(residency, pageCount);

                        if (newResidency == NULL) {
                            residencyCapacity = 0;
                            command = (const struct load_command *)((const char *)command + command->cmdsize);
                            continue;
                        }
                        residency = newResidency;
                        residencyCapacity = pageCount;
                    }
                    if (rounded >= (size_t)pageSize) {
                        void *address = (void *)(segment->vmaddr + slide);

                        if (mincore(address, rounded, (char *)residency) == 0) {
                            size_t pageIndex;
                            int modified = 0;
                            int resident = 0;

                            for (pageIndex = 0; pageIndex < pageCount; ++pageIndex) {
                                if ((residency[pageIndex] & MINCORE_MODIFIED) != 0)
                                    modified = 1;
                                if ((residency[pageIndex] & MINCORE_INCORE) != 0)
                                    ++resident;
                            }
                            if (!modified && resident != 0) {
                                mmap((char *)address + pageSize, rounded - (size_t)pageSize,
                                     segment->initprot & 7, MAP_FIXED | MAP_PRIVATE, fd,
                                     (off_t)(segment->fileoff + pageSize));
                            }
                        }
                    }
                }
            }
            command = (const struct load_command *)((const char *)command + command->cmdsize);
        }
    }
    free(residency);
    g_scav_wanted = 1;
    return &g_scav_wanted;
}

void wk26_memory_install(void)
{
    static const char *webCorePath = "/var/wkd/WebCore.framework/";
    uint32_t imageCount;
    uint32_t index;
    pthread_t thread;

    setenv("WK26_MEM_STARTED", "1", 1);
    g_real_task_info = (wk26_task_info_fn)dlsym(RTLD_DEFAULT, "task_info");
    if (g_real_task_info != NULL) {
        imageCount = _dyld_image_count();
        for (index = 0; index < imageCount; ++index) {
            const char *name = _dyld_get_image_name(index);

            if (name != NULL && strstr(name, "/var/wkd/") != NULL) {
                wk26_rebind_lazy(_dyld_get_image_header(index),
                                 _dyld_get_image_vmaddr_slide(index), "_task_info",
                                 (const void *)wk26_task_info);
            }
        }
    }
    imageCount = _dyld_image_count();
    for (index = 0; index < imageCount; ++index) {
        const char *name = _dyld_get_image_name(index);

        if (name != NULL && strstr(name, webCorePath) != NULL) {
            wk26_rebind_lazy(_dyld_get_image_header(index),
                             _dyld_get_image_vmaddr_slide(index),
                             "_CTFontCollectionCreateMatchingFontDescriptors",
                             (const void *)wk26_CTFontCollectionCreateMatchingFontDescriptors);
        }
    }
    wk26_fonts_install();
    if (getenv("JSC_forceRAMSize") == NULL)
        setenv("JSC_forceRAMSize", "134217728", 1);
    if (getenv("JSC_criticalGCMemoryThreshold") == NULL)
        setenv("JSC_criticalGCMemoryThreshold", "0.4000", 1);
    if (getenv("JSC_jitMemoryReservationSize") == NULL)
        setenv("JSC_jitMemoryReservationSize", "8388608", 1);
    setenv("JSC_useRegExpJIT", "1", 1);
    if (pthread_create(&thread, NULL, wk26_mem_thread, NULL) == 0)
        pthread_detach(thread);
}
