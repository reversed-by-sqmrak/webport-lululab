/*
 * the replacement WebKit links dlsym, dlopen, dispatch_source_create and two
 * CTFont calls from itself first. ios 6 lacks the newer forms, so these
 * symbols forward to the fallbacks in libWK26Stubs without letting WebCore
 * resolve the original system functions for the old engine
 */
#include <CoreFoundation/CoreFoundation.h>
#include <CoreText/CoreText.h>
#include <dispatch/dispatch.h>
#include <dlfcn.h>
#include <stdint.h>

extern void *wk26_dlopen(const char *path, int mode);
extern void *wk26_dlsym(void *handle, const char *symbol);
extern dispatch_source_t wk26_dispatch_source_create(dispatch_source_type_t type, uintptr_t handle, unsigned long mask,
                                                     dispatch_queue_t queue);
extern CTFontRef wk26_CTFontCreateWithFontDescriptor(CTFontDescriptorRef descriptor, CGFloat size,
                                                     const CGAffineTransform *matrix);
extern CFArrayRef wk26_CTFontDescriptorCreateMatchingFontDescriptors(CTFontDescriptorRef descriptor,
                                                                     CFSetRef mandatory_attributes);

void *dlopen(const char *path, int mode)
{
    return wk26_dlopen(path, mode);
}

void *dlsym(void *handle, const char *symbol)
{
    return wk26_dlsym(handle, symbol);
}

dispatch_source_t dispatch_source_create(dispatch_source_type_t type, uintptr_t handle, unsigned long mask,
                                         dispatch_queue_t queue)
{
    return wk26_dispatch_source_create(type, handle, mask, queue);
}

CTFontRef CTFontCreateWithFontDescriptor(CTFontDescriptorRef descriptor, CGFloat size, const CGAffineTransform *matrix)
{
    return wk26_CTFontCreateWithFontDescriptor(descriptor, size, matrix);
}

CFArrayRef CTFontDescriptorCreateMatchingFontDescriptors(CTFontDescriptorRef descriptor, CFSetRef mandatory_attributes)
{
    return wk26_CTFontDescriptorCreateMatchingFontDescriptors(descriptor, mandatory_attributes);
}
