#ifndef WK26_STUBS_H
#define WK26_STUBS_H

#ifdef __OBJC__
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <objc/message.h>
#else
#include <CoreFoundation/CoreFoundation.h>
#endif
#import <CoreGraphics/CoreGraphics.h>
#import <CoreText/CoreText.h>
#import <Security/Security.h>
#import <Accelerate/Accelerate.h>
#import <dispatch/dispatch.h>
#import <dlfcn.h>
#import <pthread.h>
#import <dirent.h>
#import <mach/mach_time.h>
#import <Block.h>

#include <stdbool.h>
#ifndef MIN
#define MIN(a, b) ((a) < (b) ? (a) : (b))
#endif
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <sys/types.h>
#import <OpenGLES/ES2/gl.h>
#import <OpenGLES/ES2/glext.h>
#include "stubs_spi.h"


/* types introduced after ios 6 */
typedef enum {
    QOS_CLASS_USER_INTERACTIVE = 0x21,
    QOS_CLASS_USER_INITIATED = 0x19,
    QOS_CLASS_DEFAULT = 0x15,
    QOS_CLASS_UTILITY = 0x11,
    QOS_CLASS_BACKGROUND = 0x09,
    QOS_CLASS_UNSPECIFIED = 0x00
} qos_class_t;

typedef qos_class_t dispatch_qos_class_t;
typedef uintptr_t dispatch_block_flags_t;

typedef enum {
    OS_LOG_TYPE_DEFAULT = 0,
    OS_LOG_TYPE_INFO = 1,
    OS_LOG_TYPE_DEBUG = 2,
    OS_LOG_TYPE_ERROR = 16,
    OS_LOG_TYPE_FAULT = 17
} os_log_type_t;

typedef void *os_log_t;

typedef CF_OPTIONS(uint32_t, CTFontTransformOptions) {
    kCTFontTransformApplyShaping = (1 << 0),
    kCTFontTransformApplyPositioning = (1 << 1)
};

typedef CF_OPTIONS(CFOptionFlags, CTFontShapeOptions) {
    kCTFontShapeWithKerning = (1 << 0),
    kCTFontShapeWithClusterComposition = (1 << 1),
    kCTFontShapeRightToLeft = (1 << 2)
};

typedef CF_OPTIONS(uint32_t, CTFontDescriptorOptions) {
    kCTFontDescriptorOptionSystemUIFont = 1 << 1,
    kCTFontDescriptorOptionPreferAppleSystemFont = kCTFontOptionsPreferSystemFont
};

typedef CF_OPTIONS(CFOptionFlags, CTFontFallbackOption) {
    kCTFontFallbackOptionNone = 0,
    kCTFontFallbackOptionSystem = 1 << 0,
    kCTFontFallbackOptionUserInstalled = 1 << 1,
    kCTFontFallbackOptionDefault = kCTFontFallbackOptionSystem | kCTFontFallbackOptionUserInstalled
};

typedef CF_ENUM(uint8_t, CTCompositionLanguage) {
    kCTCompositionLanguageUnset,
    kCTCompositionLanguageNone,
    kCTCompositionLanguageJapanese,
    kCTCompositionLanguageSimplifiedChinese,
    kCTCompositionLanguageTraditionalChinese
};

typedef CF_ENUM(uint32_t, CTFontTextStylePlatform) {
    kCTFontTextStylePlatformDefault = (CTFontTextStylePlatform)-1,
    kCTFontTextStylePlatformPhone = 0,
    kCTFontTextStylePlatformWatch = 1,
    kCTFontTextStylePlatformTV = 2,
    kCTFontTextStylePlatformMac = 3,
    kCTFontTextStylePlatformMacTouchBar = 4,
    kCTFontTextStylePlatformVision = 5,
    kCTFontTextStylePlatformVisionLegacy = 6
};

typedef CF_ENUM(CFIndex, CTFontPalette) {
    kCTFontPaletteLight = -1,
    kCTFontPaletteDark = -2
};

