#import "wk26_stubs.h"
#include <sqlite3.h>
#include <mach-o/dyld.h>
#include <sys/syslimits.h>
#include <sys/resource.h>
#include <sys/uio.h>
#include <sys/attr.h>
#include <sys/xattr.h>

/* declarations for private cf and security functions that ios 6 does not export in headers */
extern CFTypeRef MGCopyAnswer(CFStringRef question, CFDictionaryRef options);
extern CFHTTPCookieStorageRef _CFHTTPCookieStorageGetDefault(CFAllocatorRef allocator);
extern CFHTTPCookieStorageRef _CFHTTPCookieStorageCreateInMemory(CFAllocatorRef allocator, CFStringRef identifier);
extern CFArrayRef _CFHTTPCookieStorageCopyCookiesForURLWithMainDocumentURL(CFHTTPCookieStorageRef storage, CFURLRef url, CFURLRef mainDocumentURL, Boolean sendSecureCookies);
extern CFArrayRef _CFHTTPParsedCookiesWithResponseHeaderFields(CFAllocatorRef allocator, CFDictionaryRef headerFields, CFURLRef url);
extern CFArrayRef CFHTTPCookieStorageCopyCookiesForURL(CFHTTPCookieStorageRef storage, CFURLRef url, CFURLRef mainDocumentURL);
extern CFArrayRef CFHTTPCookieCreateWithResponseHeaderFields(CFAllocatorRef allocator, CFDictionaryRef headerFields, CFURLRef url);
extern CFURLCacheRef CFURLCacheCopySharedURLCache(void);
extern void CFURLCacheSetDiskCapacity(CFURLCacheRef cache, CFIndex capacity);
extern void CFURLCacheSetMemoryCapacity(CFURLCacheRef cache, CFIndex capacity);
extern CFURLCacheRef _CFURLStorageSessionCopyCache(CFAllocatorRef allocator, CFURLStorageSessionRef session);
extern Boolean _CFHostIsDomainTopLevel(CFStringRef domain);
extern Boolean _CFNetworkIsKnownHSTSHostWithSession(CFURLRef url, CFURLStorageSessionRef session);
extern CFDataRef _CFCachedURLResponseGetMemMappedData(CFCachedURLResponseRef response);
extern void _CFCachedURLResponseSetBecameFileBackedCallBackBlock(CFCachedURLResponseRef response, void (^block)(CFCachedURLResponseRef), dispatch_queue_t queue);
extern CFDataRef _CFURLConnectionCopyTimingData(CFURLConnectionRef connection);
extern Boolean _CFRunLoopSetPerCalloutAutoreleasepoolEnabled(Boolean enabled);
extern CFArrayRef UTTypeCopyAllTagsWithClass(CFStringRef inUTI, CFStringRef inTagClass);
extern Boolean UTTypeIsDeclared(CFStringRef inUTI);
extern CFDictionaryRef UTTypeCopyDeclaration(CFStringRef inUTI);
extern const CFStringRef kUTTypeTagSpecificationKey;
extern OSStatus SecTrustEvaluate(SecTrustRef trust, SecTrustResultType *result);

static uint64_t wk26_timebase_numer;
static uint64_t wk26_timebase_denom;
static pthread_once_t wk26_timebase_once = PTHREAD_ONCE_INIT;

static void wk26_timebase_init(void)
{
    mach_timebase_info_data_t info;
    if (mach_timebase_info(&info) == KERN_SUCCESS) {
        wk26_timebase_numer = info.numer;
        wk26_timebase_denom = info.denom;
    } else {
        wk26_timebase_numer = 1;
        wk26_timebase_denom = 1;
    }
}

double __exp10(double value)
{
    return pow(10.0, value);
}

float __exp10f(float value)
{
    return powf(10.0f, value);
}

typedef struct {
    double sinval;
    double cosval;
} wk26_double2;

typedef struct {
    float sinval;
    float cosval;
} wk26_float2;

wk26_double2 __sincos_stret(double value)
{
    wk26_double2 result;
    result.sinval = sin(value);
    result.cosval = cos(value);
    return result;
}

wk26_float2 __sincosf_stret(float value)
{
    wk26_float2 result;
    result.sinval = sinf(value);
    result.cosval = cosf(value);
    return result;
}

