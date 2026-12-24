#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CoreGraphics.h>
#include <ImageIO/ImageIO.h>
#include <pthread.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include "webp/src/webp/decode.h"

#define WK26_WEBP_CACHE_SLOTS 12
/* the reference cache keeps at most 3 MB and caches items up to 1 MB */
#define WK26_WEBP_CACHE_MAX_BYTES (3u * 1024u * 1024u)
#define WK26_WEBP_CACHE_MAX_ITEM (1024u * 1024u)
#define WK26_WEBP_MAX_DIMENSION 16384
#define WK26_WEBP_FORMAT_LOSSY 1

typedef struct {
    size_t input_length;
    uint32_t hash;
    uint64_t stamp;
    CFDataRef data;
} wk26_webp_cache_entry;

static wk26_webp_cache_entry wk26_webp_cache[WK26_WEBP_CACHE_SLOTS];
static size_t wk26_webp_cache_bytes;
static uint64_t wk26_webp_cache_clock;
static pthread_mutex_t wk26_webp_cache_lock = PTHREAD_MUTEX_INITIALIZER;

/* the reference keys the cache on the first and last 64 bytes plus the length */
static uint32_t wk26_webp_key_hash(const uint8_t *bytes, size_t length)
{
    uint32_t hash = 2166136261u;
    size_t covered = length < 64 ? length : 64;
    size_t i;

    for (i = 0; i < covered; i++) {
        hash = (hash ^ bytes[i]) * 16777619u;
    }
    for (i = 0; i < covered; i++) {
        hash = (hash ^ bytes[length - covered + i]) * 16777619u;
    }
    return 16777619u * (hash ^ (uint32_t)length);
}

static CFDataRef wk26_webp_cache_lookup(size_t input_length, uint32_t hash)
{
    CFDataRef result = NULL;
    size_t i;

    pthread_mutex_lock(&wk26_webp_cache_lock);
    for (i = 0; i < WK26_WEBP_CACHE_SLOTS; i++) {
        wk26_webp_cache_entry *entry = &wk26_webp_cache[i];
        if (entry->stamp != 0 && entry->input_length == input_length && entry->hash == hash) {
            entry->stamp = ++wk26_webp_cache_clock;
            result = (CFDataRef)CFRetain(entry->data);
            break;
        }
    }
    pthread_mutex_unlock(&wk26_webp_cache_lock);
    return result;
}

static void wk26_webp_cache_drop(size_t slot)
{
    wk26_webp_cache_entry *entry = &wk26_webp_cache[slot];
    if (entry->data != NULL) {
        CFIndex encoded_length = CFDataGetLength(entry->data);
        if (encoded_length > 0) {
            wk26_webp_cache_bytes -= (size_t)encoded_length;
        }
        CFRelease(entry->data);
    }
    entry->input_length = 0;
    entry->hash = 0;
    entry->stamp = 0;
    entry->data = NULL;
}

static int wk26_webp_cache_oldest(size_t *slot)
{
    uint64_t oldest = UINT64_MAX;
    size_t i;
    int found = 0;

    for (i = 0; i < WK26_WEBP_CACHE_SLOTS; i++) {
        if (wk26_webp_cache[i].stamp != 0 && wk26_webp_cache[i].stamp < oldest) {
            oldest = wk26_webp_cache[i].stamp;
            *slot = i;
            found = 1;
        }
    }
    return found;
}

static size_t wk26_webp_cache_replacement(void)
{
    size_t slot = 0;
    uint64_t stamp = wk26_webp_cache[0].stamp;
    size_t i;

    for (i = 1; i < WK26_WEBP_CACHE_SLOTS; i++) {
        if (wk26_webp_cache[i].stamp < stamp) {
            stamp = wk26_webp_cache[i].stamp;
            slot = i;
        }
    }
    return slot;
}

static void wk26_webp_cache_store(CFDataRef output, size_t input_length, uint32_t hash)
{
    CFIndex encoded_length = CFDataGetLength(output);
    size_t slot;

    if (encoded_length <= 0 || (uint64_t)encoded_length > WK26_WEBP_CACHE_MAX_ITEM) {
        return;
    }
    pthread_mutex_lock(&wk26_webp_cache_lock);
    while (wk26_webp_cache_bytes + (size_t)encoded_length > WK26_WEBP_CACHE_MAX_BYTES) {
        if (!wk26_webp_cache_oldest(&slot)) {
            break;
        }
        wk26_webp_cache_drop(slot);
    }
    slot = wk26_webp_cache_replacement();
    wk26_webp_cache_drop(slot);
    wk26_webp_cache[slot].input_length = input_length;
    wk26_webp_cache[slot].hash = hash;
    wk26_webp_cache[slot].stamp = ++wk26_webp_cache_clock;
    wk26_webp_cache[slot].data = (CFDataRef)CFRetain(output);
    wk26_webp_cache_bytes += (size_t)encoded_length;
    pthread_mutex_unlock(&wk26_webp_cache_lock);
}

static void wk26_webp_release_pixels(void *info, const void *data, size_t size)
{
    (void)data;
    (void)size;
    free(info);
}

