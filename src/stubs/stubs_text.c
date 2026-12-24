#import "wk26_stubs.h"

#include <limits.h>

static uint16_t wk26_u16(const uint8_t *bytes)
{
    return (uint16_t)((bytes[0] << 8) | bytes[1]);
}

static uint32_t wk26_u32(const uint8_t *bytes)
{
    return ((uint32_t)bytes[0] << 24) | ((uint32_t)bytes[1] << 16) | ((uint32_t)bytes[2] << 8) | bytes[3];
}

static bool wk26_span(const uint8_t *data, CFIndex length, uint32_t offset, uint32_t size)
{
    return offset <= (uint32_t)length && size <= (uint32_t)length - offset;
}

static int wk26_coverage_index(const uint8_t *data, CFIndex length, uint32_t coverageOffset, uint16_t glyph)
{
    if (!wk26_span(data, length, coverageOffset, 4))
        return -1;
    const uint8_t *coverage = data + coverageOffset;
    uint16_t format = wk26_u16(coverage);
    if (format == 1) {
        uint16_t count = wk26_u16(coverage + 2);
        if (!wk26_span(data, length, coverageOffset + 4, (uint32_t)count * 2))
            return -1;
        uint16_t low = 0;
        uint16_t high = count;
        while (low < high) {
            uint16_t middle = (uint16_t)((low + high) / 2);
            uint16_t value = wk26_u16(coverage + 4 + middle * 2);
            if (value < glyph)
                low = (uint16_t)(middle + 1);
            else if (value > glyph)
                high = middle;
            else
                return middle;
        }
        return -1;
    }
    if (format == 2) {
        uint16_t rangeCount = wk26_u16(coverage + 2);
        if (!wk26_span(data, length, coverageOffset + 4, (uint32_t)rangeCount * 6))
            return -1;
        for (uint16_t index = 0; index < rangeCount; index++) {
            const uint8_t *range = coverage + 4 + index * 6;
            uint16_t start = wk26_u16(range);
            uint16_t end = wk26_u16(range + 2);
            uint16_t startIndex = wk26_u16(range + 4);
            if (glyph >= start && glyph <= end)
                return startIndex + (glyph - start);
        }
    }
    return -1;
}

static bool wk26_ligature_match(const uint8_t *data, CFIndex length, uint32_t ligatureSetOffset, const CGGlyph *glyphs, CFIndex count, CFIndex position, CGGlyph *replacement, uint16_t *componentCount)
{
    if (!wk26_span(data, length, ligatureSetOffset, 2))
        return false;
    const uint8_t *set = data + ligatureSetOffset;
    uint16_t ligatureCount = wk26_u16(set);
    if (!wk26_span(data, length, ligatureSetOffset + 2, (uint32_t)ligatureCount * 2))
        return false;
    for (uint16_t index = 0; index < ligatureCount; index++) {
        uint32_t ligatureOffset = ligatureSetOffset + wk26_u16(set + 2 + index * 2);
        if (!wk26_span(data, length, ligatureOffset, 4))
            continue;
        const uint8_t *ligature = data + ligatureOffset;
        CGGlyph substitute = wk26_u16(ligature);
        uint16_t components = wk26_u16(ligature + 2);
        if (components < 2 || position + components > count)
            continue;
        if (!wk26_span(data, length, ligatureOffset + 4, (uint32_t)(components - 1) * 2))
            continue;
        bool matches = true;
        for (uint16_t component = 1; component < components; component++) {
            if (glyphs[position + component] != wk26_u16(ligature + 4 + (component - 1) * 2)) {
                matches = false;
                break;
            }
        }
        if (matches) {
            *replacement = substitute;
            *componentCount = components;
            return true;
        }
    }
    return false;
}

static bool wk26_ligature_subtable_match(const uint8_t *data, CFIndex length, uint32_t subtableOffset, const CGGlyph *glyphs, CFIndex count, CFIndex position, CGGlyph *replacement, uint16_t *componentCount)
{
    if (!wk26_span(data, length, subtableOffset, 6))
        return false;
    const uint8_t *subtable = data + subtableOffset;
    if (wk26_u16(subtable) != 1)
        return false;
    uint16_t coverageOffset = wk26_u16(subtable + 2);
    uint16_t setCount = wk26_u16(subtable + 4);
    int coverageIndex = wk26_coverage_index(data, length, subtableOffset + coverageOffset, glyphs[position]);
    if (coverageIndex < 0 || coverageIndex >= setCount)
        return false;
    if (!wk26_span(data, length, subtableOffset + 6, (uint32_t)setCount * 2))
        return false;
    uint32_t setOffset = subtableOffset + wk26_u16(subtable + 6 + coverageIndex * 2);
    return wk26_ligature_match(data, length, setOffset, glyphs, count, position, replacement, componentCount);
}