typedef const struct __FPFont *FPFontRef;

CTFontRef CTFontCreateForCSS(CFStringRef name, uint16_t weight, CTFontSymbolicTraits, CGFloat size);
CTFontRef CTFontCreateForCharactersWithLanguage(CTFontRef font, const UniChar *characters, CFIndex length, CFStringRef language, CFIndex *coveredLength);
CTFontRef CTFontCreateForCharactersWithLanguageAndOption(CTFontRef font, const UniChar *characters, CFIndex length, CFStringRef language, CTFontFallbackOption option, CFIndex *coveredLength);
CTFontRef CTFontCreatePhysicalFontForCharactersWithLanguage(CTFontRef font, const UniChar *characters, CFIndex length, CFStringRef language, CFIndex *coveredLength);
CTFontDescriptorRef CTFontCreatePhysicalFontDescriptorForCharactersWithLanguage(CTFontRef font, const UniChar *characters, CFIndex length, CFStringRef language, CFIndex *coveredLength);
CTFontDescriptorRef CTFontDescriptorCreateForUIType(CTFontUIFontType type, CGFloat size, CFStringRef language);
CTFontDescriptorRef CTFontDescriptorCreateWithTextStyle(CFStringRef style, CFStringRef sizeCategory, CFStringRef language);
CTFontDescriptorRef CTFontDescriptorCreateWithTextStyleAndAttributes(CFStringRef style, CFStringRef sizeCategory, CFDictionaryRef attributes);
CTFontDescriptorRef CTFontDescriptorCreateCopyWithSymbolicTraits(CTFontDescriptorRef original, CTFontSymbolicTraits value, CTFontSymbolicTraits mask);
CTFontDescriptorRef CTFontDescriptorCreateForCSSFamily(CFStringRef family, CFStringRef language);
CTFontDescriptorRef CTFontDescriptorCreateLastResort(void);
CFArrayRef FPFontCreateFontsFromData(CFDataRef);
CFStringRef FPFontCopyPostScriptName(FPFontRef);
CFDataRef FPFontCopySFNTData(FPFontRef);
bool CTFontDescriptorIsSystemUIFont(CTFontDescriptorRef);
bool CTFontIsSystemUIFont(CTFontRef);
bool CTFontIsAppleColorEmoji(CTFontRef);
bool CTFontHasTable(CTFontRef, CTFontTableTag);
bool CTFontGetGlyphsForCharacterRange(CTFontRef, CGGlyph *, CFRange);
CTFontRef CTFontCreateForCharacters(CTFontRef, const UniChar *, CFIndex, CFIndex *);
CGFloat CTFontDescriptorGetTextStyleSize(CFStringRef style, CFTypeRef sizeCategory, CTFontTextStylePlatform platform, CGFloat *weight, CGFloat *lineSpacing);
CGFloat CTFontGetAccessibilityBoldWeightOfWeight(CGFloat);
CGSize CTFontGetSbixImageSizeForGlyphAndContentsScale(CTFontRef, CGGlyph, CGFloat);
CTFontUIFontType CTFontGetUIFontType(CTFontRef);
CTFontDescriptorOptions CTFontDescriptorGetOptions(CTFontDescriptorRef);
CFBitVectorRef CTFontCopyGlyphCoverageForFeature(CTFontRef, CFDictionaryRef);
CFBitVectorRef CTFontCopyColorGlyphCoverage(CTFontRef);
CTFontRef CTFontCreateWithFontDescriptorAndOptions(CTFontDescriptorRef, CGFloat, const CGAffineTransform *, CTFontOptions);
CTFontSymbolicTraits CTFontGetPhysicalSymbolicTraits(CTFontRef);
void CTFontGetUnsummedAdvancesForGlyphsAndStyle(CTFontRef, CTFontOrientation, CGFontRenderingStyle, const CGGlyph *, CGSize *, CFIndex);
void CTRunGetBaseAdvancesAndOrigins(CTRunRef, CFRange, CGSize *, CGPoint *);
bool CTFontTransformGlyphs(CTFontRef, CGGlyph[], CGSize[], CFIndex, CTFontTransformOptions);
CGSize CTFontShapeGlyphs(CTFontRef, CGGlyph[], CGSize[], CGPoint[], CFIndex[], const UniChar[], CFIndex, CTFontShapeOptions, CFStringRef, void (^)(CFRange, CGGlyph **, CGSize **, CGPoint **, CFIndex **));
void CTParagraphStyleSetCompositionLanguage(CTParagraphStyleRef, CTCompositionLanguage);

