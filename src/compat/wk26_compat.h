#ifndef WK26_COMPAT_H
#define WK26_COMPAT_H

#include <stdint.h>
#include <mach/mach.h>
#include <mach-o/loader.h>
#include <CoreFoundation/CoreFoundation.h>

#define WK26_HIDDEN __attribute__((visibility("hidden")))

#ifdef __cplusplus
extern "C" {
#endif

int wk26_compat_install(void);
int *wk26_mem_fullscreen_begin(void);

WK26_HIDDEN void *wk26_dlsym_ours(const char *symbol);
WK26_HIDDEN kern_return_t wk26_task_info(task_name_t task, task_flavor_t flavor,
                                         task_info_t info, mach_msg_type_number_t *count);
WK26_HIDDEN int wk26_rebind_lazy(const struct mach_header *header, intptr_t slide,
                                 const char *symbol, const void *replacement);
WK26_HIDDEN void *wk26_mem_thread(void *unused);
WK26_HIDDEN void wk26_mem_release(int mode);
WK26_HIDDEN void wk26_mem_resolve(void);
WK26_HIDDEN void wk26_bfcache_set(int maxSize);
WK26_HIDDEN void *wk26_webp_to_png(void *data);
WK26_HIDDEN void wk26_fonts_install(void);
WK26_HIDDEN void wk26_memory_install(void);
WK26_HIDDEN CFArrayRef wk26_CTFontCollectionCreateMatchingFontDescriptors(void);

WK26_HIDDEN extern int g_wk26_fix_handle;

#ifdef __cplusplus
}
#endif

#endif
