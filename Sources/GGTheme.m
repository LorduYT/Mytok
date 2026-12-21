#import "GGTheme.h"
#import "GGConfig.h"
#import <objc/runtime.h>
#import <QuartzCore/QuartzCore.h>

static char GGOriginalBackgroundKey, GGBarSnapshotKey, GGNavSnapshotKey;
static const NSInteger GGGlassTag = 1195853647;

@interface GGTheme ()
@property(nonatomic, strong) NSHashTable<UIViewController *> *controllers;
@end

@implementation GGTheme
+ (instancetype)shared {
    static GGTheme *instance;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        instance = [GGTheme new];
        instance.controllers = [NSHashTable weakObjectsHashTable];
    });
    return instance;
}

- (void)styleNavigation:(UINavigationBar *)bar {
    if (!bar) return;
    if (@available(iOS 13.0, *)) {
        NSDictionary *saved = objc_getAssociatedObject(bar, &GGNavSnapshotKey);
        if (GGEnabled() && saved) return;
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
        } else if (saved) {
            bar.standardAppearance = saved[@"standard"];
            bar.compactAppearance = saved[@"compact"] == NSNull.null ? nil : saved[@"compact"];
            bar.scrollEdgeAppearance = saved[@"scroll"] == NSNull.null ? nil : saved[@"scroll"];
            objc_setAssociatedObject(bar, &GGNavSnapshotKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
}

- (void)styleTabContainer:(UIView *)view {
    UIVisualEffectView *glass = (UIVisualEffectView *)[view viewWithTag:GGGlassTag];
    id background = objc_getAssociatedObject(view, &GGOriginalBackgroundKey);
    if (!GGEnabled()) {
        [glass removeFromSuperview];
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
                objc_setAssociatedObject(view, &GGBarSnapshotKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
        }
        return;
    }
    if (!background) {
        objc_setAssociatedObject(view, &GGOriginalBackgroundKey,
                                 view.backgroundColor ?: NSNull.null, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if ([view isKindOfClass:UITabBar.class]) {
        UITabBar *bar = (UITabBar *)view;
        if (!objc_getAssociatedObject(view, &GGBarSnapshotKey)) {
            objc_setAssociatedObject(view, &GGBarSnapshotKey,
                @{@"background": bar.backgroundImage ?: NSNull.null,
                  @"shadow": bar.shadowImage ?: NSNull.null,
                  @"translucent": @(bar.translucent)}, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        bar.backgroundImage = [UIImage new];
        bar.shadowImage = [UIImage new];
        bar.translucent = YES;
    }
    view.backgroundColor = UIColor.clearColor;
    if (!glass) {
        UIBlurEffectStyle style = UIBlurEffectStyleDark;
        if (@available(iOS 13.0, *)) style = UIBlurEffectStyleSystemThinMaterialDark;
        glass = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:style]];
        glass.tag = GGGlassTag;
        glass.userInteractionEnabled = NO;
        glass.layer.cornerRadius = 27.0;
        glass.layer.masksToBounds = YES;
        glass.layer.borderWidth = 0.7;
        glass.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.24].CGColor;
        glass.contentView.backgroundColor = [UIColor colorWithWhite:0.10 alpha:0.22];
        [view insertSubview:glass atIndex:0];
        GGLog([NSString stringWithFormat:@"Styled tab container: %@", NSStringFromClass(view.class)]);
    }
    CGFloat h = MIN(62.0, CGRectGetHeight(view.bounds) - 6.0);
    glass.frame = CGRectMake(8.0, 3.0, MAX(0.0, CGRectGetWidth(view.bounds) - 16.0), MAX(0.0, h));
}

- (BOOL)isBottomContainer:(UIView *)view {
    if (!view.window || view.hidden || view.alpha < 0.01) return NO;
    CGRect frame = [view convertRect:view.bounds toView:view.window];
    CGSize window = view.window.bounds.size;
    if (frame.size.width < window.width * 0.70 || frame.size.height < 40 ||
        frame.size.height > 140 || CGRectGetMinY(frame) < window.height * 0.65) return NO;
    if ([view isKindOfClass:UITabBar.class]) return YES;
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

- (void)applyToController:(UIViewController *)controller {
    if (!NSThread.isMainThread || !controller.isViewLoaded || !controller.view.window) return;
    NSString *name = NSStringFromClass(controller.class);
    BOOL host = [name hasPrefix:@"AWE"] || [name hasPrefix:@"TTK"] ||
                [name hasPrefix:@"TikTok"] || ([name hasPrefix:@"_TtC"] && [name containsString:@"TikTok"]) ||
                [name hasPrefix:@"DarkAppTik"] || [name hasPrefix:@"GG"];
    if (!host) return;
    [self.controllers addObject:controller];
    [self styleNavigation:controller.navigationController.navigationBar];
    UITabBar *native = controller.tabBarController.tabBar;
    if (native.window) [self styleTabContainer:native];
    NSMutableArray<UIView *> *stack = [NSMutableArray arrayWithObject:controller.view];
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
    for (UIViewController *controller in self.controllers.allObjects) [self applyToController:controller];
}
@end
