#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <CoreFoundation/CoreFoundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <CoreText/CoreText.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <dlfcn.h>
#import <mach/mach.h>
#import <mach-o/dyld.h>
#import <pthread.h>
#import <stdlib.h>
#import <string.h>
#import <sys/mman.h>
#import <sys/sysctl.h>
#import <unistd.h>
#import <libkern/OSAtomic.h>
#import <dispatch/dispatch.h>

#import "wk26_compat.h"

int g_wk26_fix_handle;

NSString * const _WebViewRemoteInspectorHasSessionChangedNotification = @"_WebViewRemoteInspectorHasSessionChangedNotification";

/* iOS 6 ships the old UIKit string drawing entry points, not the modern ones added by libWK26Stubs */
@interface NSString (WK26StringDrawing)
- (CGSize)__web_drawAtPoint:(CGPoint)point forWidth:(CGFloat)width withFont:(id)font ellipsis:(int)ellipsis letterSpacing:(CGFloat)letterSpacing includeEmoji:(BOOL)includeEmoji measureOnly:(BOOL)measureOnly renderedStringOut:(id *)renderedStringOut;
- (CGSize)__web_drawAtPoint:(CGPoint)point forWidth:(CGFloat)width withFont:(id)font ellipsis:(int)ellipsis letterSpacing:(CGFloat)letterSpacing includeEmoji:(BOOL)includeEmoji measureOnly:(BOOL)measureOnly renderedStringOut:(id *)renderedStringOut drawUnderline:(BOOL)drawUnderline;
- (CGSize)__web_drawInRect:(CGRect)rect withFont:(id)font ellipsis:(int)ellipsis alignment:(int)alignment letterSpacing:(CGFloat)letterSpacing lineSpacing:(CGFloat)lineSpacing includeEmoji:(BOOL)includeEmoji truncationRect:(CGRect *)truncationRect measureOnly:(BOOL)measureOnly renderedStringOut:(id *)renderedStringOut;
- (CGSize)__web_drawInRect:(CGRect)rect withFont:(id)font ellipsis:(int)ellipsis alignment:(int)alignment letterSpacing:(CGFloat)letterSpacing lineSpacing:(CGFloat)lineSpacing includeEmoji:(BOOL)includeEmoji truncationRect:(CGRect *)truncationRect measureOnly:(BOOL)measureOnly renderedStringOut:(id *)renderedStringOut drawUnderline:(BOOL)drawUnderline;
@end

@interface WK26DataDeallocator : NSObject {
    void (^_block)(void *, unsigned int);
    void *_bytes;
    unsigned int _length;
}
- (id)initWithBlock:(void (^)(void *, unsigned int))block bytes:(void *)bytes length:(unsigned int)length;
@end

@implementation WK26DataDeallocator

- (id)initWithBlock:(void (^)(void *, unsigned int))block bytes:(void *)bytes length:(unsigned int)length
{
    self = [super init];
    if (self != nil) {
        _block = [block copy];
        _bytes = bytes;
        _length = length;
    }
    return self;
}

- (void)dealloc
{
    if (_block != nil) {
        _block(_bytes, _length);
        [_block release];
    }
    [super dealloc];
}

@end

@interface WebGeolocationManager : NSObject {
    void *_private;
}
+ (id)sharedGeolocationManager;
- (void)suspend;
- (void)resume;
@end

@implementation WebGeolocationManager

+ (id)sharedGeolocationManager
{
    static id shared;

    if (shared == nil)
        shared = [[self alloc] init];
    return shared;
}

- (void)suspend
{
    Class providerClass = objc_getClass("WebGeolocationProviderIOS");
    SEL sharedSelector = sel_registerName("sharedGeolocationProvider");
    id provider;

    if (providerClass == Nil || class_getClassMethod(providerClass, sharedSelector) == NULL)
        return;
    provider = ((id (*)(id, SEL))objc_msgSend)((id)providerClass, sharedSelector);
    if (provider != nil)
        ((void (*)(id, SEL))objc_msgSend)(provider, sel_registerName("suspend"));
}

- (void)resume
{
    Class providerClass = objc_getClass("WebGeolocationProviderIOS");
    SEL sharedSelector = sel_registerName("sharedGeolocationProvider");
    id provider;

    if (providerClass == Nil || class_getClassMethod(providerClass, sharedSelector) == NULL)
        return;
    provider = ((id (*)(id, SEL))objc_msgSend)((id)providerClass, sharedSelector);
    if (provider != nil)
        ((void (*)(id, SEL))objc_msgSend)(provider, sel_registerName("resume"));
}

@end


static inline id wk26_send0(id object, const char *selector)
{
    return ((id (*)(id, SEL))objc_msgSend)(object, sel_registerName(selector));
}

static inline id wk26_send1(id object, const char *selector, id argument)
{
    return ((id (*)(id, SEL, id))objc_msgSend)(object, sel_registerName(selector), argument);
}

static inline BOOL wk26_responds(id object, SEL selector)
{
    return ((BOOL (*)(id, SEL, SEL))objc_msgSend)(object,
                                                  sel_registerName("respondsToSelector:"),
                                                  selector);
}

static inline id wk26_send2(id object, const char *selector, id first, id second)
{
    return ((id (*)(id, SEL, id, id))objc_msgSend)(object, sel_registerName(selector), first, second);
}

static inline void wk26_send_void1(id object, const char *selector, id argument)
{
    ((void (*)(id, SEL, id))objc_msgSend)(object, sel_registerName(selector), argument);
}

static inline void wk26_send_void2(id object, const char *selector, id first, id second)
{
    ((void (*)(id, SEL, id, id))objc_msgSend)(object, sel_registerName(selector), first, second);
}

static inline void wk26_send_void3(id object, const char *selector, id first, id second, id third)
{
    ((void (*)(id, SEL, id, id, id))objc_msgSend)(object, sel_registerName(selector), first, second, third);
}

static inline BOOL wk26_send_bool0(id object, const char *selector)
{
    return ((BOOL (*)(id, SEL))objc_msgSend)(object, sel_registerName(selector));
}

static inline int wk26_send_int0(id object, const char *selector)
{
    return ((int (*)(id, SEL))objc_msgSend)(object, sel_registerName(selector));
}

static inline float wk26_send_float0(id object, const char *selector)
{
    return ((float (*)(id, SEL))objc_msgSend)(object, sel_registerName(selector));
}

static inline id *wk26_send_id_pointer0(id object, const char *selector)
{
    return ((id *(*)(id, SEL))objc_msgSend)(object, sel_registerName(selector));
}

static IMP wk26_swizzle_get(Class cls, const char *selector, IMP replacement)
{
    Method method;

    if (cls == Nil)
        return NULL;
    method = class_getInstanceMethod(cls, sel_registerName(selector));
    if (method == NULL)
        return NULL;
    return method_setImplementation(method, replacement);
}

static void wk26_register_method(const char *className, const char *selector, IMP implementation,
                                 const char *types, BOOL classMethod)
{
    Class cls = objc_getClass(className);
    Class target;

    if (cls == Nil)
        return;
    target = classMethod ? object_getClass(cls) : cls;
    if (class_getInstanceMethod(target, sel_registerName(selector)) == NULL)
        class_addMethod(target, sel_registerName(selector), implementation, types);
}

static void wk26_register_alias(const char *className, BOOL classMethod, const char *newSelector,
                                const char *existingSelector)
{
    Class cls = objc_getClass(className);
    Class target;
    Method existing;
    SEL registered;

    if (cls == Nil)
        return;
    target = classMethod ? object_getClass(cls) : cls;
    registered = sel_registerName(newSelector);
    if (class_getInstanceMethod(target, registered) != NULL)
        return;
    existing = class_getInstanceMethod(target, sel_registerName(existingSelector));
    if (existing != NULL) {
        class_addMethod(target, registered, method_getImplementation(existing),
                        method_getTypeEncoding(existing));
    }
}

static char g_key_compositing_degradation[] = "wk26.compositingDegradation";
static char g_key_layout_interval[] = "wk26.layoutInterval";
static char g_key_baseline_font[] = "wk26.baselineOfPrimaryFont";
static char g_key_transient[] = "wk26.transient";
static char g_key_visit_count[] = "wk26.visitCount";
static char g_key_data_deallocator[] = "wk26.dataDeallocator";
static char g_key_single_line[] = "wk26.isSingleLine";
static char g_key_disconnected[] = "wk26.isDisconnected";
static char g_key_webcore_conn[] = "wk26.webcoreConn";

static id (*g_orig_tv_initWithFrame)(id, SEL, CGRect);
static BOOL (*g_orig_boolValueForKey)(id, SEL, id);
static void (*g_orig_preferencesChanged)(id, SEL, id);
static void (*g_orig_visitedWithTitle)(id, SEL, id);
static void (*g_orig_selectNSRangeOnElement)(id, SEL, NSRange, id);
static void (*g_orig_setDefersCallbacks)(id, SEL, BOOL);
static void *(*g_orig_fontForSelection)(id, SEL, void *);
static id (*g_orig_axSpeechHint)(id, SEL);
static CGSize (*g_orig_sdSizeForWidth)(id, SEL, float, id);
static CGSize (*g_orig_sdDrawAtPoint)(id, SEL, CGPoint, float, id);
static CGSize (*g_orig_sdSizeInRect)(id, SEL, CGRect, id);
static CGSize (*g_orig_sdDrawInRect)(id, SEL, CGRect, id);
static void (*g_orig_wvTileDidDraw)(id, SEL, id);
static void (*g_orig_wvDidCommit)(id, SEL, id);
static void (*g_orig_bvDidFinish)(id, SEL, id, id);
static void (*g_orig_bvDidFail)(id, SEL, id, id, id);
static BOOL (*g_orig_inputCanBecomeFirstResponder)(id, SEL);
static void (*g_orig_bvUpdateAccessory)(id, SEL);
static void (*g_orig_feSetTextElementStyle)(id, SEL, id);
static void (*g_orig_setDelegateQueue)(id, SEL, id);
static void (*g_orig_connStart)(id, SEL);
static void (*g_orig_connCancel)(id, SEL);
static id (*g_orig_hitApprox)(id, SEL, CGPoint *);
static id (*g_orig_hitDeepest)(id, SEL, CGPoint);
static id (*g_orig_hitScrollable)(id, SEL, CGPoint);
static void (*g_orig_wakSendSync)(id, SEL, id);
static id (*g_orig_domDataRep)(id, SEL, BOOL);
static id (*g_orig_domMimeType)(id, SEL);

