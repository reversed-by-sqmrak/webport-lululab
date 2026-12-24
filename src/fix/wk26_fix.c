/*
 * fixes for the rebuilt webkit: abort signal collection, per site user
 * agents, media autoplay settings and the javascriptcore jit reservation
 * every structure offset here matches the 621.2.4 armv7 frameworks
 */
#include <ctype.h>
#include <dlfcn.h>
#include <mach/mach.h>
#include <mach-o/dyld.h>
#include <objc/message.h>
#include <objc/runtime.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>

#include "wk26_fix_site.h"

/* webkit functions the reference links against */
extern void *wk26_fast_malloc(size_t size) asm("__ZN3WTF10fastMallocEm");
extern void wk26_fast_free(void *ptr) asm("__ZN3WTF8fastFreeEPv");
extern void wk26_wtf_string_from_utf8(void *out, const char *bytes, unsigned length)
    asm("__ZN3WTF6StringC1ENSt3__14spanIKDuLm4294967295EEE");
extern void wk26_string_impl_destroy(void *impl, void *unused) asm("__ZN3WTF10StringImpl7destroyEPS0_");
extern int wk26_contains_impl_slow(const void *set, const void *ptr)
    asm("__ZNK3WTF20ConcurrentPtrHashSet16containsImplSlowEPv");
extern void wk26_marked_block_about_to_mark_slow(void *block, unsigned version, void *cell)
    asm("__ZN3JSC11MarkedBlock15aboutToMarkSlowEjPNS_8HeapCellE");
extern void wk26_slot_visitor_append_slow(void *visitor, void *cell, unsigned dependency)
    asm("__ZN3JSC11SlotVisitor10appendSlowEPNS_6JSCellEN3WTF10DependencyE");
extern void wk26_page_for_each_page(void *function) asm("__ZN7WebCore4Page11forEachPageERKN3WTF8FunctionIFvRS0_EEE");
extern void wk26_page_update_media_rate_restrictions(void *page)
    asm("__ZN7WebCore4Page40updateMediaElementRateChangeRestrictionsEv");

/* the five exported entry points and the two weak template instances */
int wk26_fix_setting_get(void *page, unsigned index);
void wk26_fix_setting_set(void *page, unsigned index, int enabled);
int wk26_fix_autoplay_pages(int enabled);
void wk26_fix_install(void);
void wk26_jit_install(void);

static void wk26_invariant_fail(void) __attribute__((noreturn));
static void wk26_invariant_fail(void)
{
    __builtin_trap();
}

static int wk26_concurrent_ptr_hash_set_contains(const void *set, const void *ptr)
{
    uint32_t key = (uint32_t)(uintptr_t)ptr;
    uint32_t hash;
    const uint8_t *table;
    uint32_t mask;
    uint32_t size;
    uint32_t index;
    uint32_t start;

    table = *(const uint8_t *const *)((const char *)set + 0x1c);
    if (*(const uint8_t *const *)((const char *)set + 0x20) == table)
        return wk26_contains_impl_slow(set, ptr);

    key += ~(key << 15);
    key ^= key >> 10;
    key += key << 3;
    key ^= key >> 6;
    key += ~(key << 11);
    key ^= key >> 16;
    hash = key;

    size = *(const uint32_t *)table;
    /* the 621.2.4 table keeps the mask at +8, not the +4 the old headers use */
    mask = *(const uint32_t *)(table + 8);
    start = hash & mask;
    index = start;
    for (;;) {
        const uint8_t *entry;

        if (index >= size)
            wk26_invariant_fail();
        entry = *(const uint8_t *const *)(table + 0x10 + index * 4);
        if (entry == ptr)
            return 1;
        if (!entry)
            return 0;
        index = (index + 1) & mask;
        if (index == start)
            wk26_invariant_fail();
    }
}

