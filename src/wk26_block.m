#import "wk26_block.h"
#import "wk26_hosts.h"

#import <objc/runtime.h>

static BOOL g_block_trackers;
static BOOL g_block_ads;

/* smallest transparent gif, 43 bytes */
static const unsigned char kPixelGif[43] = {
    0x47, 0x49, 0x46, 0x38, 0x39, 0x61, 0x01, 0x00, 0x01, 0x00, 0x80, 0x00, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00, 0x21, 0xf9, 0x04, 0x01, 0x00, 0x00, 0x00, 0x00, 0x2c, 0x00, 0x00,
    0x00, 0x00, 0x01, 0x00, 0x01, 0x00, 0x00, 0x02, 0x02, 0x44, 0x01, 0x00, 0x3b};

void wk26_block_configure(BOOL trackers, BOOL ads)
{
    g_block_trackers = trackers;
    g_block_ads = ads;
}

static BOOL host_blocked(NSString *urlString)
{
    NSString *host = [[[NSURL URLWithString:urlString] host] lowercaseString];
    const char *utf8 = [host UTF8String];

    if (!utf8) {
        return NO;
    }
    if (g_block_trackers && wk26_host_in_list(utf8, wk26_tracker_hosts)) {
        return YES;
    }
    return g_block_ads && wk26_host_in_list(utf8, wk26_ad_hosts);
}

/* response type that the caller is most likely to parse without an error */
static NSString *content_type_for(NSString *accept, NSString *ext, BOOL main_document)
{
    static NSArray *images;

    if (!images) {
        images = [[NSArray alloc] initWithObjects:@"ico", @"gif", @"png", @"svg", @"jpeg", @"jpg", @"webp", nil];
    }
    if ([accept hasPrefix:@"image/"] || [images containsObject:ext]) {
        return @"image/gif";
    }
    if ([accept isEqualToString:@"text/css"] || [ext isEqualToString:@"css"]) {
        return @"text/css";
    }
    if (main_document || [accept isEqualToString:@"text/html"]) {
        return @"text/html";
    }
    if ([accept rangeOfString:@"json"].location != NSNotFound || [ext isEqualToString:@"json"]) {
        return @"application/json";
    }
    if ([accept isEqualToString:@"*/*"] || [ext isEqualToString:@"js"]) {
        return @"application/javascript";
    }
    return @"text/plain";
}

@implementation WK26BlockProtocol

+ (BOOL)canInitWithRequest:(NSURLRequest *)request
{
    NSString *scheme = [[[request URL] scheme] lowercaseString];
    id cache;

    if (![scheme isEqualToString:@"http"] && ![scheme isEqualToString:@"https"]) {
        return NO;
    }
    /* an open resource cache means the page is served from disk, leave it alone */
    cache = [objc_getClass("PCResourceCache") performSelector:@selector(sharedCache)];
    if (cache && [cache performSelector:@selector(isOpen)]) {
        return NO;
    }
    return host_blocked([[request URL] absoluteString]);
}

+ (NSURLRequest *)canonicalRequestForRequest:(NSURLRequest *)request
{
    return request;
}

- (void)startLoading
{
    NSURLRequest *request = [self request];
    id<NSURLProtocolClient> client = [self client];
    NSString *accept = [[request valueForHTTPHeaderField:@"Accept"] lowercaseString];
    NSString *ext = [[[[request URL] path] pathExtension] lowercaseString];
    NSURL *main_url = [request mainDocumentURL];
    BOOL main_document = main_url && [[[request URL] absoluteString] isEqualToString:[main_url absoluteString]];
    NSString *type = content_type_for(accept ? accept : @"", ext ? ext : @"", main_document);
    NSData *body = [type isEqualToString:@"image/gif"] ? [NSData dataWithBytes:kPixelGif length:sizeof(kPixelGif)]
                                                         : [NSData data];
    NSDictionary *headers = [NSDictionary dictionaryWithObjectsAndKeys:
        type, @"Content-Type",
        [NSString stringWithFormat:@"%lu", (unsigned long)[body length]], @"Content-Length",
        @"*", @"Access-Control-Allow-Origin",
        @"blocked", @"X-WK26", nil];
    NSHTTPURLResponse *response = [[NSHTTPURLResponse alloc] initWithURL:[request URL]
                                                              statusCode:200
                                                             HTTPVersion:@"HTTP/1.1"
                                                            headerFields:headers];

    [client URLProtocol:self didReceiveResponse:response cacheStoragePolicy:NSURLCacheStorageNotAllowed];
    [client URLProtocol:self didLoadData:body];
    [client URLProtocolDidFinishLoading:self];
    [response release];
}

- (void)stopLoading
{
}

@end
