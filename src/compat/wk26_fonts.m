#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <CoreFoundation/CoreFoundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <CoreText/CoreText.h>
#import <mach-o/dyld.h>
#import <dlfcn.h>
#import <string.h>
#import <stdlib.h>
#import <dispatch/dispatch.h>

#import "wk26_compat.h"

extern void *objc_autoreleasePoolPush(void);
extern void objc_autoreleasePoolPop(void *context);

typedef CTFontRef (*wk26_ctfont_create_for_characters_fn)(CTFontRef, const UniChar *, CFIndex,
                                                         CFIndex *);
typedef CTFontRef (*wk26_ctfont_create_with_name_fn)(CFStringRef, CGFloat,
                                                     const CGAffineTransform *);
typedef CFArrayRef (*wk26_ctfont_descriptor_create_array_fn)(CTFontDescriptorRef, CFSetRef);
typedef CTFontDescriptorRef (*wk26_ctfont_descriptor_create_fn)(CTFontDescriptorRef, CFSetRef);

static wk26_ctfont_create_for_characters_fn g_real_create_for_characters;
static wk26_ctfont_create_with_name_fn g_real_create_with_name;
static wk26_ctfont_descriptor_create_array_fn g_real_descriptor_create_array;
static wk26_ctfont_descriptor_create_fn g_real_descriptor_create;

static id g_font_families;
static id g_font_psnames;
static id g_font_folded;
static dispatch_once_t g_font_names_once = 0;
static CTFontRef g_emoji_font;
static int g_emoji_font_tried;
static int g_fonts_installed;

static void wk26_font_names_init(void)
{
    void *pool = objc_autoreleasePoolPush();
    NSMutableSet *families = [NSMutableSet set];
    NSMutableSet *psnames = [NSMutableSet set];
    NSMutableDictionary *folded = [NSMutableDictionary dictionary];
    NSArray *familyNames = [UIFont familyNames];

    for (NSString *family in familyNames) {
        NSArray *fontNames;

        [families addObject:family];
        [folded setObject:family forKey:[family lowercaseString]];
        fontNames = [UIFont fontNamesForFamilyName:family];
        for (NSString *fontName in fontNames) {
            [psnames addObject:fontName];
            [folded setObject:fontName forKey:[fontName lowercaseString]];
        }
    }
    g_font_families = [families copy];
    g_font_psnames = [psnames copy];
    g_font_folded = [folded copy];
    objc_autoreleasePoolPop(pool);
}

static void wk26_font_names_ensure(void)
{
    dispatch_once(&g_font_names_once, ^{
        wk26_font_names_init();
    });
}

static BOOL wk26_font_character_is_glyphless(UniChar character)
{
    return character == 0x034F
        || character == 0x061C
        || character == 0x180E
        || (character & 0xFFF0) == 0x2060
        || (character >= 0x200B && character <= 0x200F)
        || (character >= 0x202A && character <= 0x202E)
        || (character & 0xFFF0) == 0xFE00
        || (character >= 0xFFF9 && character <= 0xFFFB)
        || character == 0xFEFF;
}

static CTFontRef wk26_real_create_for_characters(CTFontRef font, const UniChar *characters,
                                                 CFIndex count, CFIndex *used)
{
    if (g_real_create_for_characters == NULL)
        return NULL;
    return g_real_create_for_characters(font, characters, count, used);
}

static CTFontRef wk26_real_create_with_name(CFStringRef name, CGFloat size,
                                            const CGAffineTransform *matrix)
{
    if (g_real_create_with_name != NULL)
        return g_real_create_with_name(name, size, matrix);
    return CTFontCreateWithName(name, size, matrix);
}

