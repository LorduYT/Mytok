#import "GGConfig.h"
#import "GGTheme.h"
#import "GGSettings.h"
#import "GGPrivacy.h"
#import "STWelcome.h"
#import "STNotificationArchive.h"
#import <objc/runtime.h>
#include <string.h>

static char GGApplyingKey;
static char GGWindowEntryKey;

@interface GGWindowEntry : NSObject <UIGestureRecognizerDelegate>
@property(nonatomic, weak) UIWindow *window;
- (void)held:(UILongPressGestureRecognizer *)gesture;
@end

@implementation GGWindowEntry
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    return YES;
}
- (void)held:(UILongPressGestureRecognizer *)gesture {
    if (!GGFlag(@"gesture", YES)) return;
    if (gesture.state != UIGestureRecognizerStateBegan) return;
    UIViewController *top = self.window.rootViewController;
    for (NSUInteger i = 0; top && i < 20; ++i) {
        UIViewController *next = nil;
        if (top.presentedViewController) next = top.presentedViewController;
        else if ([top isKindOfClass:UINavigationController.class]) next = [(UINavigationController *)top visibleViewController];
        else if ([top isKindOfClass:UITabBarController.class]) next = [(UITabBarController *)top selectedViewController];
        if (!next || next == top) break;
        top = next;
    }
    if (!top.isBeingDismissed) GGPresentSettings(top);
}
@end

@interface UIViewController (GGEntry)
- (void)gg_viewWillAppear:(BOOL)animated;
- (void)gg_viewDidAppear:(BOOL)animated;
- (void)gg_viewDidLayoutSubviews;
- (void)gg_openSettings;
@end

@implementation UIViewController (GGEntry)
- (void)gg_viewWillAppear:(BOOL)animated {
    [self gg_viewWillAppear:animated];
    if (GGSupportedHost()) [[GGTheme shared] prepareController:self];
}
- (void)gg_viewDidAppear:(BOOL)animated {
    [self gg_viewDidAppear:animated];
    if (!GGSupportedHost()) return;
    UIWindow *window = self.view.window;
    if (window && !objc_getAssociatedObject(window, &GGWindowEntryKey)) {
        GGWindowEntry *entry = [GGWindowEntry new];
        entry.window = window;
        UILongPressGestureRecognizer *gesture = [[UILongPressGestureRecognizer alloc] initWithTarget:entry action:@selector(held:)];
        gesture.numberOfTouchesRequired = 2;
        gesture.minimumPressDuration = 1.0;
        gesture.cancelsTouchesInView = NO;
        gesture.delegate = entry;
        [window addGestureRecognizer:gesture];
        objc_setAssociatedObject(window, &GGWindowEntryKey, entry, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [[GGTheme shared] controllerDidAppear:self];
    NSString *name=NSStringFromClass(self.class);
    if([name hasPrefix:@"AWE"] || [name hasPrefix:@"TTK"] || [name hasPrefix:@"TikTok"]) {
        __weak UIViewController *weakOwner=self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(0.45*NSEC_PER_SEC)),dispatch_get_main_queue(),^{STPresentWelcome(weakOwner,NO);});
    }

}

- (void)gg_viewDidLayoutSubviews {
    [self gg_viewDidLayoutSubviews];
    if (!GGSupportedHost() || [objc_getAssociatedObject(self, &GGApplyingKey) boolValue]) return;
    objc_setAssociatedObject(self, &GGApplyingKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [[GGTheme shared] applyToController:self];
    objc_setAssociatedObject(self, &GGApplyingKey, @NO, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (void)gg_openSettings { GGPresentSettings(self); }
@end

static BOOL GGExchange(Class cls, SEL original, SEL replacement) {
    Method a = class_getInstanceMethod(cls, original);
    Method b = class_getInstanceMethod(cls, replacement);
    if (!a || !b || strcmp(method_getTypeEncoding(a), method_getTypeEncoding(b)) != 0) return NO;
    method_exchangeImplementations(a, b);
    return YES;
}

__attribute__((constructor)) static void GGInitialize(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!GGSupportedHost()) { GGLog(@"Unsupported app build; module inactive"); return; }
        BOOL preparing = GGExchange(UIViewController.class, @selector(viewWillAppear:), @selector(gg_viewWillAppear:));
        BOOL appeared = GGExchange(UIViewController.class, @selector(viewDidAppear:), @selector(gg_viewDidAppear:));
        BOOL layout = GGExchange(UIViewController.class, @selector(viewDidLayoutSubviews), @selector(gg_viewDidLayoutSubviews));
        if (!preparing || !appeared || !layout) {
            if (preparing) GGExchange(UIViewController.class, @selector(viewWillAppear:), @selector(gg_viewWillAppear:));
            if (appeared) GGExchange(UIViewController.class, @selector(viewDidAppear:), @selector(gg_viewDidAppear:));
            if (layout) GGExchange(UIViewController.class, @selector(viewDidLayoutSubviews), @selector(gg_viewDidLayoutSubviews));
            GGLog(@"Hook installation failed; prior steps rolled back");
            return;
        }
        NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
        NSString *revisionKey = [GGPreferencePrefix stringByAppendingString:@"designRevision"];
        if ([defaults integerForKey:revisionKey] < 9) {
            NSDictionary *baseline = @{@"enabled": @YES, @"profileGradient": @1, @"avatarShape": @0, @"avatarScale": @1, @"profileFont": @0, @"rainbowNames": @NO, @"profileBadge": @NO, @"visualFlame": @NO, @"accent": @0};
            for (NSString *key in baseline) [defaults setObject:baseline[key] forKey:[GGPreferencePrefix stringByAppendingString:key]];
            [defaults setInteger:9 forKey:revisionKey];
        }
        [[GGPrivacy shared] start];
        [STNotificationArchive.shared start];
        GGLog(@"Startok v10.0 loaded for 34.1.0 (341018); runtime UI verification required");
    });
}
