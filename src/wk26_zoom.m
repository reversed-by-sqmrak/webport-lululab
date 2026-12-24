/*
 * page zoom bar for Safari. the new webkit has no text size control on iOS 6,
 * so a long press on the bottom toolbar slides in -25% / reset / +25% buttons
 * that drive WebView pageSizeMultiplier
 */
#import "wk26_zoom.h"
#import "wk26_images.h"
#import "wk26_swizzle.h"

#import <UIKit/UIKit.h>
#import <math.h>

extern id objc_storeWeak(id *location, id value);
extern id objc_loadWeakRetained(id *location);

/* private Safari and webkit interfaces, declared so the calls type check */
@protocol WK26WebView <NSObject>
- (float)pageSizeMultiplier;
- (void)setPageSizeMultiplier:(float)multiplier;
@end

@protocol WK26SafariTab <NSObject>
- (id)browserView;
- (id)webView;
@end

@protocol WK26SafariBrowser <NSObject>
+ (id)sharedBrowserController;
- (id)tabController;
- (id)activeTabDocument;
@end

@protocol WK26PopoverRect <NSObject>
- (CGRect)actionPopoverPresentationRect;
@end

#define ZOOM_STEP 0.25f
#define ZOOM_MIN 0.5f
#define ZOOM_MAX 3.0f
#define ZOOM_EPS 0.001f

static IMP g_orig_close_tab;
static IMP g_orig_switch_tab;
static IMP g_orig_set_frame;
static IMP g_orig_install_recognizers;
static IMP g_orig_update_buttons;
static id g_zoomed_tab;
static const char kLongPressKey;

@interface WK26PageZoomPanel : NSObject <UIGestureRecognizerDelegate> {
    UIToolbar *_toolbar;
    id _tabDocument;
    UIToolbar *_bar;
    UIControl *_catcher;
    UIBarButtonItem *_zoomOut;
    UIBarButtonItem *_reset;
    UIBarButtonItem *_zoomIn;
    CGRect _toolbarFrame;
}
@property (nonatomic, assign) UIToolbar *toolbar;
@property (nonatomic, assign) id tabDocument;
@property (nonatomic, retain) UIToolbar *bar;
@property (nonatomic, retain) UIControl *catcher;
@property (nonatomic, retain) UIBarButtonItem *zoomOut;
@property (nonatomic, retain) UIBarButtonItem *reset;
@property (nonatomic, retain) UIBarButtonItem *zoomIn;
@property (nonatomic, assign) CGRect toolbarFrame;
+ (WK26PageZoomPanel *)shared;
- (void)showFromToolbar:(UIToolbar *)toolbar;
- (void)dismissAnimated:(BOOL)animated;
- (void)refresh;
- (void)step:(float)delta;
- (void)longPressed:(UILongPressGestureRecognizer *)recognizer;
- (void)outsideTouched;
- (void)zoomOutPressed;
- (void)zoomInPressed;
- (void)resetPressed;
@end

static id current_tab(void)
{
    Class bc = objc_getClass("BrowserController");
    id browser = [bc respondsToSelector:@selector(sharedBrowserController)] ? [(id<WK26SafariBrowser>)bc sharedBrowserController] : nil;
    id tabs = [browser respondsToSelector:@selector(tabController)] ? [(id<WK26SafariBrowser>)browser tabController] : nil;

    return [tabs respondsToSelector:@selector(activeTabDocument)] ? [(id<WK26SafariBrowser>)tabs activeTabDocument] : nil;
}

static id<WK26WebView> tab_web_view(id tab)
{
    id view = [tab respondsToSelector:@selector(browserView)] ? [(id<WK26SafariTab>)tab browserView] : nil;
    id web = [view respondsToSelector:@selector(webView)] ? [(id<WK26SafariTab>)view webView] : nil;

    return [web respondsToSelector:@selector(setPageSizeMultiplier:)] ? web : nil;
}

/* WebView is only safe to touch with the web thread lock held */
static void *(*g_lookup)(const char *name);

static void web_thread_lock(void)
{
    static void (*lock)(void);
    static BOOL looked_up;

    if (!looked_up) {
        lock = g_lookup ? g_lookup("WebThreadLock") : NULL;
        looked_up = lock != NULL;
    }
    if (lock) {
        lock();
    }
}

