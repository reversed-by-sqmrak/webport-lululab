#import "wk26_stubs.h"
#include <math.h>
#include <float.h>

static bool wk26_wordRoundingAllowed;
static bool wk26_wordRoundingEnabled;
static bool wk26_ascentRoundingEnabled;

static void *wk26_GSFontGetAscent;
static void *wk26_GSFontGetDescent;
static void *wk26_GSFontGetLineSpacing;
static void *wk26_GSFontGetCTFont;
static void *wk26_TextRunAllowsRoundingHacks;
static void *wk26_WKGetCurrentGraphicsContext;
static void *wk26_UIGraphicsGetCurrentContext;

static void wk26_wsd_softlink(void) __attribute__((constructor));
static void wk26_wsd_softlink(void)
{
    wk26_GSFontGetAscent = dlsym(RTLD_DEFAULT, "GSFontGetAscent");
    wk26_GSFontGetDescent = dlsym(RTLD_DEFAULT, "GSFontGetDescent");
    wk26_GSFontGetLineSpacing = dlsym(RTLD_DEFAULT, "GSFontGetLineSpacing");
    wk26_GSFontGetCTFont = dlsym(RTLD_DEFAULT, "GSFontGetCTFont");
    wk26_TextRunAllowsRoundingHacks = dlsym(RTLD_DEFAULT, "__ZN7WebCore7TextRun19allowsRoundingHacksEv");
    wk26_WKGetCurrentGraphicsContext = dlsym(RTLD_DEFAULT, "WKGetCurrentGraphicsContext");
    wk26_UIGraphicsGetCurrentContext = dlsym(RTLD_DEFAULT, "UIGraphicsGetCurrentContext");
}

static CTFontRef wk26_ctfont_from_font(id font)
{
    if (!font)
        return NULL;
    if (CFGetTypeID((CFTypeRef)font) == CTFontGetTypeID())
        return (CTFontRef)CFRetain((CFTypeRef)font);
    if (wk26_GSFontGetCTFont) {
        CTFontRef ctfont = ((CTFontRef (*)(id))wk26_GSFontGetCTFont)(font);
        if (ctfont)
            return (CTFontRef)CFRetain(ctfont);
    }
    return CTFontCreateUIFontForLanguage(kCTFontUIFontSystem, 12.0f, NULL);
}

static float wk26_font_ascent(id font, CTFontRef ctfont)
{
    if (wk26_GSFontGetAscent)
        return ((float (*)(id))wk26_GSFontGetAscent)(font);
    return (float)CTFontGetAscent(ctfont);
}

static float wk26_font_descent(id font, CTFontRef ctfont)
{
    if (wk26_GSFontGetDescent)
        return ((float (*)(id))wk26_GSFontGetDescent)(font);
    return (float)CTFontGetDescent(ctfont);
}

static float wk26_line_spacing_for_font(id font)
{
    if (wk26_GSFontGetLineSpacing)
        return ((float (*)(id))wk26_GSFontGetLineSpacing)(font);
    CTFontRef ctfont = wk26_ctfont_from_font(font);
    if (!ctfont)
        return 0.0f;
    float result = ceilf((float)(CTFontGetAscent(ctfont) + CTFontGetDescent(ctfont) + CTFontGetLeading(ctfont)));
    CFRelease(ctfont);
    return result;
}

static int wk26_rounding_hacks(void)
{
    if (!wk26_wordRoundingAllowed)
        return 0;
    if (!wk26_wordRoundingEnabled)
        return 0;
    if (!wk26_TextRunAllowsRoundingHacks)
        return 0;
    return ((int (*)(void))wk26_TextRunAllowsRoundingHacks)();
}

