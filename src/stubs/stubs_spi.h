#ifndef WK26_STUBS_SPI_H
#define WK26_STUBS_SPI_H

#include <mach-o/loader.h>
#include <uuid/uuid.h>
#include <sys/time.h>
#include <time.h>

typedef const struct __CFHTTPCookie *CFHTTPCookieRef;
typedef struct OpaqueCFHTTPCookieStorage *CFHTTPCookieStorageRef;
typedef const struct _CFURLCache *CFURLCacheRef;
typedef const struct __CFURLStorageSession *CFURLStorageSessionRef;
typedef const struct __CFURLConnection *CFURLConnectionRef;
typedef const struct _CFCachedURLResponse *CFCachedURLResponseRef;
typedef struct CGImageSource *CGImageSourceRef;
typedef struct CGPDFPage *CGPDFPageRef;
typedef struct CGStyle *CGStyleRef;
typedef uint32_t CGFontRenderingStyle;

typedef struct vImage_CGImageFormat {
    uint32_t bitsPerComponent;
    uint32_t bitsPerPixel;
    CGColorSpaceRef colorSpace;
    CGBitmapInfo bitmapInfo;
    uint32_t version;
    const CGFloat *decode;
    CGColorRenderingIntent renderingIntent;
} vImage_CGImageFormat;

typedef struct vImageConverter *vImageConverterRef;

vImageConverterRef vImageConverter_CreateWithCGImageFormat(const vImage_CGImageFormat *, const vImage_CGImageFormat *, const CGFloat *backgroundColor, vImage_Flags, vImage_Error *);
vImage_Error vImageConvert_AnyToAny(const vImageConverterRef, const vImage_Buffer *, const vImage_Buffer *, void *, vImage_Flags);
vImage_Error vImageCopyBuffer(const vImage_Buffer *, const vImage_Buffer *, size_t, vImage_Flags);
void CGPathAddRoundedRect(CGMutablePathRef, const CGAffineTransform *, CGRect, CGFloat, CGFloat);

#ifndef AT_FDCWD
#define AT_FDCWD (-2)
#endif
#ifndef AT_SYMLINK_NOFOLLOW
#define AT_SYMLINK_NOFOLLOW 0x0020
#endif
#ifndef AT_REMOVEDIR
#define AT_REMOVEDIR 0x80
#endif
#ifndef CLOCK_REALTIME
#define CLOCK_REALTIME 0
#endif

typedef int clockid_t;
typedef size_t rsize_t;

CFHTTPCookieStorageRef _CFHTTPCookieStorageGetDefault(CFAllocatorRef allocator);
CFHTTPCookieStorageRef _CFHTTPCookieStorageCreateInMemory(CFAllocatorRef allocator, CFStringRef identifier);
extern const struct dispatch_source_type_s _dispatch_source_type_vm;

CFArrayRef _CFHTTPCookieStorageCopyCookiesForURLWithMainDocumentURL(CFHTTPCookieStorageRef storage, CFURLRef url, CFURLRef mainDocumentURL, Boolean sendSecureCookies);
CFArrayRef _CFHTTPParsedCookiesWithResponseHeaderFields(CFAllocatorRef allocator, CFDictionaryRef headerFields, CFURLRef url);
CFArrayRef CFHTTPCookieStorageCopyCookiesForURL(CFHTTPCookieStorageRef storage, CFURLRef url, CFURLRef mainDocumentURL);
CFArrayRef CFHTTPCookieCreateWithResponseHeaderFields(CFAllocatorRef allocator, CFDictionaryRef headerFields, CFURLRef url);
CFURLCacheRef CFURLCacheCopySharedURLCache(void);
void CFURLCacheSetDiskCapacity(CFURLCacheRef cache, CFIndex capacity);
void CFURLCacheSetMemoryCapacity(CFURLCacheRef cache, CFIndex capacity);
CFURLCacheRef _CFURLStorageSessionCopyCache(CFAllocatorRef allocator, CFURLStorageSessionRef session);
Boolean _CFHostIsDomainTopLevel(CFStringRef domain);
Boolean _CFNetworkIsKnownHSTSHostWithSession(CFURLRef url, CFURLStorageSessionRef session);
CFDataRef _CFCachedURLResponseGetMemMappedData(CFCachedURLResponseRef response);
void _CFCachedURLResponseSetBecameFileBackedCallBackBlock(CFCachedURLResponseRef response, void (^block)(CFCachedURLResponseRef), dispatch_queue_t queue);
CFDataRef _CFURLConnectionCopyTimingData(CFURLConnectionRef connection);
Boolean _CFRunLoopSetPerCalloutAutoreleasepoolEnabled(Boolean enabled);
Boolean UTTypeIsDeclared(CFStringRef inUTI);
CFDictionaryRef UTTypeCopyDeclaration(CFStringRef inUTI);
CFArrayRef UTTypeCopyAllTagsWithClass(CFStringRef inUTI, CFStringRef inTagClass);
extern const CFStringRef kUTTypeTagSpecificationKey;
OSStatus SecTrustGetTrustResult(SecTrustRef trust, SecTrustResultType *result);
CFStringRef SecCertificateGetSignatureHashAlgorithm(SecCertificateRef certificate);
OSStatus SecTrustSerialize(SecTrustRef trust, CFDataRef *serialized);
OSStatus SecTrustDeserialize(CFDataRef data, SecTrustRef *trust);

#endif
