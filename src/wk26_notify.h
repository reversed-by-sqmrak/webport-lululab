#ifndef WK26_NOTIFY_H
#define WK26_NOTIFY_H

/*
 * NSNotificationCenter keeps its observers in private tables. the old webkit
 * images register observers during launch and keep receiving notifications
 * after the replacement is loaded, so the registrations have to be refused
 * and the existing ones removed.
 */

/* swaps the registration methods, -1 when the center or a method is missing, 0 on success */
int wkn_watch_registrations(void);

/*
 * walks the observer tables of the default NS and CF notification centers.
 * stats receives six counters: centers checked, entries checked, old entries,
 * unique old observers, observers removed, and a completion flag. when dry_run
 * is set nothing is removed. -1 when a table does not look like a table
 */
int wkn_purge_old_observers(int *stats, int dry_run);

/* observer registrations refused so far */
int wkn_rejected(void);

#endif