extern int32_t OSAtomicAdd32Barrier(int32_t amount, volatile int32_t *value);

int32_t OSAtomicIncrement32Barrier(int32_t *value)
{
    return OSAtomicAdd32Barrier(1, value);
}

void *_platform_memmove(void *dst, const void *src, size_t len)
{
    return memmove(dst, src, len);
}

void *_platform_memset(void *dst, int value, size_t len)
{
    return memset(dst, value, len);
}

void _platform_memset_pattern16(void *dst, const void *pattern, size_t len)
{
    memset_pattern16(dst, pattern, len);
}

dispatch_queue_attr_t dispatch_queue_attr_make_with_qos_class(dispatch_queue_attr_t attr, dispatch_qos_class_t qosClass, int relativePriority)
{
    return attr;
}

int pthread_attr_set_qos_class_np(pthread_attr_t *attr, qos_class_t qosClass, int relativePriority)
{
    return 0;
}

int pthread_set_qos_class_self_np(qos_class_t qosClass, int relativePriority)
{
    return 0;
}

int pthread_get_qos_class_np(pthread_t thread, qos_class_t *qosClass, int *relativePriority)
{
    if (qosClass)
        *qosClass = QOS_CLASS_UNSPECIFIED;
    if (relativePriority)
        *relativePriority = 0;
    return 0;
}

dispatch_block_t dispatch_block_create_with_qos_class(dispatch_block_flags_t flags, dispatch_qos_class_t qosClass, int relativePriority, dispatch_block_t block)
{
    return block ? Block_copy(block) : NULL;
}

void dispatch_activate(dispatch_object_t object)
{
    if (object)
        dispatch_resume(object);
}

unsigned char _dispatch_source_type_memorypressure[0x100];

static void wk26_init_memorypressure_type(void) __attribute__((constructor));
static void wk26_init_memorypressure_type(void)
{
    memcpy(_dispatch_source_type_memorypressure, &_dispatch_source_type_data_add, sizeof(_dispatch_source_type_memorypressure));
}

void cache_simulate_memory_warning_event(void)
{
}

CFTypeRef CFAutorelease(CFTypeRef value)
{
    if (value)
        [(id)value autorelease];
    return value;
}

NSArray *__NSArray0__;
NSDictionary *__NSDictionary0__;

static void wk26_init_empty_collections(void) __attribute__((constructor));
static void wk26_init_empty_collections(void)
{
    __NSArray0__ = [[NSArray alloc] init];
    __NSDictionary0__ = [[NSDictionary alloc] init];
}

void *wk26_dispatch_source_create(dispatch_source_type_t type, uintptr_t handle, uintptr_t mask, dispatch_queue_t queue)
{
    static void *realSourceCreate;
    if (!realSourceCreate) {
        realSourceCreate = dlsym(RTLD_DEFAULT, "dispatch_source_create");
        if (!realSourceCreate)
            return NULL;
    }
    dispatch_source_type_t actualType = type;
    uintptr_t actualMask = mask;
    if (type == (dispatch_source_type_t)&_dispatch_source_type_memorypressure) {
        actualType = &_dispatch_source_type_vm;
        actualMask = 0;
    }
    void *result = ((void *(*)(dispatch_source_type_t, uintptr_t, uintptr_t, dispatch_queue_t))realSourceCreate)(actualType, handle, actualMask, queue);
    if (!result && actualMask)
        result = ((void *(*)(dispatch_source_type_t, uintptr_t, uintptr_t, dispatch_queue_t))realSourceCreate)(actualType, handle, 0, queue);
    return result;
}


void WTFInvokeCrashHook(void)
{
}

void WKWindowFirstResponder(void)
{
}

void WKWindowMakeFirstResponder(void)
{
}

void WKWindowPrepareForDrawing(void)
{
}

void WebKitSetIsClassic(void)
{
}

void GSFontPurgeFontCache(void)
{
}

int IOSurfaceAcceleratorTransformSurface(void)
{
    return -1;
}

bool MGGetBoolAnswer(CFStringRef question)
{
    CFTypeRef answer = MGCopyAnswer(question, NULL);
    if (!answer)
        return false;
    bool result = CFGetTypeID(answer) == CFBooleanGetTypeID() && CFBooleanGetValue((CFBooleanRef)answer);
    CFRelease(answer);
    return result;
}