static dispatch_queue_t g_startq;
static void (*g_p_hit_lock)(void);
static int (*g_p_hit_locked)(void);
static unsigned char g_wv_allow_cookies = 1;
static unsigned char g_wv_accelerated_image_decoding = 1;
static char g_tiles_drawn_key;
static BOOL g_string_drawing_installed;
static void *g_webp_png;
static void *g_wk26_media_handle;
static void *g_fix_setting_set;
static void *g_fix_setting_get;
static void *g_p_core_webview;
static int g_mse_settings_resolved;
static int g_media_registration_tried;
static void *g_media_registration;
static int g_autoplay_resolved;
static void *g_autoplay_walk;

static void wk26_resolve_webp(void)
{
    void *handle;

    if (g_webp_png != NULL)
        return;
    handle = dlopen("/var/wkd/libWK26Media.dylib", RTLD_LAZY | RTLD_NOLOAD);
    if (handle == NULL)
        handle = dlopen("/var/wkd/libWK26Media.dylib", RTLD_LAZY);
    if (handle == NULL)
        return;
    g_webp_png = dlsym(handle, "WK26WebPTranscodeToPNG");
}

void *wk26_webp_to_png(void *data)
{
    id object = (id)data;
    const unsigned char *bytes;
    void *(*transcode)(id);
    id result;

    if (object == nil)
        return NULL;
    if ([object length] < 16)
        return NULL;
    bytes = (const unsigned char *)[object bytes];
    if (memcmp(bytes, "RIFF", 4) != 0 || memcmp(bytes + 8, "WEBP", 4) != 0)
        return NULL;
    wk26_resolve_webp();
    if (g_webp_png == NULL)
        return NULL;
    transcode = (void *(*)(id))g_webp_png;
    result = (id)transcode(object);
    if (result == nil)
        return NULL;
    return (void *)[result autorelease];
}

