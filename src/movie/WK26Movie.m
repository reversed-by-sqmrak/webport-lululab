/*
 * the media engine hands fullscreen video to this library; the movie host
 * presents MediaPlayer's controller in a separate window and reports its
 * state back through the callback table
 */
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <MediaPlayer/MediaPlayer.h>
#import <dispatch/dispatch.h>
#import <stdint.h>

typedef void (*WK26MovieExitCallback)(void *ctx, double position, BOOL ended);

void WK26Trace(const char *message);

@interface WK26MoviePresenterViewController : UIViewController
@end

@interface WK26MovieHost : NSObject {
    BOOL _finished;
    MPMoviePlayerViewController *_vc;
    UIViewController *_presenter;
    WK26MovieExitCallback _onExit;
    void *_ctx;
    NSTimer *_poll;
}

@property (nonatomic, retain) MPMoviePlayerViewController *vc;
@property (nonatomic, assign) UIViewController *presenter;
@property (nonatomic, assign) WK26MovieExitCallback onExit;
@property (nonatomic, assign) void *ctx;
@property (nonatomic, assign) BOOL finished;
@property (nonatomic, retain) NSTimer *poll;

- (void)finishWithReason:(const char *)reason ended:(BOOL)ended;
- (void)finishWithReason:(const char *)reason ended:(BOOL)ended errorCode:(int)errorCode;
- (void)playbackDidFinish:(NSNotification *)notification;
- (void)sample:(NSTimer *)timer;
@end

static int movie_active;
static int movie_last_error;
static BOOL movie_transitioning;
static unsigned int movie_retry_count;
static int movie_current_ms;
static int movie_duration_ms;
static WK26MovieHost *movie_host;
static UIWindow *movie_overlay_window;
static UIWindow *movie_previous_key_window;

/*
 * the trace hook is empty in the reference build; callers still evaluate the
 * error description, so keep the argument evaluation at the call sites
 */
void WK26Trace(const char *message)
{
    (void)message;
}

static void wk26_movie_remove_overlay_window(void)
{
    UIWindow *window = movie_overlay_window;

    if (window == nil)
        return;
    movie_overlay_window = nil;
    [window setHidden:YES];
    [window setRootViewController:nil];
    if (movie_previous_key_window != nil)
        [movie_previous_key_window makeKeyWindow];
    [movie_previous_key_window release];
    movie_previous_key_window = nil;
    [window release];
}

static void wk26_movie_dismissal_completed(void)
{
    movie_transitioning = NO;
    wk26_movie_remove_overlay_window();
}

static MPMovieSourceType wk26_movie_source_type(NSURL *content_url)
{
    NSString *path = [[content_url path] lowercaseString];

    if (path == nil)
        return MPMovieSourceTypeStreaming;
    if ([path hasSuffix:@".m3u8"] || [path hasSuffix:@".m3u"])
        return MPMovieSourceTypeStreaming;
    if ([path rangeOfString:@"/hls_variant/"].location != NSNotFound)
        return MPMovieSourceTypeStreaming;
    if ([path rangeOfString:@"/hls_playlist/"].location != NSNotFound)
        return MPMovieSourceTypeStreaming;
    return MPMovieSourceTypeFile;
}