static float page_zoom(id tab)
{
    id<WK26WebView> web = tab_web_view(tab);

    if (!web) {
        return 1.0f;
    }
    web_thread_lock();
    return [web pageSizeMultiplier];
}

static void set_page_zoom(id tab, float scale)
{
    id<WK26WebView> web = tab_web_view(tab);

    if (!web) {
        return;
    }
    web_thread_lock();
    if (fabsf([web pageSizeMultiplier] - scale) < ZOOM_EPS) {
        return;
    }
    [web setPageSizeMultiplier:scale];
    if (fabsf(scale - 1.0f) >= ZOOM_EPS) {
        objc_storeWeak(&g_zoomed_tab, tab);
    } else {
        id zoomed = objc_loadWeakRetained(&g_zoomed_tab);
        if (zoomed == tab) {
            objc_storeWeak(&g_zoomed_tab, nil);
        }
        [zoomed release];
    }
}

@implementation WK26PageZoomPanel

@synthesize toolbar = _toolbar;
@synthesize tabDocument = _tabDocument;
@synthesize bar = _bar;
@synthesize catcher = _catcher;
@synthesize zoomOut = _zoomOut;
@synthesize reset = _reset;
@synthesize zoomIn = _zoomIn;
@synthesize toolbarFrame = _toolbarFrame;

+ (WK26PageZoomPanel *)shared
{
    static WK26PageZoomPanel *panel;

    if (!panel) {
        panel = [[WK26PageZoomPanel alloc] init];
    }
    return panel;
}

- (void)dealloc
{
    [_bar release];
    [_catcher release];
    [_zoomOut release];
    [_reset release];
    [_zoomIn release];
    [super dealloc];
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)recognizer shouldReceiveTouch:(UITouch *)touch
{
    UIView *view = [recognizer view];
    CGRect hit;
    CGPoint where;

    if (![view respondsToSelector:@selector(actionPopoverPresentationRect)]) {
        return NO;
    }
    hit = CGRectInset([(id<WK26PopoverRect>)view actionPopoverPresentationRect], -8.0f, -4.0f);
    where = touch ? [touch locationInView:view] : CGPointZero;
    return CGRectContainsPoint(hit, where);
}

- (void)longPressed:(UILongPressGestureRecognizer *)recognizer
{
    if ([recognizer state] != UIGestureRecognizerStateBegan) {
        return;
    }
    if (self.bar) {
        [self dismissAnimated:YES];
    } else {
        [self showFromToolbar:(UIToolbar *)[recognizer view]];
    }
}

- (UIBarButtonItem *)titled:(NSString *)title action:(SEL)action
{
    return [[[UIBarButtonItem alloc] initWithTitle:title
                                             style:UIBarButtonItemStyleBordered
                                            target:self
                                            action:action] autorelease];
}

- (UIBarButtonItem *)spaceItem:(UIBarButtonSystemItem)kind width:(CGFloat)width
{
    UIBarButtonItem *item = [[[UIBarButtonItem alloc] initWithBarButtonSystemItem:kind target:nil action:NULL] autorelease];

    if (width > 0) {
        [item setWidth:width];
    }
    return item;
}

