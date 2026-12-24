#import "wk26_stubs.h"

#include <math.h>
#include <sys/mman.h>

extern CGGradientRef CGGradientCreateWithColorComponents(CGColorSpaceRef, const CGFloat *, const CGFloat *, size_t);
extern CGGradientRef CGGradientCreateWithColorComponentsAndOptions(CGColorSpaceRef, const CGFloat *, const CGFloat *, size_t, CFDictionaryRef);
extern CGImageRef CGIOSurfaceContextCreateImageReference(CGContextRef);
extern CGColorSpaceRef CGColorSpaceCreateCopyWithStandardRange(CGColorSpaceRef);
extern CGColorSpaceRef CGColorSpaceCreateExtended(CGColorSpaceRef);
extern CGShadingRef CGShadingCreateConic(CGColorSpaceRef, CGPoint, CGFloat, CGFunctionRef);
extern CGStyleRef CGStyleCreateColorMatrix(const void *);
extern CGStyleRef CGStyleCreateGaussianBlur(const void *);
extern OSStatus CGImageSourceSetAllowableTypes(CFArrayRef);
extern CGColorRef CGColorCreateCopyByMatchingToColorSpace(CGColorSpaceRef, CGColorRenderingIntent, CGColorRef, CFDictionaryRef);
extern void CGContextDrawPDFPageWithAnnotations(CGContextRef, CGPDFPageRef);
extern void CGContextDrawPathDirect(CGContextRef, CGPathDrawingMode, CGPathRef);
extern void CGContextDrawConicGradient(CGContextRef, CGGradientRef, CGPoint, CGFloat);

CFArrayRef CTFontManagerCreateFontDescriptorsFromData(CFDataRef data);

static CTFontDescriptorRef wk26_font_descriptor_from_data(CFDataRef data);

static CTFontDescriptorRef wk26_descriptor_for_font(CTFontRef font)
{
    if (!font)
        return NULL;
    CTFontDescriptorRef descriptor = CTFontCopyFontDescriptor(font);
    CFRelease(font);
    return descriptor;
}

static CGFloat wk26_text_style_size(CFStringRef style)
{
    if (!style)
        return 17.0f;
    if (CFStringHasSuffix(style, CFSTR("Title1")))
        return 28.0f;
    if (CFStringHasSuffix(style, CFSTR("Title2")))
        return 22.0f;
    if (CFStringHasSuffix(style, CFSTR("Title3")))
        return 20.0f;
    if (CFStringHasSuffix(style, CFSTR("Headline")))
        return 17.0f;
    if (CFStringHasSuffix(style, CFSTR("Subhead")))
        return 15.0f;
    if (CFStringHasSuffix(style, CFSTR("Footnote")))
        return 13.0f;
    if (CFStringHasSuffix(style, CFSTR("Caption1")))
        return 12.0f;
    if (CFStringHasSuffix(style, CFSTR("Caption2")))
        return 11.0f;
    return 17.0f;
}

CTFontDescriptorRef CTFontDescriptorCreateWithTextStyle(CFStringRef style, CFStringRef sizeCategory, CFStringRef language)
{
    CTFontUIFontType type = kCTFontUIFontSystem;
    if (style && CFStringHasSuffix(style, CFSTR("Headline")))
        type = kCTFontUIFontEmphasizedSystem;
    return wk26_descriptor_for_font(CTFontCreateUIFontForLanguage(type, wk26_text_style_size(style), NULL));
}

CTFontDescriptorRef CTFontDescriptorCreateForUIType(CTFontUIFontType type, CGFloat size, CFStringRef language)
{
    return wk26_descriptor_for_font(CTFontCreateUIFontForLanguage(type, size, language));
}

bool CTFontDescriptorIsSystemUIFont(CTFontDescriptorRef descriptor)
{
    if (!descriptor)
        return false;
    CFStringRef name = (CFStringRef)CTFontDescriptorCopyAttribute(descriptor, kCTFontNameAttribute);
    if (!name)
        return false;
    bool result = CFStringHasPrefix(name, CFSTR(".")) || CFStringHasPrefix(name, CFSTR("Helvetica"));
    CFRelease(name);
    return result;
}