static int wk26_contains_opaque_root(void *visitor, void *ptr)
{
    void *set = *(void **)((char *)visitor + 0x3c);
    int found = wk26_concurrent_ptr_hash_set_contains(set, ptr);

    if (found && *(uint8_t *)((char *)visitor + 0x43) == 1) {
        void **vtable = *(void ***)visitor;

        ((void (*)(void *, void *))vtable[19])(visitor, ptr);
    }
    return found;
}

static void wk26_hash_table_clear(void *table);
static void wk26_weak_impl_deref(void *impl);

static void wk26_registered_event_listener_release(void *listener)
{
    uint32_t *refcount = (uint32_t *)listener;
    uint32_t old = *refcount;
    void *callback;

    if (old - 1 != 0) {
        *refcount = old - 1;
        return;
    }
    callback = ((void **)listener)[2];
    ((void **)listener)[2] = NULL;
    if (callback) {
        uint32_t *callback_refcount = (uint32_t *)((char *)callback + 8);

        if (*callback_refcount == 1) {
            void **vtable = *(void ***)callback;

            ((void (*)(void *))vtable[1])(callback);
        } else {
            *callback_refcount = *callback_refcount - 1;
        }
    }
    if (*refcount != 1)
        wk26_invariant_fail();
    wk26_fast_free(listener);
}

static void wk26_event_listener_vector_release(void *vector)
{
    uint32_t size = ((uint32_t *)vector)[2];
    void **buffer = *(void ***)vector;
    uint32_t i;

    for (i = 0; i < size; i++) {
        void *entry = buffer[i];

        buffer[i] = NULL;
        if (entry)
            wk26_registered_event_listener_release(entry);
    }
    if (buffer && buffer != (void **)((char *)vector + 12)) {
        *(void **)vector = NULL;
        ((uint32_t *)vector)[1] = 0;
        wk26_fast_free(buffer);
    }
}

static void wk26_event_listener_pair_release(void *pair)
{
    void *string;

    wk26_event_listener_vector_release((char *)pair + 4);
    string = *(void **)pair;
    *(void **)pair = NULL;
    if (string) {
        uint32_t old = __atomic_fetch_sub((uint32_t *)string, 2, __ATOMIC_ACQ_REL);

        if (old == 2)
            wk26_string_impl_destroy(string, NULL);
    }
}

static void wk26_event_target_data_destroy(void *data)
{
    uint32_t size = ((uint32_t *)data)[2];
    void **buffer = *(void ***)data;
    uint32_t i;

    for (i = 0; i < size; i++)
        wk26_event_listener_pair_release((char *)buffer + i * 20);
    if (buffer && buffer != (void **)((char *)data + 12)) {
        *(void **)data = NULL;
        ((uint32_t *)data)[1] = 0;
        wk26_fast_free(buffer);
    }
}

static void wk26_weak_impl_destroy(void *impl)
{
    *(uint32_t *)impl = 1;
    wk26_event_target_data_destroy((char *)impl + 8);
    wk26_fast_free(impl);
}

static void wk26_weak_impl_deref(void *impl)
{
    uint32_t old;

    if (!impl)
        return;
    old = __atomic_fetch_sub((uint32_t *)impl, 1, __ATOMIC_ACQ_REL);
    if (old == 1)
        wk26_weak_impl_destroy(impl);
}

static void wk26_list_node_destroy(void *node)
{
    void *impl = ((void **)node)[2];
    void *prev = ((void **)node)[0];
    void *next = ((void **)node)[1];

    ((void **)node)[2] = NULL;
    if (impl)
        wk26_weak_impl_deref(impl);
    *(void **)((char *)prev + 4) = next;
    *(void **)next = prev;
    ((void **)node)[0] = node;
    ((void **)node)[1] = node;
    wk26_fast_free(node);
}

static void wk26_hash_table_clear(void *table)
{
    uint32_t count = ((uint32_t *)table)[-1];
    void **buckets = (void **)table;
    uint32_t i;

    for (i = 0; i < count; i++) {
        void *node = buckets[i];

        if (node != (void *)-1) {
            buckets[i] = NULL;
            if (node)
                wk26_list_node_destroy(node);
        }
    }
    wk26_fast_free((char *)table - 16);
}