static CGImageRef wk26_webp_create_image(uint8_t *pixels, int width, int height,
                                         size_t bytes_per_pixel, int has_alpha)
{
    size_t bytes_per_row = (size_t)width * bytes_per_pixel;
    CGDataProviderRef provider;
    CGColorSpaceRef color_space;
    CGImageRef image;

    provider = CGDataProviderCreateWithData(pixels, pixels, bytes_per_row * (size_t)height,
                                            wk26_webp_release_pixels);
    if (provider == NULL) {
        free(pixels);
        return NULL;
    }
    color_space = CGColorSpaceCreateDeviceRGB();
    if (color_space == NULL) {
        CGDataProviderRelease(provider);
        return NULL;
    }
    image = CGImageCreate((size_t)width, (size_t)height, 8, bytes_per_pixel * 8,
                          bytes_per_row, color_space,
                          has_alpha ? kCGImageAlphaLast : kCGImageAlphaNone,
                          provider, NULL, false, kCGRenderingIntentDefault);
    CGColorSpaceRelease(color_space);
    CGDataProviderRelease(provider);
    return image;
}

static CFDataRef wk26_webp_encode_image(CGImageRef image, int use_jpeg)
{
    CFMutableDataRef data = CFDataCreateMutable(kCFAllocatorDefault, 0);
    CGImageDestinationRef destination;
    CFDataRef result = NULL;

    if (data == NULL) {
        return NULL;
    }
    destination = CGImageDestinationCreateWithData(data,
                                                   use_jpeg ? CFSTR("public.jpeg") : CFSTR("public.png"),
                                                   1, NULL);
    if (destination == NULL) {
        CFRelease(data);
        return NULL;
    }
    if (use_jpeg) {
        float quality = 0.9f;
        CFNumberRef number = CFNumberCreate(kCFAllocatorDefault, kCFNumberFloatType, &quality);
        CFDictionaryRef options = NULL;
        if (number != NULL) {
            const void *keys[] = { kCGImageDestinationLossyCompressionQuality };
            const void *values[] = { number };
            options = CFDictionaryCreate(kCFAllocatorDefault, keys, values, 1,
                                         &kCFTypeDictionaryKeyCallBacks,
                                         &kCFTypeDictionaryValueCallBacks);
        }
        if (number == NULL || options == NULL) {
            if (options != NULL) {
                CFRelease(options);
            }
            if (number != NULL) {
                CFRelease(number);
            }
            CFRelease(destination);
            CFRelease(data);
            return NULL;
        }
        CGImageDestinationAddImage(destination, image, options);
        CFRelease(options);
        CFRelease(number);
    } else {
        CGImageDestinationAddImage(destination, image, NULL);
    }
    if (CGImageDestinationFinalize(destination)) {
        result = (CFDataRef)CFRetain(data);
    }
    CFRelease(destination);
    CFRelease(data);
    return result;
}

CFDataRef wk26_webp_transcode(CFDataRef input, int* malformed)
{
    const uint8_t *bytes;
    CFIndex input_length;
    uint32_t riff_size;
    size_t riff_total;
    uint32_t hash;
    CFDataRef output;
    WebPBitstreamFeatures features;
    uint8_t *pixels;
    int decoded_width = 0;
    int decoded_height = 0;
    size_t bytes_per_pixel;
    CGImageRef image;
    int use_jpeg;

    if (malformed != NULL) {
        *malformed = 0;
    }
    if (input == NULL) {
        return NULL;
    }
    input_length = CFDataGetLength(input);
    bytes = CFDataGetBytePtr(input);
    if (bytes == NULL || input_length < 16) {
        return NULL;
    }
    if (memcmp(bytes, "RIFF", 4) != 0 || memcmp(bytes + 8, "WEBP", 4) != 0) {
        return NULL;
    }
    memcpy(&riff_size, bytes + 4, sizeof(riff_size));
    if (riff_size > UINT32_MAX - 8u) {
        if (malformed != NULL) {
            *malformed = 1;
        }
        return NULL;
    }
    riff_total = (size_t)riff_size + 8u;
    if (riff_total < 16u || riff_total > (size_t)input_length) {
        if (malformed != NULL) {
            *malformed = 1;
        }
        return NULL;
    }

    hash = wk26_webp_key_hash(bytes, (size_t)input_length);
    output = wk26_webp_cache_lookup((size_t)input_length, hash);
    if (output != NULL) {
        return output;
    }

    memset(&features, 0, sizeof(features));
    if (WebPGetFeatures(bytes, (size_t)input_length, &features) != VP8_STATUS_OK) {
        return NULL;
    }
    if (features.has_animation) {
        return NULL;
    }
    if (features.width < 1 || features.width > WK26_WEBP_MAX_DIMENSION ||
        features.height < 1 || features.height > WK26_WEBP_MAX_DIMENSION) {
        return NULL;
    }

    if (features.has_alpha) {
        pixels = WebPDecodeRGBA(bytes, (size_t)input_length, &decoded_width, &decoded_height);
        bytes_per_pixel = 4;
    } else {
        pixels = WebPDecodeRGB(bytes, (size_t)input_length, &decoded_width, &decoded_height);
        bytes_per_pixel = 3;
    }
    if (pixels == NULL) {
        return NULL;
    }
    if (decoded_width != features.width || decoded_height != features.height) {
        free(pixels);
        return NULL;
    }

    image = wk26_webp_create_image(pixels, decoded_width, decoded_height,
                                   bytes_per_pixel, features.has_alpha != 0);
    if (image == NULL) {
        return NULL;
    }
    /* the reference converts lossy opaque images through jpeg at quality 0.9 */
    use_jpeg = features.format == WK26_WEBP_FORMAT_LOSSY && !features.has_alpha;
    output = wk26_webp_encode_image(image, use_jpeg);
    CGImageRelease(image);
    if (output == NULL) {
        return NULL;
    }
    wk26_webp_cache_store(output, (size_t)input_length, hash);
    return output;
}

CFDataRef WK26WebPTranscodeToPNG(CFDataRef input)
{
    return wk26_webp_transcode(input, NULL);
}