static CFDictionaryRef wk26_attrs(CTFontRef font, float letterSpacing)
{
    CFNumberRef kern = NULL;
    CFDictionaryRef result;
    if (letterSpacing == 0.0f) {
        const void *keys[2] = { kCTFontAttributeName, kCTForegroundColorFromContextAttributeName };
        const void *values[2] = { font, kCFBooleanTrue };
        return CFDictionaryCreate(NULL, keys, values, 2, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    }
    kern = CFNumberCreate(NULL, kCFNumberFloat32Type, &letterSpacing);
    const void *keys[3] = { kCTFontAttributeName, kCTForegroundColorFromContextAttributeName, kCTKernAttributeName };
    const void *values[3] = { font, kCFBooleanTrue, kern };
    result = CFDictionaryCreate(NULL, keys, values, 3, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    if (kern)
        CFRelease(kern);
    return result;
}

static float wk26_run_width(const UniChar *characters, CFIndex length, CTFontRef font, float letterSpacing, int rounding)
{
    if (!characters || length < 1 || !font)
        return 0.0f;
    UniChar stackChars[256];
    CGGlyph stackGlyphs[256];
    CGSize stackAdvances[256];
    UniChar *input = stackChars;
    CGGlyph *glyphs = stackGlyphs;
    CGSize *advances = stackAdvances;
    if (length > 256) {
        input = malloc((size_t)length * sizeof(UniChar));
        glyphs = malloc((size_t)length * sizeof(CGGlyph));
        advances = malloc((size_t)length * sizeof(CGSize));
        if (!input || !glyphs || !advances) {
            free(input);
            free(glyphs);
            free(advances);
            return 0.0f;
        }
    }
    for (CFIndex index = 0; index < length; index++) {
        UniChar character = characters[index];
        if ((character >= 9 && character <= 10) || character == 32 || character == 160)
            character = ' ';
        input[index] = character;
    }
    bool allGlyphs = CTFontGetGlyphsForCharacters(font, input, glyphs, length);
    float result = 0.0f;
    if (allGlyphs) {
        CTFontGetAdvancesForGlyphs(font, kCTFontOrientationHorizontal, glyphs, advances, length);
        if (!rounding) {
            for (CFIndex index = 0; index < length; index++) {
                float width = (float)advances[index].width;
                if (width != 0.0f)
                    width += letterSpacing;
                result += width;
            }
        } else {
            float word = 0.0f;
            for (CFIndex index = 0; index < length; index++) {
                float width = (float)advances[index].width;
                if (width != 0.0f)
                    width += letterSpacing;
                if (input[index] == ' ') {
                    result += ceilf(word);
                    word = 0.0f;
                    result += ceilf(width);
                } else {
                    word += width;
                    bool endOfWord = (index + 1 == length) || input[index + 1] == ' ';
                    if (endOfWord) {
                        result += ceilf(word);
                        word = 0.0f;
                    }
                }
            }
            result += ceilf(word);
        }
    } else {
        CFStringRef string = CFStringCreateWithCharacters(NULL, characters, length);
        if (string) {
            CFDictionaryRef attributes = wk26_attrs(font, letterSpacing);
            if (attributes) {
                CFAttributedStringRef attributed = CFAttributedStringCreate(NULL, string, attributes);
                CFRelease(attributes);
                if (attributed) {
                    CTLineRef line = CTLineCreateWithAttributedString(attributed);
                    CFRelease(attributed);
                    if (line) {
                        result = (float)CTLineGetTypographicBounds(line, NULL, NULL, NULL);
                        CFRelease(line);
                    }
                }
            }
            CFRelease(string);
        }
    }
    if (input != stackChars) {
        free(input);
        free(glyphs);
        free(advances);
    }
    return result;
}


static CFIndex wk26_right_truncate(CFStringRef string, CFIndex length, CFIndex maxLength, UniChar *buffer, int includeEllipsis)
{
    CFIndex stringLength = CFStringGetLength(string);
    CFIndex location;
    if (maxLength < 1) {
        location = 0;
    } else {
        location = stringLength;
        if (stringLength > maxLength) {
            CFRange range = CFStringGetRangeOfComposedCharactersAtIndex(string, maxLength);
            location = range.location;
        }
        if (location >= 1)
            CFStringGetCharacters(string, CFRangeMake(0, location), buffer);
    }
    if (includeEllipsis)
        buffer[location++] = 0x2026;
    return location;
}

static CFIndex wk26_left_truncate(CFStringRef string, CFIndex length, CFIndex maxLength, UniChar *buffer, int includeEllipsis)
{
    CFIndex stringLength = CFStringGetLength(string);
    CFIndex keep = stringLength - maxLength;
    if (stringLength > keep) {
        CFRange range = CFStringGetRangeOfComposedCharactersAtIndex(string, keep & ~(keep >> 31));
        keep = range.location + range.length;
    }
    CFIndex offset = 0;
    if (includeEllipsis)
        buffer[offset++] = 0x2026;
    CFIndex count = stringLength - keep;
    if (count >= 1) {
        CFStringGetCharacters(string, CFRangeMake(keep, count), &buffer[offset]);
        offset += count;
    }
    return offset;
}

static CFIndex wk26_center_truncate(CFStringRef string, CFIndex length, CFIndex maxLength, UniChar *buffer, int includeEllipsis)
{
    CFIndex half = (maxLength + 1) / 2;
    CFIndex leftKeep = half;
    CFIndex rightStart = length - (maxLength - half);
    if (leftKeep > length)
        leftKeep = length;
    CFRange leftRange = CFRangeMake(0, 0);
    if (leftKeep > 1) {
        leftRange = CFStringGetRangeOfComposedCharactersAtIndex(string, leftKeep - 1);
        leftKeep = leftRange.location + leftRange.length;
    }
    CFIndex rightLocation = length;
    if (rightStart < length) {
        CFRange rightRange = CFStringGetRangeOfComposedCharactersAtIndex(string, rightStart);
        rightLocation = rightRange.location;
    }
    CFIndex offset = 0;
    if (leftKeep >= 1) {
        CFStringGetCharacters(string, CFRangeMake(0, leftKeep), buffer);
        offset = leftKeep;
    }
    if (includeEllipsis)
        buffer[offset++] = 0x2026;
    if (rightLocation < length) {
        CFIndex rightLength = length - rightLocation;
        CFStringGetCharacters(string, CFRangeMake(rightLocation, rightLength), &buffer[offset]);
        offset += rightLength;
    }
    return offset;
}

static CFIndex wk26_right_clip_to_word(CFStringRef string, CFIndex length, CFIndex maxLength, UniChar *buffer, int includeEllipsis)
{
    CFIndex stringLength = CFStringGetLength(string);
    CFIndex location = stringLength;
    if (maxLength < 1) {
        location = 0;
    } else if (stringLength > maxLength) {
        CFRange range = CFStringGetRangeOfComposedCharactersAtIndex(string, maxLength);
        location = range.location;
    }
    CFIndex index = location;
    while (index > 0) {
        UniChar character = CFStringGetCharacterAtIndex(string, --index);
        if (character == ' ' || character == 9 || character == 10 || character == 160)
            break;
    }
    if (index > 0)
        location = index;
    if (location >= 1)
        CFStringGetCharacters(string, CFRangeMake(0, location), buffer);
    if (includeEllipsis)
        buffer[location++] = 0x2026;
    return location;
}

static CFStringRef wk26_apply_ellipsis_style(CFStringRef string, int style, float width, CTFontRef font, float letterSpacing, int rounding, float *outWidth, int includeEllipsis)
{
    if (outWidth)
        *outWidth = 0.0f;
    if (!string)
        return NULL;
    if (style <= 0 || style > 6 || width >= FLT_MAX) {
        CFIndex length = CFStringGetLength(string);
        if (length > 0 && outWidth) {
            UniChar *buffer = malloc((size_t)length * sizeof(UniChar));
            if (buffer) {
                CFStringGetCharacters(string, CFRangeMake(0, length), buffer);
                *outWidth = wk26_run_width(buffer, length, font, letterSpacing, rounding);
                free(buffer);
            }
        }
        return (CFStringRef)CFRetain(string);
    }
    CFIndex length = CFStringGetLength(string);
    if (length == 0)
        return (CFStringRef)CFRetain(string);
    CFIndex capacity = length > 2047 ? 2048 : (CFIndex)length;
    UniChar *buffer = malloc((size_t)capacity * sizeof(UniChar));
    if (!buffer)
        return (CFStringRef)CFRetain(string);
    UniChar ellipsis = 0x2026;
    float ellipsisWidth = includeEllipsis ? wk26_run_width(&ellipsis, 1, font, letterSpacing, rounding) : 0.0f;
    CFIndex low = 0;
    CFIndex high = length;
    CFIndex bestLength = 0;
    CFIndex bestCharacters = 0;
    while (low <= high) {
        CFIndex middle = low + (high - low) / 2;
        CFIndex count;
        switch (style) {
        case 1: count = wk26_left_truncate(string, length, middle, buffer, includeEllipsis); break;
        case 2: case 4: case 6: count = wk26_right_truncate(string, length, middle, buffer, includeEllipsis); break;
        case 3: count = wk26_center_truncate(string, length, middle, buffer, includeEllipsis); break;
        case 5: count = wk26_right_clip_to_word(string, length, middle, buffer, includeEllipsis); break;
        default: count = 0; break;
        }
        float measured = wk26_run_width(buffer, count, font, letterSpacing, rounding);
        if (includeEllipsis && count > 0 && buffer[0] == 0x2026)
            (void)ellipsisWidth;
        if (measured <= width + 0.0001f) {
            bestLength = middle;
            bestCharacters = count;
            low = middle + 1;
        } else {
            high = middle - 1;
        }
    }
    CFIndex count;
    switch (style) {
    case 1: count = wk26_left_truncate(string, length, bestLength, buffer, includeEllipsis); break;
    case 2: case 4: case 6: count = wk26_right_truncate(string, length, bestLength, buffer, includeEllipsis); break;
    case 3: count = wk26_center_truncate(string, length, bestLength, buffer, includeEllipsis); break;
    case 5: count = wk26_right_clip_to_word(string, length, bestLength, buffer, includeEllipsis); break;
    default: count = bestCharacters; break;
    }
    if (outWidth)
        *outWidth = wk26_run_width(buffer, count, font, letterSpacing, rounding);
    CFStringRef result = CFStringCreateWithCharacters(NULL, buffer, count);
    free(buffer);
    if (!result)
        result = (CFStringRef)CFRetain(string);
    return result;
}

static void wk26_draw_run(const UniChar *characters, CFIndex length, float x, float y, id font, int drawUnderline)
{
    if (length < 1)
        return;
    CGContextRef context = NULL;
    if (wk26_WKGetCurrentGraphicsContext)
        context = ((CGContextRef (*)(void))wk26_WKGetCurrentGraphicsContext)();
    if (!context && wk26_UIGraphicsGetCurrentContext)
        context = ((CGContextRef (*)(void))wk26_UIGraphicsGetCurrentContext)();
    if (!context)
        return;
    CTFontRef ctfont = wk26_ctfont_from_font(font);
    if (!ctfont)
        return;
    CFStringRef string = CFStringCreateWithCharacters(NULL, characters, length);
    CFDictionaryRef attributes = wk26_attrs(ctfont, 0.0f);
    CFAttributedStringRef attributed = (string && attributes) ? CFAttributedStringCreate(NULL, string, attributes) : NULL;
    CTLineRef line = attributed ? CTLineCreateWithAttributedString(attributed) : NULL;
    if (attributed)
        CFRelease(attributed);
    if (attributes)
        CFRelease(attributes);
    if (string)
        CFRelease(string);
    if (!line) {
        CFRelease(ctfont);
        return;
    }
    CGContextSaveGState(context);
    CGAffineTransform transform = CGAffineTransformMakeScale(1.0f, -1.0f);
    CGContextSetTextMatrix(context, transform);
    CGContextSetTextPosition(context, x, y);
    CTLineDraw(line, context);
    if (drawUnderline) {
        CGFloat width = CTLineGetTypographicBounds(line, NULL, NULL, NULL);
        CGContextSetTextMatrix(context, CGAffineTransformIdentity);
        CGContextFillRect(context, CGRectMake(x, y + 1.0f, width, 1.0f));
    }
    CGContextRestoreGState(context);
    CFRelease(line);
    CFRelease(ctfont);
}

static CGSize wk26_draw_at_point(NSString *self, float x, float y, id font, int ellipsisStyle, float width, float letterSpacing, int measureOnly, int drawUnderline, NSString **renderedOut)
{
    if (!self || !font || [self isEqualToString:@""] || width < 0.0f) {
        if (renderedOut)
            *renderedOut = @"";
        return CGSizeZero;
    }
    CTFontRef ctfont = wk26_ctfont_from_font(font);
    if (!ctfont) {
        if (renderedOut)
            *renderedOut = @"";
        return CGSizeZero;
    }
    int rounding = wk26_rounding_hacks();
    float measuredWidth = 0.0f;
    CFStringRef string = wk26_apply_ellipsis_style((CFStringRef)self, ellipsisStyle, width, ctfont, letterSpacing, rounding, &measuredWidth, 1);
    if (string) {
        if (!measureOnly) {
            CFIndex length = CFStringGetLength(string);
            if (length > 0) {
                UniChar *characters = malloc((size_t)length * sizeof(UniChar));
                if (characters) {
                    CFStringGetCharacters(string, CFRangeMake(0, length), characters);
                    wk26_draw_run(characters, length, x, y, font, drawUnderline);
                    free(characters);
                }
            }
        }
        if (renderedOut) {
            NSString *rendered = [(NSString *)string retain];
            *renderedOut = [rendered autorelease];
        }
        CFRelease(string);
    } else if (renderedOut) {
        *renderedOut = @"";
    }
    float lineSpacing = wk26_line_spacing_for_font(font);
    CFRelease(ctfont);
    return CGSizeMake(ceilf(measuredWidth), ceilf(lineSpacing));
}

static CGSize wk26_draw_in_rect(NSString *self, float x, float y, float width, float height, id font, int ellipsisStyle, int alignment, float letterSpacing, CGRect *truncationRect, int measureOnly, NSString **renderedOut, int drawUnderline)
{
    if (!self || !font || [self isEqualToString:@""] || width < 0.0f || height < 0.0f) {
        if (truncationRect)
            *truncationRect = CGRectZero;
        if (renderedOut)
            *renderedOut = @"";
        return CGSizeZero;
    }
    CTFontRef ctfont = wk26_ctfont_from_font(font);
    if (!ctfont) {
        if (truncationRect)
            *truncationRect = CGRectZero;
        if (renderedOut)
            *renderedOut = @"";
        return CGSizeZero;
    }
    int rounding = wk26_rounding_hacks();
    float lineSpacing = wk26_line_spacing_for_font(font);
    float ascent = wk26_font_ascent(font, ctfont);
    float descent = wk26_font_descent(font, ctfont);
    NSString *normalized = [self stringByReplacingOccurrencesOfString:@"\r\n" withString:@"\n"];
    CFStringRef cfString = (CFStringRef)normalized;
    CFIndex length = CFStringGetLength(cfString);
    CFDictionaryRef attributes = wk26_attrs(ctfont, 0.0f);
    CFAttributedStringRef attributed = attributes ? CFAttributedStringCreate(NULL, cfString, attributes) : NULL;
    if (attributes)
        CFRelease(attributes);
    CTTypesetterRef typesetter = attributed ? CTTypesetterCreateWithAttributedString(attributed) : NULL;
    if (attributed)
        CFRelease(attributed);
    NSMutableString *rendered = renderedOut ? [NSMutableString string] : nil;
    float maxWidth = 0.0f;
    float baseline = y + ascent;
    float lastWidth = 0.0f;
    bool truncated = false;
    CFIndex location = 0;
    while (location < length) {
        CFIndex lineEnd = location;
        while (lineEnd < length && CFStringGetCharacterAtIndex(cfString, lineEnd) != '\n')
            lineEnd++;
        CFIndex lineLength = 0;
        if (lineEnd == location) {
            lineLength = 0;
        } else if (typesetter) {
            CFIndex suggested = CTTypesetterSuggestLineBreak(typesetter, location, width);
            if (suggested <= 1)
                suggested = 1;
            if (suggested > lineEnd - location)
                suggested = lineEnd - location;
            lineLength = suggested;
        } else {
            lineLength = lineEnd - location;
        }
        bool needsEllipsis = (lineLength < lineEnd - location) && (location + lineLength < length);
        if (!needsEllipsis && (baseline - y) + lineSpacing > height && (location + lineLength < length))
            needsEllipsis = true;
        CFStringRef lineString = NULL;
        if (needsEllipsis) {
            CFStringRef remainder = CFStringCreateWithSubstring(NULL, cfString, CFRangeMake(location, length - location));
            float measured = 0.0f;
            lineString = wk26_apply_ellipsis_style(remainder, ellipsisStyle, width, ctfont, letterSpacing, rounding, &measured, 1);
            if (remainder)
                CFRelease(remainder);
            lastWidth = measured;
            truncated = true;
        } else {
            lineString = CFStringCreateWithSubstring(NULL, cfString, CFRangeMake(location, lineLength));
            float measured = 0.0f;
            CFStringRef measuredString = wk26_apply_ellipsis_style(lineString, 0, FLT_MAX, ctfont, letterSpacing, rounding, &measured, 1);
            if (measuredString)
                CFRelease(measuredString);
            lastWidth = measured;
        }
        CFIndex lineStringLength = lineString ? CFStringGetLength(lineString) : 0;
        float lineX = x;
        if (alignment == 1)
            lineX = x + (width - lastWidth) * 0.5f;
        else if (alignment == 2)
            lineX = x + (width - lastWidth);
        if (!measureOnly && lineStringLength > 0) {
            UniChar *characters = malloc((size_t)lineStringLength * sizeof(UniChar));
            if (characters) {
                CFStringGetCharacters(lineString, CFRangeMake(0, lineStringLength), characters);
                wk26_draw_run(characters, lineStringLength, lineX, baseline, font, drawUnderline);
                free(characters);
            }
        }
        if (rendered && lineString) {
            if ([rendered length] != 0)
                [rendered appendString:@"\n"];
            [rendered appendString:(NSString *)lineString];
        }
        if (lastWidth > maxWidth)
            maxWidth = lastWidth;
        if (lineString)
            CFRelease(lineString);
        baseline += lineSpacing;
        if (needsEllipsis || truncated)
            break;
        location += lineLength;
        if (location < length && CFStringGetCharacterAtIndex(cfString, location) == '\n')
            location++;
    }
    float contentHeight = length == 0 ? 0.0f : (baseline - y) - ascent;
    if (!measureOnly && contentHeight > height)
        contentHeight = height;
    if (truncationRect) {
        truncationRect->origin.x = x;
        truncationRect->origin.y = y;
        truncationRect->size.width = lastWidth;
        truncationRect->size.height = ascent + descent;
    }
    if (renderedOut)
        *renderedOut = rendered ? rendered : @"";
    if (typesetter)
        CFRelease(typesetter);
    CFRelease(ctfont);
    return CGSizeMake(ceilf(maxWidth), ceilf(contentHeight));
}

static CGSize wk26_size_with_font(NSString *self, id font, int ellipsisStyle, NSRange *resultRange, float width, float letterSpacing)
{
    if (!self || !font || width < 0.0f || [self isEqualToString:@""]) {
        if (resultRange) {
            resultRange->location = 0;
            resultRange->length = 0;
        }
        return CGSizeZero;
    }
    CTFontRef ctfont = wk26_ctfont_from_font(font);
    if (!ctfont) {
        if (resultRange) {
            resultRange->location = 0;
            resultRange->length = 0;
        }
        return CGSizeZero;
    }
    int rounding = wk26_rounding_hacks();
    int includeEllipsis = resultRange ? 0 : 1;
    float measuredWidth = 0.0f;
    CFStringRef fitted = wk26_apply_ellipsis_style((CFStringRef)self, ellipsisStyle, width, ctfont, letterSpacing, rounding, &measuredWidth, includeEllipsis);
    if (resultRange) {
        resultRange->location = 0;
        resultRange->length = fitted ? CFStringGetLength(fitted) : 0;
    }
    if (fitted)
        CFRelease(fitted);
    float lineSpacing = wk26_line_spacing_for_font(font);
    CFRelease(ctfont);
    return CGSizeMake(ceilf(measuredWidth), ceilf(lineSpacing));
}

@interface NSString (WebStringDrawing)
+ (char)_web_wordRoundingAllowed;
+ (void)_web_setWordRoundingAllowed:(char)allowed;
+ (char)_web_wordRoundingEnabled;
+ (void)_web_setWordRoundingEnabled:(char)enabled;
+ (char)_web_ascentRoundingEnabled;
+ (void)_web_setAscentRoundingEnabled:(char)enabled;
- (CGSize)_web_sizeWithFont:(id)font;
- (CGSize)_web_sizeWithFont:(id)font forWidth:(float)width ellipsis:(int)ellipsis;
- (CGSize)_web_sizeWithFont:(id)font forWidth:(float)width ellipsis:(int)ellipsis letterSpacing:(float)letterSpacing;
- (CGSize)_web_sizeWithFont:(id)font forWidth:(float)width ellipsis:(int)ellipsis letterSpacing:(float)letterSpacing resultRange:(NSRange *)resultRange;
- (CGSize)_web_sizeInRect:(CGRect)rect withFont:(id)font ellipsis:(int)ellipsis;
- (CGSize)_web_sizeInRect:(CGRect)rect withFont:(id)font ellipsis:(int)ellipsis lineSpacing:(int)lineSpacing;
- (CGSize)_web_drawAtPoint:(CGPoint)point withFont:(id)font;
- (CGSize)_web_drawAtPoint:(CGPoint)point forWidth:(float)width withFont:(id)font ellipsis:(int)ellipsis;
- (CGSize)_web_drawAtPoint:(CGPoint)point forWidth:(float)width withFont:(id)font ellipsis:(int)ellipsis letterSpacing:(float)letterSpacing;
- (CGSize)_web_drawAtPoint:(CGPoint)point forWidth:(float)width withFont:(id)font ellipsis:(int)ellipsis letterSpacing:(float)letterSpacing includeEmoji:(char)includeEmoji;
- (CGSize)_web_drawInRect:(CGRect)rect withFont:(id)font ellipsis:(int)ellipsis alignment:(int)alignment;
- (CGSize)_web_drawInRect:(CGRect)rect withFont:(id)font ellipsis:(int)ellipsis alignment:(int)alignment lineSpacing:(int)lineSpacing;
- (CGSize)_web_drawInRect:(CGRect)rect withFont:(id)font ellipsis:(int)ellipsis alignment:(int)alignment lineSpacing:(int)lineSpacing includeEmoji:(char)includeEmoji truncationRect:(CGRect *)truncationRect;
- (CGSize)_web_drawInRect:(CGRect)rect withFont:(id)font ellipsis:(int)ellipsis alignment:(int)alignment lineSpacing:(int)lineSpacing includeEmoji:(char)includeEmoji truncationRect:(CGRect *)truncationRect measureOnly:(char)measureOnly;
- (CGSize)_web_sizeForWidth:(float)width withAttributes:(id)attributes;
- (CGSize)_web_drawAtPoint:(CGPoint)point forWidth:(float)width withAttributes:(id)attributes;
- (CGSize)_web_sizeInRect:(CGRect)rect withAttributes:(id)attributes;
- (CGSize)_web_drawInRect:(CGRect)rect withAttributes:(id)attributes;
- (NSString *)_web_stringForWidth:(float)width withFont:(id)font ellipsis:(int)ellipsis letterSpacing:(float)letterSpacing includeEmoji:(char)includeEmoji;
- (NSString *)_web_securedStringIncludingLastCharacter:(char)includeLastCharacter;
- (CGSize)__web_drawAtPoint:(CGPoint)point forWidth:(float)width withFont:(id)font ellipsis:(int)ellipsis letterSpacing:(float)letterSpacing includeEmoji:(char)includeEmoji measureOnly:(char)measureOnly;
- (CGSize)__web_drawAtPoint:(CGPoint)point forWidth:(float)width withFont:(id)font ellipsis:(int)ellipsis letterSpacing:(float)letterSpacing includeEmoji:(char)includeEmoji measureOnly:(char)measureOnly renderedStringOut:(NSString **)renderedStringOut;
- (CGSize)__web_drawAtPoint:(CGPoint)point forWidth:(float)width withFont:(id)font ellipsis:(int)ellipsis letterSpacing:(float)letterSpacing includeEmoji:(char)includeEmoji measureOnly:(char)measureOnly renderedStringOut:(NSString **)renderedStringOut drawUnderline:(char)drawUnderline;
- (CGSize)_web_drawInRect:(CGRect)rect withFont:(id)font ellipsis:(int)ellipsis alignment:(int)alignment lineSpacing:(int)lineSpacing includeEmoji:(char)includeEmoji truncationRect:(CGRect *)truncationRect measureOnly:(char)measureOnly renderedStringOut:(NSString **)renderedStringOut;
- (CGSize)__web_drawInRect:(CGRect)rect withFont:(id)font ellipsis:(int)ellipsis alignment:(int)alignment letterSpacing:(float)letterSpacing lineSpacing:(int)lineSpacing includeEmoji:(char)includeEmoji truncationRect:(CGRect *)truncationRect measureOnly:(char)measureOnly;
- (CGSize)__web_drawInRect:(CGRect)rect withFont:(id)font ellipsis:(int)ellipsis alignment:(int)alignment letterSpacing:(float)letterSpacing lineSpacing:(int)lineSpacing includeEmoji:(char)includeEmoji truncationRect:(CGRect *)truncationRect measureOnly:(char)measureOnly renderedStringOut:(NSString **)renderedStringOut;
- (CGSize)__web_drawInRect:(CGRect)rect withFont:(id)font ellipsis:(int)ellipsis alignment:(int)alignment letterSpacing:(float)letterSpacing lineSpacing:(int)lineSpacing includeEmoji:(char)includeEmoji truncationRect:(CGRect *)truncationRect measureOnly:(char)measureOnly renderedStringOut:(NSString **)renderedStringOut drawUnderline:(char)drawUnderline;
@end

@implementation NSString (WebStringDrawing)
+ (char)_web_wordRoundingAllowed { return wk26_wordRoundingAllowed; }
+ (void)_web_setWordRoundingAllowed:(char)allowed { wk26_wordRoundingAllowed = allowed; }
+ (char)_web_wordRoundingEnabled { return wk26_wordRoundingEnabled; }
+ (void)_web_setWordRoundingEnabled:(char)enabled { wk26_wordRoundingEnabled = enabled; }
+ (char)_web_ascentRoundingEnabled { return wk26_ascentRoundingEnabled; }
+ (void)_web_setAscentRoundingEnabled:(char)enabled { wk26_ascentRoundingEnabled = enabled; }
- (CGSize)_web_sizeWithFont:(id)font { return wk26_size_with_font(self, font, 0, NULL, FLT_MAX, 0.0f); }
- (CGSize)_web_sizeWithFont:(id)font forWidth:(float)width ellipsis:(int)ellipsis { return wk26_size_with_font(self, font, ellipsis, NULL, width, 0.0f); }
- (CGSize)_web_sizeWithFont:(id)font forWidth:(float)width ellipsis:(int)ellipsis letterSpacing:(float)letterSpacing { return wk26_size_with_font(self, font, ellipsis, NULL, width, letterSpacing); }
- (CGSize)_web_sizeWithFont:(id)font forWidth:(float)width ellipsis:(int)ellipsis letterSpacing:(float)letterSpacing resultRange:(NSRange *)resultRange { return wk26_size_with_font(self, font, ellipsis, resultRange, width, letterSpacing); }
- (CGSize)_web_sizeInRect:(CGRect)rect withFont:(id)font ellipsis:(int)ellipsis { return wk26_draw_in_rect(self, (float)rect.origin.x, (float)rect.origin.y, (float)rect.size.width, (float)rect.size.height, font, ellipsis, 0, 0.0f, NULL, 1, NULL, 0); }
- (CGSize)_web_sizeInRect:(CGRect)rect withFont:(id)font ellipsis:(int)ellipsis lineSpacing:(int)lineSpacing { return wk26_draw_in_rect(self, (float)rect.origin.x, (float)rect.origin.y, (float)rect.size.width, (float)rect.size.height, font, ellipsis, 0, 0.0f, NULL, 1, NULL, 0); }
- (CGSize)_web_drawAtPoint:(CGPoint)point withFont:(id)font { return wk26_draw_at_point(self, (float)point.x, (float)point.y, font, 0, FLT_MAX, 0.0f, 0, 0, NULL); }
- (CGSize)_web_drawAtPoint:(CGPoint)point forWidth:(float)width withFont:(id)font ellipsis:(int)ellipsis { return wk26_draw_at_point(self, (float)point.x, (float)point.y, font, ellipsis, width, 0.0f, 0, 0, NULL); }
- (CGSize)_web_drawAtPoint:(CGPoint)point forWidth:(float)width withFont:(id)font ellipsis:(int)ellipsis letterSpacing:(float)letterSpacing { return wk26_draw_at_point(self, (float)point.x, (float)point.y, font, ellipsis, width, letterSpacing, 0, 0, NULL); }
- (CGSize)_web_drawAtPoint:(CGPoint)point forWidth:(float)width withFont:(id)font ellipsis:(int)ellipsis letterSpacing:(float)letterSpacing includeEmoji:(char)includeEmoji { return wk26_draw_at_point(self, (float)point.x, (float)point.y, font, ellipsis, width, letterSpacing, 0, 0, NULL); }
- (CGSize)_web_drawInRect:(CGRect)rect withFont:(id)font ellipsis:(int)ellipsis alignment:(int)alignment { return wk26_draw_in_rect(self, (float)rect.origin.x, (float)rect.origin.y, (float)rect.size.width, (float)rect.size.height, font, ellipsis, alignment, 0.0f, NULL, 0, NULL, 0); }
- (CGSize)_web_drawInRect:(CGRect)rect withFont:(id)font ellipsis:(int)ellipsis alignment:(int)alignment lineSpacing:(int)lineSpacing { return wk26_draw_in_rect(self, (float)rect.origin.x, (float)rect.origin.y, (float)rect.size.width, (float)rect.size.height, font, ellipsis, alignment, 0.0f, NULL, 0, NULL, 0); }
- (CGSize)_web_drawInRect:(CGRect)rect withFont:(id)font ellipsis:(int)ellipsis alignment:(int)alignment lineSpacing:(int)lineSpacing includeEmoji:(char)includeEmoji truncationRect:(CGRect *)truncationRect { return wk26_draw_in_rect(self, (float)rect.origin.x, (float)rect.origin.y, (float)rect.size.width, (float)rect.size.height, font, ellipsis, alignment, 0.0f, truncationRect, 0, NULL, 0); }
- (CGSize)_web_drawInRect:(CGRect)rect withFont:(id)font ellipsis:(int)ellipsis alignment:(int)alignment lineSpacing:(int)lineSpacing includeEmoji:(char)includeEmoji truncationRect:(CGRect *)truncationRect measureOnly:(char)measureOnly { return wk26_draw_in_rect(self, (float)rect.origin.x, (float)rect.origin.y, (float)rect.size.width, (float)rect.size.height, font, ellipsis, alignment, 0.0f, truncationRect, measureOnly, NULL, 0); }
- (CGSize)_web_sizeForWidth:(float)width withAttributes:(id)attributes { id font = [attributes objectForKey:(id)kCTFontAttributeName]; return wk26_size_with_font(self, font, 0, NULL, width, 0.0f); }
- (CGSize)_web_drawAtPoint:(CGPoint)point forWidth:(float)width withAttributes:(id)attributes { id font = [attributes objectForKey:(id)kCTFontAttributeName]; return wk26_draw_at_point(self, (float)point.x, (float)point.y, font, 0, width, 0.0f, 0, 0, NULL); }
- (CGSize)_web_sizeInRect:(CGRect)rect withAttributes:(id)attributes { id font = [attributes objectForKey:(id)kCTFontAttributeName]; return wk26_draw_in_rect(self, (float)rect.origin.x, (float)rect.origin.y, (float)rect.size.width, (float)rect.size.height, font, 0, 0, 0.0f, NULL, 1, NULL, 0); }
- (CGSize)_web_drawInRect:(CGRect)rect withAttributes:(id)attributes { id font = [attributes objectForKey:(id)kCTFontAttributeName]; return wk26_draw_in_rect(self, (float)rect.origin.x, (float)rect.origin.y, (float)rect.size.width, (float)rect.size.height, font, 0, 0, 0.0f, NULL, 0, NULL, 0); }
- (NSString *)_web_stringForWidth:(float)width withFont:(id)font ellipsis:(int)ellipsis letterSpacing:(float)letterSpacing includeEmoji:(char)includeEmoji
{
    if (width <= 0.0f)
        return @"";
    if (!font)
        return self;
    CTFontRef ctfont = wk26_ctfont_from_font(font);
    if (!ctfont)
        return self;
    float measured = 0.0f;
    CFStringRef result = wk26_apply_ellipsis_style((CFStringRef)self, ellipsis, width, ctfont, letterSpacing, wk26_rounding_hacks(), &measured, 1);
    CFRelease(ctfont);
    if (!result)
        return self;
    return [(NSString *)result autorelease];
}
- (NSString *)_web_securedStringIncludingLastCharacter:(char)includeLastCharacter
{
    NSUInteger length = [self length];
    if (length == 0)
        return self;
    NSMutableString *result = [NSMutableString stringWithCapacity:length];
    NSUInteger count = length;
    if (!includeLastCharacter)
        count--;
    for (NSUInteger index = 0; index < count; index++)
        [result appendFormat:@"%C", (unichar)0x2022];
    if (!includeLastCharacter)
        [result appendString:[self substringFromIndex:length - 1]];
    return result;
}
- (CGSize)__web_drawAtPoint:(CGPoint)point forWidth:(float)width withFont:(id)font ellipsis:(int)ellipsis letterSpacing:(float)letterSpacing includeEmoji:(char)includeEmoji measureOnly:(char)measureOnly { return wk26_draw_at_point(self, (float)point.x, (float)point.y, font, ellipsis, width, letterSpacing, measureOnly, 0, NULL); }
- (CGSize)__web_drawAtPoint:(CGPoint)point forWidth:(float)width withFont:(id)font ellipsis:(int)ellipsis letterSpacing:(float)letterSpacing includeEmoji:(char)includeEmoji measureOnly:(char)measureOnly renderedStringOut:(NSString **)renderedStringOut { return wk26_draw_at_point(self, (float)point.x, (float)point.y, font, ellipsis, width, letterSpacing, measureOnly, 0, renderedStringOut); }
- (CGSize)__web_drawAtPoint:(CGPoint)point forWidth:(float)width withFont:(id)font ellipsis:(int)ellipsis letterSpacing:(float)letterSpacing includeEmoji:(char)includeEmoji measureOnly:(char)measureOnly renderedStringOut:(NSString **)renderedStringOut drawUnderline:(char)drawUnderline { return wk26_draw_at_point(self, (float)point.x, (float)point.y, font, ellipsis, width, letterSpacing, measureOnly, drawUnderline, renderedStringOut); }
- (CGSize)_web_drawInRect:(CGRect)rect withFont:(id)font ellipsis:(int)ellipsis alignment:(int)alignment lineSpacing:(int)lineSpacing includeEmoji:(char)includeEmoji truncationRect:(CGRect *)truncationRect measureOnly:(char)measureOnly renderedStringOut:(NSString **)renderedStringOut { return wk26_draw_in_rect(self, (float)rect.origin.x, (float)rect.origin.y, (float)rect.size.width, (float)rect.size.height, font, ellipsis, alignment, 0.0f, truncationRect, measureOnly, renderedStringOut, 0); }
- (CGSize)__web_drawInRect:(CGRect)rect withFont:(id)font ellipsis:(int)ellipsis alignment:(int)alignment letterSpacing:(float)letterSpacing lineSpacing:(int)lineSpacing includeEmoji:(char)includeEmoji truncationRect:(CGRect *)truncationRect measureOnly:(char)measureOnly { return wk26_draw_in_rect(self, (float)rect.origin.x, (float)rect.origin.y, (float)rect.size.width, (float)rect.size.height, font, ellipsis, alignment, letterSpacing, truncationRect, measureOnly, NULL, 0); }
- (CGSize)__web_drawInRect:(CGRect)rect withFont:(id)font ellipsis:(int)ellipsis alignment:(int)alignment letterSpacing:(float)letterSpacing lineSpacing:(int)lineSpacing includeEmoji:(char)includeEmoji truncationRect:(CGRect *)truncationRect measureOnly:(char)measureOnly renderedStringOut:(NSString **)renderedStringOut { return wk26_draw_in_rect(self, (float)rect.origin.x, (float)rect.origin.y, (float)rect.size.width, (float)rect.size.height, font, ellipsis, alignment, letterSpacing, truncationRect, measureOnly, renderedStringOut, 0); }
- (CGSize)__web_drawInRect:(CGRect)rect withFont:(id)font ellipsis:(int)ellipsis alignment:(int)alignment letterSpacing:(float)letterSpacing lineSpacing:(int)lineSpacing includeEmoji:(char)includeEmoji truncationRect:(CGRect *)truncationRect measureOnly:(char)measureOnly renderedStringOut:(NSString **)renderedStringOut drawUnderline:(char)drawUnderline { return wk26_draw_in_rect(self, (float)rect.origin.x, (float)rect.origin.y, (float)rect.size.width, (float)rect.size.height, font, ellipsis, alignment, letterSpacing, truncationRect, measureOnly, renderedStringOut, drawUnderline); }
@end