extern const CFStringRef kCTFontCSSFamilySerif;
extern const CFStringRef kCTFontCSSFamilySansSerif;
extern const CFStringRef kCTFontCSSFamilyCursive;
extern const CFStringRef kCTFontCSSFamilyFantasy;
extern const CFStringRef kCTFontCSSFamilyMonospace;
extern const CFStringRef kCTFontCSSWeightAttribute;
extern const CFStringRef kCTFontCSSWidthAttribute;
extern const CFStringRef kCTFontDescriptorLanguageAttribute;
extern const CFStringRef kCTFontDescriptorTextStyleAttribute;
extern const CFStringRef kCTFontDescriptorTextStyleEmphasized;
extern const CFStringRef kCTFontFallbackOptionAttribute;
extern const CFStringRef kCTFontGradeTrait;
extern const CFStringRef kCTFontIgnoreLegibilityWeightAttribute;
extern const CFStringRef kCTFontOpenTypeFeatureTag;
extern const CFStringRef kCTFontOpenTypeFeatureValue;
extern const CFStringRef kCTFontOpticalSizeAttribute;
extern const CFStringRef kCTFontPaletteAttribute;
extern const CFStringRef kCTFontPaletteColorsAttribute;
extern const CFStringRef kCTFontPostScriptNameAttribute;
extern const CFStringRef kCTFontSizeCategoryAttribute;
extern const CFStringRef kCTFontTrackAttribute;
extern const CFStringRef kCTFontUnscaledTrackingAttribute;
extern const CFStringRef kCTFontUserInstalledAttribute;
extern const CFStringRef kCTFontUIFontDesignDefault;
extern const CFStringRef kCTFontUIFontDesignMonospaced;
extern const CFStringRef kCTFontUIFontDesignRounded;
extern const CFStringRef kCTFontUIFontDesignSerif;
extern const CFStringRef kCTFontUIFontDesignTrait;
extern const CFStringRef kCTLanguageAttributeName;
extern const CFStringRef kCTFontContentSizeCategoryL;
extern const CFStringRef kCTUIFontTextStyleBody;
extern const CFStringRef kCTUIFontTextStyleCaption1;
extern const CFStringRef kCTUIFontTextStyleCaption2;
extern const CFStringRef kCTUIFontTextStyleFootnote;
extern const CFStringRef kCTUIFontTextStyleHeadline;
extern const CFStringRef kCTUIFontTextStyleShortBody;
extern const CFStringRef kCTUIFontTextStyleShortCaption1;
extern const CFStringRef kCTUIFontTextStyleShortFootnote;
extern const CFStringRef kCTUIFontTextStyleShortHeadline;
extern const CFStringRef kCTUIFontTextStyleShortSubhead;
extern const CFStringRef kCTUIFontTextStyleSubhead;
extern const CFStringRef kCTUIFontTextStyleTallBody;
extern const CFStringRef kCTUIFontTextStyleTitle0;
extern const CFStringRef kCTUIFontTextStyleTitle1;
extern const CFStringRef kCTUIFontTextStyleTitle2;
extern const CFStringRef kCTUIFontTextStyleTitle3;
extern const CFStringRef kCTUIFontTextStyleTitle4;
extern const CFStringRef kCTFontManagerRegisteredFontsChangedNotification;
extern const CGFloat kCTFontWeightUltraLight;
extern const CGFloat kCTFontWeightThin;
extern const CGFloat kCTFontWeightLight;
extern const CGFloat kCTFontWeightRegular;
extern const CGFloat kCTFontWeightMedium;
extern const CGFloat kCTFontWeightSemibold;
extern const CGFloat kCTFontWeightBold;
extern const CGFloat kCTFontWeightHeavy;
extern const CGFloat kCTFontWeightBlack;
extern const CGFloat kCTFontWidthUltraCompressed;
extern const CGFloat kCTFontWidthExtraCompressed;
extern const CGFloat kCTFontWidthExtraCondensed;
extern const CGFloat kCTFontWidthCondensed;
extern const CGFloat kCTFontWidthSemiCondensed;
extern const CGFloat kCTFontWidthStandard;
extern const CGFloat kCTFontWidthSemiExpanded;
extern const CGFloat kCTFontWidthExpanded;
extern const CGFloat kCTFontWidthExtraExpanded;