static void wk26_source_signals_clear(void *signals)
{
    void *table = *(void **)signals;

    if (table) {
        *(void **)signals = NULL;
        wk26_hash_table_clear(table);
    }
    ((uint32_t *)signals)[3] = 0;
    ((uint32_t *)signals)[4] = 0;
}

static int wk26_source_signals_empty_ignoring_null(void *signals)
{
    void *table = *(void **)signals;

    if (table && ((uint32_t *)table)[-3] != 0) {
        char *sentinel = (char *)signals + 4;
        char *link = *(char **)((char *)signals + 8);

        while (link != sentinel) {
            void *impl = *(void **)(link + 8);

            if (impl && *(void **)((char *)impl + 4) != NULL)
                return 0;
            link = *(char **)(link + 4);
            if (!link)
                wk26_invariant_fail();
        }
        wk26_source_signals_clear(signals);
    }
    return 1;
}

static void wk26_set_reason(void *reason, const char *text, uint32_t length)
{
    struct {
        const char *characters;
        uint32_t length;
    } *literal = reason;

    if (!literal)
        return;
    literal->characters = text;
    literal->length = length;
}

static __attribute__((noinline)) int
wk26_abort_signal_is_reachable(void *self, void *handle, void *context, void *visitor, void *reason)
{
    void *slot = *(void **)((char *)handle + 4);
    void *cell = *(void **)slot;
    void *signal = *(void **)((char *)cell + 0x14);
    void *following;

    (void)self;
    (void)context;
    if (*(uint8_t *)((char *)signal + 0x68) != 0)
        return 0;

    following = *(void **)((char *)signal + 0x2c);
    if (following && *(void **)((char *)following + 4) != NULL) {
        wk26_set_reason(reason, "Is Following Signal", 0x14);
        return 1;
    }

    if (*(uint8_t *)((char *)signal + 0x6a) == 1) {
        if (*(uint8_t *)((char *)signal + 0x69) == 1) {
            wk26_set_reason(reason, "Has Timeout And Abort Event Listener", 0x25);
            return 1;
        }
        if (*(uint8_t *)((char *)signal + 0x6b) == 1) {
            if (!wk26_source_signals_empty_ignoring_null((char *)signal + 0x30)) {
                wk26_set_reason(reason, "Has Source Signals And Abort Event Listener", 0x2c);
                return 1;
            }
        } else {
            int reachable = wk26_contains_opaque_root(visitor, signal);

            if (reachable)
                wk26_set_reason(reason, "Has Abort Event Listener And Is Referenced By Other Objects", 0x3c);
            return reachable;
        }
    }
    return wk26_contains_opaque_root(visitor, signal);
}

__attribute__((weak, used)) void
wk26_jsvalue_visit_abstract(void *self, void *visitor)
    asm("__ZNK7WebCore22JSValueInWrappedObject5visitIN3JSC19AbstractSlotVisitorEEEvRT_");

__attribute__((weak, used)) void
wk26_jsvalue_visit_abstract(void *self, void *visitor)
{
    void *weak = *(void **)((char *)self + 8);
    void *cell = NULL;
    void **vtable;

    if (weak && (*(uint8_t *)((char *)weak + 8) & 3) == 0)
        cell = *(void **)weak;
    vtable = *(void ***)visitor;
    ((void (*)(void *, void *))vtable[3])(visitor, cell);
}

__attribute__((weak, used)) void
wk26_jsvalue_visit_slot(void *self, void *visitor)
    asm("__ZNK7WebCore22JSValueInWrappedObject5visitIN3JSC11SlotVisitorEEEvRT_");