static void wk26_pref_set_allow_compositing_layer_visual_degradation(id self, SEL _cmd, BOOL value)
{
    (void)_cmd;
    objc_setAssociatedObject(self, g_key_compositing_degradation, [NSNumber numberWithBool:value],
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static BOOL wk26_pref_allow_compositing_layer_visual_degradation(id self, SEL _cmd)
{
    (void)_cmd;
    return [objc_getAssociatedObject(self, g_key_compositing_degradation) boolValue];
}

static void wk26_pref_set_layout_interval(id self, SEL _cmd, int value)
{
    (void)_cmd;
    objc_setAssociatedObject(self, g_key_layout_interval, [NSNumber numberWithInt:value],
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static int wk26_pref_layout_interval(id self, SEL _cmd)
{
    id value;

    (void)_cmd;
    value = objc_getAssociatedObject(self, g_key_layout_interval);
    return value == nil ? -1 : [value intValue];
}

static void wk26_pref_set_always_use_baseline_of_primary_font(id self, SEL _cmd, BOOL value)
{
    (void)_cmd;
    objc_setAssociatedObject(self, g_key_baseline_font, [NSNumber numberWithBool:value],
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static BOOL wk26_pref_always_use_baseline_of_primary_font(id self, SEL _cmd)
{
    (void)_cmd;
    return [objc_getAssociatedObject(self, g_key_baseline_font) boolValue];
}

static void wk26_frame_clear_ppt_stats(id self, SEL _cmd)
{
    (void)self;
    (void)_cmd;
}

static void wk26_frame_get_ppt_stats(id self, SEL _cmd, unsigned int *parseCount,
                                     unsigned int *layoutCount, unsigned int *forcedLayoutCount,
                                     double *parseDuration, double *layoutDuration)
{
    (void)self;
    (void)_cmd;
    if (parseCount != NULL)
        *parseCount = 0;
    if (layoutCount != NULL)
        *layoutCount = 0;
    if (forcedLayoutCount != NULL)
        *forcedLayoutCount = 0;
    if (parseDuration != NULL)
        *parseDuration = 0.0;
    if (layoutDuration != NULL)
        *layoutDuration = 0.0;
}

static void wk26_hist_set_transient_property(id self, SEL _cmd, id property, id key)
{
    NSMutableDictionary *properties;

    (void)_cmd;
    properties = (NSMutableDictionary *)objc_getAssociatedObject(self, g_key_transient);
    if (properties == nil) {
        properties = [NSMutableDictionary dictionary];
        objc_setAssociatedObject(self, g_key_transient, properties,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (property != nil)
        [properties setObject:property forKey:key];
    else
        [properties removeObjectForKey:key];
}

static id wk26_hist_transient_property_for_key(id self, SEL _cmd, id key)
{
    (void)_cmd;
    return [(NSDictionary *)objc_getAssociatedObject(self, g_key_transient) objectForKey:key];
}

static int wk26_hist_visit_count(id self, SEL _cmd)
{
    (void)_cmd;
    return [objc_getAssociatedObject(self, g_key_visit_count) intValue];
}

static void wk26_hist_visited_with_title(id self, SEL _cmd, id title)
{
    int count;

    count = [objc_getAssociatedObject(self, g_key_visit_count) intValue];
    objc_setAssociatedObject(self, g_key_visit_count, [NSNumber numberWithInt:count + 1],
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (g_orig_visitedWithTitle != NULL)
        g_orig_visitedWithTitle(self, _cmd, title);
}

static id wk26_str_unescaped_query_value(id self, SEL _cmd)
{
    id replaced;
    id result;

    (void)_cmd;
    replaced = [self stringByReplacingOccurrencesOfString:@"+" withString:@" "];
    result = [replaced stringByReplacingPercentEscapesUsingEncoding:NSUTF8StringEncoding];
    return result == nil ? replaced : result;
}

static id wk26_str_query_keys_and_values(id self, SEL _cmd)
{
    NSMutableDictionary *values = [NSMutableDictionary dictionary];
    NSArray *components = [self componentsSeparatedByString:@"&"];
    NSUInteger index;

    (void)_cmd;
    for (index = 0; index < [components count]; ++index) {
        NSString *component = [components objectAtIndex:index];
        NSRange separator = [component rangeOfString:@"="];
        NSString *key;
        NSString *value;

        if (separator.location == NSNotFound) {
            key = component;
            value = @"";
        } else {
            key = [component substringToIndex:separator.location];
            value = [component substringFromIndex:separator.location + 1];
        }
        if ([key length] == 0)
            continue;
        key = wk26_send0(key, "_webkit_unescapedQueryValue");
        value = wk26_send0(value, "_webkit_unescapedQueryValue");
        if (key != nil && value != nil)
            [values setObject:value forKey:key];
    }
    return values;
}

static id wk26_fs_name(id self, SEL _cmd)
{
    (void)_cmd;
    return wk26_send1(self, "getAttribute:", @"name");
}

static void wk26_fs_set_name(id self, SEL _cmd, id value)
{
    (void)_cmd;
    wk26_send_void2(self, "setAttribute:value:", @"name", value == nil ? @"" : value);
}

static BOOL wk26_fs_disabled(id self, SEL _cmd)
{
    (void)_cmd;
    return wk26_send1(self, "getAttribute:", @"disabled") != nil;
}

static void wk26_fs_set_disabled(id self, SEL _cmd, BOOL disabled)
{
    (void)_cmd;
    if (disabled)
        wk26_send_void2(self, "setAttribute:value:", @"disabled", @"");
    else
        wk26_send_void1(self, "removeAttribute:", @"disabled");
}

static id wk26_fs_type(id self, SEL _cmd)
{
    (void)self;
    (void)_cmd;
    return @"fieldset";
}

static void wk26_wv_clear_back_forward_cache(id self, SEL _cmd)
{
    Class cls = objc_getClass("WebView");
    SEL selector = sel_registerName("_releaseMemoryNow");

    (void)self;
    (void)_cmd;
    if (cls != Nil && class_getClassMethod(cls, selector) != NULL)
        ((void (*)(id, SEL))objc_msgSend)((id)cls, selector);
}

static id wk26_cookie_for_set_cookie_string(id self, SEL _cmd, id cookieString, id url, id partition)
{
    NSDictionary *fields;
    NSArray *cookies;

    (void)_cmd;
    (void)partition;
    if (url == nil || cookieString == nil || [cookieString length] == 0)
        return nil;
    fields = [NSDictionary dictionaryWithObject:cookieString forKey:@"Set-Cookie"];
    cookies = wk26_send2(self, "cookiesWithResponseHeaderFields:forURL:", fields, url);
    if ([cookies count] == 0)
        return nil;
    return [cookies objectAtIndex:0];
}

static unsigned int wk26_avsession_route_sharing_policy(id self, SEL _cmd)
{
    (void)self;
    (void)_cmd;
    return 0;
}

static BOOL wk26_avsession_set_category_mode_policy_options(id self, SEL _cmd, id category, id mode,
                                                             unsigned int policy, unsigned int options,
                                                             id *error)
{
    BOOL result;

    (void)_cmd;
    (void)policy;
    result = ((BOOL (*)(id, SEL, id, NSUInteger, id *))objc_msgSend)(
        self, sel_registerName("setCategory:withOptions:error:"), category, options, error);
    if (!result)
        result = ((BOOL (*)(id, SEL, id, id *))objc_msgSend)(
            self, sel_registerName("setCategory:error:"), category, error);
    if (mode != nil)
        ((BOOL (*)(id, SEL, id, id *))objc_msgSend)(self, sel_registerName("setMode:error:"),
                                                    mode, nil);
    return result;
}

static int wk26_avsession_maximum_output_number_of_channels(id self, SEL _cmd)
{
    int channels = ((int (*)(id, SEL))objc_msgSend)(
        self, sel_registerName("outputNumberOfChannels"));

    (void)_cmd;
    return channels > 0 ? channels : 2;
}

static id wk26_data_init_with_bytes_no_copy_deallocator(id self, SEL _cmd, void *bytes,
                                                        unsigned int length,
                                                        void (^block)(void *, unsigned int))
{
    id data = ((id (*)(id, SEL, void *, unsigned int, BOOL))objc_msgSend)(
        self, sel_registerName("initWithBytesNoCopy:length:freeWhenDone:"), bytes, length, NO);
    WK26DataDeallocator *deallocator;

    (void)_cmd;
    if (data == nil || block == nil)
        return data;
    deallocator = [[WK26DataDeallocator alloc] initWithBlock:block bytes:bytes length:length];
    objc_setAssociatedObject(data, g_key_data_deallocator, deallocator,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [deallocator release];
    return data;
}

static void wk26_frame_create_default_field_editor_document_structure(id self, SEL _cmd)
{
    id document = wk26_send0(self, "DOMDocument");
    id body = document == nil ? nil : wk26_send0(document, "body");

    if (body == nil) {
        wk26_send_void2(self, "loadHTMLString:baseURL:",
                        @"<html><head></head><body></body></html>",
                        [NSURL URLWithString:@"about:blank"]);
        document = wk26_send0(self, "DOMDocument");
        if (document == nil)
            return;
        body = wk26_send0(document, "body");
        if (body == nil)
            return;
    }
    if (wk26_send1(document, "getElementById:", @"text") == nil) {
        id style;

        wk26_send_void1(body, "setInnerHTML:", @"<div id=\"size\"><div id=\"text\"></div></div>");
        style = wk26_send0(body, "style");
        if (style != nil) {
            wk26_send_void3(style, "setProperty:value:priority:", @"margin", @"0", @"");
            wk26_send_void3(style, "setProperty:value:priority:", @"padding", @"0", @"");
            wk26_send_void3(style, "setProperty:value:priority:", @"-webkit-text-size-adjust",
                            @"none", @"");
        }
    }
    {
        id text = wk26_send1(document, "getElementById:", @"text");
        id webView;

        (void)wk26_send1(document, "getElementById:", @"size");
        if (text != nil) {
            wk26_send_void2(text, "setAttribute:value:", @"contenteditable", @"true");
            wk26_send_void2(text, "setAttribute:value:", @"spellcheck", @"false");
        }
        webView = wk26_send0(self, "webView");
        if (webView != nil) {
            SEL editable = sel_registerName("setEditable:");
            if (wk26_responds(webView, editable))
                ((void (*)(id, SEL, BOOL))objc_msgSend)(webView, editable, YES);
        }
    }
    (void)_cmd;
}

static void wk26_frame_set_is_single_line(id self, SEL _cmd, BOOL singleLine)
{
    id document = wk26_send0(self, "DOMDocument");
    id text = document == nil ? nil : wk26_send1(document, "getElementById:", @"text");

    objc_setAssociatedObject(self, g_key_single_line, [NSNumber numberWithBool:singleLine],
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (text != nil) {
        id style = wk26_send0(text, "style");

        if (style != nil) {
            wk26_send_void3(style, "setProperty:value:priority:", @"white-space",
                            singleLine ? @"pre" : @"pre-wrap", @"important");
            wk26_send_void3(style, "setProperty:value:priority:", @"overflow-y",
                            singleLine ? @"hidden" : @"visible", @"important");
        }
    }
    (void)_cmd;
}

static BOOL wk26_frame_is_single_line(id self, SEL _cmd)
{
    (void)_cmd;
    return [objc_getAssociatedObject(self, g_key_single_line) boolValue];
}

static void wk26_frame_set_is_disconnected(id self, SEL _cmd, BOOL disconnected)
{
    (void)_cmd;
    objc_setAssociatedObject(self, g_key_disconnected, [NSNumber numberWithBool:disconnected],
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static BOOL wk26_frame_is_disconnected(id self, SEL _cmd)
{
    (void)_cmd;
    return [objc_getAssociatedObject(self, g_key_disconnected) boolValue];
}

static void wk26_frame_select_ns_range_on_element(id self, SEL _cmd, NSRange range, id element)
{
    id node = element;
    int depth = 64;

    if (node == nil) {
        ((void (*)(id, SEL, NSRange))objc_msgSend)(self, sel_registerName("selectNSRange:"),
                                                   range);
        return;
    }
    while (--depth != 0) {
        if (wk26_send_int0(node, "nodeType") == 1)
            break;
        node = wk26_send0(node, "parentNode");
        if (node == nil) {
            ((void (*)(id, SEL, NSRange))objc_msgSend)(self,
                                                       sel_registerName("selectNSRange:"), range);
            return;
        }
    }
    if (g_orig_selectNSRangeOnElement != NULL)
        g_orig_selectNSRangeOnElement(self, _cmd, range, node);
}

static void (*g_webthread_run)(void (^)(void));
static int (*g_webthread_is_current)(void);
static int (*g_webthread_is_enabled)(void);
static void *(*g_webthread_ns_runloop)(void);
static int g_webthread_resolved;

static void wk26_resolve_webthread(void)
{
    if (g_webthread_resolved)
        return;
    g_webthread_resolved = 1;
    g_webthread_run = (void (*)(void (^)(void)))wk26_dlsym_ours("WebThreadRun");
    g_webthread_is_current = (int (*)(void))wk26_dlsym_ours("WebThreadIsCurrent");
    g_webthread_is_enabled = (int (*)(void))wk26_dlsym_ours("WebThreadIsEnabled");
    g_webthread_ns_runloop = (void *(*)(void))wk26_dlsym_ours("WebThreadNSRunLoop");
}

static void wk26_wv_set_defers_callbacks(id self, SEL _cmd, BOOL defers)
{
    if (g_orig_setDefersCallbacks == NULL)
        return;
    wk26_resolve_webthread();
    if (g_webthread_run != NULL
        && (g_webthread_is_current == NULL || g_webthread_is_current() == 0)
        && g_webthread_is_enabled != NULL && g_webthread_is_enabled() != 0
        && g_webthread_ns_runloop != NULL && g_webthread_ns_runloop() != NULL) {
        g_webthread_run(^{
            g_orig_setDefersCallbacks(self, _cmd, defers);
        });
        return;
    }
    g_orig_setDefersCallbacks(self, _cmd, defers);
}

static void wk26_wv_set_allow_cookies(id self, SEL _cmd, BOOL allow)
{
    (void)self;
    (void)_cmd;
    g_wv_allow_cookies = allow ? 1 : 0;
}

static BOOL wk26_wv_allow_cookies(id self, SEL _cmd)
{
    (void)self;
    (void)_cmd;
    return g_wv_allow_cookies != 0;
}

static void wk26_wv_set_accelerated_image_decoding(id self, SEL _cmd, BOOL enabled)
{
    (void)self;
    (void)_cmd;
    g_wv_accelerated_image_decoding = enabled ? 1 : 0;
}

static BOOL wk26_wv_accelerated_image_decoding(id self, SEL _cmd)
{
    (void)self;
    (void)_cmd;
    return g_wv_accelerated_image_decoding != 0;
}

static void wk26_wak_set_accelerated_drawing_enabled(id self, SEL _cmd, BOOL enabled)
{
    /* ios 6 has no accelerated drawing toggle to forward to */
    (void)self;
    (void)_cmd;
    (void)enabled;
}

static void wk26_wc_remove_image_from_cache_for_url(id self, SEL _cmd, id url)
{
    /* ios 6 webcache has no per-url image eviction entry point */
    (void)self;
    (void)_cmd;
    (void)url;
}

static BOOL wk26_wc_add_image_to_cache_for_url(id self, SEL _cmd, id image, id url)
{
    /* ios 6 webcache keeps its images internally and accepts no manual insert */
    (void)self;
    (void)_cmd;
    (void)image;
    (void)url;
    return NO;
}

static void *wk26_wf_font_for_selection(id self, SEL _cmd, void *argument)
{
    void *font;

    if (g_orig_fontForSelection == NULL)
        return NULL;
    font = g_orig_fontForSelection(self, _cmd, argument);
    if (font == NULL)
        return NULL;
    if (CFGetTypeID((CFTypeRef)font) == CTFontGetTypeID()) {
        CFStringRef name = CTFontCopyPostScriptName((CTFontRef)font);
        UIFont *uiFont = [UIFont fontWithName:(NSString *)name
                                          size:CTFontGetSize((CTFontRef)font)];

        if (name != NULL)
            CFRelease(name);
        return (void *)uiFont;
    }
    return font;
}

static void wk26_wv_add_user_style_sheet6(id self, SEL _cmd, id group, id world, id source,
                                          id url, id whitelist, id blacklist)
{
    SEL selector = sel_registerName("_addUserStyleSheetToGroup:world:source:url:includeMatchPatternStrings:excludeMatchPatternStrings:injectedFrames:");

    ((void (*)(id, SEL, id, id, id, id, id, id, int))objc_msgSend)(
        self, selector, group, world, source, url, whitelist, blacklist, 0);
    (void)_cmd;
}

static void wk26_wv_add_user_script7(id self, SEL _cmd, id group, id world, id source, id url,
                                     id whitelist, id blacklist, int injectionTime)
{
    SEL selector = sel_registerName("_addUserScriptToGroup:world:source:url:includeMatchPatternStrings:excludeMatchPatternStrings:injectionTime:injectedFrames:");

    ((void (*)(id, SEL, id, id, id, id, id, id, int, int))objc_msgSend)(
        self, selector, group, world, source, url, whitelist, blacklist, injectionTime, 0);
    (void)_cmd;
}

static void wk26_uikitdel_add_input_string_from_variant_key(id self, SEL _cmd, id input,
                                                            BOOL fromVariantKey)
{
    SEL selector = sel_registerName("addInputString:withFlags:");

    if (wk26_responds(self, selector))
        ((void (*)(id, SEL, id, unsigned int))objc_msgSend)(self, selector, input, 0);
    (void)_cmd;
    (void)fromVariantKey;
}

static void wk26_ctfont_does_not_recognize(id self, SEL _cmd)
{
    ((void (*)(id, SEL, SEL))objc_msgSend)(self, sel_registerName("doesNotRecognizeSelector:"), _cmd);
}

static id wk26_ctfont_font_with_size(id self, SEL _cmd, float size)
{
    CFStringRef name;
    UIFont *font;

    if (CFGetTypeID((CFTypeRef)self) != CTFontGetTypeID()) {
        wk26_ctfont_does_not_recognize(self, _cmd);
        return nil;
    }
    name = CTFontCopyPostScriptName((CTFontRef)self);
    if (name != NULL) {
        font = [UIFont fontWithName:(NSString *)name size:size];
        CFRelease(name);
        if (font != nil)
            return font;
    }
    name = CTFontCopyFamilyName((CTFontRef)self);
    if (name != NULL) {
        font = [UIFont fontWithName:(NSString *)name size:size];
        CFRelease(name);
        return font;
    }
    return nil;
}

static id wk26_ctfont_family_name(id self, SEL _cmd)
{
    CFStringRef name;

    if (CFGetTypeID((CFTypeRef)self) != CTFontGetTypeID()) {
        wk26_ctfont_does_not_recognize(self, _cmd);
        return nil;
    }
    name = CTFontCopyFamilyName((CTFontRef)self);
    return [(id)name autorelease];
}

static id wk26_ctfont_font_name(id self, SEL _cmd)
{
    CFStringRef name;

    if (CFGetTypeID((CFTypeRef)self) != CTFontGetTypeID()) {
        wk26_ctfont_does_not_recognize(self, _cmd);
        return nil;
    }
    name = CTFontCopyPostScriptName((CTFontRef)self);
    return [(id)name autorelease];
}

static float wk26_ctfont_point_size(id self, SEL _cmd)
{
    if (CFGetTypeID((CFTypeRef)self) != CTFontGetTypeID()) {
        wk26_ctfont_does_not_recognize(self, _cmd);
        return 0.0f;
    }
    return (float)CTFontGetSize((CTFontRef)self);
}

static int wk26_procinfo_thermal_state(id self, SEL _cmd)
{
    (void)self;
    (void)_cmd;
    return 0;
}

static BOOL wk26_urlreq_privacy_proxy_fail_closed(id self, SEL _cmd)
{
    (void)self;
    (void)_cmd;
    return NO;
}

static BOOL wk26_urlreq_use_enhanced_privacy_mode(id self, SEL _cmd)
{
    (void)self;
    (void)_cmd;
    return NO;
}

static void wk26_urlreq_set_privacy_proxy_fail_closed(id self, SEL _cmd, BOOL value)
{
    /* ios 6 nsurlrequest has no privacy proxy flag */
    (void)self;
    (void)_cmd;
    (void)value;
}

static void wk26_urlreq_set_use_enhanced_privacy_mode(id self, SEL _cmd, BOOL value)
{
    /* ios 6 nsurlrequest has no enhanced privacy flag */
    (void)self;
    (void)_cmd;
    (void)value;
}

static BOOL wk26_str_contains_string(id self, SEL _cmd, id other)
{
    NSRange range;

    (void)_cmd;
    if (other == nil) {
        [NSException raise:NSInvalidArgumentException
                    format:@"-[%@ containsString:]: nil argument", [self class]];
        return NO;
    }
    if ([other length] == 0 || self == nil)
        return YES;
    range = [self rangeOfString:other];
    return range.location != NSNotFound;
}

static NSString *wk26_base64_line_ending(unsigned int options)
{
    NSString *primary = (options & 0x10) != 0 ? @"\r" : @"\r\n";
    NSString *lineEnding = (options & 0x10) != 0 ? @"\r\n" : @"\n";

    if ((options & 0x20) == 0)
        lineEnding = primary;
    return lineEnding;
}

static id wk26_data_base64_encoded_string_with_options(id self, SEL _cmd, unsigned int options)
{
    static const char alphabet[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    const unsigned char *bytes = (const unsigned char *)[self bytes];
    NSUInteger length = [self length];
    NSUInteger offset = 0;
    NSUInteger lineCharacters = 0;
    int lineLimit = (options & 0x2) != 0 ? 75 : ((options & 0x1) != 0 ? 63 : -1);
    NSString *lineEnding = wk26_base64_line_ending(options);
    NSMutableString *result = [NSMutableString stringWithCapacity:length];

    (void)_cmd;
    while (offset < length) {
        unsigned int first = bytes[offset];
        unsigned int second = offset + 1 < length ? bytes[offset + 1] : 0;
        unsigned int third = offset + 2 < length ? bytes[offset + 2] : 0;
        unsigned int group = (first << 16) | (second << 8) | third;
        char encoded[4];
        NSString *piece;

        encoded[0] = alphabet[(group >> 18) & 0x3f];
        encoded[1] = alphabet[(group >> 12) & 0x3f];
        encoded[2] = offset + 1 < length ? alphabet[(group >> 6) & 0x3f] : '=';
        encoded[3] = offset + 2 < length ? alphabet[group & 0x3f] : '=';
        piece = [[[NSString alloc] initWithBytes:encoded length:4 encoding:NSASCIIStringEncoding] autorelease];
        [result appendString:piece];
        lineCharacters += 4;
        offset += 3;
        if (lineLimit >= 0 && lineCharacters > (NSUInteger)lineLimit && offset < length) {
            [result appendString:lineEnding];
            lineCharacters = 0;
        }
    }
    return result;
}

static id wk26_url_init_with_data_representation_relative_to_url(id self, SEL _cmd, id data,
                                                               id baseURL)
{
    NSString *string;
    NSURL *url;

    (void)_cmd;
    if (data == nil) {
        [self release];
        return nil;
    }
    string = [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease];
    if (string == nil) {
        string = [[[NSString alloc] initWithData:data
                                        encoding:NSNonLossyASCIIStringEncoding] autorelease];
    }
    [self release];
    if (string == nil)
        return nil;
    url = [[NSURL alloc] initWithString:string relativeToURL:baseURL];
    return url;
}

static UIEdgeInsets wk26_view_safe_area_insets(id self, SEL _cmd)
{
    (void)self;
    (void)_cmd;
    return UIEdgeInsetsZero;
}

static id wk26_vc_view_if_loaded(id self, SEL _cmd)
{
    (void)_cmd;
    if (!wk26_send_bool0(self, "isViewLoaded"))
        return nil;
    return wk26_send0(self, "view");
}

static id wk26_vc_popover_presentation_controller(id self, SEL _cmd)
{
    (void)self;
    (void)_cmd;
    return nil;
}

static id wk26_image_named_in_bundle_trait(id self, SEL _cmd, id name, id bundle, id trait)
{
    NSString *path;

    (void)self;
    (void)_cmd;
    (void)trait;
    if (name == nil)
        return nil;
    if (bundle == nil)
        return [UIImage imageNamed:name];
    path = [(NSBundle *)bundle pathForResource:name ofType:@"png"];
    if (path == nil)
        path = [(NSBundle *)bundle pathForResource:name ofType:@"tiff"];
    if (path != nil)
        return [UIImage imageWithContentsOfFile:path];
    path = [(NSBundle *)bundle pathForResource:name ofType:nil];
    if (path != nil)
        return [UIImage imageWithContentsOfFile:path];
    return nil;
}

static void wk26_clm_request_when_in_use_authorization(id self, SEL _cmd)
{
    (void)_cmd;
    ((void (*)(id, SEL))objc_msgSend)(self, sel_registerName("startUpdatingLocation"));
}

static id wk26_cl_floor(id self, SEL _cmd)
{
    (void)self;
    (void)_cmd;
    return nil;
}

static id wk26_url_by_resolving_alias_file(id self, SEL _cmd, id url, unsigned int options,
                                           id *error)
{
    (void)self;
    (void)_cmd;
    (void)options;
    if (error != NULL)
        *error = nil;
    return url;
}

static void wk26_pb_perform_as_data_owner(id self, SEL _cmd, int owner, void (^block)(void))
{
    (void)self;
    (void)_cmd;
    (void)owner;
    if (block != nil)
        block();
}

static CGRect wk26_screen_reference_bounds(id self, SEL _cmd)
{
    (void)_cmd;
    if (self == nil)
        return CGRectZero;
    return [(UIScreen *)self bounds];
}

static int wk26_app_classic_mode(id self, SEL _cmd)
{
    (void)self;
    (void)_cmd;
    return 0;
}

static id wk26_ax_speech_hint(id self, SEL _cmd)
{
    id hint;

    if (g_orig_axSpeechHint == NULL)
        return nil;
    hint = g_orig_axSpeechHint(self, _cmd);
    if ([hint isKindOfClass:[NSArray class]]) {
        if ([(NSArray *)hint count] == 0)
            return nil;
        return [(NSArray *)hint componentsJoinedByString:@" "];
    }
    return hint;
}

static void wk26_resolve_preference_helpers(void)
{
    void *fixHandle;

    if (g_mse_settings_resolved)
        return;
    g_mse_settings_resolved = 1;
    g_p_core_webview = wk26_dlsym_ours("_Z4coreP7WebView");
    fixHandle = g_wk26_fix_handle != 0 ? (void *)(uintptr_t)g_wk26_fix_handle : RTLD_DEFAULT;
    g_fix_setting_get = dlsym(fixHandle, "wk26_fix_setting_get");
    g_fix_setting_set = dlsym(fixHandle, "wk26_fix_setting_set");
}

static void wk26_preferences_changed(id self, SEL _cmd, id preferences)
{
    void *core;

    if (g_orig_preferencesChanged != NULL)
        g_orig_preferencesChanged(self, _cmd, preferences);
    wk26_resolve_preference_helpers();
    if (g_p_core_webview == NULL || g_fix_setting_get == NULL || g_fix_setting_set == NULL)
        return;
    core = ((void *(*)(id))g_p_core_webview)(self);
    if (core == NULL)
        return;
    if (((int (*)(void *, int))g_fix_setting_get)(core, 0) != 0) {
        ((void (*)(void *, int, int))g_fix_setting_set)(core, 0, 0);
        ((void (*)(void *, int, int))g_fix_setting_set)(core, 2, 0);
    }
    if (!g_media_registration_tried) {
        g_media_registration_tried = 1;
        g_wk26_media_handle = dlopen("/var/wkd/libWK26Media.dylib",
                                     RTLD_LAZY | RTLD_NOLOAD);
        if (g_wk26_media_handle != NULL)
            g_media_registration = dlsym(g_wk26_media_handle, "WK26RegisterVLCMediaEngine");
    }
    if (g_media_registration != NULL)
        ((void (*)(void))g_media_registration)();
    ((void (*)(void *, int, int))g_fix_setting_set)(core, 3, 1);
    ((void (*)(void *, int, int))g_fix_setting_set)(core, 4, 1);
    ((void (*)(void *, int, int))g_fix_setting_set)(core, 5, 1);
    if (!g_autoplay_resolved) {
        void *fixHandle = g_wk26_fix_handle != 0 ? (void *)(uintptr_t)g_wk26_fix_handle : RTLD_DEFAULT;

        g_autoplay_resolved = 1;
        g_autoplay_walk = dlsym(fixHandle, "wk26_fix_autoplay_pages");
    }
    if (g_autoplay_walk != NULL)
        ((void (*)(int))g_autoplay_walk)(1);
}

static BOOL wk26_bool_value_for_key(id self, SEL _cmd, id key)
{
    if ([key isKindOfClass:[NSString class]]) {
        if ([key isEqualToString:@"WebKitAVFoundationEnabled"])
            return NO;
        if ([key isEqualToString:@"WebKitMediaSourceEnabled"])
            return NO;
        if ([key isEqualToString:@"WebKitVisualViewportEnabled"])
            return YES;
        if ([key isEqualToString:@"WebKitVisualViewportAPIEnabled"])
            return YES;
        if ([key isEqualToString:@"WebKitLinkPreloadEnabled"])
            return YES;
        if ([key isEqualToString:@"WebKitLazyImageLoadingEnabled"]
            || [key isEqualToString:@"WebKitLazyIframeLoadingEnabled"])
            return YES;
        if ([key isEqualToString:@"WebKitVideoPlaybackRequiresUserGesture"]
            || [key isEqualToString:@"WebKitAudioPlaybackRequiresUserGesture"]
            || [key isEqualToString:@"WebKitMediaPlaybackRequiresUserGesture"]
            || [key isEqualToString:@"WebKitRequiresUserGestureToLoadVideo"])
            return YES;
    }
    if (g_orig_boolValueForKey != NULL)
        return g_orig_boolValueForKey(self, _cmd, key);
    return NO;
}

static id wk26_tv_init_with_frame(id self, SEL _cmd, CGRect frame)
{
    id view;

    if (g_orig_tv_initWithFrame == NULL)
        return nil;
    view = g_orig_tv_initWithFrame(self, _cmd, frame);
    if (view == nil)
        return nil;
    if (wk26_responds(view, sel_registerName("setAllowsPaintingAndScriptsWhilePanning:"))) {
        ((void (*)(id, SEL, BOOL))objc_msgSend)(
            view, sel_registerName("setAllowsPaintingAndScriptsWhilePanning:"), YES);
    }
    return view;
}

static void wk26_sd_common_attributes(id attributes, id *font, int *ellipsis, float *letterSpacing,
                                      BOOL *includeEmoji, id **renderString, int *alignment,
                                      float *lineSpacing, BOOL *drawUnderline)
{
    ((void (*)(id, SEL, CGRect))objc_msgSend)(attributes, sel_registerName("setTruncationRect:"),
                                              CGRectZero);
    *font = wk26_send0(attributes, "font");
    *ellipsis = wk26_send_int0(attributes, "ellipsisStyle");
    *letterSpacing = wk26_send_float0(attributes, "letterSpacing");
    *includeEmoji = wk26_send_bool0(attributes, "includeEmoji");
    *renderString = wk26_send_id_pointer0(attributes, "renderString");
    if (alignment != NULL)
        *alignment = wk26_send_int0(attributes, "alignment");
    if (lineSpacing != NULL)
        *lineSpacing = wk26_send_float0(attributes, "lineSpacing");
    if (drawUnderline != NULL)
        *drawUnderline = wk26_send_bool0(attributes, "drawUnderline");
}

static CGSize wk26_sd_size_for_width(id self, SEL _cmd, float width, id attributes)
{
    id font;
    int ellipsis;
    float letterSpacing;
    BOOL includeEmoji;
    id *renderString;

    (void)_cmd;
    if (self == nil)
        return (CGSize){0.0f, 0.0f};
    wk26_sd_common_attributes(attributes, &font, &ellipsis, &letterSpacing, &includeEmoji,
                              &renderString, NULL, NULL, NULL);
    return [(NSString *)self __web_drawAtPoint:CGPointZero forWidth:width withFont:font
                                      ellipsis:ellipsis letterSpacing:letterSpacing
                                   includeEmoji:includeEmoji measureOnly:YES
                              renderedStringOut:renderString];
}

static CGSize wk26_sd_draw_at_point(id self, SEL _cmd, CGPoint point, float width, id attributes)
{
    id font;
    int ellipsis;
    float letterSpacing;
    BOOL includeEmoji;
    BOOL drawUnderline;
    id *renderString;

    (void)_cmd;
    if (self == nil)
        return (CGSize){0.0f, 0.0f};
    wk26_sd_common_attributes(attributes, &font, &ellipsis, &letterSpacing, &includeEmoji,
                              &renderString, NULL, NULL, &drawUnderline);
    return [(NSString *)self __web_drawAtPoint:point forWidth:width withFont:font
                                      ellipsis:ellipsis letterSpacing:letterSpacing
                                   includeEmoji:includeEmoji measureOnly:NO
                              renderedStringOut:renderString drawUnderline:drawUnderline];
}

static CGSize wk26_sd_size_in_rect(id self, SEL _cmd, CGRect rect, id attributes)
{
    id font;
    int ellipsis;
    int alignment;
    float letterSpacing;
    float lineSpacing;
    BOOL includeEmoji;
    id *renderString;

    (void)_cmd;
    if (self == nil)
        return (CGSize){0.0f, 0.0f};
    wk26_sd_common_attributes(attributes, &font, &ellipsis, &letterSpacing, &includeEmoji,
                              &renderString, &alignment, &lineSpacing, NULL);
    return [(NSString *)self __web_drawInRect:rect withFont:font ellipsis:ellipsis
                                    alignment:alignment letterSpacing:letterSpacing
                                  lineSpacing:lineSpacing includeEmoji:includeEmoji
                               truncationRect:NULL measureOnly:YES
                             renderedStringOut:renderString];
}

static CGSize wk26_sd_draw_in_rect(id self, SEL _cmd, CGRect rect, id attributes)
{
    id font;
    int ellipsis;
    int alignment;
    float letterSpacing;
    float lineSpacing;
    BOOL includeEmoji;
    BOOL drawUnderline;
    id *renderString;

    (void)_cmd;
    if (self == nil)
        return (CGSize){0.0f, 0.0f};
    wk26_sd_common_attributes(attributes, &font, &ellipsis, &letterSpacing, &includeEmoji,
                              &renderString, &alignment, &lineSpacing, &drawUnderline);
    return [(NSString *)self __web_drawInRect:rect withFont:font ellipsis:ellipsis
                                    alignment:alignment letterSpacing:letterSpacing
                                  lineSpacing:lineSpacing includeEmoji:includeEmoji
                               truncationRect:NULL measureOnly:NO
                             renderedStringOut:renderString drawUnderline:drawUnderline];
}

static void wk26_report_tiles_for_webview(id webView)
{
    id forwarder = wk26_send0(webView, "_UIKitDelegateForwarder");
    id asyncForwarder;

    if (forwarder == nil)
        return;
    asyncForwarder = wk26_send0(forwarder, "asyncForwarder");
    if (asyncForwarder == nil)
        return;
    ((void (*)(id, SEL, id))objc_msgSend)(asyncForwarder,
                                          sel_registerName("webViewDidDrawTiles:"), webView);
}

static void wk26_tr_wv_tile_did_draw(id self, SEL _cmd, id argument)
{
    id mailDelegate;
    SEL mailSelector = sel_registerName("_webthread_webView:tileDidDraw:");
    SEL forwarderSelector = sel_registerName("webViewDidDrawTiles:");
    void (*threadLock)(void);

    (void)_cmd;
    mailDelegate = wk26_send0(self, "_webMailDelegate");
    if (mailDelegate != nil
        && wk26_responds(mailDelegate, mailSelector)) {
        ((void (*)(id, SEL, id, id))objc_msgSend)(mailDelegate, mailSelector, self, argument);
        return;
    }
    if (objc_getAssociatedObject(self, &g_tiles_drawn_key) != nil)
        return;
    objc_setAssociatedObject(self, &g_tiles_drawn_key, (id)kCFBooleanTrue,
                             OBJC_ASSOCIATION_ASSIGN);
    threadLock = (void (*)(void))wk26_dlsym_ours("WebThreadLock");
    if (threadLock != NULL)
        threadLock();
    {
        id forwarder = wk26_send0(self, "_UIKitDelegateForwarder");
        id asyncForwarder = forwarder == nil ? nil : wk26_send0(forwarder, "asyncForwarder");

        if (asyncForwarder != nil)
            ((void (*)(id, SEL, id))objc_msgSend)(asyncForwarder, forwarderSelector, self);
    }
}

static void wk26_tr_wv_did_commit(id self, SEL _cmd, id frame)
{
    id preferences;

    if (self != nil) {
        preferences = wk26_send0(self, "preferences");
        if (preferences != nil
            && class_getInstanceMethod(object_getClass(preferences),
                                       sel_registerName("_setBoolValue:forKey:")) != NULL) {
            BOOL enabled = ((BOOL (*)(id, SEL, id))objc_msgSend)(
                preferences, sel_registerName("_boolValueForKey:"), @"WebKitInputTypeColorEnabled");
            if (!enabled) {
                ((void (*)(id, SEL, BOOL, id))objc_msgSend)(
                    preferences, sel_registerName("_setBoolValue:forKey:"), YES,
                    @"WebKitInputTypeColorEnabled");
            }
        }
    }
    if (frame != nil && wk26_send0(self, "mainFrame") == frame)
        objc_setAssociatedObject(self, &g_tiles_drawn_key, nil, OBJC_ASSOCIATION_ASSIGN);
    if (g_orig_wvDidCommit != NULL)
        g_orig_wvDidCommit(self, _cmd, frame);
}

static void wk26_schedule_tiles_report(id webView)
{
    void *rawView = (void *)[webView retain];
    dispatch_time_t when = dispatch_time(DISPATCH_TIME_NOW, 150000000);

    dispatch_after(when, dispatch_get_main_queue(), ^{
        wk26_report_tiles_for_webview((id)rawView);
        [(id)rawView release];
    });
}

static void wk26_tr_bv_did_finish(id self, SEL _cmd, id webView, id frame)
{
    if (g_orig_bvDidFinish != NULL)
        g_orig_bvDidFinish(self, _cmd, webView, frame);
    if (frame != nil && wk26_send0(webView, "mainFrame") == frame)
        wk26_schedule_tiles_report(webView);
}

static void wk26_tr_bv_did_fail(id self, SEL _cmd, id webView, id error, id frame)
{
    if (g_orig_bvDidFail != NULL)
        g_orig_bvDidFail(self, _cmd, webView, error, frame);
    if (frame != nil && wk26_send0(webView, "mainFrame") == frame)
        wk26_schedule_tiles_report(webView);
}

static BOOL wk26_fix_input_can_become_first_responder(id self, SEL _cmd)
{
    if (g_orig_inputCanBecomeFirstResponder != NULL
        && g_orig_inputCanBecomeFirstResponder(self, _cmd))
        return YES;
    if (!wk26_responds(self, sel_registerName("_isAssistedDateType")))
        return NO;
    if (wk26_send0(self, "readOnly") != nil)
        return NO;
    return wk26_send0(self, "_isAssistedDateType") != nil;
}

static void wk26_fix_bv_update_accessory(id self, SEL _cmd)
{
    if (wk26_responds(self, sel_registerName("_currentAssistedNode"))
        && wk26_responds(self, sel_registerName("takeTraitsFrom:"))) {
        id node = wk26_send0(self, "_currentAssistedNode");

        if (node != nil
            && wk26_responds(node, sel_registerName("textInputTraits"))) {
            id traits = wk26_send0(node, "textInputTraits");

            if (traits != nil)
                wk26_send_void1(self, "takeTraitsFrom:", traits);
        }
    }
    if (g_orig_bvUpdateAccessory != NULL)
        g_orig_bvUpdateAccessory(self, _cmd);
}

static void wk26_fe_set_text_element_style(id self, SEL _cmd, id style)
{
    id webView;
    id document;
    id element;
    id elementStyle;
    id fontFamily;
    NSString *replacement = @"\"Helvetica Neue\", Helvetica, sans-serif";

    if (g_orig_feSetTextElementStyle != NULL)
        g_orig_feSetTextElementStyle(self, _cmd, style);
    webView = wk26_send0(self, "webView");
    if (webView == nil)
        return;
    document = wk26_send0(webView, "mainFrameDocument");
    if (document == nil) {
        id frame = wk26_send0(webView, "mainFrame");

        document = frame == nil ? nil : wk26_send0(frame, "DOMDocument");
    }
    if (document == nil)
        return;
    element = wk26_send1(document, "getElementById:", @"text");
    if (element == nil)
        return;
    elementStyle = wk26_send0(element, "style");
    if (elementStyle == nil)
        return;
    fontFamily = wk26_send1(elementStyle, "getPropertyValue:", @"font-family");
    if (fontFamily == nil || [fontFamily length] == 0
        || [fontFamily rangeOfString:@"."].location == 0
        || [fontFamily rangeOfString:@"\"."].location != NSNotFound) {
        wk26_send_void3(elementStyle, "setProperty:value:priority:", @"font-family",
                        replacement, @"important");
    }
}

static void wk26_hit_lock_if_needed(void)
{
    if (g_p_hit_lock != NULL && g_p_hit_locked != NULL && g_p_hit_locked() == 0)
        g_p_hit_lock();
}

static id wk26_hit_approx(id self, SEL _cmd, CGPoint *point)
{
    wk26_hit_lock_if_needed();
    return g_orig_hitApprox != NULL ? g_orig_hitApprox(self, _cmd, point) : nil;
}

static id wk26_hit_deepest(id self, SEL _cmd, CGPoint point)
{
    wk26_hit_lock_if_needed();
    return g_orig_hitDeepest != NULL ? g_orig_hitDeepest(self, _cmd, point) : nil;
}

static id wk26_hit_scrollable(id self, SEL _cmd, CGPoint point)
{
    wk26_hit_lock_if_needed();
    return g_orig_hitScrollable != NULL ? g_orig_hitScrollable(self, _cmd, point) : nil;
}

static void wk26_wak_send_sync(id self, SEL _cmd, id event)
{
    wk26_hit_lock_if_needed();
    if (g_orig_wakSendSync != NULL)
        g_orig_wakSendSync(self, _cmd, event);
}

static id wk26_dom_data_rep(id self, SEL _cmd, BOOL includeData)
{
    id original;

    if (g_orig_domDataRep == NULL)
        return nil;
    original = g_orig_domDataRep(self, _cmd, includeData);
    {
        id converted = (id)wk26_webp_to_png(original);

        return converted != nil ? converted : original;
    }
}

static id wk26_dom_mime_type(id self, SEL _cmd)
{
    id mimeType;

    if (g_orig_domMimeType == NULL)
        return nil;
    mimeType = g_orig_domMimeType(self, _cmd);
    if (mimeType != nil && [mimeType caseInsensitiveCompare:@"image/webp"] == NSOrderedSame
        && g_orig_domDataRep != NULL) {
        id data = g_orig_domDataRep(self, sel_registerName("dataRepresentation:"), YES);

        if (wk26_webp_to_png(data) != NULL)
            return @"image/png";
    }
    return mimeType;
}

static void wk26_set_delegate_queue(id self, SEL _cmd, id queue)
{
    if (queue != nil) {
        id retainedSelf;
        id retainedQueue;

        objc_setAssociatedObject(self, g_key_webcore_conn, (id)kCFBooleanTrue,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (g_startq != NULL && objc_getAssociatedObject(self, g_key_webcore_conn) != nil) {
            retainedSelf = [self retain];
            retainedQueue = [queue retain];
            dispatch_async(g_startq, ^{
                if (g_orig_setDelegateQueue != NULL)
                    g_orig_setDelegateQueue(retainedSelf,
                                            sel_registerName("setDelegateQueue:"), retainedQueue);
                [retainedQueue release];
                [retainedSelf release];
            });
            return;
        }
    }
    if (g_orig_setDelegateQueue != NULL)
        g_orig_setDelegateQueue(self, _cmd, queue);
}

static void wk26_conn_start(id self, SEL _cmd)
{
    if (g_startq != NULL && objc_getAssociatedObject(self, g_key_webcore_conn) != nil) {
        id retainedSelf = [self retain];

        dispatch_async(g_startq, ^{
            if (g_orig_connStart != NULL)
                g_orig_connStart(retainedSelf, sel_registerName("start"));
            [retainedSelf release];
        });
        return;
    }
    if (g_orig_connStart != NULL)
        g_orig_connStart(self, _cmd);
}

static void wk26_conn_cancel(id self, SEL _cmd)
{
    if (g_startq != NULL && objc_getAssociatedObject(self, g_key_webcore_conn) != nil) {
        id retainedSelf = [self retain];

        dispatch_async(g_startq, ^{
            if (g_orig_connCancel != NULL)
                g_orig_connCancel(retainedSelf, sel_registerName("cancel"));
            [retainedSelf release];
        });
        return;
    }
    if (g_orig_connCancel != NULL)
        g_orig_connCancel(self, _cmd);
}

#define WK26_COLOR_METHOD(name, r, g, b, a) \
static UIColor *g_color_##name; \
static id wk26_color_##name(id self, SEL _cmd) \
{ \
    (void)self; \
    (void)_cmd; \
    if (g_color_##name == nil) { \
        g_color_##name = [[UIColor colorWithRed:(r) green:(g) blue:(b) alpha:(a)] retain]; \
    } \
    return g_color_##name; \
}

WK26_COLOR_METHOD(system_blue, 0.0f, 0.4784313725f, 1.0f, 1.0f)
WK26_COLOR_METHOD(system_brown, 0.6352941176f, 0.5176470588f, 0.3686274510f, 1.0f)
WK26_COLOR_METHOD(system_gray, 0.5568627451f, 0.5568627451f, 0.5764705882f, 1.0f)
WK26_COLOR_METHOD(system_green, 0.2039215686f, 0.7803921569f, 0.3490196078f, 1.0f)
WK26_COLOR_METHOD(system_indigo, 0.3450980392f, 0.3372549020f, 0.8392156863f, 1.0f)
WK26_COLOR_METHOD(system_orange, 1.0f, 0.5843137255f, 0.0f, 1.0f)
WK26_COLOR_METHOD(system_pink, 1.0f, 0.1764705882f, 0.3333333333f, 1.0f)
WK26_COLOR_METHOD(system_purple, 0.6862745098f, 0.3215686275f, 0.8705882353f, 1.0f)
WK26_COLOR_METHOD(system_red, 1.0f, 0.2313725490f, 0.1882352941f, 1.0f)
WK26_COLOR_METHOD(system_teal, 0.3529411765f, 0.7843137255f, 0.9803921569f, 1.0f)
WK26_COLOR_METHOD(system_yellow, 1.0f, 0.8f, 0.0f, 1.0f)
WK26_COLOR_METHOD(system_background, 1.0f, 1.0f, 1.0f, 1.0f)
WK26_COLOR_METHOD(secondary_system_background, 0.9490196078f, 0.9490196078f, 0.9686274510f, 1.0f)
WK26_COLOR_METHOD(tertiary_system_background, 1.0f, 1.0f, 1.0f, 1.0f)
WK26_COLOR_METHOD(system_grouped_background, 0.9490196078f, 0.9490196078f, 0.9686274510f, 1.0f)
WK26_COLOR_METHOD(secondary_system_grouped_background, 1.0f, 1.0f, 1.0f, 1.0f)
WK26_COLOR_METHOD(tertiary_system_grouped_background, 0.9490196078f, 0.9490196078f, 0.9686274510f, 1.0f)
WK26_COLOR_METHOD(system_fill, 0.4705882353f, 0.4705882353f, 0.5019607843f, 0.2f)
WK26_COLOR_METHOD(secondary_system_fill, 0.4705882353f, 0.4705882353f, 0.5019607843f, 0.16f)
WK26_COLOR_METHOD(tertiary_system_fill, 0.4627450980f, 0.4627450980f, 0.5019607843f, 0.12f)
WK26_COLOR_METHOD(quaternary_system_fill, 0.4549019608f, 0.4549019608f, 0.5019607843f, 0.08f)
WK26_COLOR_METHOD(label, 0.0f, 0.0f, 0.0f, 1.0f)
WK26_COLOR_METHOD(secondary_label, 0.2352941176f, 0.2352941176f, 0.2627450980f, 0.6f)
WK26_COLOR_METHOD(tertiary_label, 0.2352941176f, 0.2352941176f, 0.2627450980f, 0.3f)
WK26_COLOR_METHOD(quaternary_label, 0.2352941176f, 0.2352941176f, 0.2627450980f, 0.18f)
WK26_COLOR_METHOD(placeholder_text, 0.2352941176f, 0.2352941176f, 0.2627450980f, 0.3f)
WK26_COLOR_METHOD(separator, 0.2352941176f, 0.2352941176f, 0.2627450980f, 0.29f)
WK26_COLOR_METHOD(opaque_separator, 0.7764705882f, 0.7764705882f, 0.7843137255f, 1.0f)
WK26_COLOR_METHOD(table_cell_selection_tint, 0.0f, 0.4784313725f, 1.0f, 1.0f)

typedef struct {
    const char *className;
    const char *selector;
    IMP implementation;
    const char *types;
    BOOL classMethod;
} wk26_method_entry;

static const wk26_method_entry g_method_entries[] = {
    { "WebPreferences", "_setAllowCompositingLayerVisualDegradation:", (IMP)wk26_pref_set_allow_compositing_layer_visual_degradation, "v@:c", NO },
    { "WebPreferences", "_allowCompositingLayerVisualDegradation", (IMP)wk26_pref_allow_compositing_layer_visual_degradation, "c@:", NO },
    { "WebPreferences", "_setLayoutInterval:", (IMP)wk26_pref_set_layout_interval, "v@:i", NO },
    { "WebPreferences", "_layoutInterval", (IMP)wk26_pref_layout_interval, "i@:", NO },
    { "WebPreferences", "_setAlwaysUseBaselineOfPrimaryFont:", (IMP)wk26_pref_set_always_use_baseline_of_primary_font, "v@:c", NO },
    { "WebPreferences", "_alwaysUseBaselineOfPrimaryFont", (IMP)wk26_pref_always_use_baseline_of_primary_font, "c@:", NO },
    { "WebFrame", "clearPPTStats", (IMP)wk26_frame_clear_ppt_stats, "v@:", NO },
    { "WebFrame", "getPPTStatsWithParseCount:withLayoutCount:withForcedLayoutCount:withParseDuration:withLayoutDuration:", (IMP)wk26_frame_get_ppt_stats, "v@:^I^I^I^d^d", NO },
    { "WebHistoryItem", "_setTransientProperty:forKey:", (IMP)wk26_hist_set_transient_property, "v@:@@", NO },
    { "WebHistoryItem", "_transientPropertyForKey:", (IMP)wk26_hist_transient_property_for_key, "@@:@", NO },
    { "WebHistoryItem", "visitCount", (IMP)wk26_hist_visit_count, "i@:", NO },
    { "NSString", "_webkit_unescapedQueryValue", (IMP)wk26_str_unescaped_query_value, "@@:", NO },
    { "NSString", "_webkit_queryKeysAndValues", (IMP)wk26_str_query_keys_and_values, "@@:", NO },
    { "DOMHTMLFieldSetElement", "name", (IMP)wk26_fs_name, "@@:", NO },
    { "DOMHTMLFieldSetElement", "setName:", (IMP)wk26_fs_set_name, "v@:@", NO },
    { "DOMHTMLFieldSetElement", "disabled", (IMP)wk26_fs_disabled, "c@:", NO },
    { "DOMHTMLFieldSetElement", "setDisabled:", (IMP)wk26_fs_set_disabled, "v@:c", NO },
    { "DOMHTMLFieldSetElement", "type", (IMP)wk26_fs_type, "@@:", NO },
    { "WebView", "_clearBackForwardCache", (IMP)wk26_wv_clear_back_forward_cache, "v@:", NO },
    { "NSHTTPCookie", "_cookieForSetCookieString:forURL:partition:", (IMP)wk26_cookie_for_set_cookie_string, "@@:@@@", YES },
    { "AVAudioSession", "routeSharingPolicy", (IMP)wk26_avsession_route_sharing_policy, "I@:", NO },
    { "AVAudioSession", "setCategory:mode:routeSharingPolicy:options:error:", (IMP)wk26_avsession_set_category_mode_policy_options, "c@:@@II^@", NO },
    { "AVAudioSession", "maximumOutputNumberOfChannels", (IMP)wk26_avsession_maximum_output_number_of_channels, "i@:", NO },
    { "NSData", "initWithBytesNoCopy:length:deallocator:", (IMP)wk26_data_init_with_bytes_no_copy_deallocator, "@@:^vI@?", NO },
    { "WebFrame", "createDefaultFieldEditorDocumentStructure", (IMP)wk26_frame_create_default_field_editor_document_structure, "v@:", NO },
    { "WebFrame", "setIsSingleLine:", (IMP)wk26_frame_set_is_single_line, "v@:c", NO },
    { "WebFrame", "isSingleLine", (IMP)wk26_frame_is_single_line, "c@:", NO },
    { "WebFrame", "_setIsDisconnected:", (IMP)wk26_frame_set_is_disconnected, "v@:c", NO },
    { "WebFrame", "_isDisconnected", (IMP)wk26_frame_is_disconnected, "c@:", NO },
    { "WebView", "_setAllowCookies:", (IMP)wk26_wv_set_allow_cookies, "v@:c", YES },
    { "WebView", "_setAcceleratedImageDecoding:", (IMP)wk26_wv_set_accelerated_image_decoding, "v@:c", YES },
    { "WebView", "_acceleratedImageDecoding", (IMP)wk26_wv_accelerated_image_decoding, "c@:", YES },
    { "WAKWindow", "setAcceleratedDrawingEnabled:", (IMP)wk26_wak_set_accelerated_drawing_enabled, "v@:c", NO },
    { "WebCache", "removeImageFromCacheForURL:", (IMP)wk26_wc_remove_image_from_cache_for_url, "v@:@", YES },
    { "WebCache", "addImageToCache:forURL:", (IMP)wk26_wc_add_image_to_cache_for_url, "c@:@@", YES },
    { "WebView", "_allowCookies", (IMP)wk26_wv_allow_cookies, "c@:", YES },
    { "WebView", "_addUserStyleSheetToGroup:world:source:url:whitelist:blacklist:", (IMP)wk26_wv_add_user_style_sheet6, "v@:@@@@@@", YES },
    { "WebView", "_addUserScriptToGroup:world:source:url:whitelist:blacklist:injectionTime:", (IMP)wk26_wv_add_user_script7, "v@:@@@@@@i", YES },
    { "WebDefaultUIKitDelegate", "addInputString:fromVariantKey:", (IMP)wk26_uikitdel_add_input_string_from_variant_key, "v@:@c", NO },
    { "__NSCFType", "fontWithSize:", (IMP)wk26_ctfont_font_with_size, "@@:f", NO },
    { "__NSCFType", "familyName", (IMP)wk26_ctfont_family_name, "@@:", NO },
    { "__NSCFType", "fontName", (IMP)wk26_ctfont_font_name, "@@:", NO },
    { "__NSCFType", "pointSize", (IMP)wk26_ctfont_point_size, "f@:", NO },
    { "NSProcessInfo", "thermalState", (IMP)wk26_procinfo_thermal_state, "i@:", NO },
    { "NSURLRequest", "_privacyProxyFailClosedForUnreachableNonMainHosts", (IMP)wk26_urlreq_privacy_proxy_fail_closed, "c@:", NO },
    { "NSURLRequest", "_useEnhancedPrivacyMode", (IMP)wk26_urlreq_use_enhanced_privacy_mode, "c@:", NO },
    { "NSMutableURLRequest", "_setPrivacyProxyFailClosedForUnreachableNonMainHosts:", (IMP)wk26_urlreq_set_privacy_proxy_fail_closed, "v@:c", NO },
    { "NSMutableURLRequest", "_setUseEnhancedPrivacyMode:", (IMP)wk26_urlreq_set_use_enhanced_privacy_mode, "v@:c", NO },
    { "NSString", "containsString:", (IMP)wk26_str_contains_string, "c@:@", NO },
    { "NSData", "base64EncodedStringWithOptions:", (IMP)wk26_data_base64_encoded_string_with_options, "@@:I", NO },
    { "NSURL", "initWithDataRepresentation:relativeToURL:", (IMP)wk26_url_init_with_data_representation_relative_to_url, "@@:@@", NO },
    { "UIView", "safeAreaInsets", (IMP)wk26_view_safe_area_insets, "{UIEdgeInsets=ffff}@:", NO },
    { "UIViewController", "viewIfLoaded", (IMP)wk26_vc_view_if_loaded, "@@:", NO },
    { "UIViewController", "popoverPresentationController", (IMP)wk26_vc_popover_presentation_controller, "@@:", NO },
    { "UIImage", "imageNamed:inBundle:compatibleWithTraitCollection:", (IMP)wk26_image_named_in_bundle_trait, "@@:@@@", YES },
    { "CLLocationManager", "requestWhenInUseAuthorization", (IMP)wk26_clm_request_when_in_use_authorization, "v@:", NO },
    { "CLLocation", "floor", (IMP)wk26_cl_floor, "@@:", NO },
    { "NSURL", "URLByResolvingAliasFileAtURL:options:error:", (IMP)wk26_url_by_resolving_alias_file, "@@:@I^@", YES },
    { "UIPasteboard", "_performAsDataOwner:block:", (IMP)wk26_pb_perform_as_data_owner, "v@:i@?", YES },
    { "UIScreen", "_referenceBounds", (IMP)wk26_screen_reference_bounds, "{CGRect={CGPoint=ff}{CGSize=ff}}@:", NO },
    { "UIApplication", "_classicMode", (IMP)wk26_app_classic_mode, "i@:", YES },
    { "UIColor", "systemBlueColor", (IMP)wk26_color_system_blue, "@@:", YES },
    { "UIColor", "systemBrownColor", (IMP)wk26_color_system_brown, "@@:", YES },
    { "UIColor", "systemGrayColor", (IMP)wk26_color_system_gray, "@@:", YES },
    { "UIColor", "systemGreenColor", (IMP)wk26_color_system_green, "@@:", YES },
    { "UIColor", "systemIndigoColor", (IMP)wk26_color_system_indigo, "@@:", YES },
    { "UIColor", "systemOrangeColor", (IMP)wk26_color_system_orange, "@@:", YES },
    { "UIColor", "systemPinkColor", (IMP)wk26_color_system_pink, "@@:", YES },
    { "UIColor", "systemPurpleColor", (IMP)wk26_color_system_purple, "@@:", YES },
    { "UIColor", "systemRedColor", (IMP)wk26_color_system_red, "@@:", YES },
    { "UIColor", "systemTealColor", (IMP)wk26_color_system_teal, "@@:", YES },
    { "UIColor", "systemYellowColor", (IMP)wk26_color_system_yellow, "@@:", YES },
    { "UIColor", "systemBackgroundColor", (IMP)wk26_color_system_background, "@@:", YES },
    { "UIColor", "secondarySystemBackgroundColor", (IMP)wk26_color_secondary_system_background, "@@:", YES },
    { "UIColor", "tertiarySystemBackgroundColor", (IMP)wk26_color_tertiary_system_background, "@@:", YES },
    { "UIColor", "systemGroupedBackgroundColor", (IMP)wk26_color_system_grouped_background, "@@:", YES },
    { "UIColor", "secondarySystemGroupedBackgroundColor", (IMP)wk26_color_secondary_system_grouped_background, "@@:", YES },
    { "UIColor", "tertiarySystemGroupedBackgroundColor", (IMP)wk26_color_tertiary_system_grouped_background, "@@:", YES },
    { "UIColor", "systemFillColor", (IMP)wk26_color_system_fill, "@@:", YES },
    { "UIColor", "secondarySystemFillColor", (IMP)wk26_color_secondary_system_fill, "@@:", YES },
    { "UIColor", "tertiarySystemFillColor", (IMP)wk26_color_tertiary_system_fill, "@@:", YES },
    { "UIColor", "quaternarySystemFillColor", (IMP)wk26_color_quaternary_system_fill, "@@:", YES },
    { "UIColor", "labelColor", (IMP)wk26_color_label, "@@:", YES },
    { "UIColor", "secondaryLabelColor", (IMP)wk26_color_secondary_label, "@@:", YES },
    { "UIColor", "tertiaryLabelColor", (IMP)wk26_color_tertiary_label, "@@:", YES },
    { "UIColor", "quaternaryLabelColor", (IMP)wk26_color_quaternary_label, "@@:", YES },
    { "UIColor", "placeholderTextColor", (IMP)wk26_color_placeholder_text, "@@:", YES },
    { "UIColor", "separatorColor", (IMP)wk26_color_separator, "@@:", YES },
    { "UIColor", "opaqueSeparatorColor", (IMP)wk26_color_opaque_separator, "@@:", YES },
    { "UIColor", "tableCellDefaultSelectionTintColor", (IMP)wk26_color_table_cell_selection_tint, "@@:", YES },
};

static void wk26_install_string_drawing(void)
{
    if (g_string_drawing_installed)
        return;
    g_string_drawing_installed = YES;
    g_orig_sdSizeForWidth = (CGSize (*)(id, SEL, float, id))wk26_swizzle_get(
        objc_getClass("NSString"), "_web_sizeForWidth:withAttributes:", (IMP)wk26_sd_size_for_width);
    g_orig_sdDrawAtPoint = (CGSize (*)(id, SEL, CGPoint, float, id))wk26_swizzle_get(
        objc_getClass("NSString"), "_web_drawAtPoint:forWidth:withAttributes:", (IMP)wk26_sd_draw_at_point);
    g_orig_sdSizeInRect = (CGSize (*)(id, SEL, CGRect, id))wk26_swizzle_get(
        objc_getClass("NSString"), "_web_sizeInRect:withAttributes:", (IMP)wk26_sd_size_in_rect);
    g_orig_sdDrawInRect = (CGSize (*)(id, SEL, CGRect, id))wk26_swizzle_get(
        objc_getClass("NSString"), "_web_drawInRect:withAttributes:", (IMP)wk26_sd_draw_in_rect);
}

static void wk26_install_watchdog(void)
{
    if (getenv("WK26_WATCHDOG_STARTED") != NULL)
        return;
    if (g_orig_setDelegateQueue == NULL) {
        g_orig_setDelegateQueue = (void (*)(id, SEL, id))wk26_swizzle_get(
            objc_getClass("NSURLConnection"), "setDelegateQueue:", (IMP)wk26_set_delegate_queue);
    }
    if (g_startq == NULL)
        g_startq = dispatch_queue_create("wk26.urlconn.start", NULL);
    if (g_orig_connStart == NULL) {
        g_orig_connStart = (void (*)(id, SEL))wk26_swizzle_get(
            objc_getClass("NSURLConnection"), "start", (IMP)wk26_conn_start);
    }
    if (g_orig_connCancel == NULL) {
        g_orig_connCancel = (void (*)(id, SEL))wk26_swizzle_get(
            objc_getClass("NSURLConnection"), "cancel", (IMP)wk26_conn_cancel);
    }
    setenv("WK26_WATCHDOG_STARTED", "1", 1);
}

static void wk26_install_hit_testing(void)
{
    g_p_hit_lock = (void (*)(void))wk26_dlsym_ours("WebThreadLock");
    g_p_hit_locked = (int (*)(void))wk26_dlsym_ours("WebThreadIsLockedOrDisabled");
    g_orig_hitApprox = (id (*)(id, SEL, CGPoint *))wk26_swizzle_get(
        objc_getClass("WebFrame"), "approximateNodeAtViewportLocation:", (IMP)wk26_hit_approx);
    g_orig_hitDeepest = (id (*)(id, SEL, CGPoint))wk26_swizzle_get(
        objc_getClass("WebFrame"), "deepestNodeAtViewportLocation:", (IMP)wk26_hit_deepest);
    g_orig_hitScrollable = (id (*)(id, SEL, CGPoint))wk26_swizzle_get(
        objc_getClass("WebFrame"), "scrollableNodeAtViewportLocation:", (IMP)wk26_hit_scrollable);
    g_orig_wakSendSync = (void (*)(id, SEL, id))wk26_swizzle_get(
        objc_getClass("WAKWindow"), "sendEventSynchronously:", (IMP)wk26_wak_send_sync);
    g_orig_domDataRep = (id (*)(id, SEL, BOOL))wk26_swizzle_get(
        objc_getClass("DOMHTMLImageElement"), "dataRepresentation:", (IMP)wk26_dom_data_rep);
    g_orig_domMimeType = (id (*)(id, SEL))wk26_swizzle_get(
        objc_getClass("DOMHTMLImageElement"), "mimeType", (IMP)wk26_dom_mime_type);
    g_orig_axSpeechHint = (id (*)(id, SEL))wk26_swizzle_get(
        objc_getClass("WebAccessibilityObjectWrapper"), "accessibilitySpeechHint",
        (IMP)wk26_ax_speech_hint);
}

int wk26_compat_install(void)
{
    void *fixHandle;
    size_t index;

    fixHandle = dlopen("/var/wkd/libWK26Fix.dylib", RTLD_LAZY | RTLD_LOCAL);
    g_wk26_fix_handle = (int)(uintptr_t)fixHandle;
    if (fixHandle != NULL) {
        void (*installFix)(void) = (void (*)(void))dlsym(fixHandle, "wk26_fix_install");

        if (installFix != NULL)
            installFix();
    }

    g_orig_tv_initWithFrame = (id (*)(id, SEL, CGRect))wk26_swizzle_get(
        objc_getClass("UIWebTiledView"), "initWithFrame:", (IMP)wk26_tv_init_with_frame);
    g_orig_boolValueForKey = (BOOL (*)(id, SEL, id))wk26_swizzle_get(
        objc_getClass("WebPreferences"), "_boolValueForKey:", (IMP)wk26_bool_value_for_key);
    g_orig_preferencesChanged = (void (*)(id, SEL, id))wk26_swizzle_get(
        objc_getClass("WebView"), "_preferencesChanged:", (IMP)wk26_preferences_changed);

    for (index = 0; index < sizeof(g_method_entries) / sizeof(g_method_entries[0]); ++index) {
        const wk26_method_entry *entry = &g_method_entries[index];

        wk26_register_method(entry->className, entry->selector, entry->implementation,
                             entry->types, entry->classMethod);
    }

    g_orig_visitedWithTitle = (void (*)(id, SEL, id))wk26_swizzle_get(
        objc_getClass("WebHistoryItem"), "_visitedWithTitle:", (IMP)wk26_hist_visited_with_title);
    g_orig_selectNSRangeOnElement = (void (*)(id, SEL, NSRange, id))wk26_swizzle_get(
        objc_getClass("WebFrame"), "selectNSRange:onElement:",
        (IMP)wk26_frame_select_ns_range_on_element);
    if (g_orig_setDefersCallbacks == NULL) {
        g_orig_setDefersCallbacks = (void (*)(id, SEL, BOOL))wk26_swizzle_get(
            objc_getClass("WebView"), "setDefersCallbacks:", (IMP)wk26_wv_set_defers_callbacks);
    }
    g_orig_fontForSelection = (void *(*)(id, SEL, void *))wk26_swizzle_get(
        objc_getClass("WebFrame"), "fontForSelection:", (IMP)wk26_wf_font_for_selection);

    wk26_register_alias(
        "WebView", YES,
        "_addOriginAccessWhitelistEntryWithSourceOrigin:destinationProtocol:destinationHost:allowDestinationSubdomains:",
        "_addOriginAccessAllowListEntryWithSourceOrigin:destinationProtocol:destinationHost:allowDestinationSubdomains:");
    wk26_register_alias(
        "WebView", YES,
        "_removeOriginAccessWhitelistEntryWithSourceOrigin:destinationProtocol:destinationHost:allowDestinationSubdomains:",
        "_removeOriginAccessAllowListEntryWithSourceOrigin:destinationProtocol:destinationHost:allowDestinationSubdomains:");
    wk26_register_alias("WebView", YES, "_resetOriginAccessWhitelists",
                        "_resetOriginAccessAllowLists");
    wk26_register_alias(
        "WebView", YES,
        "_addUserStyleSheetToGroup:world:source:url:whitelist:blacklist:injectedFrames:",
        "_addUserStyleSheetToGroup:world:source:url:includeMatchPatternStrings:excludeMatchPatternStrings:injectedFrames:");
    wk26_register_alias(
        "WebView", YES,
        "_addUserScriptToGroup:world:source:url:whitelist:blacklist:injectionTime:injectedFrames:",
        "_addUserScriptToGroup:world:source:url:includeMatchPatternStrings:excludeMatchPatternStrings:injectionTime:injectedFrames:");

    wk26_install_string_drawing();
    wk26_register_alias("WebSecurityOrigin", NO, "domain", "host");
    wk26_register_alias("UIColor", YES, "_disambiguated_due_to_CIImage_colorWithCGColor:",
                        "colorWithCGColor:");
    wk26_register_alias("DOMHTMLElement", NO, "setScrollXOffset:scrollYOffset:adjustForPurpleCaret:",
                        "setScrollXOffset:scrollYOffset:adjustForIOSCaret:");

    g_orig_wvTileDidDraw = (void (*)(id, SEL, id))wk26_swizzle_get(
        objc_getClass("WebView"), "_dispatchTileDidDraw:", (IMP)wk26_tr_wv_tile_did_draw);
    g_orig_wvDidCommit = (void (*)(id, SEL, id))wk26_swizzle_get(
        objc_getClass("WebView"), "_didCommitLoadForFrame:", (IMP)wk26_tr_wv_did_commit);
    g_orig_bvDidFinish = (void (*)(id, SEL, id, id))wk26_swizzle_get(
        objc_getClass("UIWebBrowserView"), "webView:didFinishLoadForFrame:",
        (IMP)wk26_tr_bv_did_finish);
    g_orig_bvDidFail = (void (*)(id, SEL, id, id, id))wk26_swizzle_get(
        objc_getClass("UIWebBrowserView"), "webView:didFailLoadWithError:forFrame:",
        (IMP)wk26_tr_bv_did_fail);
    g_orig_inputCanBecomeFirstResponder = (BOOL (*)(id, SEL))wk26_swizzle_get(
        objc_getClass("DOMHTMLInputElement"), "nodeCanBecomeFirstResponder",
        (IMP)wk26_fix_input_can_become_first_responder);
    g_orig_bvUpdateAccessory = (void (*)(id, SEL))wk26_swizzle_get(
        objc_getClass("UIWebBrowserView"), "_updateAccessory", (IMP)wk26_fix_bv_update_accessory);
    g_orig_feSetTextElementStyle = (void (*)(id, SEL, id))wk26_swizzle_get(
        objc_getClass("UIFieldEditor"), "_setTextElementStyle:", (IMP)wk26_fe_set_text_element_style);

    wk26_install_watchdog();
    if (getenv("WK26_MEM_STARTED") == NULL)
        wk26_memory_install();
    wk26_install_hit_testing();
    return 0;
}