static void wk26_movie_present_on_main(NSString *url_string, double start_time,
                                       WK26MovieExitCallback on_exit, void *ctx)
{
    UIApplication *app;
    UIWindow *window = nil;
    UIViewController *presenter = nil;
    UIViewController *top;
    WK26MoviePresenterViewController *presenter_controller;
    NSURL *content_url;
    NSString *escaped;
    MPMovieSourceType source_type;
    MPMoviePlayerViewController *controller;
    MPMoviePlayerController *player;
    NSNotificationCenter *center;
    WK26MovieHost *host;
    NSTimer *timer;

    if (movie_host != nil)
        return;
    if (movie_transitioning) {
        if (movie_retry_count++ <= 29) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 100 * NSEC_PER_MSEC),
                           dispatch_get_main_queue(), ^{
                wk26_movie_present_on_main(url_string, start_time, on_exit, ctx);
            });
            return;
        }
        movie_transitioning = NO;
        movie_retry_count = 0;
    }

    app = [UIApplication sharedApplication];
    window = [[app keyWindow] retain];
    presenter = [[window rootViewController] retain];
    if (presenter == nil) {
        for (UIWindow *candidate in [app windows]) {
            if ([candidate rootViewController] == nil)
                continue;
            [window release];
            window = [candidate retain];
            presenter = [[window rootViewController] retain];
            break;
        }
    }
    if (presenter == nil) {
        if (movie_overlay_window == nil) {
            CGRect bounds = CGRectZero;
            UIScreen *screen = [UIScreen mainScreen];

            if (screen != nil)
                bounds = [screen bounds];
            [movie_previous_key_window release];
            movie_previous_key_window = [[app keyWindow] retain];
            movie_overlay_window = [[UIWindow alloc] initWithFrame:bounds];
            [movie_overlay_window setWindowLevel:UIWindowLevelNormal + 1.0];
            [movie_overlay_window setBackgroundColor:[UIColor blackColor]];
            presenter_controller = [[WK26MoviePresenterViewController alloc] init];
            [movie_overlay_window setRootViewController:presenter_controller];
            [[presenter_controller view] setBackgroundColor:[UIColor blackColor]];
            [presenter_controller release];
            [movie_overlay_window makeKeyAndVisible];
        }
        presenter = [[movie_overlay_window rootViewController] retain];
    }

    top = presenter;
    presenter = nil;
    while (YES) {
        UIViewController *next = [[top presentedViewController] retain];

        if (next == nil) {
            [next release];
            break;
        }
        [top release];
        top = next;
    }
    [window release];

    if (top == nil) {
        if (on_exit != NULL)
            on_exit(ctx, 0.0, NO);
        return;
    }

    content_url = [NSURL URLWithString:url_string];
    if (content_url == nil) {
        escaped = [url_string stringByAddingPercentEscapesUsingEncoding:NSUTF8StringEncoding];
        content_url = [NSURL URLWithString:escaped];
    }
    if (content_url == nil) {
        if (on_exit != NULL)
            on_exit(ctx, 0.0, NO);
        [top release];
        return;
    }

    source_type = wk26_movie_source_type(content_url);

    controller = [[MPMoviePlayerViewController alloc] initWithContentURL:content_url];
    if (controller == nil) {
        if (on_exit != NULL)
            on_exit(ctx, 0.0, NO);
        [top release];
        return;
    }

    player = [controller moviePlayer];
    [player setMovieSourceType:source_type];
    [player setControlStyle:MPMovieControlStyleFullscreen];
    [player setShouldAutoplay:YES];
    if (start_time > 0.25)
        [player setInitialPlaybackTime:start_time];

    center = [NSNotificationCenter defaultCenter];
    host = [[WK26MovieHost alloc] init];
    [host setVc:controller];
    [host setPresenter:top];
    [host setOnExit:on_exit];
    [host setCtx:ctx];
    [movie_host release];
    movie_host = [host retain];
    [center addObserver:host
               selector:@selector(playbackDidFinish:)
                   name:MPMoviePlayerPlaybackDidFinishNotification
                 object:player];

    movie_transitioning = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 800 * NSEC_PER_MSEC),
                   dispatch_get_main_queue(), ^{
        movie_transitioning = NO;
    });
    [top presentMoviePlayerViewControllerAnimated:controller];
    [player prepareToPlay];
    [player play];

    movie_current_ms = -1;
    movie_duration_ms = -1;
    movie_active = 1;
    [host sample:nil];
    timer = [[NSTimer scheduledTimerWithTimeInterval:0.1
                                              target:host
                                            selector:@selector(sample:)
                                            userInfo:nil
                                             repeats:YES] retain];
    [host setPoll:timer];
    [timer release];
    [host release];
    [controller release];
    [top release];
}

int wk26_native_movie_present(const char *url, double start_time,
                              WK26MovieExitCallback on_exit, void *ctx)
{
    int started = 0;
    NSString *url_string;

    movie_last_error = 0;
    if (url == NULL || url[0] == '\0')
        return 0;

    url_string = [[NSString stringWithUTF8String:url] retain];
    if (url_string != nil && NSClassFromString(@"MPMoviePlayerViewController") != nil) {
        dispatch_async(dispatch_get_main_queue(), ^{
            wk26_movie_present_on_main(url_string, start_time, on_exit, ctx);
        });
        started = 1;
    }
    [url_string release];
    return started;
}

void wk26_native_movie_dismiss(void)
{
    dispatch_async(dispatch_get_main_queue(), ^{
        if (movie_host != nil)
            [movie_host finishWithReason:"dismissed by page" ended:NO];
    });
}

void wk26_native_movie_seek(double position)
{
    dispatch_async(dispatch_get_main_queue(), ^{
        if (movie_host == nil)
            return;
        [[[movie_host vc] moviePlayer] setCurrentPlaybackTime:position];
    });
}

int wk26_native_movie_is_active(void)
{
    return movie_active;
}

double wk26_native_movie_current_time(void)
{
    if (movie_current_ms < 0)
        return -1.0;
    return (double)movie_current_ms / 1000.0;
}

double wk26_native_movie_duration(void)
{
    if (movie_duration_ms < 0)
        return -1.0;
    return (double)movie_duration_ms / 1000.0;
}

int wk26_native_movie_last_error(void)
{
    return movie_last_error;
}

@implementation WK26MoviePresenterViewController

- (BOOL)shouldAutorotate
{
    return YES;
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations
{
    return UIInterfaceOrientationMaskPortrait | UIInterfaceOrientationMaskLandscapeLeft |
           UIInterfaceOrientationMaskLandscapeRight;
}

- (BOOL)shouldAutorotateToInterfaceOrientation:(UIInterfaceOrientation)orientation
{
    return orientation != UIInterfaceOrientationPortraitUpsideDown;
}

- (BOOL)prefersStatusBarHidden
{
    return YES;
}

@end

@implementation WK26MovieHost

@synthesize vc = _vc;
@synthesize presenter = _presenter;
@synthesize onExit = _onExit;
@synthesize ctx = _ctx;
@synthesize finished = _finished;
@synthesize poll = _poll;

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_poll release];
    _presenter = nil;
    [_vc release];
    [super dealloc];
}

