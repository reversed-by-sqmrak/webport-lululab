#ifndef WK26_ZOOM_H
#define WK26_ZOOM_H

/* resolves an exported webkit symbol, the frameworks load on first use */
typedef void *(*wk26_lookup_fn)(const char *name);

/* long press on Safari's toolbar opens a page zoom bar, 1 when the hooks went in */
int wk26_install_page_zoom(wk26_lookup_fn lookup);

#endif
