/*
 * rebinds symbol pointers that other images already resolved against the old
 * system webkit, so UIKit and Safari talk to the copy in /var/wkd.
 * walks the dyld bind opcode streams, no symbol table needed
 */
#include "wk26_rebind.h"

#include <dlfcn.h>
#include <mach-o/dyld.h>
#include <mach-o/loader.h>
#include <mach/mach.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>

#define MAX_SOURCES 8
#define MAX_SEGMENTS 32
#define MAX_DYLIBS 512

typedef struct {
    uintptr_t lo;
    uintptr_t hi;
} range;

typedef struct {
    range ranges[MAX_SOURCES * MAX_SEGMENTS];
    int count;
    const struct mach_header *headers[MAX_SOURCES];
    int header_count;
} source_set;

typedef struct {
    const wk26_rebind_config *cfg;
    const source_set *sources;
    uintptr_t seg_start[MAX_SEGMENTS * 4];
    int seg_count;
    const char *dylibs[MAX_DYLIBS];
    int dylib_count;
    int rebound;
} walker;

static const char *base_name(const char *path)
{
    const char *slash = strrchr(path, '/');
    return slash ? slash + 1 : path;
}

static int name_is_source(const wk26_rebind_config *cfg, const char *name)
{
    int i;

    for (i = 0; i < cfg->source_count; i++) {
        if (strcmp(name, cfg->source_names[i]) == 0 ||
            strcmp(base_name(name), base_name(cfg->source_names[i])) == 0) {
            return 1;
        }
    }
    return 0;
}

static int in_sources(const source_set *set, uintptr_t addr)
{
    int i;

    for (i = 0; i < set->count; i++) {
        if (addr >= set->ranges[i].lo && addr < set->ranges[i].hi) {
            return 1;
        }
    }
    return 0;
}

static void collect_sources(const wk26_rebind_config *cfg, source_set *set)
{
    uint32_t count = _dyld_image_count();
    uint32_t i;

    memset(set, 0, sizeof(*set));
    for (i = 0; i < count && set->header_count < MAX_SOURCES; i++) {
        const char *name = _dyld_get_image_name(i);
        const struct mach_header *mh = _dyld_get_image_header(i);
        intptr_t slide = _dyld_get_image_vmaddr_slide(i);
        const struct load_command *lc;
        uint32_t c;

        if (!name || !mh || mh->magic != MH_MAGIC || !name_is_source(cfg, name)) {
            continue;
        }
        set->headers[set->header_count++] = mh;
        lc = (const struct load_command *)(mh + 1);
        for (c = 0; c < mh->ncmds; c++) {
            if (lc->cmd == LC_SEGMENT) {
                const struct segment_command *seg = (const struct segment_command *)lc;
                if (strcmp(seg->segname, SEG_PAGEZERO) != 0 && strcmp(seg->segname, SEG_LINKEDIT) != 0 &&
                    seg->vmsize != 0 && set->count < MAX_SOURCES * MAX_SEGMENTS) {
                    set->ranges[set->count].lo = seg->vmaddr + slide;
                    set->ranges[set->count].hi = seg->vmaddr + slide + seg->vmsize;
                    set->count++;
                }
            }
            lc = (const struct load_command *)((const char *)lc + lc->cmdsize);
        }
    }
}

static int is_source_header(const source_set *set, const struct mach_header *mh)
{
    int i;

    for (i = 0; i < set->header_count; i++) {
        if (set->headers[i] == mh) {
            return 1;
        }
    }
    return 0;
}

static int skipped(const wk26_rebind_config *cfg, const char *name)
{
    int i;

    for (i = 0; i < cfg->skip_count; i++) {
        if (strstr(name, cfg->skip_substrings[i])) {
            return 1;
        }
    }
    if (cfg->only_prefix && strncmp(name, cfg->only_prefix, strlen(cfg->only_prefix)) != 0) {
        return 1;
    }
    return 0;
}

static int make_writable(uintptr_t slot)
{
    uintptr_t page = slot & ~((uintptr_t)getpagesize() - 1);
    size_t len = (slot + sizeof(void *) > page + (uintptr_t)getpagesize()) ? 2 * (size_t)getpagesize()
                                                                            : (size_t)getpagesize();

    if (mprotect((void *)page, len, PROT_READ | PROT_WRITE) == 0) {
        return 1;
    }
    /* read only const segments need a copy on write remap */
    return vm_protect(mach_task_self(), page, len, 0, VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY) ==
           KERN_SUCCESS;
}

