#import "GGConfig.h"
#import "GGTheme.h"
#import "GGSettings.h"
#import "GGPrivacy.h"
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
- (void)gg_viewDidAppear:(BOOL)animated;
- (void)gg_viewDidLayoutSubviews;
- (void)gg_openSettings;
@end

@implementation UIViewController (GGEntry)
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
    Class modern = NSClassFromString(@"TTKSettingsViewController");
    Class legacy = NSClassFromString(@"AWESettingsTableViewController");
    Class dark = NSClassFromString(@"DarkAppTikSettingsViewController");
    if ((modern && [self isKindOfClass:modern]) || (legacy && [self isKindOfClass:legacy]) || (dark && [self isKindOfClass:dark])) {
        NSMutableArray<UIBarButtonItem *> *items = [self.navigationItem.rightBarButtonItems mutableCopy] ?: [NSMutableArray array];
        for (UIBarButtonItem *item in items) if ([item.accessibilityIdentifier isEqualToString:@"GorillaGlass.settings"]) return;
        UIBarButtonItem *entry = [[UIBarButtonItem alloc] initWithTitle:@"Glass" style:UIBarButtonItemStylePlain target:self action:@selector(gg_openSettings)];
        entry.accessibilityIdentifier = @"GorillaGlass.settings";
        entry.accessibilityLabel = @"Настройки Gorilla Glass";
        [items addObject:entry];
        self.navigationItem.rightBarButtonItems = items;
        GGLog([NSString stringWithFormat:@"Settings entry attached: %@", NSStringFromClass(self.class)]);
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
        BOOL appeared = GGExchange(UIViewController.class, @selector(viewDidAppear:), @selector(gg_viewDidAppear:));
        BOOL layout = GGExchange(UIViewController.class, @selector(viewDidLayoutSubviews), @selector(gg_viewDidLayoutSubviews));
        if (!appeared || !layout) {
            if (appeared) GGExchange(UIViewController.class, @selector(viewDidAppear:), @selector(gg_viewDidAppear:));
            if (layout) GGExchange(UIViewController.class, @selector(viewDidLayoutSubviews), @selector(gg_viewDidLayoutSubviews));
            GGLog(@"Hook installation failed; prior steps rolled back");
            return;
        }
        [[GGPrivacy shared] start];
        GGLog(@"Gorilla Glass v4 loaded for 34.1.0 (341018); runtime UI verification required");
    });
}