- (void)finishWithReason:(const char *)reason ended:(BOOL)ended
{
    [self finishWithReason:reason ended:ended errorCode:0];
}

- (void)finishWithReason:(const char *)reason ended:(BOOL)ended errorCode:(int)errorCode
{
    NSTimer *timer;
    MPMoviePlayerViewController *controller;
    double position = 0.0;
    double current;
    UIViewController *presenter;
    UIViewController *presented;
    int current_ms;
    WK26MovieExitCallback callback;
    void *callback_ctx;

    (void)reason;
    if (self.finished)
        return;
    self.finished = YES;
    movie_active = 0;
    movie_last_error = errorCode;

    timer = [[self poll] retain];
    [timer invalidate];
    self.poll = nil;
    [timer release];

    controller = self.vc;
    current = [[controller moviePlayer] currentPlaybackTime];
    if (current >= 0.0)
        position = current;
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [[controller moviePlayer] stop];

    presenter = [self presenter];
    if (presenter != nil) {
        movie_transitioning = YES;
        presented = [presenter presentedViewController];
        if (presented != nil) {
            if (presented == controller) {
                [presenter dismissViewControllerAnimated:YES completion:^{
                    wk26_movie_dismissal_completed();
                }];
            } else {
                [controller dismissViewControllerAnimated:NO completion:^{
                    wk26_movie_dismissal_completed();
                }];
            }
        } else {
            movie_transitioning = NO;
            wk26_movie_remove_overlay_window();
        }
    } else {
        movie_transitioning = NO;
        wk26_movie_remove_overlay_window();
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        wk26_movie_remove_overlay_window();
    });

    current_ms = (int)(position * 1000.0);
    if (position <= 0.0)
        current_ms = -1;
    movie_current_ms = current_ms;
    movie_duration_ms = -1;

    callback = self.onExit;
    callback_ctx = self.ctx;
    self.onExit = NULL;
    [movie_host release];
    movie_host = nil;
    if (callback != NULL)
        callback(callback_ctx, position, ended);
}

- (void)playbackDidFinish:(NSNotification *)notification
{
    NSDictionary *user_info = [notification userInfo];
    id reason_object = [user_info objectForKey:MPMoviePlayerPlaybackDidFinishReasonUserInfoKey];
    NSInteger reason = 2;
    id error = [user_info objectForKey:@"error"];
    MPMoviePlayerViewController *controller;
    double current;
    double duration;

    if (reason_object != nil)
        reason = [reason_object integerValue];
    if (error != nil)
        WK26Trace([[error description] UTF8String]);

    controller = self.vc;
    current = [[controller moviePlayer] currentPlaybackTime];
    duration = [[controller moviePlayer] duration];
    if (reason == 1) {
        NSInteger code = -1;

        if (error != nil) {
            code = [error code];
            if (code == 0)
                code = -1;
        }
        [self finishWithReason:"error" ended:NO errorCode:(int)code];
    } else if (reason != 0) {
        [self finishWithReason:"user exited" ended:NO];
    } else {
        BOOL ended = (duration <= 0.0) || (current >= duration - 1.0);

        [self finishWithReason:"ended" ended:ended];
    }
}

- (void)sample:(NSTimer *)timer
{
    MPMoviePlayerViewController *controller = self.vc;
    MPMoviePlayerController *player = [controller moviePlayer];
    double current = [player currentPlaybackTime];
    double duration = [player duration];
    int current_ms = (int)(current * 1000.0);
    int duration_ms = (int)(duration * 1000.0);

    (void)timer;
    if (current < 0.0)
        current_ms = -1;
    movie_current_ms = current_ms;
    if (duration <= 0.0)
        duration_ms = -1;
    movie_duration_ms = duration_ms;
}

- (MPMoviePlayerViewController *)vc
{
    return _vc;
}

- (void)setVc:(MPMoviePlayerViewController *)vc
{
    if (_vc == vc)
        return;
    [vc retain];
    [_vc release];
    _vc = vc;
}

- (UIViewController *)presenter
{
    return _presenter;
}

- (void)setPresenter:(UIViewController *)presenter
{
    _presenter = presenter;
}

- (WK26MovieExitCallback)onExit
{
    return _onExit;
}

- (void)setOnExit:(WK26MovieExitCallback)onExit
{
    _onExit = onExit;
}

- (void *)ctx
{
    return _ctx;
}

- (void)setCtx:(void *)ctx
{
    _ctx = ctx;
}

- (BOOL)finished
{
    return _finished;
}

- (void)setFinished:(BOOL)finished
{
    _finished = finished;
}

- (NSTimer *)poll
{
    return _poll;
}

- (void)setPoll:(NSTimer *)poll
{
    if (_poll == poll)
        return;
    [poll retain];
    [_poll release];
    _poll = poll;
}

@end
