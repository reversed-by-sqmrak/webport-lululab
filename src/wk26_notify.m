/*
 * the system webkit stays loaded next to the new one and registers its own
 * observers. its class and block code must not receive notifications meant for
 * the replacement, so registrations from the old images are refused and the
 * observers already in the center tables are removed before the new webkit
 * starts using notifications
 */
#import "wk26_notify.h"
#import "wk26_images.h"
#import "wk26_swizzle.h"

#import <CoreFoundation/CoreFoundation.h>
#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <mach-o/dyld.h>
#import <mach-o/loader.h>
#import <string.h>

#define MAX_RANGES 64
#define MAX_OLD_OBSERVERS 512
#define MAX_CENTER_ENTRIES 1000000u
#define CENTER_ENTRY_SIZE 32

static IMP g_orig_add_observer;
static IMP g_orig_add_block_observer;
static int g_rejected;
static struct {
    uintptr_t lo;
    uintptr_t hi;
} g_ranges[MAX_RANGES];
static int g_range_count = -1;

static void build_ranges(void)
{
    uint32_t count = _dyld_image_count();
    uint32_t i;

    g_range_count = 0;
    for (i = 0; i < count; i++) {
        const char *name = _dyld_get_image_name(i);
        const struct mach_header *mh;
        intptr_t slide;
        const struct load_command *lc;
        uint32_t c;

        if (!wk26_is_system_webkit_path(name)) {
            continue;
        }
        mh = _dyld_get_image_header(i);
        slide = _dyld_get_image_vmaddr_slide(i);
        if (!mh || mh->magic != MH_MAGIC) {
            continue;
        }
        lc = (const struct load_command *)(mh + 1);
        for (c = 0; c < mh->ncmds; c++) {
            if (lc->cmd == LC_SEGMENT) {
                const struct segment_command *seg = (const struct segment_command *)lc;
                if (seg->vmsize && strcmp(seg->segname, SEG_PAGEZERO) != 0 &&
                    strcmp(seg->segname, SEG_LINKEDIT) != 0 && g_range_count < MAX_RANGES) {
                    g_ranges[g_range_count].lo = seg->vmaddr + slide;
                    g_ranges[g_range_count].hi = seg->vmaddr + slide + seg->vmsize;
                    g_range_count++;
                }
            }
            lc = (const struct load_command *)((const char *)lc + lc->cmdsize);
        }
    }
}

static BOOL address_in_old_image(uintptr_t address)
{
    int i;

    if (!address) {
        return NO;
    }
    if (g_range_count < 0) {
        build_ranges();
    }
    for (i = 0; i < g_range_count; i++) {
        if (address >= g_ranges[i].lo && address < g_ranges[i].hi) {
            return YES;
        }
    }
    return NO;
}

/* an object belongs to the old webkit when its class pointer sits in an old image */
static BOOL object_from_old_image(uintptr_t object)
{
    uintptr_t isa = 0;

    if (!object || !wk26_safe_read((const void *)object, &isa, sizeof(isa))) {
        return NO;
    }
    return address_in_old_image(isa);
}

static BOOL pointer_is_old(uintptr_t pointer)
{
    return address_in_old_image(pointer) || object_from_old_image(pointer);
}

static void wk26_add_observer(id self, SEL _cmd, id observer, SEL selector, NSString *name, id object)
{
    if (observer && pointer_is_old((uintptr_t)observer)) {
        g_rejected++;
        return;
    }
    ((void (*)(id, SEL, id, SEL, NSString *, id))g_orig_add_observer)(self, _cmd, observer, selector, name, object);
}

static id wk26_add_block_observer(id self, SEL _cmd, NSString *name, id object, NSOperationQueue *queue,
                                  void (^block)(NSNotification *))
{
    uintptr_t invoke = 0;

    /* a block keeps its invoke pointer at offset 12 */
    if (block && wk26_safe_read((const char *)block + 12, &invoke, sizeof(invoke)) && address_in_old_image(invoke)) {
        g_rejected++;
        return nil;
    }
    return ((id (*)(id, SEL, NSString *, id, NSOperationQueue *, id))g_orig_add_block_observer)(
        self, _cmd, name, object, queue, block);
}

int wkn_watch_registrations(void)
{
    Class cls = objc_getClass("NSNotificationCenter");
    Method add;
    Method add_block;

    if (!cls) {
        return -1;
    }
    if (g_orig_add_observer) {
        return 0;
    }
    add = class_getInstanceMethod(cls, sel_registerName("addObserver:selector:name:object:"));
    add_block = class_getInstanceMethod(cls, sel_registerName("addObserverForName:object:queue:usingBlock:"));
    if (!add) {
        return -1;
    }
    g_orig_add_observer = method_setImplementation(add, (IMP)wk26_add_observer);
    if (add_block) {
        g_orig_add_block_observer = method_setImplementation(add_block, (IMP)wk26_add_block_observer);
    }
    return 0;
}

int wkn_rejected(void)
{
    return g_rejected;
}

