#ifndef WK26_REBIND_H
#define WK26_REBIND_H

typedef struct {
    /* images whose symbols are replaced, matched by path or file name */
    const char *const *source_names;
    int source_count;
    /* dlopen handles searched in order for the replacement symbol */
    void *const *handles;
    int handle_count;
    /* images with one of these substrings in their path are left alone */
    const char *const *skip_substrings;
    int skip_count;
    /* when set, only images whose path starts with this are rewritten */
    const char *only_prefix;
} wk26_rebind_config;

/* points every bind of a loaded image at the replacement, returns slots rewritten */
int wkrb_rebind(const wk26_rebind_config *cfg);

#endif
