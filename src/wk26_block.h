#ifndef WK26_BLOCK_H
#define WK26_BLOCK_H

#import <Foundation/Foundation.h>

/* answers requests to known ad and tracker hosts with an empty body */
@interface WK26BlockProtocol : NSURLProtocol
@end

void wk26_block_configure(BOOL trackers, BOOL ads);

#endif