/*
 * one center table holds a fixed array of CENTER_ENTRY_SIZE byte entries. the
 * first 8 bytes tell whether the slot is used, the next pointer is the
 * notification name, the one at offset 16 is the observer and the one at
 * offset 20 is a block observer when present. the table is read through
 * vm_read_overwrite so a changed layout fails instead of crashing
 */
static int check_center_table(uint32_t entries, int count, int capacity)
{
    if (count < 0 || capacity < 0 || count > capacity || (unsigned)capacity > MAX_CENTER_ENTRIES ||
        (count != 0 && entries == 0)) {
        return -1;
    }
    return 0;
}

static int validate_center_entries(uint32_t entries, int count)
{
    int used = 0;
    int strings = 0;
    int i;

    for (i = 0; i < count; i++) {
        uint64_t pair = 0;
        uint32_t name = 0;

        if (!wk26_safe_read((const char *)entries + (size_t)i * CENTER_ENTRY_SIZE, &pair, sizeof(pair))) {
            return -1;
        }
        if (pair == 0) {
            continue;
        }
        used++;
        if (wk26_safe_read((const char *)entries + (size_t)i * CENTER_ENTRY_SIZE + 8, &name, sizeof(name)) &&
            name && CFGetTypeID((CFTypeRef)(uintptr_t)name) == CFStringGetTypeID()) {
            strings++;
        }
    }
    if (used && 3 * used > 4 * strings) {
        return -1;
    }
    return 0;
}

static int add_unique(int *observers, int count, uint32_t observer)
{
    int i;

    if (!observer) {
        return count;
    }
    for (i = 0; i < count; i++) {
        if ((uint32_t)observers[i] == observer) {
            return count;
        }
    }
    if (count < MAX_OLD_OBSERVERS) {
        observers[count++] = (int)observer;
    }
    return count;
}

int wkn_purge_old_observers(int *stats, int dry_run)
{
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    void *(*local_center)(void);
    uint32_t centers[2];
    int center_count = 0;
    uint32_t ns_internal = 0;
    int observers[MAX_OLD_OBSERVERS];
    int observer_count = 0;
    int c;
    int i;

    if (stats) {
        memset(stats, 0, 6 * sizeof(stats[0]));
    }
    if (!center || !stats) {
        return -1;
    }
    if (wk26_safe_read((const char *)center + 4, &ns_internal, sizeof(ns_internal)) == 0 || ns_internal == 0) {
        return -1;
    }
    centers[center_count++] = ns_internal;
    local_center = (void *(*)(void))dlsym(RTLD_DEFAULT, "CFNotificationCenterGetLocalCenter");
    if (local_center) {
        void *cf_center = local_center();
        if (cf_center && (uint32_t)(uintptr_t)cf_center != ns_internal) {
            centers[center_count++] = (uint32_t)(uintptr_t)cf_center;
        }
    }

    for (c = 0; c < center_count; c++) {
        uint32_t entries = 0;
        uint32_t raw_count = 0;
        uint32_t raw_capacity = 0;
        int count;
        int capacity;

        if (!wk26_safe_read((const char *)(uintptr_t)centers[c] + 12, &entries, sizeof(entries)) ||
            !wk26_safe_read((const char *)(uintptr_t)centers[c] + 16, &raw_count, sizeof(raw_count)) ||
            !wk26_safe_read((const char *)(uintptr_t)centers[c] + 20, &raw_capacity, sizeof(raw_capacity))) {
            return -1;
        }
        count = (int)raw_count;
        capacity = (int)raw_capacity;
        if (check_center_table(entries, count, capacity) != 0 || validate_center_entries(entries, count) != 0) {
            return -1;
        }
        stats[5] = 1;
        stats[0]++;
        for (i = 0; i < count; i++) {
            uint64_t pair = 0;
            uint32_t observer = 0;
            uint32_t block = 0;
            BOOL old;

            if (!wk26_safe_read((const char *)entries + (size_t)i * CENTER_ENTRY_SIZE, &pair, sizeof(pair)) ||
                pair == 0) {
                continue;
            }
            stats[1]++;
            if (!wk26_safe_read((const char *)entries + (size_t)i * CENTER_ENTRY_SIZE + 16, &observer,
                                sizeof(observer))) {
                observer = 0;
            }
            if (!wk26_safe_read((const char *)entries + (size_t)i * CENTER_ENTRY_SIZE + 20, &block, sizeof(block))) {
                block = 0;
            }
            old = pointer_is_old(observer);
            if (!old && block) {
                uint32_t invoke = 0;

                if (wk26_safe_read((const char *)(uintptr_t)block + 12, &invoke, sizeof(invoke)) &&
                    address_in_old_image(invoke)) {
                    old = YES;
                }
            }
            if (old) {
                stats[2]++;
                observer_count = add_unique(observers, observer_count, observer);
            }
        }
    }
    stats[3] = observer_count;
    if (dry_run) {
        return 0;
    }
    for (i = 0; i < observer_count; i++) {
        [center removeObserver:(id)(uintptr_t)(uint32_t)observers[i]];
        stats[4]++;
    }
    return 0;
}
