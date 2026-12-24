#ifndef WK26_HOSTS_H
#define WK26_HOSTS_H

/* null terminated lowercase host lists, recovered from WK26.dylib __const */
extern const char *const wk26_tracker_hosts[];
extern const char *const wk26_ad_hosts[];

/* true when host or any parent domain of it is in the list, case folded */
int wk26_host_in_list(const char *host, const char *const *list);

#endif