static CTFontRef wk26_guard_create_for_characters(CTFontRef font, const UniChar *characters,
                                                  CFIndex count, CFIndex *used)
{
    if (characters != NULL && count >= 1 && wk26_font_character_is_glyphless(characters[0])) {
        if (used != NULL)
            *used = 0;
        return NULL;
    }
    if (characters != NULL && count == 1) {
        if ((characters[0] & 0xF800) == 0xD800) {
            if (used != NULL)
                *used = 0;
            return NULL;
        }
        return wk26_real_create_for_characters(font, characters, count, used);
    }
    if (characters == NULL || count < 2 || (characters[0] & 0xFC00) != 0xD800
        || (characters[1] & 0xFC00) != 0xDC00)
        return wk26_real_create_for_characters(font, characters, count, used);

    if (!g_emoji_font_tried) {
        g_emoji_font_tried = 1;
        g_emoji_font = wk26_real_create_with_name(CFSTR("AppleColorEmoji"), 12.0, NULL);
    }
    if (g_emoji_font == NULL)
        return wk26_real_create_for_characters(font, characters, count, used);
    {
        CGGlyph glyphs[2];

        if (CTFontGetGlyphsForCharacters(g_emoji_font, characters, glyphs, 2)) {
            CTFontRef copy = CTFontCreateCopyWithAttributes(g_emoji_font, CTFontGetSize(font),
                                                            NULL, NULL);
            CFIndex length;

            if (copy == NULL)
                return wk26_real_create_for_characters(font, characters, count, used);
            length = 2;
            while (length < count) {
                UniChar character = characters[length];

                if ((character & 0xFFF0) != 0xFE00 && character != 0x200D
                    && character != 0x20E3)
                    break;
                ++length;
            }
            if (used != NULL)
                *used = length;
            return copy;
        }
    }
    if (g_emoji_font == NULL)
        return wk26_real_create_for_characters(font, characters, count, used);
    if (used != NULL)
        *used = 0;
    return NULL;
}

static BOOL wk26_guard_descriptor_is_installed(CTFontDescriptorRef descriptor)
{
    CFDictionaryRef attributes;
    id family;
    id name;
    BOOL familyInstalled;
    BOOL result;

    if (descriptor == NULL)
        return YES;
    wk26_font_names_ensure();
    if (g_font_families == nil || [g_font_families count] == 0)
        return YES;
    attributes = CTFontDescriptorCopyAttributes(descriptor);
    if (attributes == NULL)
        return YES;
    family = (id)CFDictionaryGetValue(attributes, kCTFontFamilyNameAttribute);
    name = (id)CFDictionaryGetValue(attributes, kCTFontNameAttribute);
    if (family != nil)
        CFRetain((CFTypeRef)family);
    if (name != nil)
        CFRetain((CFTypeRef)name);
    CFRelease(attributes);
    familyInstalled = family == nil
        || CFGetTypeID((CFTypeRef)family) != CFStringGetTypeID()
        || [family hasPrefix:@"."]
        || [g_font_families containsObject:family];
    if (name != nil && familyInstalled) {
        if (CFGetTypeID((CFTypeRef)name) == CFStringGetTypeID()
            && ![name hasPrefix:@"."]
            && ![g_font_psnames containsObject:name])
            result = [g_font_families containsObject:name];
        else
            result = YES;
    } else {
        result = familyInstalled;
    }
    if (family != nil)
        CFRelease((CFTypeRef)family);
    if (name != nil)
        CFRelease((CFTypeRef)name);
    return result;
}

static CFArrayRef wk26_guard_descriptor_create_array(CTFontDescriptorRef descriptor,
                                                     CFSetRef mandatoryAttributes)
{
    if (g_real_descriptor_create_array == NULL)
        return NULL;
    if (!wk26_guard_descriptor_is_installed(descriptor))
        return NULL;
    return g_real_descriptor_create_array(descriptor, mandatoryAttributes);
}

static CTFontDescriptorRef wk26_guard_descriptor_create(CTFontDescriptorRef descriptor,
                                                        CFSetRef mandatoryAttributes)
{
    if (g_real_descriptor_create == NULL)
        return NULL;
    if (!wk26_guard_descriptor_is_installed(descriptor))
        return NULL;
    return g_real_descriptor_create(descriptor, mandatoryAttributes);
}