static void wk26_apply_ligature_lookup(const uint8_t *data, CFIndex length, uint32_t lookupOffset, CGGlyph *glyphs, CFIndex *count, uint32_t *mapping)
{
    if (!wk26_span(data, length, lookupOffset, 6))
        return;
    const uint8_t *lookup = data + lookupOffset;
    uint16_t type = wk26_u16(lookup);
    uint16_t subtableCount = wk26_u16(lookup + 4);
    if (!wk26_span(data, length, lookupOffset + 6, (uint32_t)subtableCount * 2))
        return;
    for (CFIndex position = 0; position < *count; ) {
        bool applied = false;
        for (uint16_t subtableIndex = 0; subtableIndex < subtableCount && !applied; subtableIndex++) {
            uint32_t subtableOffset = lookupOffset + wk26_u16(lookup + 6 + subtableIndex * 2);
            uint16_t actualType = type;
            uint32_t actualOffset = subtableOffset;
            if (type == 7) {
                if (!wk26_span(data, length, subtableOffset, 8) || wk26_u16(data + subtableOffset) != 1)
                    continue;
                actualType = wk26_u16(data + subtableOffset + 2);
                actualOffset = subtableOffset + wk26_u32(data + subtableOffset + 4);
            }
            if (actualType != 4)
                continue;
            CGGlyph replacement = 0;
            uint16_t components = 0;
            if (!wk26_ligature_subtable_match(data, length, actualOffset, glyphs, *count, position, &replacement, &components))
                continue;
            glyphs[position] = replacement;
            if (components > 1) {
                CFIndex tail = *count - position - components;
                memmove(&glyphs[position + 1], &glyphs[position + components], (size_t)tail * sizeof(CGGlyph));
                memmove(&mapping[position + 1], &mapping[position + components], (size_t)tail * sizeof(uint32_t));
                *count -= components - 1;
            }
            applied = true;
        }
        position++;
    }
}

static void wk26_mark_feature(uint8_t bits[32], uint16_t index)
{
    if (index < 256)
        bits[index >> 3] |= (uint8_t)(1u << (index & 7));
}

static bool wk26_feature_marked(const uint8_t bits[32], uint16_t index)
{
    return index < 256 && (bits[index >> 3] & (1u << (index & 7))) != 0;
}

static bool wk26_collect_langsys_features(const uint8_t *data, CFIndex length, uint32_t scriptOffset, uint32_t langSysOffset, uint8_t bits[32])
{
    if (!langSysOffset || !wk26_span(data, length, langSysOffset, 6))
        return false;
    const uint8_t *langSys = data + langSysOffset;
    uint16_t requiredFeature = wk26_u16(langSys + 2);
    if (requiredFeature != 0xFFFF)
        wk26_mark_feature(bits, requiredFeature);
    uint16_t featureCount = wk26_u16(langSys + 4);
    if (!wk26_span(data, length, langSysOffset + 6, (uint32_t)featureCount * 2))
        return true;
    for (uint16_t index = 0; index < featureCount; index++)
        wk26_mark_feature(bits, wk26_u16(langSys + 6 + index * 2));
    return true;
}