__attribute__((weak, used)) void
wk26_jsvalue_visit_slot(void *self, void *visitor)
{
    void *weak = *(void **)((char *)self + 8);
    uint32_t cell;
    uint32_t marked;

    if (!weak || (*(uint8_t *)((char *)weak + 8) & 3) != 0)
        return;
    cell = *(uint32_t *)weak;
    if (!cell)
        return;

    if (cell & 8) {
        marked = *(uint8_t *)(cell - 47);
    } else {
        void *block = (void *)(cell & 0xffffc000);
        uint32_t version = *(uint32_t *)((char *)visitor + 0x44);

        if (*(uint32_t *)((char *)block + 0x14) != version)
            wk26_marked_block_about_to_mark_slow(block, version, (void *)(uintptr_t)cell);
        marked = *(uint32_t *)(
            (char *)block + 0x1c + ((cell >> 9) & 0x1f) * 4
        );
        marked >>= (cell >> 4) & 0x1f;
    }
    if ((marked & 1) == 0 || *(uint32_t *)((char *)visitor + 0x58) != 0)
        wk26_slot_visitor_append_slow(visitor, (void *)(uintptr_t)cell, 0);
}

__attribute__((weak, used, section("__TEXT,__const"))) const float
wk26_headroom_from_image asm("__ZN7WebCore8Headroom9FromImageE") = 0.0f;

__attribute__((weak, used, section("__TEXT,__const"))) const float
wk26_headroom_none asm("__ZN7WebCore8Headroom4NoneE") = 1.0f;

static void wk26_noop_destroy(void *self)
{
    (void)self;
}

static void wk26_free_wrapper(void *self)
{
    wk26_fast_free(self);
}

typedef struct {
    const void *vtable;
    const int *enabled;
    int *count;
} wk26_autoplay_wrapper;

static void wk26_autoplay_page(void *self, void *page)
{
    wk26_autoplay_wrapper *wrapper = self;
    uint32_t *settings = *(uint32_t **)((char *)page + 0x44);
    int enabled = *wrapper->enabled;
    uint32_t value;

    value = settings[0x228 / 4] & 0xdfffffff;
    if (enabled)
        value += 0x20000000;
    settings[0x228 / 4] = value;
    value = settings[0x228 / 4] & 0xefffffff;
    if (enabled)
        value += 0x10000000;
    settings[0x228 / 4] = value;
    value = settings[0x228 / 4] & 0xbfffffff;
    if (enabled)
        value += 0x40000000;
    settings[0x228 / 4] = value;
    wk26_page_update_media_rate_restrictions(page);
    (*wrapper->count)++;
}

static void *const wk26_autoplay_vtable[] = {
    NULL,
    NULL,
    (void *)wk26_noop_destroy,
    (void *)wk26_free_wrapper,
    (void *)wk26_autoplay_page,
};

int wk26_fix_autoplay_pages(int enabled)
{
    wk26_autoplay_wrapper *wrapper = wk26_fast_malloc(sizeof(*wrapper));
    wk26_autoplay_wrapper *callable = wrapper;
    int count = 0;

    wrapper->vtable = &wk26_autoplay_vtable[2];
    wrapper->enabled = &enabled;
    wrapper->count = &count;
    wk26_page_for_each_page(&callable);
    if (callable) {
        void **vtable = *(void ***)callable;

        ((void (*)(void *))vtable[1])(callable);
    }
    return count;
}

static const uint32_t wk26_setting_words[6] = { 0x224, 0x224, 0x224, 0x228, 0x228, 0x228 };
static const uint32_t wk26_setting_shifts[6] = { 16, 22, 12, 29, 28, 30 };

int wk26_fix_setting_get(void *page, unsigned index)
{
    uint32_t *settings;

    if (!page || index > 5)
        return -1;
    settings = *(uint32_t **)((char *)page + 0x44);
    return (settings[wk26_setting_words[index] / 4] >> wk26_setting_shifts[index]) & 1;
}

void wk26_fix_setting_set(void *page, unsigned index, int enabled)
{
    uint32_t *settings;
    uint32_t word;
    uint32_t shift;

    if (!page || index > 5)
        return;
    settings = *(uint32_t **)((char *)page + 0x44);
    word = wk26_setting_words[index] / 4;
    shift = wk26_setting_shifts[index];
    if (enabled)
        settings[word] |= 1u << shift;
    else
        settings[word] &= ~(1u << shift);
}

