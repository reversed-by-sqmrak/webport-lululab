#include <dlfcn.h>
#include <math.h>
#include <mach/mach.h>
#include <mach/mach_host.h>
#include <mach/task.h>
#include <mach/task_info.h>
#include <pthread.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/types.h>
#include <unistd.h>
#include <libkern/OSAtomic.h>
#include <dispatch/dispatch.h>

#include "wk26_compat.h"

typedef uint32_t wk26_thread_identifier;

static pthread_key_t g_wk26_tid_key;
static pthread_once_t g_wk26_tid_once = PTHREAD_ONCE_INIT;
static volatile int32_t g_wk26_next_tid;
static pthread_mutex_t g_wk26_static_mutex = PTHREAD_MUTEX_INITIALIZER;

static pthread_once_t g_wk26_host_once_control = PTHREAD_ONCE_INIT;
static host_basic_info_data_t g_wk26_host_info;

typedef struct {
    void (*entry)(void *);
    void *argument;
    char name[64];
    wk26_thread_identifier tid;
} wk26_thread_start;

static void wk26_tid_key_init(void)
{
    pthread_key_create(&g_wk26_tid_key, NULL);
}

static wk26_thread_identifier wk26_allocate_tid(void)
{
    return (wk26_thread_identifier)OSAtomicAdd32(1, &g_wk26_next_tid);
}

static void *wk26_thread_trampoline(void *context)
{
    wk26_thread_start *start = (wk26_thread_start *)context;
    void (*entry)(void *) = start->entry;
    void *argument = start->argument;
    wk26_thread_identifier tid = start->tid;

    pthread_once(&g_wk26_tid_once, wk26_tid_key_init);
    pthread_setspecific(g_wk26_tid_key, (void *)(uintptr_t)tid);
    if (start->name[0] != '\0')
        pthread_setname_np(start->name);
    free(start);
    entry(argument);
    return NULL;
}

static void wk26_host_once(void)
{
    mach_port_t host = mach_host_self();
    mach_msg_type_number_t count = HOST_BASIC_INFO_COUNT;

    host_info(host, HOST_BASIC_INFO, (host_info_t)&g_wk26_host_info, &count);
    mach_port_deallocate(mach_task_self(), host);
}

static void wk26_mutex_construct(void *self)
{
    pthread_mutexattr_t attributes;

    pthread_mutexattr_init(&attributes);
    pthread_mutexattr_settype(&attributes, PTHREAD_MUTEX_NORMAL);
    pthread_mutex_init((pthread_mutex_t *)self, &attributes);
    pthread_mutexattr_destroy(&attributes);
}

void *wk26_wtf_current_thread(void) __asm__("__ZN3WTF13currentThreadEv");
void *wk26_wtf_current_thread(void)
{
    void *tid;

    pthread_once(&g_wk26_tid_once, wk26_tid_key_init);
    tid = pthread_getspecific(g_wk26_tid_key);
    if (tid == NULL) {
        tid = (void *)(uintptr_t)wk26_allocate_tid();
        pthread_setspecific(g_wk26_tid_key, tid);
    }
    return tid;
}

wk26_thread_identifier wk26_wtf_create_thread(void (*entry)(void *), void *argument,
                                              const char *name)
    __asm__("__ZN3WTF12createThreadEPFvPvES0_PKc");
wk26_thread_identifier wk26_wtf_create_thread(void (*entry)(void *), void *argument,
                                              const char *name)
{
    wk26_thread_start *start;
    pthread_t thread;
    wk26_thread_identifier tid;

    if (entry == NULL)
        return 0;
    start = (wk26_thread_start *)calloc(1, sizeof(*start));
    if (start == NULL)
        return 0;
    start->entry = entry;
    start->argument = argument;
    if (name != NULL)
        strncpy(start->name, name, sizeof(start->name) - 1);

    pthread_once(&g_wk26_tid_once, wk26_tid_key_init);
    tid = wk26_allocate_tid();
    start->tid = tid;
    if (pthread_create(&thread, NULL, wk26_thread_trampoline, start) != 0) {
        free(start);
        return 0;
    }
    pthread_detach(thread);
    return tid;
}

void *wk26_wtf_mutex_construct(void *self) __asm__("__ZN3WTF5MutexC1Ev");
void *wk26_wtf_mutex_construct(void *self)
{
    wk26_mutex_construct(self);
    return self;
}

void *wk26_wtf_mutex_construct_base(void *self) __asm__("__ZN3WTF5MutexC2Ev");
void *wk26_wtf_mutex_construct_base(void *self)
{
    wk26_mutex_construct(self);
    return self;
}

void *wk26_wtf_condition_construct(void *self) __asm__("__ZN3WTF15ThreadConditionC1Ev");
void *wk26_wtf_condition_construct(void *self)
{
    pthread_cond_init((pthread_cond_t *)self, NULL);
    return self;
}

void *wk26_wtf_condition_construct_base(void *self) __asm__("__ZN3WTF15ThreadConditionC2Ev");
void *wk26_wtf_condition_construct_base(void *self)
{
    pthread_cond_init((pthread_cond_t *)self, NULL);
    return self;
}

