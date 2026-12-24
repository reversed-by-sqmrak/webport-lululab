#import "wk26_stubs.h"
#include <string.h>
#include <objc/runtime.h>

extern CFHTTPCookieStorageRef _CFHTTPCookieStorageGetDefault(CFAllocatorRef);
extern CFHTTPCookieStorageRef _CFHTTPCookieStorageCreateInMemory(CFAllocatorRef, CFStringRef);
extern void _dyld_register_func_for_add_image(void (*)(const struct mach_header *, intptr_t));

static NSString *wk26_UIContentSizeCategoryDidChangeNotification;
static NSString *wk26_UIContentSizeCategoryM;
static NSString *wk26_MPVolumeViewWirelessRoutesAvailableDidChangeNotification;
static CFStringRef wk26_kCFURLCachePartitionKey;

static int wk26_pushed_orientation = 0x80000000;
static void wk26_setPreferredFramesPerSecond(id self, SEL _cmd, int framesPerSecond);
static int wk26_preferredFramesPerSecond(id self, SEL _cmd);
static id wk26_calendarWithIdentifier(id self, SEL _cmd, id identifier);
static void wk26_enumerateByteRangesUsingBlock(id self, SEL _cmd, void (^block)(const void *, NSRange, BOOL *));
static id wk26_initWithCFHTTPCookieStorage(id self, SEL _cmd, CFHTTPCookieStorageRef store);
static id (*wk26_orig_initWithCFHTTPCookieStorage)(id, SEL, CFHTTPCookieStorageRef);
static void wk26_getCookiesForURL_policy(id self, SEL _cmd, id url, id mainDocumentURL, id partition, id policyProperties, void (^completion)(id));
static void wk26_getCookiesForURL(id self, SEL _cmd, id url, id mainDocumentURL, id partition, void (^completion)(id));
static void wk26_setCookies_policy(id self, SEL _cmd, id cookies, id url, id mainDocumentURL, id policyProperties);
static void wk26_saveCookies_block(id self, SEL _cmd, void (^completion)(void));
static id wk26_storagePartition(id self, SEL _cmd);
static id wk26_unarchivedObjectOfClass(Class self, SEL _cmd, Class cls, id data, id *error);
static id wk26_unarchivedObjectOfClasses(Class self, SEL _cmd, id classes, id data, id *error);
static id wk26_archivedDataWithRootObject(Class self, SEL _cmd, id object, BOOL secure, id *error);
static void wk26_ta_bounds_imp(CGRect *out, id self, SEL _cmd);

static void wk26_init_softlink(void) __attribute__((constructor));
static void wk26_init_softlink(void)
{
    wk26_UIContentSizeCategoryDidChangeNotification = [(NSString *)CFSTR("UIContentSizeCategoryDidChangeNotification") retain];
    wk26_UIContentSizeCategoryM = [(NSString *)CFSTR("UIContentSizeCategoryM") retain];
    wk26_kCFURLCachePartitionKey = CFSTR("_kCFURLCachePartitionKey");
    wk26_MPVolumeViewWirelessRoutesAvailableDidChangeNotification = [(NSString *)CFSTR("MPVolumeViewWirelessRoutesAvailableDidChangeNotification") retain];
}

static void *wk26_self_handle;

static void *wk26_self_dlopen(void)
{
    if (wk26_self_handle)
        return wk26_self_handle;
    Dl_info info;
    if (dladdr((void *)&wk26_init_softlink, &info) == 0 || !info.dli_fname)
        return NULL;
    wk26_self_handle = dlopen(info.dli_fname, RTLD_LAZY | RTLD_LOCAL);
    return wk26_self_handle;
}

int wk26_dlopen(const char *path, int mode)
{
    void *result = dlopen(path, mode);
    if (path && !result) {
        const char *name = strrchr(path, '/');
        name = name ? name + 1 : path;
        if (strcmp(name, "MediaAccessibility") == 0)
            return (int)wk26_self_dlopen();
        return 0;
    }
    return (int)result;
}

static int wk26_MTEnableCaption2015Behavior(void)
{
    return 0;
}

static int wk26_UIAccessibilityIsReduceMotionEnabled(void)
{
    return 0;
}

static NSMutableDictionary *wk26_synthesized_symbols;

static bool wk26_should_synthesize(const char *name)
{
    size_t length = strlen(name);
    if (length >= 3 && strcmp(name + length - 3, "Key") == 0)
        return true;
    if (length >= 12 && strcmp(name + length - 12, "Notification") == 0)
        return true;
    if (strncmp(name, "AVAudioSession", 14) == 0)
        return true;
    return false;
}

void *wk26_dlsym(void *handle, const char *name)
{
    void *result = dlsym(handle, name);
    if (!name || result)
        return result;
    void *selfHandle = wk26_self_dlopen();
    if (selfHandle && selfHandle != handle) {
        result = dlsym(selfHandle, name);
        if (result)
            return result;
    }
    if (strcmp(name, "UIContentSizeCategoryDidChangeNotification") == 0)
        return wk26_UIContentSizeCategoryDidChangeNotification;
    if (strcmp(name, "UIContentSizeCategoryM") == 0)
        return wk26_UIContentSizeCategoryM;
    if (strcmp(name, "_kCFURLCachePartitionKey") == 0)
        return (void *)wk26_kCFURLCachePartitionKey;
    if (strcmp(name, "MPVolumeViewWirelessRoutesAvailableDidChangeNotification") == 0)
        return wk26_MPVolumeViewWirelessRoutesAvailableDidChangeNotification;
    if (strcmp(name, "MTEnableCaption2015Behavior") == 0)
        return (void *)&wk26_MTEnableCaption2015Behavior;
    if (strcmp(name, "UIAccessibilityIsReduceMotionEnabled") == 0)
        return (void *)&wk26_UIAccessibilityIsReduceMotionEnabled;
    if (!wk26_should_synthesize(name))
        return NULL;
    if (!wk26_synthesized_symbols)
        wk26_synthesized_symbols = [[NSMutableDictionary alloc] init];
    NSString *key = [NSString stringWithUTF8String:name];
    NSValue *value = [wk26_synthesized_symbols objectForKey:key];
    if (!value) {
        NSString **slot = malloc(sizeof(NSString *));
        if (!slot)
            return NULL;
        *slot = [key retain];
        value = [NSValue valueWithPointer:slot];
        [wk26_synthesized_symbols setObject:value forKey:key];
    }
    return [value pointerValue];
}

Method wk26_find_method(Class cls, SEL selector);

