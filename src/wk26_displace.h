#ifndef WK26_DISPLACE_H
#define WK26_DISPLACE_H

#include "wk26_hook.h"

/*
 * loads the webkit stack from /var/wkd next to the system one and makes the
 * process use it: class names, bound symbols and UIKit categories move over.
 * 0 on success, -1 when the replacement could not be loaded
 */
int wkd_displace(wk26_hook_fn hook);

#endif