int MGGetSInt32Answer(CFStringRef question, int defaultValue)
{
    CFTypeRef answer = MGCopyAnswer(question, NULL);
    if (!answer)
        return defaultValue;
    SInt32 value = defaultValue;
    if (CFGetTypeID(answer) == CFNumberGetTypeID())
        CFNumberGetValue((CFNumberRef)answer, kCFNumberSInt32Type, &value);
    CFRelease(answer);
    return value;
}

int MGGetFloat32Answer(CFStringRef question, float defaultValue)
{
    CFTypeRef answer = MGCopyAnswer(question, NULL);
    if (!answer)
        return *(int *)&defaultValue;
    float value = defaultValue;
    if (CFGetTypeID(answer) == CFNumberGetTypeID())
        CFNumberGetValue((CFNumberRef)answer, kCFNumberFloat32Type, &value);
    CFRelease(answer);
    return *(int *)&value;
}

void os_release(void *object)
{
}

void *os_retain(void *object)
{
    return object;
}

os_log_t _os_log_create(void *dso, const char *subsystem, const char *category)
{
    return (os_log_t)_os_log_default;
}

void _os_log_internal(void *dso, os_log_t log, os_log_type_t type, const char *message, ...)
{
}

void os_log_with_args(void *dso, os_log_type_t type, const char *message, va_list args, void *log)
{
}

bool os_variant_allows_internal_security_policies(const char *variant)
{
    return false;
}

bool _os_feature_enabled_impl(void)
{
    return false;
}

void os_fault_with_payload(uint32_t reason, uint64_t flags, const char *message, ...)
{
}

void abort_with_reason(const char *reason, ...)
{
    __builtin_trap();
}

int sandbox_extension_issue_generic(const char *directory, uint64_t flags, const char *path, uint64_t pathLength, char *buffer, size_t bufferSize)
{
    return 0;
}

int timingsafe_bcmp(const void *b1, const void *b2, size_t len)
{
    const unsigned char *p1 = b1;
    const unsigned char *p2 = b2;
    unsigned char difference = 0;
    for (size_t index = 0; index < len; index++)
        difference |= p1[index] ^ p2[index];
    return difference ? 1 : 0;
}

int memset_s(void *dst, rsize_t dstSize, int value, rsize_t count)
{
    if (!dst)
        return EINVAL;
    if (count < dstSize)
        dstSize = count;
    memset(dst, value, dstSize);
    return 0;
}

const char *sqlite3_errstr(int error)
{
    switch (error & 0xff) {
    case 0: return "not an error";
    case 1: return "SQL logic error or missing database";
    case 2: return "internal error";
    case 3: return "access permission denied";
    case 4: return "callback requested query abort";
    case 5: return "database is locked";
    case 6: return "database table is locked";
    case 7: return "out of memory";
    case 8: return "attempt to write a readonly database";
    case 9: return "interrupted";
    case 10: return "disk I/O error";
    case 11: return "database disk image is malformed";
    case 12: return "unknown operation";
    case 13: return "database or disk is full";
    case 14: return "unable to open database file";
    case 15: return "locking protocol";
    case 16: return "empty";
    case 17: return "database schema has changed";
    case 18: return "string or blob too big";
    case 19: return "constraint failed";
    case 20: return "datatype mismatch";
    case 21: return "library routine called out of sequence";
    case 22: return "large file support is disabled";
    case 23: return "authorization denied";
    case 24: return "auxiliary database format error";
    case 25: return "bind or column index out of range";
    case 26: return "file is encrypted or is not a database";
    default: return "unknown error";
    }
}

int sqlite3_bind_blob64(sqlite3_stmt *statement, int index, const void *data, sqlite3_uint64 length, void (*destructor)(void *))
{
    static int (*realBindBlob)(sqlite3_stmt *, int, const void *, int, void (*)(void *)) = NULL;
    if (length >= 0x80000000u) {
        if (destructor)
            destructor((void *)data);
        return 18;
    }
    if (!realBindBlob)
        realBindBlob = dlsym(RTLD_DEFAULT, "sqlite3_bind_blob");
    if (!realBindBlob)
        return 21;
    return realBindBlob(statement, index, data, (int)length, destructor);
}