Method wk26_find_method(Class cls, SEL selector)
{
    for (Class current = cls; current; current = class_getSuperclass(current)) {
        unsigned int count = 0;
        Method *methods = class_copyMethodList(current, &count);
        Method found = NULL;
        for (unsigned int index = 0; index < count; index++) {
            if (sel_isEqual(method_getName(methods[index]), selector)) {
                found = methods[index];
                break;
            }
        }
        free(methods);
        if (found)
            return found;
    }
    return NULL;
}

static CFStringRef wk26_preferredContentSizeCategory(void)
{
    return CFSTR("UICTContentSizeCategoryL");
}

static void wk26_install_contentsize_shim(void) __attribute__((constructor));
static void wk26_install_contentsize_shim(void)
{
    Class cls = objc_getClass("UIApplication");
    if (cls && !wk26_find_method(cls, sel_registerName("preferredContentSizeCategory")))
        class_addMethod(cls, sel_registerName("preferredContentSizeCategory"), (IMP)wk26_preferredContentSizeCategory, "@@:");
}

static id wk26_UIFont_fontDescriptor(id self)
{
    if (CFGetTypeID((CFTypeRef)self) == CTFontGetTypeID()) {
        CTFontDescriptorRef descriptor = CTFontCopyFontDescriptor((CTFontRef)self);
        return descriptor ? [(id)descriptor autorelease] : nil;
    }
    NSString *fontName = nil;
    CGFloat pointSize = 0.0f;
    SEL fontNameSelector = sel_registerName("fontName");
    if ([self respondsToSelector:fontNameSelector])
        fontName = [(id)self performSelector:fontNameSelector];
    SEL pointSizeSelector = sel_registerName("pointSize");
    if ([self respondsToSelector:pointSizeSelector]) {
        double (*getPointSize)(id, SEL) = (double (*)(id, SEL))objc_msgSend;
        pointSize = getPointSize(self, pointSizeSelector);
    }
    CTFontRef font = CTFontCreateWithName(fontName ? (CFStringRef)fontName : CFSTR("Helvetica"), pointSize, NULL);
    if (!font)
        return nil;
    CTFontDescriptorRef descriptor = CTFontCopyFontDescriptor(font);
    CFRelease(font);
    return descriptor ? [(id)descriptor autorelease] : nil;
}

static void wk26_install_fontdescriptor_shim(void) __attribute__((constructor));
static void wk26_install_fontdescriptor_shim(void)
{
    Class cls = objc_getClass("UIFont");
    if (cls && !wk26_find_method(cls, sel_registerName("fontDescriptor")))
        class_addMethod(cls, sel_registerName("fontDescriptor"), (IMP)wk26_UIFont_fontDescriptor, "@@:");
    cls = objc_getClass("UICFFont");
    if (cls && !wk26_find_method(cls, sel_registerName("fontDescriptor")))
        class_addMethod(cls, sel_registerName("fontDescriptor"), (IMP)wk26_UIFont_fontDescriptor, "@@:");
}

static char wk26_popupVariantKey;
static char wk26_characterSetKey;