static void *find_replacement(const wk26_rebind_config *cfg, const source_set *sources, const char *symbol)
{
    int i;

    for (i = 0; i < cfg->handle_count; i++) {
        void *p = dlsym(cfg->handles[i], symbol);
        if (p && !in_sources(sources, (uintptr_t)p)) {
            return p;
        }
    }
    return NULL;
}

static void bind_one(walker *w, uintptr_t slot, int ordinal, const char *symbol, int type, int64_t addend)
{
    uintptr_t *p = (uintptr_t *)slot;
    int is_source;
    void *repl;

    if (type != BIND_TYPE_POINTER || !symbol) {
        return;
    }
    if (ordinal >= 1 && ordinal <= w->dylib_count) {
        is_source = name_is_source(w->cfg, w->dylibs[ordinal - 1]);
    } else if (ordinal == BIND_SPECIAL_DYLIB_FLAT_LOOKUP) {
        /* flat lookups have no library name, the old value tells where it pointed */
        is_source = in_sources(w->sources, *p);
    } else {
        return;
    }
    if (!is_source) {
        return;
    }
    repl = find_replacement(w->cfg, w->sources, symbol[0] == '_' ? symbol + 1 : symbol);
    if (!repl) {
        return;
    }
    repl = (char *)repl + addend;
    if (*p == (uintptr_t)repl) {
        return;
    }
    if (!make_writable(slot)) {
        return;
    }
    *p = (uintptr_t)repl;
    w->rebound++;
}

static int uleb(const uint8_t **p, const uint8_t *end, uint64_t *out)
{
    uint64_t v = 0;
    unsigned shift = 0;

    while (*p < end) {
        uint8_t b = *(*p)++;
        if (shift < 64) {
            v |= (uint64_t)(b & 0x7f) << shift;
        }
        shift += 7;
        if (!(b & 0x80)) {
            *out = v;
            return 1;
        }
    }
    return 0;
}

static int sleb(const uint8_t **p, const uint8_t *end, int64_t *out)
{
    int64_t v = 0;
    unsigned shift = 0;

    while (*p < end) {
        uint8_t b = *(*p)++;
        if (shift < 64) {
            v |= (int64_t)(b & 0x7f) << shift;
        }
        shift += 7;
        if (!(b & 0x80)) {
            if ((b & 0x40) && shift < 64) {
                v |= -((int64_t)1 << shift);
            }
            *out = v;
            return 1;
        }
    }
    return 0;
}

/* interpreter for one bind stream, lazy streams use DONE as a separator */
static void run_bind_stream(walker *w, const uint8_t *p, const uint8_t *end, int lazy)
{
    int ordinal = 0;
    const char *symbol = NULL;
    int type = BIND_TYPE_POINTER;
    int64_t addend = 0;
    uintptr_t seg_base = 0;
    uint64_t offset = 0;
    int have_seg = 0;
    const int step = (int)sizeof(void *);

    while (p < end) {
        uint8_t byte = *p++;
        uint8_t op = byte & BIND_OPCODE_MASK;
        uint8_t imm = byte & BIND_IMMEDIATE_MASK;
        uint64_t v;
        uint64_t i;

        switch (op) {
        case BIND_OPCODE_DONE:
            if (!lazy) {
                return;
            }
            break;
        case BIND_OPCODE_SET_DYLIB_ORDINAL_IMM:
            ordinal = imm;
            break;
        case BIND_OPCODE_SET_DYLIB_ORDINAL_ULEB:
            if (!uleb(&p, end, &v)) {
                return;
            }
            ordinal = (int)v;
            break;
        case BIND_OPCODE_SET_DYLIB_SPECIAL_IMM:
            ordinal = imm ? (int)(int8_t)(BIND_OPCODE_MASK | imm) : 0;
            break;
        case BIND_OPCODE_SET_SYMBOL_TRAILING_FLAGS_IMM:
            symbol = (const char *)p;
            while (p < end && *p) {
                p++;
            }
            if (p >= end) {
                return;
            }
            p++;
            break;
        case BIND_OPCODE_SET_TYPE_IMM:
            type = imm;
            break;
        case BIND_OPCODE_SET_ADDEND_SLEB:
            if (!sleb(&p, end, &addend)) {
                return;
            }
            break;
        case BIND_OPCODE_SET_SEGMENT_AND_OFFSET_ULEB:
            if (imm >= w->seg_count || !uleb(&p, end, &offset)) {
                return;
            }
            seg_base = w->seg_start[imm];
            have_seg = 1;
            break;
        case BIND_OPCODE_ADD_ADDR_ULEB:
            if (!uleb(&p, end, &v)) {
                return;
            }
            offset += v;
            break;
        case BIND_OPCODE_DO_BIND:
            if (!have_seg) {
                return;
            }
            bind_one(w, seg_base + (uintptr_t)offset, ordinal, symbol, type, addend);
            offset += step;
            break;
        case BIND_OPCODE_DO_BIND_ADD_ADDR_ULEB:
            if (!have_seg || !uleb(&p, end, &v)) {
                return;
            }
            bind_one(w, seg_base + (uintptr_t)offset, ordinal, symbol, type, addend);
            offset += step + v;
            break;
        case BIND_OPCODE_DO_BIND_ADD_ADDR_IMM_SCALED:
            if (!have_seg) {
                return;
            }
            bind_one(w, seg_base + (uintptr_t)offset, ordinal, symbol, type, addend);
            offset += step + (uint64_t)imm * step;
            break;
        case BIND_OPCODE_DO_BIND_ULEB_TIMES_SKIPPING_ULEB: {
            uint64_t count;
            uint64_t skip;
            if (!have_seg || !uleb(&p, end, &count) || !uleb(&p, end, &skip) || count > 0x100000) {
                return;
            }
            for (i = 0; i < count; i++) {
                bind_one(w, seg_base + (uintptr_t)offset, ordinal, symbol, type, addend);
                offset += step + skip;
            }
            break;
        }
        default:
            return;
        }
    }
}