CGColorRef CGColorCreateCopyByMatchingToColorSpace(CGColorSpaceRef, CGColorRenderingIntent, CGColorRef, CFDictionaryRef);
CGColorSpaceRef CGColorSpaceCreateCopyWithStandardRange(CGColorSpaceRef);
CGColorSpaceRef CGColorSpaceCreateExtended(CGColorSpaceRef);
bool CGColorSpaceUsesExtendedRange(CGColorSpaceRef);
void CGContextDrawConicGradient(CGContextRef, CGGradientRef, CGPoint, CGFloat);
void CGContextDrawPathDirect(CGContextRef, CGPathDrawingMode, CGPathRef);
void CGContextDrawPDFPageWithAnnotations(CGContextRef, CGPDFPageRef);
CGGradientRef CGGradientCreateWithColorComponentsAndOptions(CGColorSpaceRef, const CGFloat *, const CGFloat *, size_t, CFDictionaryRef);
CGImageRef CGIOSurfaceContextCreateImageReference(CGContextRef);
OSStatus CGImageSourceSetAllowableTypes(CFArrayRef);
void CGPathAddUnevenCornersRoundedRect(CGMutablePathRef, const CGAffineTransform *, CGRect, const CGSize[4]);
CGShadingRef CGShadingCreateConic(CGColorSpaceRef, CGPoint, CGFloat, CGFunctionRef);
CGStyleRef CGStyleCreateColorMatrix(const void *);
CGStyleRef CGStyleCreateGaussianBlur(const void *);
CGImageRef CGIOSurfaceContextCreateImage(CGContextRef);

extern const CFStringRef kCGColorSpaceDisplayP3;
extern const CFStringRef kCGColorSpaceExtendedSRGB;
extern const CFStringRef kCGColorSpaceGenericXYZ;
extern const CFStringRef kCGColorSpaceLinearSRGB;
extern const CFStringRef kCGColorSpaceITUR_2020;
extern const CFStringRef kCGColorSpaceROMMRGB;
extern const CFStringRef kCGColorSpaceLinearDisplayP3;
extern const CFStringRef kCGColorSpaceExtendedLinearSRGB;
extern const CFStringRef kCGColorSpaceExtendedDisplayP3;
extern const CFStringRef kCGColorSpaceExtendedLinearDisplayP3;
extern const CFStringRef kCGColorSpaceExtendedITUR_2020;
extern const CFStringRef kCGGradientInterpolatesPremultiplied;
extern const CFStringRef kCGImagePropertyImageCount;
extern const CFStringRef kCGImageSourceShouldCacheImmediately;
extern const CFStringRef kCIInputColorKey;
extern const CFStringRef kCIInputSaturationKey;
extern const CFStringRef kCAContentsFormatRGBA10XR;
extern const CFStringRef kCAFilterColorBlendMode;
extern const CFStringRef kCAFilterHueBlendMode;
extern const CFStringRef kCAFilterLuminosityBlendMode;
extern const CFStringRef kCAFilterSaturationBlendMode;
extern const CFStringRef kIOSurfaceName;
extern const CFStringRef kIOSurfaceAcceleratorUnwireSurfaceKey;
extern const CFStringRef kUTTypeZipArchive;
extern const CFStringRef kCFStreamPropertySourceApplication;

