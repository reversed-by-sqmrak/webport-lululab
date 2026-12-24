/*
 * Settings pane for Web Port, loaded by Preferences from
 * /Library/PreferenceBundles/WK26Prefs.bundle. it only writes the files that
 * WK26.dylib reads at launch, it never talks to a running app
 */
#import <AppList/AppList.h>
#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>
#import <UIKit/UIKit.h>

#import <math.h>
#import <stdio.h>
#import <string.h>
#import <sys/stat.h>
#import <unistd.h>

#import "../src/wk26_ua.h"

#define WK26_OVERRIDES_DIR "/Library/WK26/Overrides"
#define WK26_ENGINE_PREFS @"/var/mobile/Library/Preferences/me.lululab.wk.plist"
#define WK26_UA_FILE @"/Library/WK26/UserAgent"
#define LULULAB_PREFS_BUNDLE @"/Library/PreferenceBundles/LululabPrefs.bundle"

static NSString *const kIdentifierKey = @"WK26Identifier";
static NSString *const kModeKey = @"WK26UAMode";

static NSDictionary *engine_prefs(void)
{
    NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:WK26_ENGINE_PREFS];

    return [prefs isKindOfClass:[NSDictionary class]] ? prefs : [NSDictionary dictionary];
}

static void write_engine_bool(NSString *key, BOOL value)
{
    NSMutableDictionary *prefs = [engine_prefs() mutableCopy];

    [prefs setObject:[NSNumber numberWithBool:value] forKey:key];
    [prefs writeToFile:WK26_ENGINE_PREFS atomically:YES];
    [prefs release];
}

static BOOL engine_bool(NSString *key, BOOL fallback)
{
    id value = [engine_prefs() objectForKey:key];

    return [value respondsToSelector:@selector(boolValue)] ? [value boolValue] : fallback;
}