OSStatus SecTrustGetTrustResult(SecTrustRef trust, SecTrustResultType *result)
{
    if (!trust || !result)
        return errSecParam;
    return SecTrustEvaluate(trust, result);
}

CFStringRef SecCertificateGetSignatureHashAlgorithm(SecCertificateRef certificate)
{
    return CFSTR("SecSignatureHashAlgorithmSHA256");
}

OSStatus SecTrustSerialize(SecTrustRef trust, CFDataRef *serialized)
{
    if (serialized)
        *serialized = NULL;
    return 0;
}

OSStatus SecTrustDeserialize(CFDataRef data, SecTrustRef *trust)
{
    if (trust)
        *trust = NULL;
    return 0;
}

OSStatus SecTrustSetClientAuditToken(SecTrustRef trust, CFDataRef token)
{
    return errSecSuccess;
}

Boolean UTTypeIsDeclared(CFStringRef inUTI)
{
    if (!inUTI)
        return false;
    CFDictionaryRef declaration = UTTypeCopyDeclaration(inUTI);
    if (!declaration)
        return false;
    CFRelease(declaration);
    return true;
}

CFArrayRef UTTypeCopyAllTagsWithClass(CFStringRef inUTI, CFStringRef inTagClass)
{
    if (!inUTI || !inTagClass)
        return NULL;
    CFDictionaryRef declaration = UTTypeCopyDeclaration(inUTI);
    if (!declaration)
        return NULL;
    CFTypeRef specification = CFDictionaryGetValue(declaration, kUTTypeTagSpecificationKey);
    if (!specification || CFGetTypeID(specification) != CFDictionaryGetTypeID()) {
        CFRelease(declaration);
        return NULL;
    }
    CFTypeRef tags = CFDictionaryGetValue((CFDictionaryRef)specification, inTagClass);
    if (!tags) {
        CFRelease(declaration);
        return NULL;
    }
    CFArrayRef result = NULL;
    if (CFGetTypeID(tags) == CFArrayGetTypeID())
        result = CFRetain(tags);
    else if (CFGetTypeID(tags) == CFStringGetTypeID())
        result = CFArrayCreate(kCFAllocatorDefault, &tags, 1, &kCFTypeArrayCallBacks);
    CFRelease(declaration);
    return result;
}

Boolean _CFRunLoopSetPerCalloutAutoreleasepoolEnabled(Boolean enabled)
{
    return true;
}

Boolean _CFHostIsDomainTopLevel(CFStringRef domain)
{
    return false;
}

Boolean _CFNetworkIsKnownHSTSHostWithSession(CFURLRef url, CFURLStorageSessionRef session)
{
    return false;
}

CFDataRef _CFCachedURLResponseGetMemMappedData(CFCachedURLResponseRef response)
{
    return NULL;
}

void _CFCachedURLResponseSetBecameFileBackedCallBackBlock(CFCachedURLResponseRef response, void (^block)(CFCachedURLResponseRef), dispatch_queue_t queue)
{
}

CFDataRef _CFURLConnectionCopyTimingData(CFURLConnectionRef connection)
{
    return NULL;
}

CFArrayRef _CFHTTPCookieStorageCopyCookiesForURLWithMainDocumentURL(CFHTTPCookieStorageRef storage, CFURLRef url, CFURLRef mainDocumentURL, Boolean sendSecureCookies)
{
    if (!url)
        return NULL;
    if (!storage)
        storage = _CFHTTPCookieStorageGetDefault(kCFAllocatorDefault);
    if (!storage)
        return NULL;
    return CFHTTPCookieStorageCopyCookiesForURL(storage, url, mainDocumentURL);
}

CFArrayRef _CFHTTPParsedCookiesWithResponseHeaderFields(CFAllocatorRef allocator, CFDictionaryRef headerFields, CFURLRef url)
{
    if (!headerFields || !url)
        return NULL;
    return CFHTTPCookieCreateWithResponseHeaderFields(allocator, headerFields, url);
}