static CTFontRef wk26_guard_create_with_name(CFStringRef name, CGFloat size,
                                             const CGAffineTransform *matrix)
{
    NSString *requested = (NSString *)name;
    NSString *resolved = requested;

    wk26_font_names_ensure();
    if (requested == nil || g_font_families == nil || [g_font_families count] == 0
        || [requested hasPrefix:@"."]
        || [g_font_psnames containsObject:requested]
        || [g_font_families containsObject:requested]) {
        return wk26_real_create_with_name(name, size, matrix);
    }
    resolved = [g_font_folded objectForKey:[requested lowercaseString]];
    if (resolved == nil)
        resolved = @"Helvetica";
    return wk26_real_create_with_name((CFStringRef)resolved, size, matrix);
}

CFArrayRef wk26_CTFontCollectionCreateMatchingFontDescriptors(void)
{
    CFMutableArrayRef result = CFArrayCreateMutable(kCFAllocatorDefault, 0,
                                                    &kCFTypeArrayCallBacks);
    void *pool = objc_autoreleasePoolPush();
    NSArray *familyNames = [UIFont familyNames];

    if (result != NULL) {
        for (NSString *family in familyNames) {
            const void *keys[] = { kCTFontFamilyNameAttribute };
            const void *values[] = { family };
            CFDictionaryRef attributes = CFDictionaryCreate(
                kCFAllocatorDefault, keys, values, 1, &kCFTypeDictionaryKeyCallBacks,
                &kCFTypeDictionaryValueCallBacks);
            CTFontDescriptorRef descriptor;

            if (attributes == NULL)
                continue;
            descriptor = CTFontDescriptorCreateWithAttributes(attributes);
            CFRelease(attributes);
            if (descriptor != NULL) {
                CFArrayAppendValue(result, descriptor);
                CFRelease(descriptor);
            }
        }
    }
    objc_autoreleasePoolPop(pool);
    return result;
}

static void wk26_install_font_entry(const char *path, const char *symbol,
                                    const void *replacement, void **realPointer)
{
    void *handle = dlopen(path, RTLD_LAZY | RTLD_NOLOAD);
    void *real;

    if (handle == NULL) {
        *realPointer = NULL;
        return;
    }
    real = dlsym(handle, symbol + 1);
    *realPointer = real;
    if (real == NULL)
        return;
    {
        uint32_t imageCount = _dyld_image_count();
        uint32_t imageIndex;

        for (imageIndex = 0; imageIndex < imageCount; ++imageIndex) {
            const char *name = _dyld_get_image_name(imageIndex);

            if (name == NULL || strstr(name, "/var/wkd/") == NULL
                || strstr(name, "libWK26Compat") != NULL || strcmp(name, path) == 0)
                continue;
            wk26_rebind_lazy(_dyld_get_image_header(imageIndex),
                             _dyld_get_image_vmaddr_slide(imageIndex), symbol, replacement);
        }
    }
}

void wk26_fonts_install(void)
{
    if (g_fonts_installed)
        return;
    g_fonts_installed = 1;
    wk26_install_font_entry("/System/Library/Frameworks/CoreText.framework/CoreText",
                            "_CTFontCreateForCharacters",
                            (const void *)wk26_guard_create_for_characters,
                            (void **)&g_real_create_for_characters);
    wk26_install_font_entry("/var/wkd/libWK26Interpose.dylib",
                            "_CTFontDescriptorCreateMatchingFontDescriptors",
                            (const void *)wk26_guard_descriptor_create_array,
                            (void **)&g_real_descriptor_create_array);
    wk26_install_font_entry("/System/Library/Frameworks/CoreText.framework/CoreText",
                            "_CTFontDescriptorCreateMatchingFontDescriptor",
                            (const void *)wk26_guard_descriptor_create,
                            (void **)&g_real_descriptor_create);
    wk26_install_font_entry("/System/Library/Frameworks/CoreText.framework/CoreText",
                            "_CTFontCreateWithName",
                            (const void *)wk26_guard_create_with_name,
                            (void **)&g_real_create_with_name);
}