static bool wk26_gsub_script_feature_bits(const uint8_t *data, CFIndex length, uint32_t scriptListOffset, uint8_t bits[32], bool *matched)
{
    *matched = false;
    if (!wk26_span(data, length, scriptListOffset, 2))
        return false;
    uint16_t scriptCount = wk26_u16(data + scriptListOffset);
    if (!wk26_span(data, length, scriptListOffset + 2, (uint32_t)scriptCount * 6))
        return false;
    for (uint16_t index = 0; index < scriptCount; index++) {
        const uint8_t *record = data + scriptListOffset + 2 + index * 6;
        uint32_t tag = wk26_u32(record);
        if (tag != 0x6C61746E && tag != 0x44464C54)
            continue;
        *matched = true;
        uint32_t scriptOffset = scriptListOffset + wk26_u16(record + 4);
        if (!wk26_span(data, length, scriptOffset, 4))
            continue;
        uint16_t defaultLangSysOffset = wk26_u16(data + scriptOffset);
        if (defaultLangSysOffset)
            wk26_collect_langsys_features(data, length, scriptOffset, scriptOffset + defaultLangSysOffset, bits);
        uint16_t langSysCount = wk26_u16(data + scriptOffset + 2);
        if (!wk26_span(data, length, scriptOffset + 4, (uint32_t)langSysCount * 6))
            continue;
        for (uint16_t langIndex = 0; langIndex < langSysCount; langIndex++) {
            const uint8_t *langRecord = data + scriptOffset + 4 + langIndex * 6;
            uint16_t langOffset = wk26_u16(langRecord + 4);
            if (langOffset)
                wk26_collect_langsys_features(data, length, scriptOffset, scriptOffset + langOffset, bits);
        }
    }
    return *matched;
}

/* collect the lookups enabled by the latin shaping features, matching the reference feature set */
static bool wk26_gsub_features(const uint8_t *data, CFIndex length, uint32_t featureListOffset, bool filterFeatures, const uint8_t featureBits[32], uint32_t *lookups, uint16_t *lookupCount)
{
    if (!wk26_span(data, length, featureListOffset, 2))
        return false;
    uint16_t featureCount = wk26_u16(data + featureListOffset);
    if (!wk26_span(data, length, featureListOffset + 2, (uint32_t)featureCount * 6))
        return false;
    bool any = false;
    for (uint16_t index = 0; index < featureCount; index++) {
        const uint8_t *record = data + featureListOffset + 2 + index * 6;
        uint32_t tag = wk26_u32(record);
        if (filterFeatures && !wk26_feature_marked(featureBits, index))
            continue;
        if (!(tag == 0x6C696761 || tag == 0x636C6967 || tag == 0x726C6967))
            continue;
        uint32_t featureOffset = featureListOffset + wk26_u16(record + 4);
        if (!wk26_span(data, length, featureOffset, 4))
            continue;
        uint16_t lookupIndexCount = wk26_u16(data + featureOffset + 2);
        if (!wk26_span(data, length, featureOffset + 4, (uint32_t)lookupIndexCount * 2))
            continue;
        for (uint16_t lookupIndex = 0; lookupIndex < lookupIndexCount; lookupIndex++) {
            uint16_t value = wk26_u16(data + featureOffset + 4 + lookupIndex * 2);
            bool found = false;
            for (uint16_t existing = 0; existing < *lookupCount; existing++) {
                if (lookups[existing] == value) {
                    found = true;
                    break;
                }
            }
            if (!found && *lookupCount < 256) {
                lookups[(*lookupCount)++] = value;
                any = true;
            }
        }
    }
    return any;
}

CFIndex WK26GSUBApplyLigatures(CTFontRef font, CGGlyph *glyphs, CGSize *advances, CFIndex *indexes, CFIndex count);

