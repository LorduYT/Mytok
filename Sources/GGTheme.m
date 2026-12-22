#import "GGTheme.h"
#import "GGConfig.h"
#import "GGWalltok.h"
#import "STComments.h"
#import <objc/runtime.h>
#import <QuartzCore/QuartzCore.h>
#include <math.h>

static char GGOriginalBackgroundKey, GGBarSnapshotKey, GGNavSnapshotKey, GGGlassViewKey, GGRevisionKey, GGScanTimeKey;

@interface GGTheme ()
@property(nonatomic, strong) NSHashTable<UIViewController *> *controllers;
@property(nonatomic) NSUInteger revision;
@end

@implementation GGTheme
+ (instancetype)shared {
    static GGTheme *instance;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        instance = [GGTheme new];
        instance.controllers = [NSHashTable weakObjectsHashTable];
        instance.revision = 1;
        [NSNotificationCenter.defaultCenter addObserver:instance selector:@selector(preferencesChanged:) name:GGThemeChangedNotification object:nil];
        [NSNotificationCenter.defaultCenter addObserver:instance selector:@selector(preferencesChanged:) name:UIAccessibilityReduceTransparencyStatusDidChangeNotification object:nil];
    });
    return instance;
}

- (void)styleNavigation:(UINavigationBar *)bar {
    if (!bar) return;
    if (@available(iOS 13.0, *)) {
        NSDictionary *saved = objc_getAssociatedObject(bar, &GGNavSnapshotKey);
        if (GGEnabled() && saved && [objc_getAssociatedObject(bar, &GGRevisionKey) unsignedIntegerValue] == self.revision) return;
        if (GGEnabled() && !saved) {
            saved = @{
                @"standard": [bar.standardAppearance copy],
                @"compact": bar.compactAppearance ? [bar.compactAppearance copy] : NSNull.null,
                @"scroll": bar.scrollEdgeAppearance ? [bar.scrollEdgeAppearance copy] : NSNull.null
            };
            objc_setAssociatedObject(bar, &GGNavSnapshotKey, saved, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (GGEnabled()) {
            UINavigationBarAppearance *appearance = [UINavigationBarAppearance new];
            [appearance configureWithTransparentBackground];
            appearance.backgroundEffect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterialDark];
            appearance.backgroundColor = [UIColor colorWithWhite:0.03 alpha:0.20];
            appearance.shadowColor = [UIColor colorWithWhite:1 alpha:0.10];
            appearance.titleTextAttributes = @{NSForegroundColorAttributeName: UIColor.whiteColor};
            appearance.largeTitleTextAttributes = appearance.titleTextAttributes;
            bar.standardAppearance = appearance;
            bar.compactAppearance = appearance;
            bar.scrollEdgeAppearance = appearance;
            objc_setAssociatedObject(bar, &GGRevisionKey, @(self.revision), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        } else if (saved) {
            bar.standardAppearance = saved[@"standard"];
            bar.compactAppearance = saved[@"compact"] == NSNull.null ? nil : saved[@"compact"];
            bar.scrollEdgeAppearance = saved[@"scroll"] == NSNull.null ? nil : saved[@"scroll"];
            objc_setAssociatedObject(bar, &GGNavSnapshotKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
}

- (void)styleTabContainer:(UIView *)view {
    UIVisualEffectView *glass = objc_getAssociatedObject(view, &GGGlassViewKey);
    id background = objc_getAssociatedObject(view, &GGOriginalBackgroundKey);
    if (!GGEnabled()) {
        [glass removeFromSuperview];
        objc_setAssociatedObject(view, &GGGlassViewKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (background) {
            view.backgroundColor = background == NSNull.null ? nil : background;
            objc_setAssociatedObject(view, &GGOriginalBackgroundKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if ([view isKindOfClass:UITabBar.class]) {
            UITabBar *bar = (UITabBar *)view;
            NSDictionary *snapshot = objc_getAssociatedObject(view, &GGBarSnapshotKey);
            if (snapshot) {
                bar.backgroundImage = snapshot[@"background"] == NSNull.null ? nil : snapshot[@"background"];
                bar.shadowImage = snapshot[@"shadow"] == NSNull.null ? nil : snapshot[@"shadow"];
                bar.translucent = [snapshot[@"translucent"] boolValue];
                if (@available(iOS 13.0, *)) bar.standardAppearance = snapshot[@"standard"];
                if (@available(iOS 15.0, *)) bar.scrollEdgeAppearance = snapshot[@"scroll"] == NSNull.null ? nil : snapshot[@"scroll"];
                objc_setAssociatedObject(view, &GGBarSnapshotKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        }
        [GGWalltok.shared decorateBottomBar:view];
        return;
    }
    if (!background) {
        objc_setAssociatedObject(view, &GGOriginalBackgroundKey,
                                 view.backgroundColor ?: NSNull.null, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if ([view isKindOfClass:UITabBar.class]) {
        UITabBar *bar = (UITabBar *)view;
        if (!objc_getAssociatedObject(view, &GGBarSnapshotKey)) {
            NSMutableDictionary *snapshot = [@{@"background": bar.backgroundImage ?: NSNull.null,
                  @"shadow": bar.shadowImage ?: NSNull.null,
                  @"translucent": @(bar.translucent)} mutableCopy];
            if (@available(iOS 13.0, *)) snapshot[@"standard"] = [bar.standardAppearance copy];
            if (@available(iOS 15.0, *)) snapshot[@"scroll"] = bar.scrollEdgeAppearance ? [bar.scrollEdgeAppearance copy] : NSNull.null;
            objc_setAssociatedObject(view, &GGBarSnapshotKey, snapshot, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            bar.backgroundImage = [UIImage new];
            bar.shadowImage = [UIImage new];
            bar.translucent = YES;
            if (@available(iOS 13.0, *)) {
                UITabBarAppearance *appearance = [bar.standardAppearance copy];
                appearance.backgroundEffect = nil;
                appearance.backgroundColor = UIColor.clearColor;
                appearance.shadowColor = UIColor.clearColor;
                bar.standardAppearance = appearance;
                if (@available(iOS 15.0, *)) bar.scrollEdgeAppearance = appearance;
            }
        }
    }
    view.backgroundColor = UIColor.clearColor;
    if (!glass) {
        UIBlurEffectStyle style = UIBlurEffectStyleDark;
        if (@available(iOS 13.0, *)) style = UIBlurEffectStyleSystemThinMaterialDark;
        glass = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:style]];
        glass.userInteractionEnabled = NO;
        glass.layer.cornerRadius = 27.0;
        glass.layer.masksToBounds = YES;
        glass.layer.borderWidth = 0.7;
        glass.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.24].CGColor;
        glass.contentView.backgroundColor = [UIColor colorWithWhite:0.10 alpha:0.22];
        [view insertSubview:glass atIndex:0];
        objc_setAssociatedObject(view, &GGGlassViewKey, glass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        GGLog([NSString stringWithFormat:@"Styled tab container: %@", NSStringFromClass(view.class)]);
    }
    if ([objc_getAssociatedObject(glass, &GGRevisionKey) unsignedIntegerValue] != self.revision) {
        UIBlurEffectStyle style = UIBlurEffectStyleDark;
        if (@available(iOS 13.0, *)) {
            switch (GGInteger(@"material", 0)) {
                case 1: style = UIBlurEffectStyleSystemMaterialDark; break;
                case 2: style = UIBlurEffectStyleSystemThickMaterialDark; break;
                default: style = UIBlurEffectStyleSystemThinMaterialDark; break;
            }
        }
        glass.effect = UIAccessibilityIsReduceTransparencyEnabled() ? nil : [UIBlurEffect effectWithStyle:style];
        glass.contentView.backgroundColor = [UIColor colorWithRed:0.13 green:0.28 blue:0.42 alpha:UIAccessibilityIsReduceTransparencyEnabled() ? 1 : 0.72];
        NSInteger radius = GGInteger(@"radius", 0);
        glass.layer.cornerRadius = radius == 1 ? 18 : radius == 2 ? 8 : 27;
        objc_setAssociatedObject(glass, &GGRevisionKey, @(self.revision), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    CGFloat h = MIN(62.0, CGRectGetHeight(view.bounds) - 6.0);
    CGRect frame = CGRectMake(8.0, 3.0, MAX(0.0, CGRectGetWidth(view.bounds) - 16.0), MAX(0.0, h));
    if (!CGRectEqualToRect(glass.frame, frame)) glass.frame = frame;
    [GGWalltok.shared decorateBottomBar:view];
}

- (BOOL)isBottomContainer:(UIView *)view {
    if (!view.window || view.hidden || view.alpha < 0.01) return NO;
    CGRect frame = [view convertRect:view.bounds toView:view.window];
    CGSize window = view.window.bounds.size;
    if (!isfinite(frame.origin.x) || !isfinite(frame.origin.y) || !isfinite(frame.size.width) || !isfinite(frame.size.height)) return NO;
    if (frame.size.width < window.width * 0.70 || frame.size.height < 40 ||
        frame.size.height > 140 || CGRectGetMinY(frame) < window.height * 0.65) return NO;
    if ([view isKindOfClass:UITabBar.class]) return YES;
    if ([GGWalltok.shared recognizesBottomBar:view]) return YES;
    // These selector names were observed in the supplied build. Presence is only
    // a candidate: runtime validation below must establish a real button array.
    NSString *name = NSStringFromClass(view.class);
    if ([name rangeOfString:@"tabbar" options:NSCaseInsensitiveSearch].location == NSNotFound) return NO;
    SEL selector = NSSelectorFromString(@"buttonsForTabBar");
    NSMethodSignature *signature = [view methodSignatureForSelector:selector];
    if (!signature || signature.numberOfArguments != 2 || signature.methodReturnType[0] != '@') return NO;
    NSInvocation *invocation = [NSInvocation invocationWithMethodSignature:signature];
    invocation.target = view;
    invocation.selector = selector;
    [invocation invoke];
    __unsafe_unretained id result = nil;
    [invocation getReturnValue:&result];
    if (![result isKindOfClass:NSArray.class] || [result count] < 3 || [result count] > 7) return NO;
    for (id button in result) {
        if (![button isKindOfClass:UIControl.class] || ![button isDescendantOfView:view]) return NO;
    }
    return YES;
}

- (BOOL)isHostController:(UIViewController *)controller {
    NSString *name=NSStringFromClass(controller.class);
    return [name hasPrefix:@"AWE"] || [name hasPrefix:@"TTK"] || [name hasPrefix:@"TikTok"] || ([name hasPrefix:@"_TtC"] && [name containsString:@"TikTok"]) || [name hasPrefix:@"DarkAppTik"];
}
- (void)transitionBackground:(UIView *)view {
    if(!view) return;
    id original=objc_getAssociatedObject(view,&GGOriginalBackgroundKey);
    if(GGEnabled()) {
        if(!original) objc_setAssociatedObject(view,&GGOriginalBackgroundKey,view.backgroundColor ?: NSNull.null,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        view.backgroundColor=[UIColor colorWithRed:0.09 green:0.15 blue:0.20 alpha:1];
    } else if(original) {view.backgroundColor=original==NSNull.null ? nil:original;objc_setAssociatedObject(view,&GGOriginalBackgroundKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);}
}
- (void)prepareController:(UIViewController *)controller {
    if(!NSThread.isMainThread || !controller.isViewLoaded || ![self isHostController:controller]) return;
    [self.controllers addObject:controller];
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    for(UIWindow *window in UIApplication.sharedApplication.windows) if(window.rootViewController && window.windowLevel==UIWindowLevelNormal) [self transitionBackground:window];
    [self transitionBackground:controller.navigationController.view];
    [self transitionBackground:controller.tabBarController.view];
    [GGWalltok.shared decorateProfile:controller];
    [STComments.shared applyToController:controller];
    [self styleNavigation:controller.navigationController.navigationBar];
    [CATransaction commit];
}
- (void)applyToController:(UIViewController *)controller {
    if (!NSThread.isMainThread || !controller.isViewLoaded || !controller.view.window) return;
    if (![self isHostController:controller]) return;
    [self.controllers addObject:controller];
    NSTimeInterval now = NSProcessInfo.processInfo.systemUptime;
    NSNumber *last = objc_getAssociatedObject(controller, &GGScanTimeKey);
    NSString *className=NSStringFromClass(controller.class);
    BOOL surface=[className containsString:@"Profile"] || [className containsString:@"Comment"];
    if (!surface && last && now - last.doubleValue < 0.20) return;
    objc_setAssociatedObject(controller, &GGScanTimeKey, @(now), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [self prepareController:controller];
    UITabBar *native = controller.tabBarController.tabBar;
    if (native.window) [self styleTabContainer:native];
    NSMutableArray<UIView *> *stack = [NSMutableArray arrayWithObject:controller.view.window];
    NSUInteger visited = 0;
    while (stack.count && visited++ < 600) {
        UIView *view = stack.lastObject;
        [stack removeLastObject];
        if ([self isBottomContainer:view]) [self styleTabContainer:view];
        NSArray *children = view.subviews;
        if (stack.count + children.count <= 600) [stack addObjectsFromArray:children];
    }
}

- (void)refresh {
    for (UIViewController *controller in self.controllers.allObjects) {
        objc_setAssociatedObject(controller, &GGScanTimeKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [self applyToController:controller];
    }
}
- (void)controllerDidAppear:(UIViewController *)controller {
    objc_setAssociatedObject(controller, &GGScanTimeKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [self applyToController:controller];
}
- (void)preferencesChanged:(NSNotification *)note { ++self.revision; [self refresh]; }
@end