static void walk_image(walker *w, const struct mach_header *mh, intptr_t slide)
{
    const struct load_command *lc = (const struct load_command *)(mh + 1);
    const struct dyld_info_command *info = NULL;
    uintptr_t linkedit_base = 0;
    uint32_t c;

    for (c = 0; c < mh->ncmds; c++) {
        switch (lc->cmd) {
        case LC_SEGMENT: {
            const struct segment_command *seg = (const struct segment_command *)lc;
            if (strcmp(seg->segname, SEG_LINKEDIT) == 0) {
                linkedit_base = seg->vmaddr + slide - seg->fileoff;
            }
            if (w->seg_count < (int)(sizeof(w->seg_start) / sizeof(w->seg_start[0]))) {
                w->seg_start[w->seg_count++] = seg->vmaddr + slide;
            }
            break;
        }
        case LC_DYLD_INFO:
        case LC_DYLD_INFO_ONLY:
            info = (const struct dyld_info_command *)lc;
            break;
        case LC_LOAD_DYLIB:
        case LC_LOAD_WEAK_DYLIB:
        case LC_REEXPORT_DYLIB:
        case LC_LAZY_LOAD_DYLIB:
        case LC_LOAD_UPWARD_DYLIB: {
            const struct dylib_command *dl = (const struct dylib_command *)lc;
            if (w->dylib_count < MAX_DYLIBS) {
                w->dylibs[w->dylib_count++] = (const char *)dl + dl->dylib.name.offset;
            }
            break;
        }
        default:
            break;
        }
        lc = (const struct load_command *)((const char *)lc + lc->cmdsize);
    }
    if (!info || !linkedit_base) {
        return;
    }
    if (info->bind_size) {
        const uint8_t *s = (const uint8_t *)(linkedit_base + info->bind_off);
        run_bind_stream(w, s, s + info->bind_size, 0);
    }
    if (info->lazy_bind_size) {
        const uint8_t *s = (const uint8_t *)(linkedit_base + info->lazy_bind_off);
        run_bind_stream(w, s, s + info->lazy_bind_size, 1);
    }
}

int wkrb_rebind(const wk26_rebind_config *cfg)
{
    source_set sources;
    uint32_t count = _dyld_image_count();
    uint32_t i;
    int rebound = 0;

    if (!cfg || !cfg->source_names || cfg->source_count < 1 || !cfg->handles || cfg->handle_count < 1) {
        return -1;
    }
    collect_sources(cfg, &sources);
    if (sources.count == 0) {
        return 0;
    }
    for (i = 0; i < count; i++) {
        const char *name = _dyld_get_image_name(i);
        const struct mach_header *mh = _dyld_get_image_header(i);
        walker w;

        if (!name || !mh || mh->magic != MH_MAGIC || is_source_header(&sources, mh) || skipped(cfg, name)) {
            continue;
        }
        memset(&w, 0, sizeof(w));
        w.cfg = cfg;
        w.sources = &sources;
        walk_image(&w, mh, _dyld_get_image_vmaddr_slide(i));
        rebound += w.rebound;
    }
    return rebound;
}