- (void)showFromToolbar:(UIToolbar *)toolbar
{
    UIView *host = [toolbar superview];
    id tab = current_tab();
    UIToolbar *bar;
    UIControl *catcher;
    CGRect frame;
    NSArray *positions;
    NSNumber *position;
    NSString *minus = [NSString stringWithFormat:@"%C25%%", (unichar)0x2212];

    if (!host || !tab_web_view(tab)) {
        return;
    }
    self.toolbar = toolbar;
    self.tabDocument = tab;
    frame = toolbar ? [toolbar frame] : CGRectZero;
    self.toolbarFrame = frame;

    /* a full screen control behind the toolbar, any touch outside closes the bar */
    catcher = [[UIControl alloc] initWithFrame:[host bounds]];
    [catcher setAutoresizingMask:UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight];
    [catcher addTarget:self action:@selector(outsideTouched) forControlEvents:UIControlEventTouchDown];
    [host insertSubview:catcher belowSubview:toolbar];
    self.catcher = catcher;
    [catcher release];

    bar = [[UIToolbar alloc] initWithFrame:frame];
    [bar setBarStyle:[toolbar barStyle]];
    [bar setTranslucent:[toolbar isTranslucent]];
    [bar setTintColor:[toolbar tintColor]];
    positions = [NSArray arrayWithObjects:[NSNumber numberWithInteger:0], [NSNumber numberWithInteger:1], nil];
    for (position in positions) {
        UIImage *image = [toolbar backgroundImageForToolbarPosition:[position integerValue] barMetrics:UIBarMetricsDefault];
        if (image) {
            [bar setBackgroundImage:image forToolbarPosition:[position integerValue] barMetrics:UIBarMetricsDefault];
        }
    }
    [bar setAutoresizingMask:UIViewAutoresizingFlexibleWidth];

    self.zoomOut = [self titled:minus action:@selector(zoomOutPressed)];
    self.reset = [self titled:@"Reset" action:@selector(resetPressed)];
    /* the widest title the button can take, so the bar does not shift while zooming */
    [self.reset setPossibleTitles:[NSSet setWithObjects:@"Reset", @"Reset (300%)", nil]];
    self.zoomIn = [self titled:@"+25%" action:@selector(zoomInPressed)];
    [bar setItems:[NSArray arrayWithObjects:
        [self spaceItem:UIBarButtonSystemItemFlexibleSpace width:0], self.zoomOut,
        [self spaceItem:UIBarButtonSystemItemFixedSpace width:10.0f], self.reset,
        [self spaceItem:UIBarButtonSystemItemFixedSpace width:10.0f], self.zoomIn,
        [self spaceItem:UIBarButtonSystemItemFlexibleSpace width:0], nil]];
    [host insertSubview:bar belowSubview:toolbar];
    self.bar = bar;
    [bar release];
    [self refresh];

    [UIView animateWithDuration:0.25 animations:^{
        [self.bar setFrame:CGRectOffset(frame, 0, -frame.size.height)];
    }];
}

- (void)dismissAnimated:(BOOL)animated
{
    UIToolbar *bar = [[self.bar retain] autorelease];

    [self.catcher removeFromSuperview];
    self.catcher = nil;
    self.bar = nil;
    self.tabDocument = nil;
    if (!bar) {
        return;
    }
    if (animated) {
        CGRect home = self.toolbarFrame;
        [UIView animateWithDuration:0.2 animations:^{
            [bar setFrame:home];
        } completion:^(BOOL finished) {
            [bar removeFromSuperview];
        }];
    } else {
        [bar removeFromSuperview];
    }
}

- (void)refresh
{
    float zoom = page_zoom(self.tabDocument);
    long percent = lroundf(zoom * 100.0f);

    [self.zoomOut setEnabled:zoom > ZOOM_MIN + ZOOM_EPS * 0.9f];
    [self.zoomIn setEnabled:zoom < ZOOM_MAX - ZOOM_EPS * 0.9f];
    [self.reset setEnabled:percent != 100];
    [self.reset setTitle:percent == 100 ? @"Reset" : [NSString stringWithFormat:@"Reset (%d%%)", (int)percent]];
}

- (void)step:(float)delta
{
    id tab = self.tabDocument;
    float zoom;

    if (!tab || tab != current_tab()) {
        [self dismissAnimated:YES];
        return;
    }
    zoom = roundf((page_zoom(tab) + delta) * 4.0f) * ZOOM_STEP;
    zoom = fminf(fmaxf(zoom, ZOOM_MIN), ZOOM_MAX);
    set_page_zoom(tab, zoom);
    [self refresh];
}

- (void)zoomOutPressed
{
    [self step:-ZOOM_STEP];
}

- (void)zoomInPressed
{
    [self step:ZOOM_STEP];
}

- (void)resetPressed
{
    id tab = self.tabDocument;

    if (tab) {
        set_page_zoom(tab, 1.0f);
        [self refresh];
    }
}

- (void)outsideTouched
{
    [self dismissAnimated:YES];
}

@end