void _CFURLStorageSessionDisableCache(CFURLStorageSessionRef session)
{
    CFURLCacheRef cache = NULL;
    if (session)
        cache = _CFURLStorageSessionCopyCache(kCFAllocatorDefault, session);
    if (!cache)
        cache = CFURLCacheCopySharedURLCache();
    if (!cache)
        return;
    CFURLCacheSetMemoryCapacity(cache, 0);
    CFURLCacheSetDiskCapacity(cache, 0);
    CFRelease(cache);
}

uint64_t mach_approximate_time(void)
{
    return mach_absolute_time();
}

uint64_t mach_continuous_time(void)
{
    return mach_absolute_time();
}

uint64_t mach_continuous_approximate_time(void)
{
    return mach_absolute_time();
}

int clock_gettime(clockid_t clockID, struct timespec *time)
{
    if (!time) {
        errno = EFAULT;
        return -1;
    }
    if (clockID == CLOCK_REALTIME) {
        struct timeval now;
        if (gettimeofday(&now, NULL) != 0)
            return -1;
        time->tv_sec = now.tv_sec;
        time->tv_nsec = (long)now.tv_usec * 1000;
        return 0;
    }
    pthread_once(&wk26_timebase_once, wk26_timebase_init);
    uint64_t ticks = mach_absolute_time();
    if (wk26_timebase_denom)
        ticks = ticks * wk26_timebase_numer / wk26_timebase_denom;
    time->tv_sec = (time_t)(ticks / 1000000000ull);
    time->tv_nsec = (long)(ticks % 1000000000ull);
    return 0;
}

bool _dyld_get_image_uuid(const struct mach_header *header, uuid_t uuid)
{
    if (!header || !uuid)
        return false;
    const struct load_command *command = (const struct load_command *)(header + 1);
    for (uint32_t index = 0; index < header->ncmds; index++) {
        if (command->cmd == LC_UUID) {
            memcpy(uuid, ((const struct uuid_command *)command)->uuid, sizeof(uuid_t));
            return true;
        }
        command = (const struct load_command *)((const char *)command + command->cmdsize);
    }
    return false;
}

void _dyld_get_shared_cache_uuid(uuid_t uuid)
{
    if (uuid)
        memset(uuid, 0, sizeof(uuid_t));
}

const char *dyld_shared_cache_file_path(void)
{
    static dispatch_once_t once;
    static const char *path;
    dispatch_once(&once, ^{
        if (access("/System/Library/Caches/com.apple.dyld/dyld_shared_cache_armv7s", R_OK) == 0)
            path = "/System/Library/Caches/com.apple.dyld/dyld_shared_cache_armv7s";
        else if (access("/System/Library/Caches/com.apple.dyld/dyld_shared_cache_armv7", R_OK) == 0)
            path = "/System/Library/Caches/com.apple.dyld/dyld_shared_cache_armv7";
    });
    return path;
}

const struct mach_header *dyld_image_header_containing_address(const void *address)
{
    Dl_info info;
    if (!dladdr(address, &info) || !info.dli_fbase)
        return NULL;
    uint32_t count = _dyld_image_count();
    if (count == 0)
        return (const struct mach_header *)info.dli_fbase;
    for (uint32_t index = 0; index < count; index++) {
        if (_dyld_get_image_header(index) == info.dli_fbase)
            return _dyld_get_image_header(index);
    }
    return (const struct mach_header *)info.dli_fbase;
}

int wk26_at_path(int fd, const char *path, char *resolved);

int openat(int fd, const char *path, int flags, ...)
{
    char resolved[1024];
    mode_t mode = 0;
    if (flags & O_CREAT) {
        va_list arguments;
        va_start(arguments, flags);
        mode = (mode_t)va_arg(arguments, int);
        va_end(arguments);
    }
    if (!wk26_at_path(fd, path, resolved))
        return -1;
    return open(resolved, flags, mode);
}

int wk26_at_path(int fd, const char *path, char *resolved)
{
    if (!path) {
        errno = EFAULT;
        return 0;
    }
    if (fd == AT_FDCWD || path[0] == '/') {
        if (strlcpy(resolved, path, 1024) < 1024)
            return 1;
        errno = ENAMETOOLONG;
        return 0;
    }
    char directory[1024];
    if (fcntl(fd, F_GETPATH, directory) == -1)
        return 0;
    if (snprintf(resolved, 1024, "%s/%s", directory, path) < 1024)
        return 1;
    errno = ENAMETOOLONG;
    return 0;
}