int wk26_wtf_lock_static_mutex(void) __asm__("__ZN3WTF36lockAtomicallyInitializedStaticMutexEv");
int wk26_wtf_lock_static_mutex(void)
{
    return pthread_mutex_lock(&g_wk26_static_mutex);
}

int wk26_wtf_unlock_static_mutex(void) __asm__("__ZN3WTF38unlockAtomicallyInitializedStaticMutexEv");
int wk26_wtf_unlock_static_mutex(void)
{
    return pthread_mutex_unlock(&g_wk26_static_mutex);
}

void wk26_wtf_call_on_main_thread(void (*function)(void *), void *argument)
    __asm__("__ZN3WTF16callOnMainThreadEPFvPvES0_");
void wk26_wtf_call_on_main_thread(void (*function)(void *), void *argument)
{
    if (function == NULL)
        return;
    dispatch_async(dispatch_get_main_queue(), ^{
        function(argument);
    });
}

char *wk26_wtf_number_to_string(double value, char *buffer) __asm__("__ZN3WTF14numberToStringEdPc");
char *wk26_wtf_number_to_string(double value, char *buffer)
{
    typedef void (*number_to_string_and_size_fn)(void *, double, void *);
    static number_to_string_and_size_fn number_to_string_and_size;
    char array[124];
    struct {
        const char *data;
        uint32_t size;
    } result;

    if (number_to_string_and_size == NULL) {
        number_to_string_and_size = (number_to_string_and_size_fn)dlsym(
            RTLD_DEFAULT, "_ZN3WTF21numberToStringAndSizeEdRNSt3__15arrayIcLm124EEE");
    }
    if (number_to_string_and_size != NULL) {
        uint32_t length;

        result.data = NULL;
        result.size = 0;
        number_to_string_and_size(&result, value, array);
        length = result.size;
        if (length > 95)
            length = 95;
        memcpy(buffer, result.data, length);
        buffer[length] = '\0';
    } else {
        snprintf(buffer, 96, "%.17g", value);
    }
    return buffer;
}

unsigned wk26_webcore_system_total_memory(void) __asm__("__ZN7WebCore17systemTotalMemoryEv");
unsigned wk26_webcore_system_total_memory(void)
{
    double rounded;

    pthread_once(&g_wk26_host_once_control, wk26_host_once);
    if (g_wk26_host_info.max_mem == 0)
        return 0;
    rounded = ceil(log2((double)(uint64_t)g_wk26_host_info.max_mem));
    return (unsigned)exp2(rounded);
}

void *wk26_webcore_current_cookie_storage(void *storage)
    __asm__("__ZN7WebCore26currentCFHTTPCookieStorageEv");
void *wk26_webcore_current_cookie_storage(void *storage)
{
    typedef void *(*get_default_cookie_storage_fn)(CFAllocatorRef);
    static get_default_cookie_storage_fn get_default_cookie_storage;
    void **result = (void **)storage;

    if (result == NULL)
        return NULL;
    if (get_default_cookie_storage == NULL) {
        get_default_cookie_storage = (get_default_cookie_storage_fn)dlsym(
            RTLD_DEFAULT, "CFHTTPCookieStorageGetDefault");
    }
    if (get_default_cookie_storage == NULL) {
        *result = NULL;
        return NULL;
    }
    *result = get_default_cookie_storage(kCFAllocatorDefault);
    if (*result != NULL)
        *result = (void *)CFRetain(*result);
    return storage;
}

static uint8_t g_wk26_memory_logging;

int wk26_webkit_task_memory(void) __asm__("__ZN6WebKit13MemoryMeasure10taskMemoryEv");
int wk26_webkit_task_memory(void)
{
    task_basic_info_32_data_t info;
    mach_msg_type_number_t count = TASK_BASIC_INFO_32_COUNT;

    if (g_wk26_memory_logging != 1)
        return 0;
    if (task_info(mach_task_self(), TASK_BASIC_INFO_32, (task_info_t)&info, &count) != KERN_SUCCESS)
        return -1;
    return (int)info.resident_size;
}

void wk26_webkit_memory_logging(bool enabled)
    __asm__("__ZN6WebKit13MemoryMeasure13enableLoggingEb");
void wk26_webkit_memory_logging(bool enabled)
{
    g_wk26_memory_logging = enabled ? 1 : 0;
}

bool wk26_webkit_memory_logging_enabled(void)
    __asm__("__ZN6WebKit13MemoryMeasure16isLoggingEnabledEv");
bool wk26_webkit_memory_logging_enabled(void)
{
    return g_wk26_memory_logging != 0;
}

void wk26_webkit_memory_measure_destructor(void *self)
    __asm__("__ZN6WebKit13MemoryMeasureD1Ev");
void wk26_webkit_memory_measure_destructor(void *self)
{
    (void)self;
}

void wk26_webkit_memory_measure_destructor_base(void *self)
    __asm__("__ZN6WebKit13MemoryMeasureD2Ev");
void wk26_webkit_memory_measure_destructor_base(void *self)
{
    (void)self;
}