CTFontDescriptorRef CTFontDescriptorCreateCopyWithSymbolicTraits(CTFontDescriptorRef original, CTFontSymbolicTraits value, CTFontSymbolicTraits mask)
{
    if (!original)
        return NULL;
    CFMutableDictionaryRef traits = CFDictionaryCreateMutable(kCFAllocatorDefault, 1, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    if (!traits)
        return NULL;
    CTFontSymbolicTraits symbolic = mask & value;
    CFNumberRef number = CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt32Type, &symbolic);
    if (number) {
        CFDictionarySetValue(traits, kCTFontSymbolicTrait, number);
        CFRelease(number);
    }
    CFMutableDictionaryRef attributes = CFDictionaryCreateMutable(kCFAllocatorDefault, 1, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CTFontDescriptorRef result = NULL;
    if (attributes) {
        CFDictionarySetValue(attributes, kCTFontTraitsAttribute, traits);
        result = CTFontDescriptorCreateCopyWithAttributes(original, attributes);
        CFRelease(attributes);
    }
    CFRelease(traits);
    return result;
}

CTFontRef CTFontCreateForCSS(CFStringRef name, uint16_t weight, CTFontSymbolicTraits traits, CGFloat size)
{
    if (!name)
        name = CFSTR("Helvetica");
    CTFontRef font = CTFontCreateWithName(name, size, NULL);
    if (!font)
        return NULL;
    if (!traits)
        return font;
    CTFontRef copy = CTFontCreateCopyWithSymbolicTraits(font, size, NULL, traits, traits);
    if (!copy)
        return font;
    CFRelease(font);
    return copy;
}


CTFontRef CTFontCreatePhysicalFontForCharactersWithLanguage(CTFontRef font, const UniChar *characters, CFIndex length, CFStringRef language, CFIndex *coveredLength)
{
    if (coveredLength)
        *coveredLength = 0;
    if (!font || !characters || length <= 0) {
        if (coveredLength)
            *coveredLength = 0;
        return NULL;
    }
    CFStringRef string = CFStringCreateWithCharacters(kCFAllocatorDefault, characters, length);
    if (!string) {
        if (coveredLength)
            *coveredLength = 0;
        return NULL;
    }
    CTFontRef result = CTFontCreateForString(font, string, CFRangeMake(0, CFStringGetLength(string)));
    CFRelease(string);
    if (coveredLength)
        *coveredLength = result ? length : 0;
    return result;
}

CTFontDescriptorRef CTFontCreatePhysicalFontDescriptorForCharactersWithLanguage(CTFontRef font, const UniChar *characters, CFIndex length, CFStringRef language, CFIndex *coveredLength)
{
    if (coveredLength)
        *coveredLength = 0;
    if (!font || !characters || length <= 0)
        return NULL;
    CFStringRef string = CFStringCreateWithCharacters(kCFAllocatorDefault, characters, length);
    if (!string)
        return NULL;
    CTFontRef found = CTFontCreateForString(font, string, CFRangeMake(0, CFStringGetLength(string)));
    CFRelease(string);
    if (coveredLength)
        *coveredLength = found ? length : 0;
    if (!found)
        return NULL;
    CTFontDescriptorRef descriptor = CTFontCopyFontDescriptor(found);
    CFRelease(found);
    return descriptor;
}

CFArrayRef CTFontManagerCreateFontDescriptorsFromData(CFDataRef data)
{
    CTFontDescriptorRef descriptor = wk26_font_descriptor_from_data(data);
    if (!descriptor)
        return NULL;
    CFArrayRef array = CFArrayCreate(kCFAllocatorDefault, (const void **)&descriptor, 1, &kCFTypeArrayCallBacks);
    CFRelease(descriptor);
    return array;
}

CTFontRef CTFontCreateForCharactersWithLanguage(CTFontRef font, const UniChar *characters, CFIndex length, CFStringRef language, CFIndex *coveredLength)
{
    if (coveredLength)
        *coveredLength = 0;
    if (!font || !characters || length <= 0)
        return NULL;
    CFIndex covered = 0;
    CTFontRef result = CTFontCreateForCharacters(font, characters, length, &covered);
    if (result && covered >= 1) {
        if (coveredLength)
            *coveredLength = covered;
        return result;
    }
    if (result)
        CFRelease(result);
    UniChar stackBuffer[32];
    UniChar *buffer = stackBuffer;
    if ((unsigned long)length >= 33) {
        buffer = malloc((size_t)length * sizeof(UniChar));
        if (!buffer)
            return NULL;
    }
    CFIndex filtered = 0;
    for (CFIndex index = 0; index < length; index++) {
        UniChar character = characters[index];
        UniChar base = (UniChar)(character & 0xFFF0);
        bool variation = base == 0xFE00 || character == 0x200D || character == 0x20E3;
        if (!variation)
            buffer[filtered++] = character;
    }
    if (filtered >= 1 && filtered < length)
        result = CTFontCreateForCharacters(font, buffer, filtered, &covered);
    if (buffer != stackBuffer)
        free(buffer);
    if (result && covered >= 1) {
        if (coveredLength)
            *coveredLength = length;
        return result;
    }
    if (result)
        CFRelease(result);
    return NULL;
}

CTFontRef CTFontCreateForCharactersWithLanguageAndOption(CTFontRef font, const UniChar *characters, CFIndex length, CFStringRef language, CTFontFallbackOption option, CFIndex *coveredLength)
{
    return CTFontCreateForCharactersWithLanguage(font, characters, length, (CFStringRef)coveredLength, coveredLength);
}

bool CTFontIsAppleColorEmoji(CTFontRef font)
{
    if (!font)
        return false;
    CFStringRef name = CTFontCopyPostScriptName(font);
    if (!name)
        return false;
    bool result = CFStringHasPrefix(name, CFSTR("AppleColorEmoji"));
    CFRelease(name);
    return result;
}

bool CTFontTransformGlyphs(CTFontRef font, CGGlyph glyphs[], CGSize advances[], CFIndex count, CTFontTransformOptions options)
{
    return false;
}

CFBitVectorRef CTFontCopyGlyphCoverageForFeature(CTFontRef font, CFDictionaryRef feature)
{
    CFIndex glyphCount = font ? CTFontGetGlyphCount(font) : 0;
    if (glyphCount < 0)
        glyphCount = 0;
    CFMutableBitVectorRef bits = CFBitVectorCreateMutable(kCFAllocatorDefault, glyphCount);
    if (!bits)
        return NULL;
    CFBitVectorSetCount(bits, glyphCount);
    CFBitVectorSetAllBits(bits, 0);
    return bits;
}

CFBitVectorRef CTFontCopyColorGlyphCoverage(CTFontRef font)
{
    return NULL;
}

CTFontUIFontType CTFontGetUIFontType(CTFontRef font)
{
    return (CTFontUIFontType)-1;
}

CTFontDescriptorOptions CTFontDescriptorGetOptions(CTFontDescriptorRef descriptor)
{
    return 0;
}

CGFloat CTFontGetAccessibilityBoldWeightOfWeight(CGFloat weight)
{
    return weight;
}

CGSize CTFontGetSbixImageSizeForGlyphAndContentsScale(CTFontRef font, CGGlyph glyph, CGFloat contentsScale)
{
    CGSize result = CGSizeZero;
    if (!font)
        return result;
    CGRect bounds = CGRectNull;
    CTFontGetBoundingRectsForGlyphs(font, kCTFontOrientationDefault, &glyph, &bounds, 1);
    if (!CGRectIsNull(bounds))
        result = bounds.size;
    return result;
}

bool CTFontGetGlyphsForCharacterRange(CTFontRef font, CGGlyph glyphs[], CFRange range)
{
    if (!font || !glyphs || range.length < 1)
        return false;
    CFIndex count = range.length;
    UniChar stackBuffer[256];
    UniChar *characters = stackBuffer;
    if ((unsigned long)count > 256) {
        characters = malloc((size_t)count * sizeof(UniChar));
        if (!characters)
            return false;
    }
    for (CFIndex index = 0; index < count; index++)
        characters[index] = (UniChar)(range.location + index);
    bool result = CTFontGetGlyphsForCharacters(font, characters, glyphs, count);
    if (characters != stackBuffer)
        free(characters);
    return result;
}

bool CTFontHasTable(CTFontRef font, CTFontTableTag tag)
{
    if (!font)
        return false;
    CFArrayRef tables = CTFontCopyAvailableTables(font, 0);
    if (!tables)
        return false;
    bool found = false;
    CFIndex count = CFArrayGetCount(tables);
    for (CFIndex index = 0; index < count; index++) {
        if ((CTFontTableTag)(uintptr_t)CFArrayGetValueAtIndex(tables, index) == tag) {
            found = true;
            break;
        }
    }
    CFRelease(tables);
    return found;
}

bool CTFontIsSystemUIFont(CTFontRef font)
{
    if (!font)
        return false;
    CFStringRef name = CTFontCopyPostScriptName(font);
    if (!name)
        return false;
    bool result = CFStringGetLength(name) >= 1 && CFStringGetCharacterAtIndex(name, 0) == '.';
    CFRelease(name);
    return result;
}

CTFontDescriptorRef CTFontDescriptorCreateLastResort(void)
{
    return CTFontDescriptorCreateWithNameAndSize(CFSTR("LastResort"), 0.0f);
}

CFArrayRef CTFontManagerCopyAvailableFontFamilyNames(void)
{
    return CFArrayCreate(kCFAllocatorDefault, NULL, 0, &kCFTypeArrayCallBacks);
}

void CTFontGetUnsummedAdvancesForGlyphsAndStyle(CTFontRef font, CTFontOrientation orientation, CGFontRenderingStyle style, const CGGlyph glyphs[], CGSize advances[], CFIndex count)
{
    if (!font || !glyphs || !advances || count < 1)
        return;
    CTFontGetAdvancesForGlyphs(font, orientation, glyphs, advances, count);
}

void CTRunGetBaseAdvancesAndOrigins(CTRunRef run, CFRange range, CGSize baseAdvances[], CGPoint origins[])
{
    if (!run)
        return;
    CFIndex count = range.length;
    if (count == 0)
        count = CTRunGetGlyphCount(run);
    if (baseAdvances)
        CTRunGetAdvances(run, range, baseAdvances);
    if (origins)
        memset(origins, 0, (size_t)count * sizeof(CGPoint));
}

void CTParagraphStyleSetCompositionLanguage(CTParagraphStyleRef style, CTCompositionLanguage language)
{
}

CTFontSymbolicTraits CTFontGetPhysicalSymbolicTraits(CTFontRef font)
{
    return CTFontGetSymbolicTraits(font);
}

CTFontRef CTFontCreateWithFontDescriptorAndOptions(CTFontDescriptorRef descriptor, CGFloat size, const CGAffineTransform *matrix, CTFontOptions options)
{
    return CTFontCreateWithFontDescriptor(descriptor, size, matrix);
}

CTFontDescriptorRef CTFontDescriptorCreateForCSSFamily(CFStringRef family, CFStringRef language)
{
    return NULL;
}

CGFloat CTFontDescriptorGetTextStyleSize(CFStringRef style, CFTypeRef sizeCategory, CTFontTextStylePlatform platform, CGFloat *weight, CGFloat *lineSpacing)
{
    static const struct {
        const char *name;
        float size;
        float weight;
        float lineSpacing;
    } styles[] = {
        { "UICTFontTextStyleBody", 17.0f, 0.0f, 22.0f },
        { "UICTFontTextStyleHeadline", 17.0f, 0.23f, 22.0f },
        { "UICTFontTextStyleSubhead", 15.0f, 0.0f, 20.0f },
        { "UICTFontTextStyleFootnote", 13.0f, 0.0f, 19.0f },
        { "UICTFontTextStyleCaption1", 12.0f, 0.0f, 16.0f },
        { "UICTFontTextStyleCaption2", 11.0f, 0.0f, 13.0f },
        { "UICTFontTextStyleTitle0", 28.0f, 0.0f, 34.0f },
        { "UICTFontTextStyleTitle1", 28.0f, 0.0f, 34.0f },
        { "UICTFontTextStyleTitle2", 22.0f, 0.0f, 28.0f },
        { "UICTFontTextStyleTitle3", 20.0f, 0.0f, 25.0f },
        { "UICTFontTextStyleTitle4", 17.0f, 0.0f, 22.0f },
        { "UICTFontTextStyleShortBody", 17.0f, 0.0f, 21.0f },
        { "UICTFontTextStyleShortHeadline", 17.0f, 0.23f, 21.0f },
        { "UICTFontTextStyleShortSubhead", 15.0f, 0.0f, 19.0f },
        { "UICTFontTextStyleShortFootnote", 13.0f, 0.0f, 17.0f },
        { "UICTFontTextStyleShortCaption1", 12.0f, 0.0f, 15.0f },
        { "UICTFontTextStyleTallBody", 17.0f, 0.0f, 24.0f },
    };
    if (style) {
        for (size_t index = 0; index < sizeof(styles) / sizeof(styles[0]); index++) {
            CFStringRef candidate = CFStringCreateWithCString(kCFAllocatorDefault, styles[index].name, kCFStringEncodingUTF8);
            if (!candidate)
                continue;
            bool equal = CFEqual(style, candidate) != 0;
            CFRelease(candidate);
            if (equal) {
                if (weight)
                    *weight = styles[index].weight;
                if (lineSpacing)
                    *lineSpacing = styles[index].lineSpacing;
                return styles[index].size;
            }
        }
    }
    if (weight)
        *weight = 0.0f;
    if (lineSpacing)
        *lineSpacing = 22.0f;
    return 17.0f;
}

CTFontDescriptorRef CTFontDescriptorCreateWithTextStyleAndAttributes(CFStringRef style, CFStringRef sizeCategory, CFDictionaryRef attributes)
{
    CTFontDescriptorRef descriptor = CTFontDescriptorCreateWithTextStyle(style, sizeCategory, NULL);
    if (!descriptor)
        return NULL;
    if (!attributes || CFDictionaryGetCount(attributes) == 0)
        return descriptor;
    CTFontDescriptorRef result = CTFontDescriptorCreateCopyWithAttributes(descriptor, attributes);
    CFRelease(descriptor);
    return result;
}

/* font data handling keeps duplicate postscript names from colliding on ios 6 */
static unsigned wk26_fontdata_serial;

static uint16_t wk26_read_be16(const uint8_t *bytes)
{
    return (uint16_t)((bytes[0] << 8) | bytes[1]);
}

static uint32_t wk26_read_be32(const uint8_t *bytes)
{
    return ((uint32_t)bytes[0] << 24) | ((uint32_t)bytes[1] << 16) | ((uint32_t)bytes[2] << 8) | bytes[3];
}

static bool wk26_rewrite_postscript_names(CFMutableDataRef data)
{
    UInt8 *bytes = CFDataGetMutableBytePtr(data);
    CFIndex length = CFDataGetLength(data);
    if (!bytes || length < 12)
        return false;
    uint32_t tag = wk26_read_be32(bytes);
    if (tag != 0x00010000 && tag != 0x74727565 && tag != 0x4F54544F && tag != 0x74746366)
        return false;
    uint32_t offsetBase = 0;
    if (tag == 0x74746366) {
        if (length < 16)
            return false;
        offsetBase = wk26_read_be32(bytes + 12);
    }
    if (offsetBase + 12 > (uint32_t)length)
        return false;
    uint16_t tableCount = wk26_read_be16(bytes + offsetBase + 4);
    if (!tableCount)
        return false;
    bool rewritten = false;
    bool haveUnique = false;
    char unique[32] = { 0 };
    size_t uniqueLength = 0;
    for (uint16_t tableIndex = 0; tableIndex < tableCount; tableIndex++) {
        uint32_t recordOffset = offsetBase + 12 + (uint32_t)tableIndex * 16;
        if (recordOffset + 16 > (uint32_t)length)
            break;
        if (wk26_read_be32(bytes + recordOffset) != 0x6E616D65)
            continue;
        uint32_t nameOffset = wk26_read_be32(bytes + recordOffset + 8);
        uint32_t nameLength = wk26_read_be32(bytes + recordOffset + 12);
        if (!nameOffset || nameOffset + 6 > (uint32_t)length)
            continue;
        if (nameOffset + nameLength > (uint32_t)length)
            nameLength = (uint32_t)length - nameOffset;
        uint16_t recordCount = wk26_read_be16(bytes + nameOffset + 2);
        uint16_t stringOffset = wk26_read_be16(bytes + nameOffset + 4);
        uint32_t stringsStart = nameOffset + stringOffset;
        for (uint16_t recordIndex = 0; recordIndex < recordCount; recordIndex++) {
            uint32_t offset = nameOffset + 6 + (uint32_t)recordIndex * 12;
            if (offset + 12 > (uint32_t)length || offset + 12 > nameOffset + nameLength)
                break;
            uint16_t platform = wk26_read_be16(bytes + offset);
            uint16_t nameID = wk26_read_be16(bytes + offset + 6);
            uint16_t nameSize = wk26_read_be16(bytes + offset + 8);
            uint16_t nameStringOffset = wk26_read_be16(bytes + offset + 10);
            if (nameID != 6)
                continue;
            uint32_t destination = stringsStart + nameStringOffset;
            if (destination + nameSize > (uint32_t)length || nameSize == 0)
                continue;
            bool utf16 = platform == 3 || platform == 0;
            size_t characterCount = utf16 ? nameSize / 2 : nameSize;
            if (characterCount < 4)
                continue;
            if (!haveUnique) {
                snprintf(unique, sizeof(unique), "WK26%x", ++wk26_fontdata_serial);
                uniqueLength = strlen(unique);
                haveUnique = true;
            }
            for (size_t index = 0; index < characterCount; index++) {
                char replacement = index < uniqueLength ? unique[index] : (char)('A' + (index % 26));
                if (utf16) {
                    bytes[destination + index * 2] = 0;
                    bytes[destination + index * 2 + 1] = (UInt8)replacement;
                } else {
                    bytes[destination + index] = (UInt8)replacement;
                }
            }
            rewritten = true;
        }
    }
    return rewritten;
}

static CTFontDescriptorRef wk26_font_descriptor_from_data(CFDataRef data)
{
    if (!data || CFDataGetLength(data) < 12)
        return NULL;
    const UInt8 *bytes = CFDataGetBytePtr(data);
    if (!bytes)
        return NULL;
    uint32_t tag = wk26_read_be32(bytes);
    if (tag != 0x00010000 && tag != 0x74727565 && tag != 0x4F54544F && tag != 0x74746366)
        return NULL;
    CFMutableDataRef rewritten = CFDataCreateMutableCopy(kCFAllocatorDefault, 0, data);
    CFDataRef fontData = data;
    if (rewritten) {
        if (wk26_rewrite_postscript_names(rewritten))
            fontData = rewritten;
        else {
            CFRelease(rewritten);
            rewritten = NULL;
        }
    }
    CGDataProviderRef provider = CGDataProviderCreateWithCFData(fontData);
    if (provider) {
        CGFontRef font = CGFontCreateWithDataProvider(provider);
        CGDataProviderRelease(provider);
        if (font) {
            CFStringRef name = CGFontCopyPostScriptName(font);
            if (name) {
                CFErrorRef error = NULL;
                bool registered = CTFontManagerRegisterGraphicsFont(font, &error);
                CFIndex errorCode = error ? CFErrorGetCode(error) : 0;
                if (error)
                    CFRelease(error);
                CGFontRelease(font);
                if (registered || errorCode == 105) {
                    if (rewritten)
                        CFRelease(rewritten);
                    CTFontDescriptorRef descriptor = CTFontDescriptorCreateWithNameAndSize(name, 0.0f);
                    CFRelease(name);
                    return descriptor;
                }
                CFRelease(name);
                if (rewritten)
                    CFRelease(rewritten);
                return NULL;
            }
            CGFontRelease(font);
        }
    }
    if (rewritten)
        CFRelease(rewritten);
    return NULL;
}

CTFontDescriptorRef CTFontManagerCreateFontDescriptorFromData(CFDataRef data)
{
    return wk26_font_descriptor_from_data(data);
}

CFArrayRef CTFontManagerCreateFontDescriptorsFromURL(CFURLRef fileURL)
{
    if (!fileURL)
        return NULL;
    CFDataRef resourceData = NULL;
    SInt32 errorCode = 0;
    Boolean ok = CFURLCreateDataAndPropertiesFromResource(kCFAllocatorDefault, fileURL, &resourceData, NULL, NULL, &errorCode);
    if (!ok || !resourceData)
        return NULL;
    CFArrayRef result = CTFontManagerCreateFontDescriptorsFromData(resourceData);
    CFRelease(resourceData);
    return result;
}

CFArrayRef FPFontCreateFontsFromData(CFDataRef data)
{
    if (!data || CFDataGetLength(data) < 12)
        return NULL;
    const UInt8 *bytes = CFDataGetBytePtr(data);
    if (!bytes)
        return NULL;
    uint32_t tag = wk26_read_be32(bytes);
    if (tag != 0x00010000 && tag != 0x74727565 && tag != 0x4F54544F && tag != 0x74746366)
        return NULL;
    CGDataProviderRef provider = CGDataProviderCreateWithCFData(data);
    if (!provider)
        return NULL;
    CGFontRef font = CGFontCreateWithDataProvider(provider);
    CGDataProviderRelease(provider);
    if (!font)
        return NULL;
    CGFontRelease(font);
    return CFArrayCreate(kCFAllocatorDefault, (const void **)&data, 1, &kCFTypeArrayCallBacks);
}

CFStringRef FPFontCopyPostScriptName(FPFontRef font)
{
    if (!font)
        return NULL;
    CTFontDescriptorRef descriptor = wk26_font_descriptor_from_data((CFDataRef)font);
    if (!descriptor)
        return CFStringCreateCopy(kCFAllocatorDefault, CFSTR(""));
    CFStringRef name = (CFStringRef)CTFontDescriptorCopyAttribute(descriptor, kCTFontNameAttribute);
    CFRelease(descriptor);
    if (!name)
        return CFStringCreateCopy(kCFAllocatorDefault, CFSTR(""));
    return name;
}

CFDataRef FPFontCopySFNTData(FPFontRef font)
{
    return font ? CFRetain((CFDataRef)font) : NULL;
}

CGColorRef CGColorCreateCopyByMatchingToColorSpace(CGColorSpaceRef space, CGColorRenderingIntent intent, CGColorRef color, CFDictionaryRef options)
{
    return color ? CGColorRetain(color) : NULL;
}

CGColorSpaceRef CGColorSpaceCreateCopyWithStandardRange(CGColorSpaceRef space)
{
    return NULL;
}

CGColorSpaceRef CGColorSpaceCreateExtended(CGColorSpaceRef space)
{
    return NULL;
}

bool CGColorSpaceUsesExtendedRange(CGColorSpaceRef space)
{
    return false;
}

void CGContextDrawConicGradient(CGContextRef context, CGGradientRef gradient, CGPoint center, CGFloat angle)
{
}

CGShadingRef CGShadingCreateConic(CGColorSpaceRef space, CGPoint center, CGFloat angle, CGFunctionRef function)
{
    return NULL;
}

CGStyleRef CGStyleCreateColorMatrix(const void *style)
{
    return NULL;
}

CGStyleRef CGStyleCreateGaussianBlur(const void *style)
{
    return NULL;
}

OSStatus CGImageSourceSetAllowableTypes(CFArrayRef allowableTypes)
{
    return noErr;
}

void CGContextDrawPDFPageWithAnnotations(CGContextRef context, CGPDFPageRef page)
{
    if (context && page)
        CGContextDrawPDFPage(context, page);
}

CGImageRef CGIOSurfaceContextCreateImageReference(CGContextRef context)
{
    return context ? CGIOSurfaceContextCreateImage(context) : NULL;
}

void CGContextDrawPathDirect(CGContextRef context, CGPathDrawingMode mode, CGPathRef path)
{
    if (!context || !path)
        return;
    CGContextAddPath(context, path);
    CGContextDrawPath(context, mode);
}

CGGradientRef CGGradientCreateWithColorComponentsAndOptions(CGColorSpaceRef space, const CGFloat *components, const CGFloat *locations, size_t count, CFDictionaryRef options)
{
    return CGGradientCreateWithColorComponents(space, components, locations, count);
}

void CGPathAddUnevenCornersRoundedRect(CGMutablePathRef path, const CGAffineTransform *transform, CGRect rect, const CGSize corners[4])
{
    if (!path || !corners)
        return;
    if (corners[0].width == corners[3].width && corners[0].height == corners[3].height
        && corners[1].width == corners[0].width && corners[1].height == corners[0].height
        && corners[2].width == corners[0].width && corners[2].height == corners[0].height) {
        CGPathAddRoundedRect(path, transform, rect, corners[0].width, corners[0].height);
        return;
    }
    CGFloat minX = CGRectGetMinX(rect);
    CGFloat maxX = CGRectGetMaxX(rect);
    CGFloat minY = CGRectGetMinY(rect);
    CGFloat maxY = CGRectGetMaxY(rect);
    CGFloat width = CGRectGetWidth(rect);
    CGFloat height = CGRectGetHeight(rect);
    CGSize bottomLeft = corners[0];
    CGSize bottomRight = corners[1];
    CGSize topRight = corners[2];
    CGSize topLeft = corners[3];
    if (topRight.width + topLeft.width > width) {
        CGFloat scale = width / (topRight.width + topLeft.width);
        topRight.width *= scale;
        topLeft.width *= scale;
    }
    if (bottomLeft.width + bottomRight.width > width) {
        CGFloat scale = width / (bottomLeft.width + bottomRight.width);
        bottomRight.width *= scale;
        bottomLeft.width *= scale;
    }
    if (topLeft.height + bottomLeft.height > height) {
        CGFloat scale = height / (topLeft.height + bottomLeft.height);
        topLeft.height *= scale;
        bottomLeft.height *= scale;
    }
    if (topRight.height + bottomRight.height > height) {
        CGFloat scale = height / (topRight.height + bottomRight.height);
        topRight.height *= scale;
        bottomRight.height *= scale;
    }
    CGPathMoveToPoint(path, transform, minX + topLeft.width, minY);
    CGPathAddLineToPoint(path, transform, maxX - topRight.width, minY);
    CGPathAddArcToPoint(path, transform, maxX, minY, maxX, minY + topRight.height, MIN(topRight.width, topRight.height));
    CGPathAddLineToPoint(path, transform, maxX, maxY - bottomRight.height);
    CGPathAddArcToPoint(path, transform, maxX, maxY, maxX - bottomRight.width, maxY, MIN(bottomRight.width, bottomRight.height));
    CGPathAddLineToPoint(path, transform, minX + bottomLeft.width, maxY);
    CGPathAddArcToPoint(path, transform, minX, maxY, minX, maxY - bottomLeft.height, MIN(bottomLeft.width, bottomLeft.height));
    CGPathAddLineToPoint(path, transform, minX, minY + topLeft.height);
    CGPathAddArcToPoint(path, transform, minX, minY, minX + topLeft.width, minY, MIN(topLeft.width, topLeft.height));
    CGPathCloseSubpath(path);
}

int glMapBufferRange(GLenum target, GLintptr offset, GLsizeiptr length, GLbitfield access)
{
    return (int)glMapBufferRangeEXT(target, offset, length, access);
}

void glTexStorage2D(GLenum target, GLsizei levels, GLenum internalformat, GLsizei width, GLsizei height)
{
    glTexStorage2DEXT(target, levels, internalformat, width, height);
}

void glTexStorage3D(GLenum target, GLsizei levels, GLenum internalformat, GLsizei width, GLsizei height, GLsizei depth)
{
    glEnable(0);
}

void glCopyBufferSubData(GLenum readTarget, GLenum writeTarget, GLintptr readOffset, GLintptr writeOffset, GLsizeiptr size)
{
    glEnable(0);
}

void glDrawArraysInstancedEXT(GLenum mode, GLint first, GLsizei count, GLsizei instanceCount)
{
}

void glDrawElementsInstancedEXT(GLenum mode, GLsizei count, GLenum type, const void *indices, GLsizei instanceCount)
{
}

void glVertexAttribDivisorEXT(GLuint index, GLuint divisor)
{
}

void glGetActiveUniformsiv(GLuint program, GLsizei uniformCount, const GLuint *uniformIndices, GLenum pname, GLint *params)
{
    if (uniformCount >= 1 && params)
        memset(params, 0, (size_t)uniformCount * sizeof(GLint));
}

void glGetInternalformativ(GLenum target, GLenum internalformat, GLenum pname, GLsizei bufSize, GLint *params)
{
    if (bufSize >= 1 && params)
        memset(params, 0, (size_t)bufSize * sizeof(GLint));
}

void glRenderbufferStorageMultisample(GLenum target, GLsizei samples, GLenum internalformat, GLsizei width, GLsizei height)
{
    glRenderbufferStorageMultisampleAPPLE(target, samples, internalformat, width, height);
}

vImageConverterRef vImageConverter_CreateWithCGImageFormat(const vImage_CGImageFormat *srcFormat, const vImage_CGImageFormat *destFormat, const CGFloat *backgroundColor, vImage_Flags flags, vImage_Error *error)
{
    if (!srcFormat || !destFormat) {
        if (error)
            *error = kvImageNullPointerArgument;
        return NULL;
    }
    if (srcFormat->bitsPerComponent == 8 && destFormat->bitsPerComponent == 8 && srcFormat->bitsPerPixel == 32 && destFormat->bitsPerPixel == 32) {
        uint32_t values[4] = { srcFormat->bitmapInfo, destFormat->bitmapInfo, 32, 32 };
        CFDataRef result = CFDataCreate(kCFAllocatorDefault, (const UInt8 *)values, 16);
        if (error)
            *error = result ? kvImageNoError : -21771;
        return (vImageConverterRef)result;
    }
    if (error)
        *error = kvImageInvalidParameter;
    return NULL;
}

vImage_Error vImageConvert_AnyToAny(const vImageConverterRef converter, const vImage_Buffer *srcs, const vImage_Buffer *dests, void *tempBuffer, vImage_Flags flags)
{
    if (!converter || !srcs || !dests)
        return kvImageNullPointerArgument;
    if (CFGetTypeID((CFTypeRef)converter) != CFDataGetTypeID() || CFDataGetLength((CFDataRef)converter) != 16)
        return kvImageInvalidParameter;
    const uint8_t *info = CFDataGetBytePtr((CFDataRef)converter);
    uint32_t srcBitmap = *(const uint32_t *)info;
    uint32_t destBitmap = *(const uint32_t *)(info + 4);
    uint8_t srcAlpha = (uint8_t)(srcBitmap & 0x1F);
    uint8_t destAlpha = (uint8_t)(destBitmap & 0x1F);
    bool srcAlphaPresent = ((srcBitmap & 0x7000) == 0x2000) && ((0x54 >> srcAlpha) & 1);
    bool destAlphaPresent = ((destBitmap & 0x7000) == 0x2000) && ((0x54 >> destAlpha) & 1);
    vImage_Buffer dest = *dests;
    if (srcAlphaPresent != destAlphaPresent) {
        vImage_Buffer source = *srcs;
        uint32_t map = 50331906;
        vImage_Error error = vImagePermuteChannels_ARGB8888(&source, &dest, (const uint8_t *)&map, flags);
        if (error)
            return error;
    } else if (srcs->data != dests->data) {
        vImagePixelCount height = MIN(srcs->height, dests->height);
        vImagePixelCount width = MIN(srcs->width, dests->width);
        size_t rowBytes = width * 4;
        for (vImagePixelCount row = 0; row < height; row++)
            memcpy((uint8_t *)dest.data + row * dest.rowBytes, (const uint8_t *)srcs->data + row * srcs->rowBytes, rowBytes);
    }
    bool srcPremultiplied = srcAlpha == 1 || srcAlpha == 2;
    bool destPremultiplied = destAlpha == 1 || destAlpha == 2;
    if (srcPremultiplied != destPremultiplied) {
        if (destPremultiplied)
            return vImagePremultiplyData_RGBA8888(&dest, &dest, flags);
        return vImageUnpremultiplyData_RGBA8888(&dest, &dest, flags);
    }
    return kvImageNoError;
}

vImage_Error vImageCopyBuffer(const vImage_Buffer *src, const vImage_Buffer *dest, size_t pixelSize, vImage_Flags flags)
{
    if (!src || !dest)
        return kvImageNullPointerArgument;
    if (!src->data || !dest->data)
        return kvImageNullPointerArgument;
    if (!pixelSize)
        return kvImageInvalidParameter;
    if (src->width != dest->width || src->height != dest->height)
        return kvImageBufferSizeMismatch;
    size_t bytesPerRow = (size_t)src->width * pixelSize;
    if (bytesPerRow > src->rowBytes || bytesPerRow > dest->rowBytes)
        return kvImageBufferSizeMismatch;
    for (vImagePixelCount row = 0; row < src->height; row++)
        memcpy((uint8_t *)dest->data + row * dest->rowBytes, (const uint8_t *)src->data + row * src->rowBytes, bytesPerRow);
    return kvImageNoError;
}

void vDSP_vaddi(const int *A, vDSP_Stride iA, const int *B, vDSP_Stride iB, int *C, vDSP_Stride iC, vDSP_Length N)
{
    if (!A || !B || !C || N == 0)
        return;
    for (vDSP_Length index = 0; index < N; index++)
        C[index * iC] = A[index * iA] + B[index * iB];
}