DIR *fdopendir(int fd)
{
    char path[1024];
    if (fcntl(fd, F_GETPATH, path) == -1)
        return NULL;
    DIR *directory = opendir(path);
    if (!directory)
        return NULL;
    close(fd);
    return directory;
}

int fchmodat(int fd, const char *path, mode_t mode, int flags)
{
    char resolved[1024];
    if (!wk26_at_path(fd, path, resolved))
        return -1;
    if (flags & AT_SYMLINK_NOFOLLOW)
        return lchmod(resolved, mode);
    return chmod(resolved, mode);
}

int unlinkat(int fd, const char *path, int flags)
{
    char resolved[1024];
    if (!wk26_at_path(fd, path, resolved))
        return -1;
    if (flags & AT_REMOVEDIR)
        return rmdir(resolved);
    return unlink(resolved);
}

int utimensat(int fd, const char *path, const struct timespec times[2], int flags)
{
    char resolved[1024];
    if (!wk26_at_path(fd, path, resolved))
        return -1;
    struct timeval values[2];
    struct timeval *pointer = NULL;
    if (times) {
        values[0].tv_sec = times[0].tv_sec;
        values[0].tv_usec = times[0].tv_nsec / 1000;
        values[1].tv_sec = times[1].tv_sec;
        values[1].tv_usec = times[1].tv_nsec / 1000;
        pointer = values;
    }
    if (flags & AT_SYMLINK_NOFOLLOW)
        return lutimes(resolved, pointer);
    return utimes(resolved, pointer);
}

int mkostemp(char *path, int flags)
{
    int fd = mkstemp(path);
    if (fd >= 0 && (flags & O_CLOEXEC))
        fcntl(fd, F_SETFD, FD_CLOEXEC);
    return fd;
}

int mkostemps(char *path, int suffixLength, int flags)
{
    int fd = mkstemps(path, suffixLength);
    if (fd >= 0 && (flags & O_CLOEXEC))
        fcntl(fd, F_SETFD, FD_CLOEXEC);
    return fd;
}

void WKWindowFirstResponder(void);
void WKWindowMakeFirstResponder(void);
void WKWindowPrepareForDrawing(void);

/* placeholder-free forwarding for the private wakwindow methods the reference adds */
@interface WAKWindow : NSObject
@end
@implementation WAKWindow (WK26WindowRef)
- (void *)_windowRef { return NULL; }
@end

@interface NSProcessInfo (WK26LowPowerMode)
- (BOOL)isLowPowerModeEnabled;
@end
@implementation NSProcessInfo (WK26LowPowerMode)
- (BOOL)isLowPowerModeEnabled { return NO; }
@end

@interface NSURLConnection (WK26TimingData)
- (id)_timingData;
@end
@implementation NSURLConnection (WK26TimingData)
- (id)_timingData { return nil; }
@end

@interface MPRemoteCommand : NSObject {
    BOOL _enabled;
}
- (id)addTargetWithHandler:(id)handler;
- (void)removeTarget:(id)target;
- (void)removeTarget:(id)target action:(SEL)action;
- (void)setEnabled:(BOOL)enabled;
- (BOOL)isEnabled;
@end
@implementation MPRemoteCommand
- (id)addTargetWithHandler:(id)handler { return [[[NSObject alloc] init] autorelease]; }
- (void)removeTarget:(id)target { }
- (void)removeTarget:(id)target action:(SEL)action { }
- (void)setEnabled:(BOOL)enabled { _enabled = enabled; }
- (BOOL)isEnabled { return _enabled; }
@end

