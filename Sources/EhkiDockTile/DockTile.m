#import <AppKit/AppKit.h>

@interface EhkiDockTile : NSObject <NSDockTilePlugIn>
@end

@implementation EhkiDockTile {
    NSDockTile *_tile;
    NSString *_shown;
}

- (void)setDockTile:(NSDockTile *)tile {
    NSDistributedNotificationCenter *center = NSDistributedNotificationCenter.defaultCenter;
    [center removeObserver:self];
    _tile = tile;
    _shown = nil;
    if (!tile) return;
    [center addObserver:self selector:@selector(refresh) name:[self.app stringByAppendingString:@".theme"] object:nil
        suspensionBehavior:NSNotificationSuspensionBehaviorDeliverImmediately];
    [self refresh];
}

- (NSString *)app {
    return [[NSBundle bundleForClass:self.class] objectForInfoDictionaryKey:@"EhkiApp"];
}

- (NSString *)theme {
    CFStringRef app = (__bridge CFStringRef)self.app;
    CFPreferencesSynchronize(app, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    id theme = CFBridgingRelease(CFPreferencesCopyValue(CFSTR("theme"), app, kCFPreferencesCurrentUser, kCFPreferencesAnyHost));
    return [@[@"sand", @"solarized", @"hibiscus", @"ink"] containsObject:theme ?: @""] ? theme : @"nabra";
}

- (void)refresh {
    NSString *theme = self.theme;
    if ([theme isEqualToString:_shown ?: @"nabra"]) return;
    NSURL *file = [[NSBundle bundleForClass:self.class] URLForResource:theme withExtension:@"png"];
    NSImage *picture = file ? [[NSImage alloc] initWithContentsOfURL:file] : nil;
    if (!picture) return;
    NSImageView *view = [[NSImageView alloc] initWithFrame:NSMakeRect(0, 0, _tile.size.width, _tile.size.height)];
    view.image = picture;
    view.imageScaling = NSImageScaleProportionallyUpOrDown;
    _tile.contentView = view;
    _shown = theme;
    [_tile display];
}

@end