CFIndex WK26GSUBApplyLigatures(CTFontRef font, CGGlyph *glyphs, CGSize *advances, CFIndex *indexes, CFIndex count)
{
    if (!font || !glyphs || !advances || !indexes)
        return count;
    if (count < 2 || count > 4096)
        return count;
    CFDataRef table = CTFontCopyTable(font, 'GSUB', 0);
    if (!table)
        return count;
    const uint8_t *data = CFDataGetBytePtr(table);
    CFIndex length = CFDataGetLength(table);
    if (!data || length < 10 || !wk26_span(data, length, 0, 10)) {
        CFRelease(table);
        return count;
    }
    uint32_t version = wk26_u32(data);
    if (version != 0x00010000) {
        CFRelease(table);
        return count;
    }
    uint32_t scriptListOffset = wk26_u16(data + 4);
    uint32_t featureListOffset = wk26_u16(data + 6);
    uint32_t lookupListOffset = wk26_u16(data + 8);
    bool matched = false;
    uint8_t featureBits[32] = { 0 };
    wk26_gsub_script_feature_bits(data, length, scriptListOffset, featureBits, &matched);
    uint32_t lookups[256];
    uint16_t lookupCount = 0;
    wk26_gsub_features(data, length, featureListOffset, matched, featureBits, lookups, &lookupCount);
    if (!lookupCount) {
        CFRelease(table);
        return count;
    }
    for (uint16_t first = 0; first < lookupCount; first++) {
        for (uint16_t second = (uint16_t)(first + 1); second < lookupCount; second++) {
            if (lookups[second] < lookups[first]) {
                uint32_t temporary = lookups[first];
                lookups[first] = lookups[second];
                lookups[second] = temporary;
            }
        }
    }
    if (!wk26_span(data, length, lookupListOffset, 2)) {
        CFRelease(table);
        return count;
    }
    uint16_t lookupListCount = wk26_u16(data + lookupListOffset);
    CGGlyph *workGlyphs = malloc((size_t)count * sizeof(CGGlyph));
    uint32_t *mapping = malloc((size_t)count * sizeof(uint32_t));
    if (!workGlyphs || !mapping) {
        free(workGlyphs);
        free(mapping);
        CFRelease(table);
        return count;
    }
    memcpy(workGlyphs, glyphs, (size_t)count * sizeof(CGGlyph));
    for (CFIndex index = 0; index < count; index++)
        mapping[index] = (uint32_t)index;
    CFIndex newCount = count;
    for (uint16_t index = 0; index < lookupCount; index++) {
        uint16_t lookupIndex = (uint16_t)lookups[index];
        if (lookupIndex >= lookupListCount)
            continue;
        if (!wk26_span(data, length, lookupListOffset + 2, (uint32_t)lookupListCount * 2))
            break;
        uint32_t lookupOffset = lookupListOffset + wk26_u16(data + lookupListOffset + 2 + lookupIndex * 2);
        wk26_apply_ligature_lookup(data, length, lookupOffset, workGlyphs, &newCount, mapping);
    }
    if (newCount != count) {
        for (CFIndex index = 0; index < newCount; index++) {
            uint32_t original = mapping[index];
            if (workGlyphs[index] == glyphs[original]) {
                advances[index] = advances[original];
            } else {
                CGSize advance = CGSizeZero;
                CTFontGetAdvancesForGlyphs(font, kCTFontOrientationHorizontal, &workGlyphs[index], &advance, 1);
                advances[index] = advance;
            }
            indexes[index] = indexes[original];
        }
    }
    memcpy(glyphs, workGlyphs, (size_t)newCount * sizeof(CGGlyph));
    free(workGlyphs);
    free(mapping);
    CFRelease(table);
    return newCount;
}

#define WK26_SHAPE_MAX 256