@interface MPRemoteCommandCenter : NSObject {
    NSMutableDictionary *_commands;
}
+ (MPRemoteCommandCenter *)sharedCommandCenter;
- (id)wk26_commandNamed:(NSString *)name;
- (MPRemoteCommand *)pauseCommand;
- (MPRemoteCommand *)playCommand;
- (MPRemoteCommand *)stopCommand;
- (MPRemoteCommand *)togglePlayPauseCommand;
- (MPRemoteCommand *)seekForwardCommand;
- (MPRemoteCommand *)seekBackwardCommand;
- (MPRemoteCommand *)skipForwardCommand;
- (MPRemoteCommand *)skipBackwardCommand;
- (MPRemoteCommand *)nextTrackCommand;
- (MPRemoteCommand *)previousTrackCommand;
- (MPRemoteCommand *)changePlaybackRateCommand;
- (MPRemoteCommand *)changePlaybackPositionCommand;
@end
@implementation MPRemoteCommandCenter
+ (MPRemoteCommandCenter *)sharedCommandCenter
{
    static MPRemoteCommandCenter *shared;
    if (!shared)
        shared = [[MPRemoteCommandCenter alloc] init];
    return shared;
}
- (id)init
{
    self = [super init];
    if (self)
        _commands = [[NSMutableDictionary alloc] init];
    return self;
}
- (id)wk26_commandNamed:(NSString *)name
{
    id command = [_commands objectForKey:name];
    if (!command) {
        command = [[[MPRemoteCommand alloc] init] autorelease];
        [_commands setObject:command forKey:name];
    }
    return command;
}
- (MPRemoteCommand *)pauseCommand { return [self wk26_commandNamed:(NSString *)CFSTR("pause")]; }
- (MPRemoteCommand *)playCommand { return [self wk26_commandNamed:(NSString *)CFSTR("play")]; }
- (MPRemoteCommand *)stopCommand { return [self wk26_commandNamed:(NSString *)CFSTR("stop")]; }
- (MPRemoteCommand *)togglePlayPauseCommand { return [self wk26_commandNamed:(NSString *)CFSTR("togglePlayPause")]; }
- (MPRemoteCommand *)seekForwardCommand { return [self wk26_commandNamed:(NSString *)CFSTR("seekForward")]; }
- (MPRemoteCommand *)seekBackwardCommand { return [self wk26_commandNamed:(NSString *)CFSTR("seekBackward")]; }
- (MPRemoteCommand *)skipForwardCommand { return [self wk26_commandNamed:(NSString *)CFSTR("skipForward")]; }
- (MPRemoteCommand *)skipBackwardCommand { return [self wk26_commandNamed:(NSString *)CFSTR("skipBackward")]; }
- (MPRemoteCommand *)nextTrackCommand { return [self wk26_commandNamed:(NSString *)CFSTR("nextTrack")]; }
- (MPRemoteCommand *)previousTrackCommand { return [self wk26_commandNamed:(NSString *)CFSTR("previousTrack")]; }
- (MPRemoteCommand *)changePlaybackRateCommand { return [self wk26_commandNamed:(NSString *)CFSTR("changePlaybackRate")]; }
- (MPRemoteCommand *)changePlaybackPositionCommand { return [self wk26_commandNamed:(NSString *)CFSTR("changePlaybackPosition")]; }
@end

@interface MPRemoteCommandEvent : NSObject
@end
@implementation MPRemoteCommandEvent
@end

@interface MPSeekCommandEvent : MPRemoteCommandEvent
@end
@implementation MPSeekCommandEvent
@end

@interface MPChangePlaybackPositionCommandEvent : MPRemoteCommandEvent
@end
@implementation MPChangePlaybackPositionCommandEvent
@end

@interface NSURLSession : NSObject
@end
@implementation NSURLSession
@end

