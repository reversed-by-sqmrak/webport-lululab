#ifndef WK26_IMAGES_H
#define WK26_IMAGES_H

#include <stddef.h>
#include <stdint.h>

/* system frameworks that carry the iOS 6 webkit, the private jsc comes first on 6.x */
#define WK26_SYS_WEBCORE "/System/Library/PrivateFrameworks/WebCore.framework/WebCore"
#define WK26_SYS_WEBKIT "/System/Library/PrivateFrameworks/WebKit.framework/WebKit"
#define WK26_SYS_JSC_PRIVATE "/System/Library/PrivateFrameworks/JavaScriptCore.framework/JavaScriptCore"
#define WK26_SYS_JSC_PUBLIC "/System/Library/Frameworks/JavaScriptCore.framework/JavaScriptCore"

#define WK26_WKD_DIR "/var/wkd/"
#define WK26_WKD_WEBCORE "/var/wkd/WebCore.framework/WebCore"
#define WK26_WKD_WEBKIT "/var/wkd/WebKitLegacy.framework/WebKitLegacy"
#define WK26_WKD_JSC "/var/wkd/JavaScriptCore.framework/JavaScriptCore"

/* the four system paths in one list, null terminated */
extern const char *const wk26_system_webkit_paths[];

int wk26_is_system_webkit_path(const char *path);

/* read n bytes from an address that may be garbage, 1 when the read worked */
int wk26_safe_read(const void *addr, void *out, size_t n);

/* image of the new webkit stack that exports name, NULL when none does */
void *wk26_wkd_sym(const char *name);

#endif