static int wk26_user_agent_mode = -1;
static IMP wk26_saved_user_agent = NULL;

static id wk26_send_if_responds(id object, const char *selector_name)
{
    SEL selector;
    Class cls;

    if (!object)
        return nil;
    selector = sel_registerName(selector_name);
    cls = object_getClass(object);
    if (!class_respondsToSelector(cls, selector))
        return nil;
    return objc_msgSend(object, selector);
}

static int wk26_user_agent_mode_auto(void)
{
    char mode[64];
    int decided = 0;

    if (wk26_user_agent_mode > -1)
        return wk26_user_agent_mode;

    strcpy(mode, "auto");
    {
        FILE *file = fopen("/Library/WK26/UserAgent", "r");

        if (file) {
            char line[1200];

            while (fgets(line, (int)sizeof(line), file)) {
                size_t length = strlen(line);

                while (length && (line[length - 1] == '\r' || line[length - 1] == '\n'))
                    line[--length] = '\0';
                if (length >= 5 && memcmp(line, "mode=", 5) == 0) {
                    const char *value = line + 5;

                    if (strlen(value) < sizeof(mode)) {
                        strncpy(mode, value, sizeof(mode) - 1);
                        mode[sizeof(mode) - 1] = '\0';
                    } else {
                        strcpy(mode, "auto");
                    }
                    decided = 1;
                    break;
                }
            }
            fclose(file);
        }
    }
    if (!decided || mode[0] == '\0')
        strcpy(mode, "auto");
    wk26_user_agent_mode = strcmp(mode, "auto") == 0;
    return wk26_user_agent_mode;
}

static int wk26_user_agent_should_use_original(id self)
{
    id custom = wk26_send_if_responds(self, "customUserAgent");

    if (!custom)
        return 0;
    {
        Class defaults_class = objc_getClass("NSUserDefaults");

        if (!defaults_class)
            return 1;
        {
            id defaults = objc_msgSend((id)defaults_class, sel_registerName("standardUserDefaults"));

            if (!defaults)
                return 1;
            {
                Class string_class = objc_getClass("NSString");
                id key = objc_msgSend((id)string_class, sel_registerName("stringWithUTF8String:"), "UserAgent");
                id value = objc_msgSend(defaults, sel_registerName("stringForKey:"), key);

                if (!value)
                    return 1;
                return objc_msgSend(custom, sel_registerName("isEqualToString:"), value) == nil;
            }
        }
    }
}

static void *wk26_user_agent_string(void *out, id self, SEL command)
{
    char host[256];
    char path[64];
    const char *host_text = NULL;
    const char *site_ua;
    id main_frame;
    id data_source;
    id request;
    id url;
    id host_object;
    id path_object;
    const char *host_chars;
    const char *path_chars;

    if (wk26_user_agent_mode_auto() == 0) {
        ((void *(*)(void *, id, SEL))wk26_saved_user_agent)(out, self, command);
        return out;
    }
    if (wk26_user_agent_should_use_original(self)) {
        ((void *(*)(void *, id, SEL))wk26_saved_user_agent)(out, self, command);
        return out;
    }

    memset(host, 0, sizeof(host));
    memset(path, 0, sizeof(path));
    main_frame = wk26_send_if_responds(self, "mainFrame");
    if (main_frame) {
        data_source = wk26_send_if_responds(main_frame, "provisionalDataSource");
        if (!data_source)
            data_source = wk26_send_if_responds(main_frame, "dataSource");
        if (data_source) {
            request = wk26_send_if_responds(data_source, "request");
            url = wk26_send_if_responds(request, "URL");
            if (url) {
                host_object = wk26_send_if_responds(url, "host");
                if (host_object) {
                    host_chars = (const char *)wk26_send_if_responds(host_object, "UTF8String");
                    if (host_chars && *host_chars) {
                        strncpy(host, host_chars, 255);
                        host[255] = '\0';
                        path_object = wk26_send_if_responds(url, "path");
                        path_chars = (const char *)wk26_send_if_responds(path_object, "UTF8String");
                        if (path_chars) {
                            strncpy(path, path_chars, 63);
                            path[63] = '\0';
                        }
                        host_text = host;
                    }
                }
            }
        }
    }
    if (!host_text || !*host_text) {
        ((void *(*)(void *, id, SEL))wk26_saved_user_agent)(out, self, command);
        return out;
    }

    site_ua = wk26_site_user_agent(host_text, path);
    if (!site_ua) {
        ((void *(*)(void *, id, SEL))wk26_saved_user_agent)(out, self, command);
        return out;
    }
    wk26_wtf_string_from_utf8(out, site_ua, (unsigned)strlen(site_ua));
    return out;
}