static id wk26_initKeyEventPopupVariant(id self, SEL _cmd, int eventType, double timeStamp, id characters, id charactersIgnoringModifiers, unsigned modifiers, BOOL isRepeating, BOOL isPopupVariant, unsigned short keyCode, BOOL isTabKey, int characterSet)
{
    SEL selector = sel_registerName("initWithKeyEventType:timeStamp:characters:charactersIgnoringModifiers:modifiers:isRepeating:withFlags:withInputManagerHint:keyCode:isTabKey:");
    id (*initialize)(id, SEL, int, double, id, id, unsigned, BOOL, uint32_t, id, unsigned short, BOOL) = (id (*)(id, SEL, int, double, id, id, unsigned, BOOL, uint32_t, id, unsigned short, BOOL))objc_msgSend;
    id result = initialize(self, selector, eventType, timeStamp, characters, charactersIgnoringModifiers, modifiers, isRepeating, 0, nil, keyCode, isTabKey);
    if (result) {
        objc_setAssociatedObject(result, &wk26_popupVariantKey, [NSNumber numberWithBool:isPopupVariant], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(result, &wk26_characterSetKey, [NSNumber numberWithInt:characterSet], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return result;
}

static id wk26_initKeyEventWithFlags(id self, SEL _cmd, int eventType, double timeStamp, id characters, id charactersIgnoringModifiers, unsigned modifiers, BOOL isRepeating, uint32_t flags, unsigned short keyCode, BOOL isTabKey, int characterSet)
{
    SEL selector = sel_registerName("initWithKeyEventType:timeStamp:characters:charactersIgnoringModifiers:modifiers:isRepeating:withFlags:withInputManagerHint:keyCode:isTabKey:");
    id (*initialize)(id, SEL, int, double, id, id, unsigned, BOOL, uint32_t, id, unsigned short, BOOL) = (id (*)(id, SEL, int, double, id, id, unsigned, BOOL, uint32_t, id, unsigned short, BOOL))objc_msgSend;
    id result = initialize(self, selector, eventType, timeStamp, characters, charactersIgnoringModifiers, modifiers, isRepeating, flags, nil, keyCode, isTabKey);
    if (result)
        objc_setAssociatedObject(result, &wk26_characterSetKey, [NSNumber numberWithInt:characterSet], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return result;
}

static id wk26_isPopupVariant(id self)
{
    id value = objc_getAssociatedObject(self, &wk26_popupVariantKey);
    return value ? [value boolValue] ? (id)1 : (id)0 : (id)0;
}

static id wk26_characterSet(id self)
{
    id value = objc_getAssociatedObject(self, &wk26_characterSetKey);
    return value ? (id)(int)[value intValue] : (id)0;
}

void wk26_install_webevent_popupvariant(void);

void wk26_install_webevent_popupvariant(void)
{
    Class cls = objc_getClass("WebEvent");
    if (!cls)
        return;
    SEL popupSelector = sel_registerName("initWithKeyEventType:timeStamp:characters:charactersIgnoringModifiers:modifiers:isRepeating:isPopupVariant:keyCode:isTabKey:characterSet:");
    if (!wk26_find_method(cls, popupSelector))
        class_addMethod(cls, popupSelector, (IMP)wk26_initKeyEventPopupVariant, "@@:id@@IccSci");
    SEL flagsSelector = sel_registerName("initWithKeyEventType:timeStamp:characters:charactersIgnoringModifiers:modifiers:isRepeating:withFlags:keyCode:isTabKey:characterSet:");
    if (!wk26_find_method(cls, flagsSelector))
        class_addMethod(cls, flagsSelector, (IMP)wk26_initKeyEventWithFlags, "@@:id@@IcISci");
    if (!wk26_find_method(cls, sel_registerName("isPopupVariant")))
        class_addMethod(cls, sel_registerName("isPopupVariant"), (IMP)wk26_isPopupVariant, "c@:");
    if (!wk26_find_method(cls, sel_registerName("characterSet")))
        class_addMethod(cls, sel_registerName("characterSet"), (IMP)wk26_characterSet, "i@:");
}

static char wk26_tabBoundsKey;
static char wk26_tabImageKey;
static char wk26_tabLabelKey;
static char wk26_bookmarkIDKey;
static char wk26_sharedLinkKey;

static void wk26_ta_bounds(CGRect *out, id self, SEL _cmd)
{
    *out = CGRectZero;
    id value = objc_getAssociatedObject(self, &wk26_tabBoundsKey);
    if (value) {
        CGRect rect = CGRectZero;
        [value getValue:&rect];
        *out = rect;
    }
}

static void wk26_ta_setBounds(id self, SEL _cmd, CGRect rect)
{
    objc_setAssociatedObject(self, &wk26_tabBoundsKey, [NSValue valueWithBytes:&rect objCType:@encode(CGRect)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static id wk26_ta_image(id self)
{
    return objc_getAssociatedObject(self, &wk26_tabImageKey);
}

static void wk26_ta_setImage(id self, SEL _cmd, id image)
{
    objc_setAssociatedObject(self, &wk26_tabImageKey, image, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static id wk26_ta_label(id self)
{
    return objc_getAssociatedObject(self, &wk26_tabLabelKey);
}

static void wk26_ta_setLabel(id self, SEL _cmd, id label)
{
    objc_setAssociatedObject(self, &wk26_tabLabelKey, [label copy], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void wk26_nop(id self, SEL _cmd) { }
static void wk26_nop_obj2(id self, SEL _cmd, id first, id second) { }
static void wk26_nop_bool(id self, SEL _cmd, BOOL value) { }
static id wk26_returnNO(id self, SEL _cmd) { return NULL; }

static void wk26_scheduleLayerFlush(id self, SEL _cmd, id unused)
{
    if (![self respondsToSelector:sel_registerName("webFrame")])
        return;
    id frame = [self performSelector:sel_registerName("webFrame")];
    if (!frame || ![frame respondsToSelector:sel_registerName("webView")])
        return;
    id view = [frame performSelector:sel_registerName("webView")];
    if (view && [view respondsToSelector:_cmd])
        ((void (*)(id, SEL))objc_msgSend)(view, _cmd);
}

static void wk26_dispatchTileDidDraw(id self, SEL _cmd, id argument)
{
    if (![self respondsToSelector:sel_registerName("webFrame")])
        return;
    id frame = [self performSelector:sel_registerName("webFrame")];
    if (!frame || ![frame respondsToSelector:sel_registerName("webView")])
        return;
    id view = [frame performSelector:sel_registerName("webView")];
    if (view && [view respondsToSelector:_cmd])
        ((void (*)(id, SEL, id))objc_msgSend)(view, _cmd, argument);
}

static void wk26_sendOrientationChangeEvent(id self, SEL _cmd, int orientation)
{
    wk26_pushed_orientation = orientation;
    SEL selector = sel_registerName("deviceOrientationChanged");
    if ([self respondsToSelector:selector])
        ((void (*)(id, SEL))objc_msgSend)(self, selector);
}

static void wk26_setNetworkStateIsOnline(id self, SEL _cmd, BOOL online) { }
static id wk26_touchEventRegions(id self, SEL _cmd) { return [NSArray array]; }

static id wk26_runOpenPanel_configuration(id self, SEL _cmd, id webView, id listener, id configuration)
{
    SEL selector = sel_registerName("webView:runOpenPanelForFileButtonWithResultListener:allowMultipleFiles:acceptMIMETypes:");
    if (![self respondsToSelector:selector]) {
        [listener cancel];
        return nil;
    }
    id multiple = [configuration objectForKey:(id)CFSTR("WebOpenPanelConfigurationAllowMultipleFilesKey")];
    id mimeTypes = [configuration objectForKey:(id)CFSTR("WebOpenPanelConfigurationMimeTypesKey")];
    return ((id (*)(id, SEL, id, id, BOOL, id))objc_msgSend)(self, selector, webView, listener, [multiple boolValue], mimeTypes);
}

static id wk26_adjust_viewport_arguments(id self, id webView, id arguments)
{
    id mutable = [[arguments mutableCopy] autorelease];
    for (id key in [arguments allKeys]) {
        if (![key isEqualToString:@"width"] && ![key isEqualToString:@"height"])
            continue;
        id value = [arguments objectForKey:key];
        if (!value) {
            [mutable setObject:value forKey:key];
            continue;
        }
        float number = [value floatValue];
        if (number != -2.0f) {
            [mutable setObject:value forKey:key];
            continue;
        }
        float width = 320.0f;
        float height = 480.0f;
        Class screenClass = objc_getClass("UIScreen");
        if (screenClass) {
            id screen = ((id (*)(id, SEL))objc_msgSend)(screenClass, sel_registerName("mainScreen"));
            if (screen) {
                CGRect bounds = ((CGRect (*)(id, SEL))objc_msgSend)(screen, sel_registerName("bounds"));
                if (bounds.size.width > 0.0f) {
                    width = (float)bounds.size.width;
                    height = (float)bounds.size.height;
                }
            }
        }
        [mutable setObject:[NSNumber numberWithFloat:([key isEqualToString:@"width"] ? width : height)] forKey:key];
    }
    return mutable;
}

static void wk26_didReceiveViewportArguments(id self, SEL _cmd, id webView, id arguments)
{
    id adjusted = wk26_adjust_viewport_arguments(self, webView, arguments);
    id frame = ([webView respondsToSelector:sel_registerName("mainFrame")] ? [webView performSelector:sel_registerName("mainFrame")] : nil);
    ((void (*)(id, SEL, id, id, id))objc_msgSend)(self, sel_registerName("webView:didReceiveViewportArguments:forFrame:"), webView, adjusted, frame);
}

static void (*wk26_orig_viewport)(id, SEL, id, id);

static void wk26_didReceiveViewportArguments7(id self, SEL _cmd, id webView, id arguments)
{
    id adjusted = wk26_adjust_viewport_arguments(self, webView, arguments);
    if (wk26_orig_viewport)
        wk26_orig_viewport(self, _cmd, webView, adjusted);
}

static int (*wk26_orig_keyboardFlags)(id, SEL);

static id wk26_keyboardFlags(id self, SEL _cmd)
{
    int result = 0;
    if (wk26_orig_keyboardFlags)
        result = wk26_orig_keyboardFlags(self, _cmd);
    if (result == 0) {
        id popup = objc_getAssociatedObject(self, &wk26_popupVariantKey);
        result = (popup && [popup boolValue]) ? 2 : 0;
    }
    return (id)(intptr_t)result;
}

static void wk26_clearBackForwardCache(id self, SEL _cmd)
{
    id list = [self performSelector:sel_registerName("backForwardList")];
    SEL sizeSelector = sel_registerName("pageCacheSize");
    SEL setSelector = sel_registerName("setPageCacheSize:");
    if (!list || ![list respondsToSelector:sizeSelector] || ![list respondsToSelector:setSelector])
        return;
    id oldSize = ((id (*)(id, SEL))objc_msgSend)(list, sizeSelector);
    ((void (*)(id, SEL, id))objc_msgSend)(list, setSelector, 0);
    ((void (*)(id, SEL, id))objc_msgSend)(list, setSelector, oldSize);
}

static uint32_t wk26_bookmarkID(id self)
{
    id value = objc_getAssociatedObject(self, &wk26_bookmarkIDKey);
    return value ? (uint32_t)[value unsignedIntValue] : 0;
}

static void wk26_setBookmarkID(id self, SEL _cmd, uint32_t identifier)
{
    objc_setAssociatedObject(self, &wk26_bookmarkIDKey, [NSNumber numberWithUnsignedInt:identifier], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static id wk26_sharedLinkID(id self)
{
    return objc_getAssociatedObject(self, &wk26_sharedLinkKey);
}

static void wk26_setSharedLinkID(id self, SEL _cmd, id identifier)
{
    objc_setAssociatedObject(self, &wk26_sharedLinkKey, identifier, OBJC_ASSOCIATION_COPY_NONATOMIC);
}

static id wk26_didReceiveMobileDocType(id self, SEL _cmd, id webView)
{
    if (![self respondsToSelector:sel_registerName("webView:didReceiveDocTypeForFrame:")])
        return nil;
    id frame = [webView respondsToSelector:sel_registerName("mainFrame")] ? [webView performSelector:sel_registerName("mainFrame")] : nil;
    return ((id (*)(id, SEL, id, id))objc_msgSend)(self, sel_registerName("webView:didReceiveDocTypeForFrame:"), webView, frame);
}

static int wk26_deviceOrientation(id self, SEL _cmd)
{
    if (wk26_pushed_orientation != (int)0x80000000)
        return wk26_pushed_orientation;
    Class cls = objc_getClass("UIApplication");
    if (!cls)
        return 0;
    id app = ((id (*)(id, SEL))objc_msgSend)(cls, sel_registerName("sharedApplication"));
    if (!app)
        return 0;
    SEL selector = sel_registerName("statusBarInterfaceOrientation");
    if ([app respondsToSelector:sel_registerName("statusBarOrientation")])
        selector = sel_registerName("statusBarOrientation");
    if (![app respondsToSelector:selector])
        return 0;
    int orientation = (int)(intptr_t)((id (*)(id, SEL))objc_msgSend)(app, selector);
    static const int orientations[] = { 180, -90, 90 };
    if (orientation >= 2 && orientation <= 4)
        return orientations[orientation - 2];
    return 0;
}

static void wk26_showPlaybackTargetPicker(id self, SEL _cmd, BOOL show, CGRect rect) { }

static void wk26_addInputString_withFlags(id self, SEL _cmd, id string, unsigned flags)
{
    ((id (*)(id, SEL, id, BOOL))objc_msgSend)(self, sel_registerName("addInputString:fromVariantKey:"), string, (flags & 2) != 0);
}

static void wk26_deleteFromInput_withFlags(id self, SEL _cmd, unsigned flags)
{
    SEL selector = sel_registerName("deleteFromInput");
    if ([self respondsToSelector:selector])
        ((void (*)(id, SEL))objc_msgSend)(self, selector);
}


static void wk26_install_quartzcore_shims(void)
{
    static bool done;
    if (done)
        return;
    Class cls = objc_getClass("CADisplayLink");
    if (!cls)
        return;
    done = true;
    SEL setSelector = sel_registerName("setPreferredFramesPerSecond:");
    SEL getSelector = sel_registerName("preferredFramesPerSecond");
    if (!wk26_find_method(cls, setSelector))
        class_addMethod(cls, setSelector, (IMP)wk26_setPreferredFramesPerSecond, "v@:i");
    if (!wk26_find_method(cls, getSelector))
        class_addMethod(cls, getSelector, (IMP)wk26_preferredFramesPerSecond, "i@:");
}

static void wk26_setPreferredFramesPerSecond(id self, SEL _cmd, int framesPerSecond)
{
    int interval = 1;
    if (framesPerSecond >= 1 && framesPerSecond <= 59) {
        double value = 60.0 / (double)framesPerSecond + 0.5;
        if ((int)value > 1)
            interval = (int)value;
    }
    if ([self respondsToSelector:sel_registerName("setFrameInterval:")])
        ((void (*)(id, SEL, int))objc_msgSend)(self, sel_registerName("setFrameInterval:"), interval);
}

static int wk26_preferredFramesPerSecond(id self, SEL _cmd)
{
    int interval = 1;
    if ([self respondsToSelector:sel_registerName("frameInterval")]) {
        int value = (int)(intptr_t)((id (*)(id, SEL))objc_msgSend)(self, sel_registerName("frameInterval"));
        if (value > 1)
            interval = value;
    }
    return 60 / interval;
}

static void wk26_setPreferredFramesPerSecond(id self, SEL _cmd, int framesPerSecond);
static int wk26_preferredFramesPerSecond(id self, SEL _cmd);

static NSMutableSet *wk26_idleReasons;

static void wk26_setIdleTimerDisabled_forReason(id self, SEL _cmd, BOOL disabled, NSString *reason)
{
    @synchronized([NSMutableSet class]) {
        if (!wk26_idleReasons)
            wk26_idleReasons = [[NSMutableSet alloc] init];
        NSString *key = reason ? reason : @"(none)";
        if (disabled)
            [wk26_idleReasons addObject:key];
        else
            [wk26_idleReasons removeObject:key];
        BOOL shouldDisable = [wk26_idleReasons count] != 0;
        if ([self respondsToSelector:sel_registerName("setIdleTimerDisabled:")])
            ((void (*)(id, SEL, BOOL))objc_msgSend)(self, sel_registerName("setIdleTimerDisabled:"), shouldDisable);
    }
}

static void wk26_install_uiapplication_shims(void)
{
    static bool done;
    if (done)
        return;
    Class cls = objc_getClass("UIApplication");
    if (!cls)
        return;
    done = true;
    SEL selector = sel_registerName("_setIdleTimerDisabled:forReason:");
    if (!wk26_find_method(cls, selector))
        class_addMethod(cls, selector, (IMP)wk26_setIdleTimerDisabled_forReason, "v@:c@");
}

static void wk26_install_quartzcore_shims(void);
static void wk26_setPreferredFramesPerSecond(id self, SEL _cmd, int framesPerSecond);
static int wk26_preferredFramesPerSecond(id self, SEL _cmd);

static void wk26_image_added(const struct mach_header *header, intptr_t slide);

static void wk26_watch_for_webkit(void) __attribute__((constructor));
static void wk26_watch_for_webkit(void)
{
    Class calendarMeta = object_getClass([NSCalendar class]);
    if (calendarMeta && !wk26_find_method(calendarMeta, sel_registerName("calendarWithIdentifier:")))
        class_addMethod(calendarMeta, sel_registerName("calendarWithIdentifier:"), (IMP)wk26_calendarWithIdentifier, "@@:@");
    Class dataClass = objc_getClass("NSData");
    if (dataClass && !wk26_find_method(dataClass, sel_registerName("enumerateByteRangesUsingBlock:")))
        class_addMethod(dataClass, sel_registerName("enumerateByteRangesUsingBlock:"), (IMP)wk26_enumerateByteRangesUsingBlock, "v@:@?");
    Class cookieClass = objc_getClass("NSHTTPCookieStorage");
    if (cookieClass) {
        SEL initSelector = sel_registerName("_initWithCFHTTPCookieStorage:");
        bool addedInitSelector = false;
        if (!wk26_find_method(cookieClass, initSelector)) {
            class_addMethod(cookieClass, initSelector, (IMP)wk26_initWithCFHTTPCookieStorage, "@@:^v");
            addedInitSelector = true;
        }
        if (!wk26_find_method(cookieClass, sel_registerName("_getCookiesForURL:mainDocumentURL:partition:policyProperties:completionHandler:")))
            class_addMethod(cookieClass, sel_registerName("_getCookiesForURL:mainDocumentURL:partition:policyProperties:completionHandler:"), (IMP)wk26_getCookiesForURL_policy, "v@:@@@@@?");
        if (!wk26_find_method(cookieClass, sel_registerName("_getCookiesForURL:mainDocumentURL:partition:completionHandler:")))
            class_addMethod(cookieClass, sel_registerName("_getCookiesForURL:mainDocumentURL:partition:completionHandler:"), (IMP)wk26_getCookiesForURL, "v@:@@@@?");
        if (!wk26_find_method(cookieClass, sel_registerName("_setCookies:forURL:mainDocumentURL:policyProperties:")))
            class_addMethod(cookieClass, sel_registerName("_setCookies:forURL:mainDocumentURL:policyProperties:"), (IMP)wk26_setCookies_policy, "v@:@@@@");
        if (!wk26_find_method(cookieClass, sel_registerName("_saveCookies:")))
            class_addMethod(cookieClass, sel_registerName("_saveCookies:"), (IMP)wk26_saveCookies_block, "v@:@?");
        Method initMethod = wk26_find_method(cookieClass, initSelector);
        if (!addedInitSelector && initMethod && !wk26_orig_initWithCFHTTPCookieStorage)
            wk26_orig_initWithCFHTTPCookieStorage = (id (*)(id, SEL, CFHTTPCookieStorageRef))method_setImplementation(initMethod, (IMP)wk26_initWithCFHTTPCookieStorage);
    }
    Class cookie = objc_getClass("NSHTTPCookie");
    if (cookie && !wk26_find_method(cookie, sel_registerName("_storagePartition")))
        class_addMethod(cookie, sel_registerName("_storagePartition"), (IMP)wk26_storagePartition, "@@:");
    wk26_install_quartzcore_shims();
    wk26_install_uiapplication_shims();
    _dyld_register_func_for_add_image(wk26_image_added);
}

static void wk26_image_added(const struct mach_header *header, intptr_t slide)
{
    static bool done;
    if (done)
        return;
    Class frameView = objc_getClass("WebFrameView");
    Class webView = objc_getClass("WebView");
    if (!frameView || !webView)
        return;
    done = true;
    Class textAttachment = objc_getClass("NSTextAttachment");
    if (!textAttachment) {
        dlopen("/System/Library/PrivateFrameworks/UIFoundation.framework/UIFoundation", RTLD_LAZY);
        textAttachment = objc_getClass("NSTextAttachment");
    }
    if (textAttachment) {
        if (!wk26_find_method(textAttachment, sel_registerName("bounds")))
            class_addMethod(textAttachment, sel_registerName("bounds"), (IMP)wk26_ta_bounds_imp, "{CGRect={CGPoint=ff}{CGSize=ff}}@:");
        if (!wk26_find_method(textAttachment, sel_registerName("setBounds:")))
            class_addMethod(textAttachment, sel_registerName("setBounds:"), (IMP)wk26_ta_setBounds, "v@:{CGRect={CGPoint=ff}{CGSize=ff}}");
        if (!wk26_find_method(textAttachment, sel_registerName("image")))
            class_addMethod(textAttachment, sel_registerName("image"), (IMP)wk26_ta_image, "@@:");
        if (!wk26_find_method(textAttachment, sel_registerName("setImage:")))
            class_addMethod(textAttachment, sel_registerName("setImage:"), (IMP)wk26_ta_setImage, "v@:@");
        if (!wk26_find_method(textAttachment, sel_registerName("accessibilityLabel")))
            class_addMethod(textAttachment, sel_registerName("accessibilityLabel"), (IMP)wk26_ta_label, "@@:");
        if (!wk26_find_method(textAttachment, sel_registerName("setAccessibilityLabel:")))
            class_addMethod(textAttachment, sel_registerName("setAccessibilityLabel:"), (IMP)wk26_ta_setLabel, "v@:@");
    }
    if (!wk26_find_method(frameView, sel_registerName("_scheduleLayerFlushForPendingTileCacheRepaint")))
        class_addMethod(frameView, sel_registerName("_scheduleLayerFlushForPendingTileCacheRepaint"), (IMP)wk26_scheduleLayerFlush, "v@:");
    if (!wk26_find_method(frameView, sel_registerName("_dispatchTileDidDraw:")))
        class_addMethod(frameView, sel_registerName("_dispatchTileDidDraw:"), (IMP)wk26_dispatchTileDidDraw, "v@:@");
    Class frame = objc_getClass("WebFrame");
    if (frame && !wk26_find_method(frame, sel_registerName("sendOrientationChangeEvent:")))
        class_addMethod(frame, sel_registerName("sendOrientationChangeEvent:"), (IMP)wk26_sendOrientationChangeEvent, "v@:i");
    if (!wk26_find_method(webView, sel_registerName("_setNetworkStateIsOnline:")))
        class_addMethod(webView, sel_registerName("_setNetworkStateIsOnline:"), (IMP)wk26_setNetworkStateIsOnline, "v@:c");
    Class webViewMeta = object_getClass(webView);
    if (!wk26_find_method(webViewMeta, sel_registerName("_setNetworkStateIsOnline:")))
        class_addMethod(webViewMeta, sel_registerName("_setNetworkStateIsOnline:"), (IMP)wk26_setNetworkStateIsOnline, "v@:c");
    if (!wk26_find_method(webView, sel_registerName("_touchEventRegions")))
        class_addMethod(webView, sel_registerName("_touchEventRegions"), (IMP)wk26_touchEventRegions, "@@:");
    wk26_install_quartzcore_shims();
    wk26_install_uiapplication_shims();
    wk26_install_webevent_popupvariant();
    Class documentView = objc_getClass("UIWebDocumentView");
    if (documentView) {
        if (!wk26_find_method(documentView, sel_registerName("addInputString:withFlags:")))
            class_addMethod(documentView, sel_registerName("addInputString:withFlags:"), (IMP)wk26_addInputString_withFlags, "v@:@I");
        if (!wk26_find_method(documentView, sel_registerName("deleteFromInputWithFlags:")))
            class_addMethod(documentView, sel_registerName("deleteFromInputWithFlags:"), (IMP)wk26_deleteFromInput_withFlags, "v@:I");
        if (!wk26_find_method(documentView, sel_registerName("webView:runOpenPanelForFileButtonWithResultListener:configuration:")))
            class_addMethod(documentView, sel_registerName("webView:runOpenPanelForFileButtonWithResultListener:configuration:"), (IMP)wk26_runOpenPanel_configuration, "v@:@@@");
        SEL viewportSelector = sel_registerName("webView:didReceiveViewportArguments:");
        Method viewportMethod = wk26_find_method(documentView, viewportSelector);
        if (viewportMethod) {
            if (!wk26_orig_viewport)
                wk26_orig_viewport = (void (*)(id, SEL, id, id))method_setImplementation(viewportMethod, (IMP)wk26_didReceiveViewportArguments7);
        } else {
            class_addMethod(documentView, viewportSelector, (IMP)wk26_didReceiveViewportArguments, "v@:@@");
        }
    }
    Class event = objc_getClass("WebEvent");
    if (event) {
        Method keyboardMethod = wk26_find_method(event, sel_registerName("keyboardFlags"));
        if (keyboardMethod && !wk26_orig_keyboardFlags) {
            wk26_orig_keyboardFlags = (int (*)(id, SEL))method_getImplementation(keyboardMethod);
            method_setImplementation(keyboardMethod, (IMP)wk26_keyboardFlags);
        }
    }
    Class fixedPosition = objc_getClass("WebFixedPositionContent");
    if (fixedPosition && !wk26_find_method(fixedPosition, sel_registerName("hasFixedPositionLayers"))) {
        Method method = wk26_find_method(fixedPosition, sel_registerName("hasFixedOrStickyPositionLayers"));
        if (method)
            class_addMethod(fixedPosition, sel_registerName("hasFixedPositionLayers"), method_getImplementation(method), method_getTypeEncoding(method));
    }
    Class historyItem = objc_getClass("WebHistoryItem");
    if (historyItem) {
        if (!wk26_find_method(historyItem, sel_registerName("_isInPageCache"))) {
            Method method = wk26_find_method(historyItem, sel_registerName("_isInBackForwardCache"));
            if (method)
                class_addMethod(historyItem, sel_registerName("_isInPageCache"), method_getImplementation(method), method_getTypeEncoding(method));
        }
        if (!wk26_find_method(historyItem, sel_registerName("_bookmarkID")))
            class_addMethod(historyItem, sel_registerName("_bookmarkID"), (IMP)wk26_bookmarkID, "I@:");
        if (!wk26_find_method(historyItem, sel_registerName("_setBookmarkID:")))
            class_addMethod(historyItem, sel_registerName("_setBookmarkID:"), (IMP)wk26_setBookmarkID, "v@:I");
        if (!wk26_find_method(historyItem, sel_registerName("_sharedLinkUniqueIdentifier")))
            class_addMethod(historyItem, sel_registerName("_sharedLinkUniqueIdentifier"), (IMP)wk26_sharedLinkID, "@@:");
        if (!wk26_find_method(historyItem, sel_registerName("_setSharedLinkUniqueIdentifier:")))
            class_addMethod(historyItem, sel_registerName("_setSharedLinkUniqueIdentifier:"), (IMP)wk26_setSharedLinkID, "v@:@");
    }
    Class htmlView = objc_getClass("WebHTMLView");
    if (htmlView && !wk26_find_method(htmlView, sel_registerName("_updateControlTints")))
        class_addMethod(htmlView, sel_registerName("_updateControlTints"), (IMP)wk26_nop, "v@:");
    Class window = objc_getClass("WAKWindow");
    if (window) {
        if (!wk26_find_method(window, sel_registerName("freezeVisibleRect")))
            class_addMethod(window, sel_registerName("freezeVisibleRect"), (IMP)wk26_nop, "v@:");
        if (!wk26_find_method(window, sel_registerName("unfreezeVisibleRect")))
            class_addMethod(window, sel_registerName("unfreezeVisibleRect"), (IMP)wk26_nop, "v@:");
        if (!wk26_find_method(window, sel_registerName("setTileControllerShouldUseLowScaleTiles:")))
            class_addMethod(window, sel_registerName("setTileControllerShouldUseLowScaleTiles:"), (IMP)wk26_nop_bool, "v@:c");
    }
    if (!wk26_find_method(webViewMeta, sel_registerName("_clearMemoryPressure")))
        class_addMethod(webViewMeta, sel_registerName("_clearMemoryPressure"), (IMP)wk26_nop, "v@:");
    if (!wk26_find_method(webViewMeta, sel_registerName("_shouldWaitForMemoryClearMessage")))
        class_addMethod(webViewMeta, sel_registerName("_shouldWaitForMemoryClearMessage"), (IMP)wk26_returnNO, "c@:");
    if (!wk26_find_method(webViewMeta, sel_registerName("_clearPrivateBrowsingSessionCookieStorage")))
        class_addMethod(webViewMeta, sel_registerName("_clearPrivateBrowsingSessionCookieStorage"), (IMP)wk26_nop, "v@:");
    if (!wk26_find_method(webView, sel_registerName("_clearBackForwardCache")))
        class_addMethod(webView, sel_registerName("_clearBackForwardCache"), (IMP)wk26_clearBackForwardCache, "v@:");
    if (!wk26_find_method(webView, sel_registerName("setHostApplicationBundleId:name:")))
        class_addMethod(webView, sel_registerName("setHostApplicationBundleId:name:"), (IMP)wk26_nop_obj2, "v@:@@");
    if (!wk26_find_method(webViewMeta, sel_registerName("_addOriginAccessWhitelistEntryWithSourceOrigin:destinationProtocol:destinationHost:allowDestinationSubdomains:"))) {
        Method allowList = wk26_find_method(webViewMeta, sel_registerName("_addOriginAccessAllowListEntryWithSourceOrigin:destinationProtocol:destinationHost:allowDestinationSubdomains:"));
        if (allowList)
            class_addMethod(webViewMeta, sel_registerName("_addOriginAccessWhitelistEntryWithSourceOrigin:destinationProtocol:destinationHost:allowDestinationSubdomains:"), method_getImplementation(allowList), method_getTypeEncoding(allowList));
    }
    if (documentView) {
        if (!wk26_find_method(documentView, sel_registerName("webViewDidReceiveMobileDocType:")))
            class_addMethod(documentView, sel_registerName("webViewDidReceiveMobileDocType:"), (IMP)wk26_didReceiveMobileDocType, "v@:@");
        if (!wk26_find_method(documentView, sel_registerName("deviceOrientation")))
            class_addMethod(documentView, sel_registerName("deviceOrientation"), (IMP)wk26_deviceOrientation, "i@:");
        if (!wk26_find_method(documentView, sel_registerName("showPlaybackTargetPicker:fromRect:")))
            class_addMethod(documentView, sel_registerName("showPlaybackTargetPicker:fromRect:"), (IMP)wk26_showPlaybackTargetPicker, "v@:c{CGRect={CGPoint=ff}{CGSize=ff}}");
    }
    Class preferences = objc_getClass("WebPreferences");
    if (preferences) {
        if (wk26_find_method(preferences, sel_registerName("acceleratedDrawingEnabled")))
            class_replaceMethod(preferences, sel_registerName("acceleratedDrawingEnabled"), (IMP)wk26_returnNO, "c@:");
        if (wk26_find_method(preferences, sel_registerName("canvasUsesAcceleratedDrawing")))
            class_replaceMethod(preferences, sel_registerName("canvasUsesAcceleratedDrawing"), (IMP)wk26_returnNO, "c@:");
    }
}

static void wk26_ta_bounds_imp(CGRect *out, id self, SEL _cmd)
{
    wk26_ta_bounds(out, self, _cmd);
}

/* helpers declared later in the file */
static id wk26_calendarWithIdentifier(id self, SEL _cmd, id identifier);
static void wk26_enumerateByteRangesUsingBlock(id self, SEL _cmd, void (^block)(const void *, NSRange, BOOL *));
static pthread_once_t wk26_cookieOnce = PTHREAD_ONCE_INIT;
static pthread_mutex_t wk26_cookieLock = PTHREAD_MUTEX_INITIALIZER;
static CFHTTPCookieStorageRef wk26_last_private_cookie_store;
static Ivar wk26_ivInternal;
static Ivar wk26_ivStorage;
static Ivar wk26_ivLock;
static NSMutableArray *wk26_cookieWrappers;
static NSMutableArray *wk26_cookieStores;

static void wk26_cookie_classes_init(void)
{
    Class storageClass = objc_getClass("NSHTTPCookieStorage");
    Class internalClass = objc_getClass("NSHTTPCookieStorageInternal");
    if (storageClass)
        wk26_ivInternal = class_getInstanceVariable(storageClass, "_internal");
    if (internalClass) {
        wk26_ivStorage = class_getInstanceVariable(internalClass, "storage");
        wk26_ivLock = class_getInstanceVariable(internalClass, "dataLock");
    }
}

static id wk26_initWithCFHTTPCookieStorage(id self, SEL _cmd, CFHTTPCookieStorageRef store)
{
    pthread_once(&wk26_cookieOnce, wk26_cookie_classes_init);
    if (!store)
        goto fallback;
    if (!wk26_ivInternal || !wk26_ivStorage || !wk26_ivLock)
        goto fallback;
    pthread_mutex_lock(&wk26_cookieLock);
    if (!wk26_cookieWrappers) {
        wk26_cookieWrappers = [[NSMutableArray alloc] init];
        wk26_cookieStores = [[NSMutableArray alloc] init];
    }
    for (NSUInteger index = 0; index < [wk26_cookieStores count]; index++) {
        if ([[wk26_cookieStores objectAtIndex:index] pointerValue] == (void *)store) {
            id existing = [wk26_cookieWrappers objectAtIndex:index];
            pthread_mutex_unlock(&wk26_cookieLock);
            object_dispose(self);
            return [existing retain];
        }
    }
    Class internalClass = objc_getClass("NSHTTPCookieStorageInternal");
    id internal = internalClass ? [[internalClass alloc] init] : nil;
    if (!internal) {
        pthread_mutex_unlock(&wk26_cookieLock);
        goto fallback;
    }
    object_setIvar(internal, wk26_ivStorage, (id)CFRetain(store));
    object_setIvar(internal, wk26_ivLock, [[NSRecursiveLock alloc] init]);
    object_setIvar(self, wk26_ivInternal, internal);
    [wk26_cookieStores addObject:[NSValue valueWithPointer:store]];
    [wk26_cookieWrappers addObject:self];
    if (store != _CFHTTPCookieStorageGetDefault(kCFAllocatorDefault))
        wk26_last_private_cookie_store = store;
    pthread_mutex_unlock(&wk26_cookieLock);
    return self;
fallback:
    if (wk26_orig_initWithCFHTTPCookieStorage)
        return wk26_orig_initWithCFHTTPCookieStorage(self, _cmd, store);
    [self release];
    return nil;
}

static void wk26_getCookiesForURL_policy(id self, SEL _cmd, id url, id mainDocumentURL, id partition, id policyProperties, void (^completion)(id))
{
    id cookies = url ? [self cookiesForURL:url] : nil;
    if (completion)
        completion(cookies);
}

static void wk26_getCookiesForURL(id self, SEL _cmd, id url, id mainDocumentURL, id partition, void (^completion)(id))
{
    id cookies = url ? [self cookiesForURL:url] : nil;
    if (completion)
        completion(cookies);
}

static void wk26_setCookies_policy(id self, SEL _cmd, id cookies, id url, id mainDocumentURL, id policyProperties)
{
    [self setCookies:cookies forURL:url mainDocumentURL:mainDocumentURL];
}

static void wk26_saveCookies_block(id self, SEL _cmd, void (^completion)(void))
{
    if ([self respondsToSelector:sel_registerName("_saveCookies")])
        [self performSelector:sel_registerName("_saveCookies")];
    if (completion)
        completion();
}

static id wk26_storagePartition(id self, SEL _cmd)
{
    return nil;
}

void *_ZN7WebCore26currentCFHTTPCookieStorageEv(void *out);
void *_ZN7WebCore26currentCFHTTPCookieStorageEv(void *out)
{
    if (!out)
        return out;
    CFHTTPCookieStorageRef storage = NULL;
    pthread_once(&wk26_cookieOnce, wk26_cookie_classes_init);
    pthread_mutex_lock(&wk26_cookieLock);
    storage = wk26_last_private_cookie_store;
    if (storage)
        CFRetain(storage);
    pthread_mutex_unlock(&wk26_cookieLock);
    if (!storage) {
        Class internalClass = objc_getClass("NSHTTPCookieStorageInternal");
        if (internalClass && wk26_ivInternal) {
            id shared = ((id (*)(id, SEL))objc_msgSend)(objc_getClass("NSHTTPCookieStorage"), sel_registerName("sharedHTTPCookieStorage"));
            if (shared) {
                id internal = *(id *)((char *)(void *)shared + ivar_getOffset(wk26_ivInternal));
                Ivar privateStorageIvar = class_getInstanceVariable(internalClass, "privateStorage");
                if (internal && privateStorageIvar) {
                    id value = *(id *)((char *)(void *)internal + ivar_getOffset(privateStorageIvar));
                    if (value) {
                        storage = (CFHTTPCookieStorageRef)value;
                        CFRetain(storage);
                    }
                }
            }
        }
    }
    *(CFHTTPCookieStorageRef *)out = storage;
    return out;
}

static id wk26_calendarWithIdentifier(id self, SEL _cmd, id identifier)
{
    if (!identifier)
        return nil;
    return [[[self alloc] initWithCalendarIdentifier:identifier] autorelease];
}

static void wk26_enumerateByteRangesUsingBlock(id self, SEL _cmd, void (^block)(const void *, NSRange, BOOL *))
{
    NSUInteger length = [self length];
    const void *bytes = [self bytes];
    if (length && bytes) {
        BOOL stop = NO;
        block(bytes, NSMakeRange(0, length), &stop);
    }
}

static void wk26_install_nskeyed_shims(void) __attribute__((constructor));
static void wk26_install_nskeyed_shims(void)
{
    Class unarchiverMeta = object_getClass([NSKeyedUnarchiver class]);
    if (!wk26_find_method(unarchiverMeta, sel_registerName("unarchivedObjectOfClass:fromData:error:")))
        class_addMethod(unarchiverMeta, sel_registerName("unarchivedObjectOfClass:fromData:error:"), (IMP)wk26_unarchivedObjectOfClass, "@@:#@^@");
    if (!wk26_find_method(unarchiverMeta, sel_registerName("unarchivedObjectOfClasses:fromData:error:")))
        class_addMethod(unarchiverMeta, sel_registerName("unarchivedObjectOfClasses:fromData:error:"), (IMP)wk26_unarchivedObjectOfClasses, "@@:@@^@");
    Class archiverMeta = object_getClass([NSKeyedArchiver class]);
    if (!wk26_find_method(archiverMeta, sel_registerName("archivedDataWithRootObject:requiringSecureCoding:error:")))
        class_addMethod(archiverMeta, sel_registerName("archivedDataWithRootObject:requiringSecureCoding:error:"), (IMP)wk26_archivedDataWithRootObject, "@@:@c^@");
}

static id wk26_unarchivedObjectOfClass(Class self, SEL _cmd, Class cls, id data, id *error)
{
    return ((id (*)(id, SEL, id, id, id *))objc_msgSend)(self, sel_registerName("unarchivedObjectOfClasses:fromData:error:"), [NSSet setWithObject:cls], data, error);
}

static id wk26_unarchivedObjectOfClasses(Class self, SEL _cmd, id classes, id data, id *error)
{
    if (error)
        *error = nil;
    if (!data)
        return nil;
    NSKeyedUnarchiver *unarchiver = [[NSKeyedUnarchiver alloc] initForReadingWithData:data];
    if (!unarchiver)
        return nil;
    if ([unarchiver respondsToSelector:sel_registerName("setRequiresSecureCoding:")] && [classes count])
        [unarchiver performSelector:sel_registerName("setRequiresSecureCoding:") withObject:(id)(uintptr_t)1];
    if ([unarchiver respondsToSelector:sel_registerName("setAllowedClasses:")] && [classes count])
        [unarchiver performSelector:sel_registerName("setAllowedClasses:") withObject:classes];
    id object = [unarchiver decodeObjectForKey:@"root"];
    if (object && [classes count]) {
        bool allowed = false;
        for (Class candidate in classes) {
            if ([object isKindOfClass:candidate]) {
                allowed = true;
                break;
            }
        }
        if (!allowed)
            object = nil;
    }
    [unarchiver finishDecoding];
    [unarchiver release];
    return object;
}

static id wk26_archivedDataWithRootObject(Class self, SEL _cmd, id object, BOOL secure, id *error)
{
    if (error)
        *error = nil;
    NSMutableData *data = [NSMutableData data];
    NSKeyedArchiver *archiver = [[NSKeyedArchiver alloc] initForWritingWithMutableData:data];
    if (!archiver)
        return nil;
    if ([archiver respondsToSelector:sel_registerName("setRequiresSecureCoding:")])
        [archiver performSelector:sel_registerName("setRequiresSecureCoding:") withObject:(id)(uintptr_t)(secure ? 1 : 0)];
    [archiver encodeObject:object forKey:@"root"];
    [archiver finishEncoding];
    [archiver release];
    return data;
}

void *wk26_CTFontCreateWithFontDescriptor(CTFontDescriptorRef descriptor, CGFloat size, const CGAffineTransform *matrix);
void *wk26_CTFontCreateWithFontDescriptor(CTFontDescriptorRef descriptor, CGFloat size, const CGAffineTransform *matrix)
{
    static CTFontRef (*realFunction)(CTFontDescriptorRef, CGFloat, const CGAffineTransform *);
    if (!realFunction) {
        void *handle = dlopen("/System/Library/Frameworks/CoreText.framework/CoreText", RTLD_LAZY);
        realFunction = dlsym(handle, "CTFontCreateWithFontDescriptor");
        if (!realFunction)
            return NULL;
    }
    return (void *)realFunction(descriptor, size, matrix);
}

void *wk26_CTFontDescriptorCreateMatchingFontDescriptors(CTFontDescriptorRef descriptor, CFArrayRef mandatoryAttributes);
void *wk26_CTFontDescriptorCreateMatchingFontDescriptors(CTFontDescriptorRef descriptor, CFArrayRef mandatoryAttributes)
{
    static CFArrayRef (*realFunction)(CTFontDescriptorRef, CFArrayRef);
    if (!realFunction) {
        void *handle = dlopen("/System/Library/Frameworks/CoreText.framework/CoreText", RTLD_LAZY);
        realFunction = dlsym(handle, "CTFontDescriptorCreateMatchingFontDescriptors");
        if (!realFunction)
            return NULL;
    }
    return (void *)realFunction(descriptor, mandatoryAttributes);
}