/* a closed tab takes its zoom with it */
static void wk26_close_tab(id self, SEL _cmd, id tab, BOOL animated)
{
    WK26PageZoomPanel *panel = [WK26PageZoomPanel shared];

    if (tab && [panel tabDocument] == tab) {
        [panel dismissAnimated:NO];
    }
    set_page_zoom(tab, 1.0f);
    ((void (*)(id, SEL, id, BOOL))g_orig_close_tab)(self, _cmd, tab, animated);
}

/* zoom belongs to the tab it was set on, leaving a foreground tab puts it back to 100% */
static void wk26_switch_tab(id self, SEL _cmd, id controller, id from, id to, BOOL in_background)
{
    ((void (*)(id, SEL, id, id, id, BOOL))g_orig_switch_tab)(self, _cmd, controller, from, to, in_background);

    if (!in_background) {
        id zoomed = objc_loadWeakRetained(&g_zoomed_tab);
        if (zoomed && zoomed != to) {
            [[WK26PageZoomPanel shared] dismissAnimated:NO];
            set_page_zoom(zoomed, 1.0f);
            objc_storeWeak(&g_zoomed_tab, nil);
        }
        [zoomed release];
    }
}

static void wk26_toolbar_set_frame(id self, SEL _cmd, CGRect frame)
{
    WK26PageZoomPanel *panel;

    ((void (*)(id, SEL, CGRect))g_orig_set_frame)(self, _cmd, frame);
    panel = [WK26PageZoomPanel shared];
    if ([panel bar] && [panel toolbar] == self && !CGRectEqualToRect(frame, [panel toolbarFrame])) {
        [panel dismissAnimated:NO];
    }
}

static void attach_long_press(id toolbar)
{
    WK26PageZoomPanel *panel;
    UILongPressGestureRecognizer *recognizer;

    if (!toolbar || objc_getAssociatedObject(toolbar, &kLongPressKey)) {
        return;
    }
    panel = [WK26PageZoomPanel shared];
    recognizer = [[UILongPressGestureRecognizer alloc] initWithTarget:panel action:@selector(longPressed:)];
    [recognizer setDelegate:panel];
    [toolbar addGestureRecognizer:recognizer];
    objc_setAssociatedObject(toolbar, &kLongPressKey, recognizer, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [recognizer release];
}

/* the toolbar rebuilds its recognizers and buttons, so the press is attached after each pass */
static void wk26_toolbar_install_recognizers(id self, SEL _cmd)
{
    ((void (*)(id, SEL))g_orig_install_recognizers)(self, _cmd);
    attach_long_press(self);
}

static void wk26_toolbar_update_buttons(id self, SEL _cmd, BOOL animated)
{
    ((void (*)(id, SEL, BOOL))g_orig_update_buttons)(self, _cmd, animated);
    attach_long_press(self);
}

int wk26_install_page_zoom(wk26_lookup_fn lookup)
{
    Class toolbar = objc_getClass("BrowserToolbar");
    Class tabs = objc_getClass("TabController");
    Class browser = objc_getClass("BrowserController");

    g_lookup = lookup;
    /* all four Safari classes have to look like iOS 6 Safari, otherwise leave it alone */
    if (!toolbar || !tabs || !browser ||
        !class_getInstanceMethod(toolbar, @selector(actionPopoverPresentationRect)) ||
        !class_getInstanceMethod(browser, sel_registerName("tabController:didSwitchFromTabDocument:toTabDocument:inBackground:")) ||
        !class_getInstanceMethod(tabs, sel_registerName("closeTabDocument:animated:"))) {
        return 0;
    }
    wk26_swizzle("TabController", "closeTabDocument:animated:", (IMP)wk26_close_tab, &g_orig_close_tab);
    wk26_swizzle("BrowserController", "tabController:didSwitchFromTabDocument:toTabDocument:inBackground:",
                 (IMP)wk26_switch_tab, &g_orig_switch_tab);
    wk26_swizzle("BrowserToolbar", "setFrame:", (IMP)wk26_toolbar_set_frame, &g_orig_set_frame);
    wk26_swizzle("BrowserToolbar", "_installGestureRecognizers", (IMP)wk26_toolbar_install_recognizers,
                 &g_orig_install_recognizers);
    wk26_swizzle("BrowserToolbar", "updateButtonsAnimated:", (IMP)wk26_toolbar_update_buttons, &g_orig_update_buttons);
    return 1;
}
