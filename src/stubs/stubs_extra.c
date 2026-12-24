#import "wk26_stubs.h"

typedef enum {
    wk26CaptionDomainSystem = 0,
    wk26CaptionDomainUser = 1
} wk26CaptionDomain;

typedef enum {
    wk26CaptionBehaviorUseValue = 0,
    wk26CaptionBehaviorUseContentIfAvailable = 1
} wk26CaptionBehavior;

typedef enum {
    wk26CaptionDisplayForcedOnly = 0,
    wk26CaptionDisplayAutomatic = 1,
    wk26CaptionDisplayAlwaysOn = 2
} wk26CaptionDisplayType;

typedef enum {
    wk26CaptionTextEdgeUndefined = 0
} wk26CaptionTextEdgeStyle;

typedef enum {
    wk26CaptionFontStyleDefault = 0
} wk26CaptionFontStyle;

int _AXSEnhanceTextLegibilityEnabled(void)
{
    return 0;
}

int _ZSt19uncaught_exceptionsv(void)
{
    return 0;
}

int malloc_engaged_nano(void)
{
    return 0;
}

CFTypeRef MAAudibleMediaPrefCopyPreferDescriptiveVideo(void)
{
    return CFRetain(kCFBooleanFalse);
}

int MACaptionAppearanceGetDisplayType(wk26CaptionDomain domain)
{
    return wk26CaptionDisplayForcedOnly;
}

void MACaptionAppearanceSetDisplayType(wk26CaptionDomain domain, int displayType)
{
}

static CGColorRef wk26_caption_color(CGFloat r, CGFloat g, CGFloat b, CGFloat a)
{
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    if (!colorSpace)
        return NULL;
    CGFloat components[4] = { r, g, b, a };
    CGColorRef color = CGColorCreate(colorSpace, components);
    CGColorSpaceRelease(colorSpace);
    return color;
}

CGColorRef MACaptionAppearanceCopyForegroundColor(wk26CaptionDomain domain, int *behavior)
{
    if (behavior)
        *behavior = wk26CaptionBehaviorUseValue;
    return wk26_caption_color(1.0f, 1.0f, 1.0f, 1.0f);
}

CGColorRef MACaptionAppearanceCopyBackgroundColor(wk26CaptionDomain domain, int *behavior)
{
    if (behavior)
        *behavior = wk26CaptionBehaviorUseValue;
    return wk26_caption_color(0.0f, 0.0f, 0.0f, 1.0f);
}

CGColorRef MACaptionAppearanceCopyWindowColor(wk26CaptionDomain domain, int *behavior)
{
    if (behavior)
        *behavior = wk26CaptionBehaviorUseValue;
    return wk26_caption_color(0.0f, 0.0f, 0.0f, 0.0f);
}

CGFloat MACaptionAppearanceGetForegroundOpacity(wk26CaptionDomain domain, int *behavior)
{
    if (behavior)
        *behavior = wk26CaptionBehaviorUseValue;
    return 1.0f;
}

CGFloat MACaptionAppearanceGetBackgroundOpacity(wk26CaptionDomain domain, int *behavior)
{
    if (behavior)
        *behavior = wk26CaptionBehaviorUseValue;
    return 1.0f;
}

CGFloat MACaptionAppearanceGetWindowOpacity(wk26CaptionDomain domain, int *behavior)
{
    if (behavior)
        *behavior = wk26CaptionBehaviorUseValue;
    return 0.0f;
}

CGFloat MACaptionAppearanceGetWindowRoundedCornerRadius(wk26CaptionDomain domain, int *behavior)
{
    if (behavior)
        *behavior = wk26CaptionBehaviorUseValue;
    return 0.0f;
}

CGFloat MACaptionAppearanceGetRelativeCharacterSize(wk26CaptionDomain domain, int *behavior)
{
    if (behavior)
        *behavior = wk26CaptionBehaviorUseValue;
    return 1.0f;
}

int MACaptionAppearanceGetTextEdgeStyle(wk26CaptionDomain domain, int *behavior)
{
    if (behavior)
        *behavior = wk26CaptionBehaviorUseValue;
    return wk26CaptionTextEdgeUndefined;
}

CTFontDescriptorRef MACaptionAppearanceCopyFontDescriptorForStyle(wk26CaptionDomain domain, int *behavior, int fontStyle)
{
    if (behavior)
        *behavior = wk26CaptionBehaviorUseValue;
    return CTFontDescriptorCreateWithNameAndSize(CFSTR("Helvetica"), 0.0f);
}

bool MACaptionAppearanceAddSelectedLanguage(wk26CaptionDomain domain, CFStringRef language)
{
    return false;
}

CFArrayRef MACaptionAppearanceCopySelectedLanguages(wk26CaptionDomain domain)
{
    return NULL;
}

CFArrayRef MACaptionAppearanceCopyPreferredCaptioningMediaCharacteristics(wk26CaptionDomain domain)
{
    return NULL;
}