struct wk26_jit_patch {
    const char *name;
    uint32_t offset;
    const char *pattern;
};

static const struct wk26_jit_patch wk26_jit_patches[3] = {
    { "BaselineJITPlan::compileInThreadImpl(effort)", 0x4ce976, "f0b503af4df8048dadf5347d" },
    { "threadSpecificAssemblerData()", 0x5a10e, "90b501af83b04df66874c0f2" },
    { "CodeBlock::bytecodeCost()", 0x948e8, "806a704700bf00bf90b501af" },
};

static uintptr_t wk26_jit_slide;
static int wk26_jit_image_found;
static int wk26_jit_installed;
static int wk26_jit_cap_set;
static uint32_t wk26_jit_cap;
static void *wk26_jit_baseline_original;
static void *wk26_jit_thread_specific;
static void *wk26_jit_bytecode_cost;

static unsigned char wk26_hex_high(char c)
{
    unsigned value = 15;

    if ((unsigned)(c - 'a') < 6)
        value = (unsigned char)c + 9;
    if ((unsigned)(c - '0') < 10)
        value = (unsigned char)c;
    return (unsigned char)(value << 4);
}

static unsigned char wk26_hex_low(char c)
{
    int value = -1;

    if ((unsigned)(c - 'a') < 6)
        value = (unsigned char)c - 87;
    if ((unsigned)(c - '0') < 10)
        value = (unsigned char)c - 48;
    return (unsigned char)value;
}

static void *wk26_find_jit_patch(const struct wk26_jit_patch *patch)
{
    uintptr_t base;
    const char *hex;
    size_t count;
    const uint8_t *bytes;
    size_t i;

    if (!wk26_jit_image_found)
        return NULL;
    base = wk26_jit_slide + patch->offset;
    hex = patch->pattern;
    count = strlen(hex) >> 1;
    if (!count)
        return (void *)(base | 1);
    bytes = (const uint8_t *)base;
    for (i = 0; i < count; i++) {
        unsigned char expected = (unsigned char)(wk26_hex_high(hex[i * 2]) | wk26_hex_low(hex[i * 2 + 1]));

        if (bytes[i] != expected)
            return NULL;
    }
    return (void *)(base | 1);
}

static void *wk26_jit_replace(void *plan, unsigned effort)
{
    void *code_block = *(void **)((char *)plan + 0x1c);
    void *result;

    if (code_block) {
        void *vm = *(void **)((char *)code_block + 0x3c);
        uint32_t plan_vm = *(uint32_t *)((char *)plan + 0x18);
        uint32_t cost = 0;

        if ((void *)(uintptr_t)plan_vm == vm && wk26_jit_bytecode_cost)
            cost = ((uint32_t (*)(void *))wk26_jit_bytecode_cost)(code_block);
        if ((void *)(uintptr_t)plan_vm == vm && wk26_jit_cap != 0 && effort == 0 && cost > wk26_jit_cap)
            result = NULL;
        else
            result = ((void *(*)(void *, unsigned))wk26_jit_baseline_original)(plan, effort);
    } else {
        result = ((void *(*)(void *, unsigned))wk26_jit_baseline_original)(plan, effort);
    }

    if (wk26_jit_thread_specific) {
        uint32_t *key = ((uint32_t *(*)(void))wk26_jit_thread_specific)();
        void *data = pthread_getspecific((pthread_key_t)*key);

        if (data) {
            uint32_t capacity = *(uint32_t *)((char *)data + 0x84);

            if (wk26_jit_cap_set && capacity > 0x100000) {
                void *buffer = *(void **)data;

                if (buffer && buffer != (char *)data + 4) {
                    wk26_fast_free(buffer);
                    *(void **)data = (char *)data + 4;
                    *(uint32_t *)((char *)data + 0x84) = 128;
                }
            }
        }
    }
    return result;
}