@interface NSDateComponentsFormatter : NSFormatter {
    NSInteger _unitsStyle;
    NSUInteger _allowedUnits;
    NSInteger _formattingContext;
    NSInteger _maximumUnitCount;
}
- (NSString *)stringFromTimeInterval:(NSTimeInterval)interval;
- (NSInteger)unitsStyle;
- (void)setUnitsStyle:(NSInteger)style;
- (NSUInteger)allowedUnits;
- (void)setAllowedUnits:(NSUInteger)units;
- (NSInteger)formattingContext;
- (void)setFormattingContext:(NSInteger)context;
- (NSInteger)maximumUnitCount;
- (void)setMaximumUnitCount:(NSInteger)count;
@end
@implementation NSDateComponentsFormatter
- (NSString *)stringFromTimeInterval:(NSTimeInterval)interval
{
    if (interval < 0.0 || interval > 1073741824.0)
        return nil;
    NSUInteger allowedUnits = _allowedUnits;
    NSInteger maximumUnitCount = _maximumUnitCount;
    if (maximumUnitCount <= 0)
        maximumUnitCount = 3;
    if (allowedUnits == 0)
        allowedUnits = (1UL << 5) | (1UL << 6) | (1UL << 7);
    NSMutableArray *components = [NSMutableArray array];
    long totalSeconds = (long)(interval + 0.5);
    if ((allowedUnits & (1UL << 5)) && (totalSeconds >= 3600 || components.count != 0)) {
        NSString *suffix = (totalSeconds >= 3600 && totalSeconds < 7200) ? @"" : @"s";
        [components addObject:[NSString stringWithFormat:@"%ld %@%@", totalSeconds / 3600, @"hour", suffix]];
    }
    if (components.count < (NSUInteger)maximumUnitCount) {
        long minutes = totalSeconds / 60;
        long minute = minutes % 60;
        if ((allowedUnits & (1UL << 6)) && (minute != 0 || components.count != 0)) {
            NSString *suffix = (minute == 1) ? @"" : @"s";
            [components addObject:[NSString stringWithFormat:@"%ld %@%@", minute, @"minute", suffix]];
        }
        if (components.count < (NSUInteger)maximumUnitCount && (allowedUnits & (1UL << 7))) {
            long second = totalSeconds % 60;
            NSString *suffix = (second == 1) ? @"" : @"s";
            [components addObject:[NSString stringWithFormat:@"%ld %@%@", second, @"second", suffix]];
        }
    }
    if (components.count == 0)
        [components addObject:@"0 seconds"];
    return [components componentsJoinedByString:@", "];
}
- (NSInteger)unitsStyle { return _unitsStyle; }
- (void)setUnitsStyle:(NSInteger)style { _unitsStyle = style; }
- (NSUInteger)allowedUnits { return _allowedUnits; }
- (void)setAllowedUnits:(NSUInteger)units { _allowedUnits = units; }
- (NSInteger)formattingContext { return _formattingContext; }
- (void)setFormattingContext:(NSInteger)context { _formattingContext = context; }
- (NSInteger)maximumUnitCount { return _maximumUnitCount; }
- (void)setMaximumUnitCount:(NSInteger)count { _maximumUnitCount = count; }
@end

@interface LSAppLink : NSObject
+ (void)openWithURL:(NSURL *)url completionHandler:(void (^)(NSError *))completionHandler;
@end
@implementation LSAppLink
+ (void)openWithURL:(NSURL *)url completionHandler:(void (^)(NSError *))completionHandler
{
    if (!completionHandler)
        return;
    void (^copied)(NSError *) = [completionHandler copy];
    dispatch_async(dispatch_get_main_queue(), ^{
        NSError *error = [NSError errorWithDomain:NSCocoaErrorDomain code:3328 userInfo:nil];
        copied(error);
        [copied release];
    });
}
@end

@interface CABackdropLayer : CALayer
@end
@implementation CABackdropLayer
@end

@interface WebApplicationCache : NSObject
+ (void)initializeWithBundleIdentifier:(NSString *)identifier;
+ (long long)maximumSize;
+ (void)setMaximumSize:(long long)size;
+ (long long)defaultOriginQuota;
+ (void)setDefaultOriginQuota:(long long)quota;
+ (long long)diskUsageForOrigin:(id)origin;
+ (void)deleteAllApplicationCaches;
+ (void)deleteCacheForOrigin:(id)origin;
+ (NSArray *)originsWithCache;
@end
@implementation WebApplicationCache
+ (void)initializeWithBundleIdentifier:(NSString *)identifier { }
+ (long long)maximumSize { return 0; }
+ (void)setMaximumSize:(long long)size { }
+ (long long)defaultOriginQuota { return 0; }
+ (void)setDefaultOriginQuota:(long long)quota { }
+ (long long)diskUsageForOrigin:(id)origin { return 0; }
+ (void)deleteAllApplicationCaches { }
+ (void)deleteCacheForOrigin:(id)origin { }
+ (NSArray *)originsWithCache { return [NSArray array]; }
@end
