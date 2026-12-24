#ifndef WK26_FONTHOOK_H
#define WK26_FONTHOOK_H

#include "wk26_hook.h"

/* font file tracking, sbix trimming and shared malloc zone, 1 when all hooks are in */
int wk26_fonthook_install(wk26_hook_fn hook);

#endif
