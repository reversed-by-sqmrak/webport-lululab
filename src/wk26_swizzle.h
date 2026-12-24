#ifndef WK26_SWIZZLE_H
#define WK26_SWIZZLE_H

#import <Foundation/Foundation.h>
#import <objc/runtime.h>

/* swaps one instance method, 1 when the class and selector exist */
static inline BOOL wk26_swizzle(const char *cls_name, const char *sel_name, IMP imp, IMP *orig)
{
    Class cls = objc_getClass(cls_name);
    Method m = cls ? class_getInstanceMethod(cls, sel_registerName(sel_name)) : NULL;

    if (!m) {
        return NO;
    }
    *orig = method_setImplementation(m, imp);
    return YES;
}

/* like wk26_swizzle but only for a method the class itself defines, not an inherited one */
static inline IMP wk26_swizzle_own(Class cls, const char *sel_name, IMP imp)
{
    unsigned int count = 0;
    Method *list = cls ? class_copyMethodList(cls, &count) : NULL;
    SEL sel = sel_registerName(sel_name);
    IMP old = NULL;
    unsigned int i;

    for (i = 0; i < count; i++) {
        if (sel_isEqual(method_getName(list[i]), sel)) {
            old = method_setImplementation(list[i], imp);
        }
    }
    free(list);
    return old;
}

#endif