/* value of one field of a package in the dpkg status database */
static NSString *dpkg_field(NSString *package, NSString *field)
{
    NSString *status = [NSString stringWithContentsOfFile:@"/var/lib/dpkg/status" encoding:NSUTF8StringEncoding error:NULL];
    NSString *head = [@"Package: " stringByAppendingString:package];
    NSString *prefix = [field stringByAppendingString:@": "];
    BOOL inside = NO;
    NSString *line;

    if (![package length] || ![field length]) {
        return nil;
    }
    for (line in [status componentsSeparatedByString:@"\n"]) {
        if (![line length]) {
            inside = NO;
            continue;
        }
        if ([line hasPrefix:@"Package: "]) {
            inside = [line isEqualToString:head];
        } else if (inside && [line hasPrefix:prefix]) {
            return [[line substringFromIndex:[prefix length]] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        }
    }
    return nil;
}

static UIImage *lululab_icon(NSString *bundle_path)
{
    CGFloat scale;
    UIImage *image;

    if (![bundle_path length]) {
        return nil;
    }
    if ([[UIScreen mainScreen] respondsToSelector:@selector(scale)]) {
        scale = [[UIScreen mainScreen] scale];
        if (scale >= 2.0f) {
            image = [UIImage imageWithContentsOfFile:[bundle_path stringByAppendingPathComponent:@"icon@2x.png"]];
            if (image) {
                if ([UIImage respondsToSelector:@selector(imageWithCGImage:scale:orientation:)]) {
                    return [UIImage imageWithCGImage:[image CGImage] scale:scale orientation:[image imageOrientation]];
                }
                return image;
            }
        }
    }
    return [UIImage imageWithContentsOfFile:[bundle_path stringByAppendingPathComponent:@"icon.png"]];
}

static BOOL identifier_is_safe(NSString *identifier)
{
    const char *id = [identifier UTF8String];

    return id && *id && !strchr(id, '/') && strcmp(id, ".") != 0 && strcmp(id, "..") != 0;
}

static NSString *override_path(NSString *identifier)
{
    char path[1024];
    int n;

    if (!identifier_is_safe(identifier)) {
        return nil;
    }
    n = snprintf(path, sizeof(path), "%s/%s", WK26_OVERRIDES_DIR, [identifier UTF8String]);
    return n > 0 && (size_t)n < sizeof(path) ? [NSString stringWithUTF8String:path] : nil;
}

static BOOL override_exists(NSString *identifier)
{
    NSString *path = override_path(identifier);
    struct stat st;

    return path && stat([path fileSystemRepresentation], &st) == 0 && S_ISREG(st.st_mode);
}

/* key=value pairs of an override file, nil when the file cannot be read */
static NSMutableDictionary *override_pairs(NSString *identifier)
{
    NSString *path = override_path(identifier);
    NSString *contents;
    NSMutableDictionary *pairs;
    NSArray *lines;
    NSString *line;

    if (!path) {
        return nil;
    }
    contents = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL];
    if (!contents) {
        return nil;
    }
    pairs = [NSMutableDictionary dictionary];
    lines = [contents componentsSeparatedByString:@"\n"];
    for (line in lines) {
        NSString *trimmed = [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        NSRange separator;
        NSString *key;
        NSString *value;

        if (![trimmed length] || [trimmed hasPrefix:@"#"]) {
            continue;
        }
        separator = [trimmed rangeOfString:@"="];
        if (separator.location == NSNotFound) {
            continue;
        }
        key = [[trimmed substringToIndex:separator.location] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        value = [[trimmed substringFromIndex:separator.location + separator.length] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if ([key length]) {
            [pairs setObject:value forKeyedSubscript:key];
        }
    }
    return pairs;
}

@interface WK26RootListController : PSListController
@end

@implementation WK26RootListController

- (id)specifiers
{
    if (!_specifiers) {
        NSArray *loaded = [self loadSpecifiersFromPlistName:@"Root" target:self] ?: @[];
        NSMutableArray *list = [NSMutableArray arrayWithArray:loaded];
        NSBundle *bundle = [NSBundle bundleForClass:[self class]];
        NSDictionary *info = [bundle infoDictionary];
        NSString *package = [info objectForKey:@"LLPackage"];
        NSString *name = dpkg_field(package, @"Name");
        NSString *version = dpkg_field(package, @"Version");
        NSString *footer = nil;

        if (![name length]) {
            name = [info objectForKey:@"CFBundleDisplayName"];
            if (!name) {
                name = [info objectForKey:@"CFBundleName"];
            }
        }
        if (![version length]) {
            version = [info objectForKey:@"CFBundleShortVersionString"];
        }
        if ([name length] && [version length]) {
            footer = [NSString stringWithFormat:@"%@ %@, a lululab project. Distributed free of charge.", name, version];
        }
        if (footer) {
            Class specClass = NSClassFromString(@"PSSpecifier");

            if (specClass) {
                id group = [specClass performSelector:@selector(groupSpecifierWithName:) withObject:nil];
                if (group) {
                    [group performSelector:@selector(setProperty:forKey:) withObject:footer withObject:@"footerText"];
                    [list addObject:group];
                }
            }
        }
        _specifiers = [list retain];
    }
    return _specifiers;
}

/* the pane shows the switch the other way round: on means blur is off */
- (id)disableBlurForSpecifier:(PSSpecifier *)specifier
{
    return [NSNumber numberWithBool:!engine_bool(@"RenderBlur", NO)];
}

- (void)setDisableBlur:(id)value specifier:(PSSpecifier *)specifier
{
    write_engine_bool(@"RenderBlur", ![value boolValue]);
}

- (id)engineBoolForSpecifier:(PSSpecifier *)specifier
{
    NSString *key = [specifier propertyForKey:@"engineKey"];
    BOOL fallback = [[specifier propertyForKey:@"default"] boolValue];

    return [NSNumber numberWithBool:engine_bool(key, fallback)];
}

- (void)setEngineBool:(id)value specifier:(PSSpecifier *)specifier
{
    write_engine_bool([specifier propertyForKey:@"engineKey"], [value boolValue]);
}

/* family icons above the list, the shared lululab one first when its bundle is installed */
- (void)viewWillAppear:(BOOL)animated
{
    UITableView *table;
    CGFloat width;
    UIImage *shared;
    UIImage *own;
    UIImage *icons[2];
    UIView *header = nil;
    NSUInteger count;
    NSUInteger i;

    [super viewWillAppear:animated];
    table = [self table];
    if ([table tableHeaderView]) {
        return;
    }
    width = table ? [table bounds].size.width : 0.0f;
    shared = lululab_icon(LULULAB_PREFS_BUNDLE);
    own = lululab_icon([[NSBundle bundleForClass:[self class]] resourcePath]);
    if (own) {
        CGFloat total;
        CGFloat x;

        if (width <= 0.0f) {
            width = 320.0f;
        }
        count = (shared ? 1 : 0) + 1;
        total = (CGFloat)count * 29.0f + ((CGFloat)count - 1.0f) * 4.0f;
        header = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, width, 45.0f)];
        [header setBackgroundColor:[UIColor clearColor]];
        [header setAutoresizingMask:UIViewAutoresizingFlexibleWidth];
        icons[0] = shared;
        icons[1] = own;
        x = roundf((width - total) * 0.5f);
        for (i = 0; i < 2; i++) {
            UIImageView *view;

            if (!icons[i]) {
                continue;
            }
            view = [[UIImageView alloc] initWithImage:icons[i]];
            [view setFrame:CGRectMake(x, 16.0f, 29.0f, 29.0f)];
            [view setAutoresizingMask:UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin];
            [header addSubview:view];
            [view release];
            x += 33.0f;
        }
    }
    [table setTableHeaderView:header];
    [header release];
}

@end

@interface WK26AppListController : PSListController
@end

@implementation WK26AppListController

- (PSSpecifier *)groupSpecifierNamed:(NSString *)name footer:(NSString *)footer
{
    PSSpecifier *group = [PSSpecifier preferenceSpecifierNamed:name
                                                        target:self
                                                           set:NULL
                                                           get:NULL
                                                        detail:nil
                                                          cell:PSGroupCell
                                                          edit:nil];

    if (footer) {
        [group setProperty:footer forKey:@"footerText"];
    }
    return group;
}

- (PSSpecifier *)toggleSpecifierNamed:(NSString *)name identifier:(NSString *)identifier icon:(UIImage *)icon
{
    PSSpecifier *spec = [PSSpecifier preferenceSpecifierNamed:name
                                                       target:self
                                                          set:@selector(setPreferenceValue:specifier:)
                                                          get:@selector(readPreferenceValue:)
                                                       detail:nil
                                                         cell:PSSwitchCell
                                                         edit:nil];
    int on_by_default = 0;
    const char *id = [identifier UTF8String];

    if (id) {
        if (strcmp(id, "com.apple.mobilesafari") == 0 || strcmp(id, "com.apple.WebSheet") == 0) {
            on_by_default = 1;
        } else {
            on_by_default = strcmp(id, "com.apple.webapp") == 0;
        }
    }
    [spec setProperty:identifier forKey:kIdentifierKey];
    [spec setProperty:[NSNumber numberWithInt:on_by_default] forKey:@"default"];
    if (icon) {
        [spec setProperty:icon forKey:@"iconImage"];
    }
    return spec;
}

- (id)specifiers
{
    if (!_specifiers) {
        NSMutableArray *list = [[NSMutableArray alloc] init];
        ALApplicationList *apps = [ALApplicationList sharedApplicationList];
        NSDictionary *names = [apps applications];
        NSArray *sorted = [names keysSortedByValueUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
        PSSpecifier *hostsGroup;
        PSSpecifier *appsGroup;
        PSSpecifier *spec;
        NSString *safari;
        NSString *identifier;
        NSString *footer;

        hostsGroup = [self groupSpecifierNamed:@"System Web Hosts" footer:nil];
        [list addObject:hostsGroup];
        safari = names[@"com.apple.mobilesafari"];
        if (!safari) {
            safari = @"Safari";
        }
        spec = [self toggleSpecifierNamed:safari
                               identifier:@"com.apple.mobilesafari"
                                     icon:[apps iconOfSize:ALApplicationIconSizeSmall forDisplayIdentifier:@"com.apple.mobilesafari"]];
        [list addObject:spec];
        spec = [self toggleSpecifierNamed:@"Wi-Fi Captive Portal (WebSheet)"
                               identifier:@"com.apple.WebSheet"
                                     icon:[apps iconOfSize:ALApplicationIconSizeSmall forDisplayIdentifier:@"com.apple.WebSheet"]];
        [list addObject:spec];
        spec = [self toggleSpecifierNamed:@"Web Clips"
                               identifier:@"com.apple.webapp"
                                     icon:[apps iconOfSize:ALApplicationIconSizeSmall forDisplayIdentifier:@"com.apple.webapp"]];
        [list addObject:spec];

        appsGroup = [self groupSpecifierNamed:@"Applications" footer:nil];
        [list addObject:appsGroup];
        for (identifier in sorted) {
            const char *id = [identifier UTF8String];
            NSString *name;

            if (!id || !*id || strcmp(id, "com.apple.springboard") == 0 ||
                strcmp(id, "com.apple.mobilesafari") == 0 || strcmp(id, "com.apple.WebSheet") == 0 ||
                strcmp(id, "com.apple.webapp") == 0) {
                continue;
            }
            name = names[identifier];
            spec = [self toggleSpecifierNamed:name
                                   identifier:identifier
                                         icon:[apps iconOfSize:ALApplicationIconSizeSmall forDisplayIdentifier:identifier]];
            [list addObject:spec];
        }

        _specifiers = list;
        footer = [self footerForDefault:YES];
        if ([footer length]) {
            [hostsGroup setProperty:footer forKey:@"footerText"];
        }
        footer = [self footerForDefault:NO];
        if ([footer length]) {
            [appsGroup setProperty:footer forKey:@"footerText"];
        }
    }
    return _specifiers;
}

- (id)footerForDefault:(BOOL)on_default
{
    NSUInteger switched = 0;
    PSSpecifier *spec;
    NSString *base = on_default ? @"" : @"Not every app survives modern WebKit.";

    for (spec in _specifiers) {
        NSString *identifier;
        NSNumber *fallback;

        if (!spec) {
            continue;
        }
        identifier = [[spec properties] objectForKey:kIdentifierKey];
        if (!identifier) {
            continue;
        }
        fallback = [[spec properties] objectForKey:@"default"];
        if ([fallback boolValue] != on_default) {
            continue;
        }
        if (override_pairs(identifier)) {
            switched++;
        }
    }
    if (switched != 0) {
        NSString *message = [NSString stringWithFormat:@"%lu switched %@ here.", (unsigned long)switched, on_default ? @"off" : @"on"];

        if ([base length]) {
            return [base stringByAppendingFormat:@" %@", message];
        }
        return message;
    }
    return base;
}

- (id)readPreferenceValue:(PSSpecifier *)specifier
{
    NSString *identifier = nil;
    NSNumber *fallback = nil;
    BOOL enabled;

    if (specifier) {
        identifier = [[specifier properties] objectForKey:kIdentifierKey];
        fallback = [[specifier properties] objectForKey:@"default"];
    }
    enabled = [fallback boolValue];
    if (override_exists(identifier)) {
        enabled = !enabled;
    }
    return [NSNumber numberWithBool:enabled];
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier
{
    NSString *identifier = nil;

    if (specifier) {
        identifier = [[specifier properties] objectForKey:kIdentifierKey];
    }
    if (value && identifier) {
        NSNumber *fallback = [[specifier properties] objectForKey:@"default"];

        [self setIdentifier:identifier enabled:[value boolValue] isDefault:[fallback boolValue]];
        [self reloadSpecifiers];
    }
}

- (void)setIdentifier:(NSString *)identifier enabled:(BOOL)enabled isDefault:(BOOL)on_default
{
    NSString *path = override_path(identifier);

    if (!path) {
        return;
    }
    if (enabled == on_default) {
        unlink([path fileSystemRepresentation]);
        return;
    }
    {
        NSString *when = [NSDateFormatter localizedStringFromDate:[NSDate date]
                                                        dateStyle:NSDateFormatterMediumStyle
                                                        timeStyle:NSDateFormatterMediumStyle];
        NSString *body = [NSString stringWithFormat:@"state=%@\ndefault=%@\nset-by=Settings\nwhen=%@\n",
                          enabled ? @"on" : @"off", on_default ? @"on" : @"off", when];

        [body writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    }
}

@end

@interface WK26UserAgentController : PSListController
@end

@implementation WK26UserAgentController {
    NSString *_mode;
}

- (void)writeMode:(NSString *)mode custom:(NSString *)custom
{
    NSMutableString *body = [NSMutableString stringWithFormat:@"mode=%@\n", mode];
    NSString *when;

    if ([custom length]) {
        [body appendFormat:@"ua=%@\n", custom];
    }
    when = [NSDateFormatter localizedStringFromDate:[NSDate date]
                                          dateStyle:NSDateFormatterMediumStyle
                                          timeStyle:NSDateFormatterMediumStyle];
    [body appendFormat:@"set-by=Settings\nwhen=%@\n", when];
    [body writeToFile:WK26_UA_FILE atomically:YES encoding:NSUTF8StringEncoding error:NULL];
}

- (NSString *)currentMode
{
    char value[0x40];

    if (!wk26_kv_read([WK26_UA_FILE fileSystemRepresentation], "mode", value, sizeof(value)) || value[0] == '\0') {
        strcpy(value, "auto");
    }
    return [NSString stringWithUTF8String:value];
}

- (NSString *)currentCustom
{
    char value[WK26_UA_MAX];

    if (!wk26_kv_read([WK26_UA_FILE fileSystemRepresentation], "ua", value, sizeof(value))) {
        return @"";
    }
    return [NSString stringWithUTF8String:value];
}

/* the string apps will report on their next launch */
- (NSString *)effectiveUA
{
    char ua[WK26_UA_MAX];

    if (!wk26_ua_resolve([WK26_UA_FILE fileSystemRepresentation], ua, sizeof(ua))) {
        return @"(none, the engine reports itself)";
    }
    return [NSString stringWithUTF8String:ua];
}

- (PSSpecifier *)groupNamed:(NSString *)name footer:(NSString *)footer
{
    PSSpecifier *group = [PSSpecifier preferenceSpecifierNamed:name
                                                        target:self
                                                           set:NULL
                                                           get:NULL
                                                        detail:nil
                                                          cell:PSGroupCell
                                                          edit:nil];

    if (footer) {
        [group setProperty:footer forKey:@"footerText"];
    }
    return group;
}

- (id)specifiers
{
    if (!_specifiers) {
        NSMutableArray *list = [[NSMutableArray alloc] init];
        NSString *mode = [[self currentMode] retain];
        size_t i;

        [_mode release];
        _mode = mode;
        [list addObject:[self groupNamed:@"User Agent" footer:@"Takes effect at the app's next launch."]];
        for (i = 0; i < WK26_UA_COUNT; i++) {
            const wk26_ua_entry *entry = &wk26_ua_table[i];
            PSSpecifier *spec = [PSSpecifier preferenceSpecifierNamed:[NSString stringWithUTF8String:entry->label]
                                                               target:self
                                                                  set:NULL
                                                                  get:NULL
                                                               detail:nil
                                                                 cell:PSButtonCell
                                                                 edit:nil];

            [spec setProperty:[NSString stringWithUTF8String:entry->id] forKey:kModeKey];
            [spec setProperty:[NSString stringWithUTF8String:entry->detail] forKey:@"staticTextMessage"];
            spec->action = @selector(selectMode:);
            [list addObject:spec];
        }
        if ([_mode isEqualToString:@"custom"]) {
            PSSpecifier *spec = [PSSpecifier preferenceSpecifierNamed:@""
                                                                target:self
                                                                   set:@selector(setCustom:specifier:)
                                                                   get:@selector(readCustom:)
                                                                detail:nil
                                                                  cell:PSEditTextCell
                                                                  edit:nil];

            [spec setProperty:@"Mozilla/5.0 ..." forKey:@"placeholder"];
            [spec setProperty:[NSNumber numberWithBool:NO] forKey:@"autoCaps"];
            [spec setProperty:[NSNumber numberWithBool:NO] forKey:@"autoCorrection"];
            [list addObject:spec];
        }
        [list addObject:[self groupNamed:@"In Effect" footer:[self effectiveUA]]];
        _specifiers = list;
    }
    return _specifiers;
}

- (void)selectMode:(PSSpecifier *)specifier
{
    NSString *mode;

    if (!specifier) {
        return;
    }
    mode = [[specifier properties] objectForKey:kModeKey];
    if (mode) {
        [self writeMode:mode custom:[self currentCustom]];
        [self reloadSpecifiers];
    }
}

- (id)readCustom:(PSSpecifier *)specifier
{
    return [self currentCustom];
}

- (void)setCustom:(id)value specifier:(PSSpecifier *)specifier
{
    [self writeMode:@"custom" custom:[value isKindOfClass:[NSString class]] ? value : @""];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    UITableViewCell *cell = [super tableView:tableView cellForRowAtIndexPath:indexPath];
    NSInteger row = [indexPath row];

    /* section 0 holds the ten mode rows, the current one gets the checkmark */
    if ([indexPath section] != 0 || row < 0 || row >= WK26_UA_COUNT) {
        return cell;
    }
    [cell setAccessoryType:[[self currentMode] isEqualToString:[NSString stringWithUTF8String:wk26_ua_table[row].id]]
                               ? UITableViewCellAccessoryCheckmark
                               : UITableViewCellAccessoryNone];
    return cell;
}

- (void)dealloc
{
    [_mode release];
    [super dealloc];
}

@end