static void wk26_find_jit_image(void)
{
    uint32_t count = _dyld_image_count();
    uint32_t i;

    for (i = 0; i < count; i++) {
        const char *name = _dyld_get_image_name(i);

        if (name && strcmp(name, "/var/wkd/JavaScriptCore.framework/JavaScriptCore") == 0) {
            wk26_jit_slide = (uintptr_t)_dyld_get_image_vmaddr_slide(i);
            wk26_jit_image_found = 1;
            break;
        }
    }
}

void wk26_jit_install(void)
{
    int (*mshook)(void *, void *, void **);
    void *baseline;
    const char *env;

    if (wk26_jit_installed)
        return;
    wk26_jit_installed = 1;

    wk26_find_jit_image();
    mshook = (int (*)(void *, void *, void **))dlsym(RTLD_DEFAULT, "MSHookFunction");
    baseline = wk26_find_jit_patch(&wk26_jit_patches[0]);
    wk26_jit_thread_specific = wk26_find_jit_patch(&wk26_jit_patches[1]);
    wk26_jit_bytecode_cost = wk26_find_jit_patch(&wk26_jit_patches[2]);

    env = getenv("JSC_jitMemoryReservationSize");
    if (env && strtoul(env, NULL, 0) >= 0x100000)
        wk26_jit_cap = (uint32_t)(strtoul(env, NULL, 0) >> 4);
    else
        wk26_jit_cap = 0x100000;
    wk26_jit_cap_set = 1;

    if (mshook && baseline && wk26_jit_thread_specific)
        mshook(baseline, (void *)wk26_jit_replace, &wk26_jit_baseline_original);
}

void wk26_fix_install(void)
{
    static int installed;
    void *webcore;
    void *vtable;
    void *is_reachable;
    void *finalize;
    void *slot;

    if (installed)
        return;
    installed = 1;

    {
        Class webview = objc_getClass("WebView");
        SEL selector = sel_registerName("_userAgentString");

        if (webview) {
            Method method = class_getInstanceMethod(webview, selector);

            if (method) {
                wk26_saved_user_agent = method_getImplementation(method);
                method_setImplementation(method, (IMP)wk26_user_agent_string);
            }
        }
    }
    wk26_jit_install();

    webcore = dlopen("/var/wkd/WebCore.framework/WebCore", RTLD_LAZY | RTLD_NOLOAD);
    if (!webcore)
        return;
    vtable = dlsym(webcore, "_ZTVN7WebCore18JSAbortSignalOwnerE");
    is_reachable = dlsym(webcore,
        "_ZN7WebCore18JSAbortSignalOwner26isReachableFromOpaqueRootsEN3JSC6HandleINS1_7UnknownEEEPvRNS1_19AbstractSlotVisitorEPN3WTF12ASCIILiteralE");
    finalize = dlsym(webcore,
        "_ZN7WebCore18JSAbortSignalOwner8finalizeEN3JSC6HandleINS1_7UnknownEEEPv");
    if (!vtable || !is_reachable || !finalize)
        return;

    slot = (char *)vtable + 16;
    if (*(void **)slot != is_reachable || *(void **)((char *)vtable + 20) != finalize)
        return;
    vm_protect(mach_task_self(), (vm_address_t)slot & ~(vm_address_t)0xfff, 0x1000, 0, 3);
    *(void **)slot = (void *)(uintptr_t)&wk26_abort_signal_is_reachable;
}
