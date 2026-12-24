/* webcore decodes images through imageio, which has no webp decoder on ios 6.
 * this replaces webcore's imageio function pointers with wrappers that feed
 * the converted png or jpeg data to the system decoder
 */

#include <CoreFoundation/CoreFoundation.h>
#include <ImageIO/ImageIO.h>
#include <mach-o/dyld.h>
#include <mach-o/loader.h>
#include <mach-o/nlist.h>
#include <stdbool.h>
#include <stdint.h>
#include <string.h>

CFDataRef wk26_webp_transcode(CFDataRef input, int* malformed);
CFStringRef CGImageSourceGetTypeWithData(CFDataRef, CFStringRef, bool*);

static int wk26_is_webp(CFDataRef data)
{
    const UInt8* bytes;
    CFIndex length;

    if (data == NULL) {
        return 0;
    }
    length = CFDataGetLength(data);
    bytes = CFDataGetBytePtr(data);
    return bytes != NULL && length >= 16
        && memcmp(bytes, "RIFF", 4) == 0
        && memcmp(bytes + 8, "WEBP", 4) == 0;
}

static CFStringRef wk26_image_source_get_type_with_data(CFDataRef data, CFStringRef hint, bool* converted)
{
    if (wk26_is_webp(data)) {
        if (converted != NULL) {
            *converted = false;
        }
        return NULL;
    }
    return CGImageSourceGetTypeWithData(data, hint, converted);
}

static CGImageSourceRef wk26_image_source_create_with_data(CFDataRef data, CFDictionaryRef options)
{
    int malformed = 0;
    CFDataRef converted = wk26_webp_transcode(data, &malformed);
    CGImageSourceRef source;

    if (converted == NULL) {
        return CGImageSourceCreateWithData(data, options);
    }
    source = CGImageSourceCreateWithData(converted, options);
    CFRelease(converted);
    return source;
}

static void wk26_image_source_update_data(CGImageSourceRef source, CFDataRef data, bool final)
{
    int malformed = 0;
    CFDataRef converted = wk26_webp_transcode(data, &malformed);

    if (converted != NULL) {
        CGImageSourceUpdateData(source, converted, final);
        CFRelease(converted);
        return;
    }
    if (malformed != 0) {
        /* a broken riff header must not reach imageio as webp */
        static CFDataRef empty;
        if (empty == NULL) {
            empty = CFDataCreate(kCFAllocatorDefault, NULL, 0);
        }
        if (empty != NULL) {
            CGImageSourceUpdateData(source, empty, false);
            return;
        }
    }
    CGImageSourceUpdateData(source, data, final);
}

typedef struct {
    const char* name;
    void* replacement;
    unsigned patched;
} wk26_image_patch;

static wk26_image_patch wk26_image_patches[] = {
    { "_CGImageSourceUpdateData", (void*)wk26_image_source_update_data, 0 },
    { "_CGImageSourceCreateWithData", (void*)wk26_image_source_create_with_data, 0 },
    { "_CGImageSourceGetTypeWithData", (void*)wk26_image_source_get_type_with_data, 0 },
};

static void wk26_patch_webcore_imageio(void)
{
    uint32_t image_count = _dyld_image_count();
    uint32_t image_index;

    for (image_index = 0; image_index < image_count; image_index++) {
        const char* image_name = _dyld_get_image_name(image_index);
        const struct mach_header* header;
        intptr_t slide;
        const char* image_base;
        const struct load_command* command;
        const struct segment_command* data_segments[2];
        int data_segment_count = 0;
        const struct symtab_command* symtab = NULL;
        const struct dysymtab_command* dysymtab = NULL;
        const struct nlist* symbols;
        const char* strings;
        const uint32_t* indirect_symbols;
        uint32_t command_index;
        int data_index;

        if (image_name == NULL
            || strstr(image_name, "WebCore.framework/WebCore") == NULL
            || strstr(image_name, "/var/wkd/") == NULL) {
            continue;
        }
        header = _dyld_get_image_header(image_index);
        if (header == NULL || header->magic != MH_MAGIC) {
            continue;
        }
        slide = _dyld_get_image_vmaddr_slide(image_index);
        image_base = (const char*)(uintptr_t)slide;
        command = (const struct load_command*)(header + 1);
        for (command_index = 0; command_index < header->ncmds; command_index++) {
            if (command->cmd == LC_SEGMENT) {
                const struct segment_command* segment = (const struct segment_command*)command;
                if (strcmp(segment->segname, "__DATA") == 0
                    || strcmp(segment->segname, "__DATA_CONST") == 0) {
                    if (data_segment_count < 2) {
                        data_segments[data_segment_count++] = segment;
                    }
                }
            } else if (command->cmd == LC_SYMTAB) {
                symtab = (const struct symtab_command*)command;
            } else if (command->cmd == LC_DYSYMTAB) {
                dysymtab = (const struct dysymtab_command*)command;
            }
            command = (const struct load_command*)((const char*)command + command->cmdsize);
        }
        if (symtab == NULL || dysymtab == NULL) {
            continue;
        }
        symbols = (const struct nlist*)(image_base + symtab->symoff);
        strings = image_base + symtab->stroff;
        indirect_symbols = (const uint32_t*)(image_base + dysymtab->indirectsymoff);

        for (data_index = 0; data_index < data_segment_count; data_index++) {
            const struct segment_command* segment = data_segments[data_index];
            const struct section* section = (const struct section*)(segment + 1);
            uint32_t section_index;
            for (section_index = 0; section_index < segment->nsects; section_index++, section++) {
                uintptr_t* slots;
                uint32_t slot_count;
                uint32_t slot_index;
                if ((section->flags & 0xfe) != S_NON_LAZY_SYMBOL_POINTERS) {
                    continue;
                }
                slots = (uintptr_t*)(image_base + section->addr);
                slot_count = section->size / sizeof(uintptr_t);
                for (slot_index = 0; slot_index < slot_count; slot_index++) {
                    uint32_t symbol_index = indirect_symbols[section->reserved1 + slot_index];
                    const char* symbol_name;
                    size_t patch_index;
                    if (symbol_index == INDIRECT_SYMBOL_LOCAL || symbol_index == INDIRECT_SYMBOL_ABS
                        || symbol_index >= symtab->nsyms) {
                        continue;
                    }
                    symbol_name = strings + symbols[symbol_index].n_un.n_strx;
                    for (patch_index = 0; patch_index < sizeof(wk26_image_patches) / sizeof(wk26_image_patches[0]); patch_index++) {
                        if (strcmp(symbol_name, wk26_image_patches[patch_index].name) != 0) {
                            continue;
                        }
                        slots[slot_index] = (uintptr_t)wk26_image_patches[patch_index].replacement;
                        wk26_image_patches[patch_index].patched++;
                    }
                }
            }
        }
        break;
    }
}

__attribute__((constructor)) static void wk26_install_imageio_hooks(void)
{
    wk26_patch_webcore_imageio();
}