extern const CFStringRef NSProcessInfoPowerStateDidChangeNotification;
extern const CFStringRef NSProcessInfoThermalStateDidChangeNotification;
extern const CFStringRef NSURLAuthenticationMethodOAuth;
extern const CGFloat NSURLSessionTaskPriorityDefault;
extern const CFStringRef kAXSEnhanceTextLegibilityChangedNotification;
extern const CFStringRef kMAXCaptionAppearanceSettingsChangedNotification;
extern CFStringRef _kCFURLCachePartitionKey;
extern int vm_kernel_page_size;

double __exp10(double);
float __exp10f(float);
int32_t OSAtomicIncrement32Barrier(int32_t *);
bool os_variant_allows_internal_security_policies(const char *variant);
bool _os_feature_enabled_impl(void);
int sandbox_extension_issue_generic(const char *, uint64_t, const char *, uint64_t, char *, size_t);
const char *dyld_shared_cache_file_path(void);
bool _dyld_get_image_uuid(const struct mach_header *, uuid_t);
void _dyld_get_shared_cache_uuid(uuid_t);
void cache_simulate_memory_warning_event(void);
void *wk26_dispatch_source_create(dispatch_source_type_t, uintptr_t, uintptr_t, dispatch_queue_t);
int wk26_dlopen(const char *, int);
void *wk26_dlsym(void *, const char *);
void wk26_shape_cache_flush(void);
void WTFInvokeCrashHook(void);
void dispatch_activate(dispatch_object_t);
dispatch_queue_attr_t dispatch_queue_attr_make_with_qos_class(dispatch_queue_attr_t, dispatch_qos_class_t, int);
int pthread_attr_set_qos_class_np(pthread_attr_t *, qos_class_t, int);
int pthread_set_qos_class_self_np(qos_class_t, int);
int pthread_get_qos_class_np(pthread_t, qos_class_t *, int *);
dispatch_block_t dispatch_block_create_with_qos_class(dispatch_block_flags_t, dispatch_qos_class_t, int, dispatch_block_t);
uint64_t mach_approximate_time(void);
uint64_t mach_continuous_time(void);
uint64_t mach_continuous_approximate_time(void);
int clock_gettime(clockid_t, struct timespec *);
int openat(int, const char *, int, ...);
int fchmodat(int, const char *, mode_t, int);
DIR *fdopendir(int);
int unlinkat(int, const char *, int);
int utimensat(int, const char *, const struct timespec[2], int);
int mkostemp(char *, int);
int mkostemps(char *, int, int);
int memset_s(void *, rsize_t, int, rsize_t);
int timingsafe_bcmp(const void *, const void *, size_t);
CFTypeRef CFAutorelease(CFTypeRef);
void abort_with_reason(const char *, ...);
void os_fault_with_payload(uint32_t, uint64_t, const char *, ...);
void *os_retain(void *);
void os_release(void *);
void os_log_with_args(void *, os_log_type_t, const char *, va_list, void *);
void *_os_log_create(void *, const char *, const char *);
void _os_log_internal(void *, void *, os_log_type_t, const char *, ...);
extern void *_os_log_default;
bool MGGetBoolAnswer(CFStringRef);
int MGGetSInt32Answer(CFStringRef, int);
int MGGetFloat32Answer(CFStringRef, float);
int IOSurfaceAcceleratorTransformSurface(void);
void GSFontPurgeFontCache(void);
void WebKitSetIsClassic(void);
void WKWindowFirstResponder(void);
void WKWindowMakeFirstResponder(void);
void WKWindowPrepareForDrawing(void);
CFTypeRef MAAudibleMediaPrefCopyPreferDescriptiveVideo(void);

#endif