CGSize CTFontShapeGlyphs(CTFontRef font, CGGlyph glyphs[], CGSize advances[], CGPoint origins[], CFIndex indexes[], const UniChar chars[], CFIndex count, CTFontShapeOptions options, CFStringRef language, void (^handler)(CFRange, CGGlyph **, CGSize **, CGPoint **, CFIndex **))
{
    if (!font || !glyphs || !advances || !origins || !indexes || !chars)
        return CGSizeZero;
    if (count < 2 || count > WK26_SHAPE_MAX)
        return CGSizeZero;
    if (options & kCTFontShapeRightToLeft) {
        for (CFIndex index = 0; index < count / 2; index++) {
            CFIndex opposite = count - 1 - index;
            CGGlyph glyph = glyphs[index];
            glyphs[index] = glyphs[opposite];
            glyphs[opposite] = glyph;
            CGSize advance = advances[index];
            advances[index] = advances[opposite];
            advances[opposite] = advance;
            CGPoint origin = origins[index];
            origins[index] = origins[opposite];
            origins[opposite] = origin;
            CFIndex stringIndex = indexes[index];
            indexes[index] = indexes[opposite];
            indexes[opposite] = stringIndex;
        }
        return CGSizeZero;
    }
    if (indexes[0] != 0)
        return CGSizeZero;
    for (CFIndex index = 1; index < count; index++) {
        if (indexes[index] <= indexes[index - 1])
            return CGSizeZero;
    }
    CFIndex lastIndex = indexes[count - 1];
    if (lastIndex < 0 || lastIndex >= count || lastIndex >= 256)
        return CGSizeZero;
    CFIndex availableCharacters = lastIndex + ((chars[lastIndex] >= 0xD800 && chars[lastIndex] <= 0xDBFF) ? 2 : 1);
    if (availableCharacters < count || availableCharacters > 256)
        return CGSizeZero;
    for (CFIndex index = 0; index < count; index++) {
        if (indexes[index] >= availableCharacters)
            return CGSizeZero;
    }
    CFStringRef string = CFStringCreateWithCharacters(kCFAllocatorDefault, chars, availableCharacters);
    if (!string)
        return CGSizeZero;
    CFNumberRef kern = NULL;
    CFDictionaryRef attributes = NULL;
    if (!(options & kCTFontShapeWithKerning)) {
        CFNumberRef zero = CFNumberCreate(kCFAllocatorDefault, kCFNumberSInt32Type, &(int32_t){ 0 });
        if (zero) {
            const void *keys[3] = { kCTFontAttributeName, kCTForegroundColorFromContextAttributeName, kCTKernAttributeName };
            const void *values[3] = { font, kCFBooleanTrue, zero };
            attributes = CFDictionaryCreate(kCFAllocatorDefault, keys, values, 3, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
            kern = zero;
        }
    } else {
        const void *keys[2] = { kCTFontAttributeName, kCTForegroundColorFromContextAttributeName };
        const void *values[2] = { font, kCFBooleanTrue };
        attributes = CFDictionaryCreate(kCFAllocatorDefault, keys, values, 2, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    }
    if (!attributes) {
        if (kern)
            CFRelease(kern);
        CFRelease(string);
        return CGSizeZero;
    }
    CFAttributedStringRef attributedString = CFAttributedStringCreate(kCFAllocatorDefault, string, attributes);
    CFRelease(string);
    CFRelease(attributes);
    if (kern)
        CFRelease(kern);
    if (!attributedString)
        return CGSizeZero;
    CTLineRef line = CTLineCreateWithAttributedString(attributedString);
    CFRelease(attributedString);
    if (!line)
        return CGSizeZero;
    CFArrayRef runs = CTLineGetGlyphRuns(line);
    if (!runs || CFArrayGetCount(runs) != 1) {
        CFRelease(line);
        return CGSizeZero;
    }
    CTRunRef run = (CTRunRef)CFArrayGetValueAtIndex(runs, 0);
    if (!run || (CTRunGetStatus(run) & 0x7) != 0) {
        CFRelease(line);
        return CGSizeZero;
    }
    CFDictionaryRef runAttributes = CTRunGetAttributes(run);
    CTFontRef runFont = runAttributes ? (CTFontRef)CFDictionaryGetValue(runAttributes, kCTFontAttributeName) : NULL;
    if (!runFont || (runFont != font && !CFEqual(runFont, font))) {
        CFRelease(line);
        return CGSizeZero;
    }
    CFIndex glyphCount = CTRunGetGlyphCount(run);
    if (glyphCount < 1 || glyphCount > WK26_SHAPE_MAX) {
        CFRelease(line);
        return CGSizeZero;
    }
    CGGlyph shapedGlyphs[WK26_SHAPE_MAX];
    CGSize shapedAdvances[WK26_SHAPE_MAX];
    CFIndex shapedIndexes[WK26_SHAPE_MAX];
    CTRunGetGlyphs(run, CFRangeMake(0, 0), shapedGlyphs);
    CTRunGetAdvances(run, CFRangeMake(0, 0), shapedAdvances);
    CTRunGetStringIndices(run, CFRangeMake(0, 0), shapedIndexes);
    CFRelease(line);
    if (shapedIndexes[0] < 0 || shapedIndexes[0] >= availableCharacters)
        return CGSizeZero;
    for (CFIndex index = 1; index < glyphCount; index++) {
        if (shapedIndexes[index] < shapedIndexes[index - 1] || shapedIndexes[index] >= availableCharacters)
            return CGSizeZero;
    }
    glyphCount = WK26GSUBApplyLigatures(font, shapedGlyphs, shapedAdvances, shapedIndexes, glyphCount);
    if (glyphCount < 1 || glyphCount > WK26_SHAPE_MAX)
        return CGSizeZero;
    if (glyphCount != count) {
        if (!handler)
            return CGSizeZero;
        CFIndex difference = glyphCount - count;
        handler(CFRangeMake(count, difference), &glyphs, &advances, &origins, &indexes);
        if (!glyphs || !advances || !origins || !indexes)
            return CGSizeZero;
    }
    for (CFIndex index = 0; index < glyphCount; index++) {
        glyphs[index] = shapedGlyphs[index];
        advances[index] = shapedAdvances[index];
        origins[index] = CGPointZero;
        indexes[index] = shapedIndexes[index];
    }
    return CGSizeZero;
}

void wk26_shape_cache_flush(void)
{
    /* the implementation has no persistent shaping cache to invalidate */
}
