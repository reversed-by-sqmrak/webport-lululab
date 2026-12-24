#include "wk26_images.h"

#include <dlfcn.h>
#include <mach/mach.h>
#include <string.h>

const char *const wk26_system_webkit_paths[] = {
    WK26_SYS_WEBCORE,
    WK26_SYS_WEBKIT,
    WK26_SYS_JSC_PRIVATE,
    WK26_SYS_JSC_PUBLIC,
    NULL,
};

int wk26_is_system_webkit_path(const char *path)
{
    size_t i;

    if (!path) {
        return 0;
    }
    for (i = 0; wk26_system_webkit_paths[i]; i++) {
        if (strcmp(path, wk26_system_webkit_paths[i]) == 0) {
            return 1;
        }
    }
    return 0;
}

int wk26_safe_read(const void *addr, void *out, size_t n)
{
    vm_size_t got = 0;

    if ((uintptr_t)addr < 0x1000 || ((uintptr_t)addr & 3) != 0) {
        return 0;
    }
    if (vm_read_overwrite(mach_task_self(), (vm_address_t)addr, n, (vm_address_t)out, &got) != KERN_SUCCESS) {
        return 0;
    }
    return got == n;
}

void *wk26_wkd_sym(const char *name)
{
    static void *handles[3];
    size_t i;

    if (!handles[0]) {
        /* only look at images that are loaded already, never pull one in */
        handles[0] = dlopen(WK26_WKD_WEBCORE, RTLD_LAZY | RTLD_NOLOAD);
        handles[1] = dlopen(WK26_WKD_WEBKIT, RTLD_LAZY | RTLD_NOLOAD);
        handles[2] = dlopen(WK26_WKD_JSC, RTLD_LAZY | RTLD_NOLOAD);
    }
    for (i = 0; i < 3; i++) {
        void *sym = handles[i] ? dlsym(handles[i], name) : NULL;
        if (sym) {
            return sym;
        }
    }
    return NULL;
}
