#import "GGWalltok.h"
#import "GGConfig.h"
#import "GGSettings.h"
#include "WTLayout.h"
#import <objc/runtime.h>
#import <QuartzCore/QuartzCore.h>

static char WTBottomKey, WTProfileColorKey, WTAvatarKey, WTRainbowKey, WTLayoutHookKey, WTHeaderKey, WTMarkKey, WTFontKey, WTStatKey, WTLabelKey, WTGradientKey, WTCanvasKey;
#include <math.h>

@interface WTTabBinding : NSObject
@property(nonatomic, weak) UIControl *native;
@property(nonatomic) CGRect frame;
@property(nonatomic, strong) NSArray<UILabel *> *labels;
@property(nonatomic, strong) NSArray<UIColor *> *colors;
@property(nonatomic, strong) UIColor *tint;
@end
@implementation WTTabBinding
@end

@interface WTBottomAdapter : NSObject
@property(nonatomic, weak) UIView *bar;
@property(nonatomic, strong) UIView *panel;
@property(nonatomic, strong) UIButton *modeButton;
@property(nonatomic, strong) NSArray<WTTabBinding *> *bindings;
- (void)restore;
- (void)update;
@end

static UIViewController *WTPresenter(UIView *view) {
    UIResponder *responder = view;
    for (NSUInteger i = 0; responder && i < 40; ++i, responder = responder.nextResponder) {
        if ([responder isKindOfClass:UIViewController.class]) return (UIViewController *)responder;
    }
    UIViewController *controller = view.window.rootViewController;
    for (NSUInteger i = 0; controller && i < 20; ++i) {
        UIViewController *next = controller.presentedViewController;
        if (!next && [controller isKindOfClass:UINavigationController.class]) next = [(UINavigationController *)controller visibleViewController];
        if (!next && [controller isKindOfClass:UITabBarController.class]) next = [(UITabBarController *)controller selectedViewController];
        if (!next || next == controller) break;
        controller = next;
    }
    return controller;
}

@implementation WTBottomAdapter
- (void)restore {
    for (WTTabBinding *binding in self.bindings) {
        if ([binding.native isDescendantOfView:self.bar]) { binding.native.frame = binding.frame; binding.native.tintColor = binding.tint; }
        for (NSUInteger i = 0; i < binding.labels.count; ++i) binding.labels[i].textColor = binding.colors[i];
    }
    [self.panel removeFromSuperview];
    [self.modeButton removeFromSuperview];
    [self.bar setNeedsLayout];
}
- (void)tapped:(UIButton *)button {
    UIView *bar = self.bar;
    if (!bar.window || bar.hidden || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    GGPresentSettings(WTPresenter(bar));
}
- (void)update {
    UIView *bar = self.bar;
    CGFloat width = CGRectGetWidth(bar.bounds), height = WTContentHeight(CGRectGetHeight(bar.bounds), bar.safeAreaInsets.bottom);
    WTBox box = WTPanelBox(width, height);
    if (box.width == 0) {
        BOOL changed = !self.panel.hidden;
        self.panel.hidden = YES; self.modeButton.hidden = YES;
        if (changed) [bar setNeedsLayout];
        return;
    }
    self.panel.hidden = NO; self.modeButton.hidden = NO;
    CGRect panelFrame = CGRectMake(box.x, box.y, box.width, box.height);
    if (!CGRectEqualToRect(self.panel.frame, panelFrame)) self.panel.frame = panelFrame;
    for (NSUInteger index = 0; index < self.bindings.count; ++index) {
        UIControl *control = self.bindings[index].native;
        if (!control || ![control isDescendantOfView:bar]) continue;
        control.tintColor = UIColor.whiteColor;
        for (UILabel *label in self.bindings[index].labels) label.textColor = UIColor.whiteColor;
        NSUInteger slot = index == 4 ? 5 : index;
        WTBox item = WTSlotBox(width, height, (unsigned int)slot);
        CGRect frame = CGRectMake(item.x, item.y, item.width, item.height);
        frame = [bar convertRect:frame toView:control.superview];
        if (!CGRectEqualToRect(control.frame, frame)) control.frame = frame;
    }
    WTBox mode = WTSlotBox(width, height, 4);
    CGRect modeFrame = CGRectMake(mode.x, mode.y, mode.width, mode.height);
    if (!CGRectEqualToRect(self.modeButton.frame, modeFrame)) self.modeButton.frame = modeFrame;
    if (@available(iOS 13.0, *)) { NSInteger icon = GGInteger(@"modeIcon", 0); [self.modeButton setImage:[UIImage systemImageNamed:icon == 1 ? @"moon.stars.fill" : icon == 2 ? @"flame.fill" : @"cloud.fill"] forState:UIControlStateNormal]; }
    if (bar.subviews.lastObject != self.modeButton) [bar bringSubviewToFront:self.modeButton];
}
@end

static void WTInstallLayoutHook(Class cls) {
    if (!cls || cls == UIView.class || cls == UIControl.class || objc_getAssociatedObject(cls, &WTLayoutHookKey)) return;
    Method method = class_getInstanceMethod(cls, @selector(layoutSubviews));
    if (!method) return;
    IMP original = method_getImplementation(method);
    IMP replacement = imp_implementationWithBlock(^(UIView *view) {
        ((void (*)(id, SEL))original)(view, @selector(layoutSubviews));
        WTBottomAdapter *adapter = objc_getAssociatedObject(view, &WTBottomKey);
        [adapter update];
    });
    if (!class_addMethod(cls, @selector(layoutSubviews), replacement, method_getTypeEncoding(method))) {
        class_replaceMethod(cls, @selector(layoutSubviews), replacement, method_getTypeEncoding(method));
    }
    objc_setAssociatedObject(cls, &WTLayoutHookKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

@implementation GGWalltok
+ (instancetype)shared {
    static GGWalltok *value;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ value = [GGWalltok new]; });
    return value;
}

- (NSArray<UIControl *> *)tabControls:(UIView *)bar {
    NSMutableArray *result = [NSMutableArray array];
    NSMutableArray *stack = [NSMutableArray arrayWithArray:bar.subviews];
    NSUInteger visited = 0;
    while (stack.count && visited++ < 150) {
        UIView *view = stack.lastObject;
        [stack removeLastObject];
        if ([view.accessibilityIdentifier isEqual:@"Walltok.bottom.panel"]) continue;
        Class nativeButton = NSClassFromString(@"AWETabBarButton"), plusButton = NSClassFromString(@"AWETabBarPlusButton");
        BOOL candidate = [bar isKindOfClass:UITabBar.class] || (nativeButton && [view isKindOfClass:nativeButton]) || (plusButton && [view isKindOfClass:plusButton]);
        if (candidate && [view isKindOfClass:UIControl.class] && CGRectGetWidth(view.bounds) >= 24 && CGRectGetHeight(view.bounds) >= 24) {
            [result addObject:(UIControl *)view];
        } else if (stack.count + view.subviews.count <= 150) [stack addObjectsFromArray:view.subviews];
    }
    [result sortUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
        CGFloat x = CGRectGetMidX([a convertRect:a.bounds toView:bar]);
        CGFloat y = CGRectGetMidX([b convertRect:b.bounds toView:bar]);
        return x < y ? NSOrderedAscending : x > y ? NSOrderedDescending : NSOrderedSame;
    }];
    return result;
}

- (void)decorateBottomBar:(UIView *)bar {
    WTBottomAdapter *adapter = objc_getAssociatedObject(bar, &WTBottomKey);
    if (!GGEnabled()) { [adapter restore]; objc_setAssociatedObject(bar, &WTBottomKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); return; }
    NSArray<UIControl *> *controls = [self tabControls:bar];
    if (adapter) {
        BOOL same = controls.count == adapter.bindings.count;
        for (NSUInteger i = 0; same && i < controls.count; ++i) same = adapter.bindings[i].native == controls[i];
        if (same) { [adapter update]; return; }
        [adapter restore];
        objc_setAssociatedObject(bar, &WTBottomKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (controls.count != 5) return;
    if (WTPanelBox(CGRectGetWidth(bar.bounds), WTContentHeight(CGRectGetHeight(bar.bounds), bar.safeAreaInsets.bottom)).width == 0) return;
    NSMutableArray *bindings = [NSMutableArray array];
    for (UIControl *control in controls) {
        WTTabBinding *binding = [WTTabBinding new];
        binding.native = control; binding.frame = control.frame;
        binding.tint = control.tintColor;
        NSMutableArray *labels = [NSMutableArray array], *colors = [NSMutableArray array], *stack = [NSMutableArray arrayWithArray:control.subviews];
        NSUInteger visited = 0;
        while (stack.count && visited++ < 60) { UIView *child = stack.lastObject; [stack removeLastObject]; if ([child isKindOfClass:UILabel.class]) { [labels addObject:child]; [colors addObject:((UILabel *)child).textColor ?: UIColor.blackColor]; } if (stack.count + child.subviews.count < 60) [stack addObjectsFromArray:child.subviews]; }
        binding.labels = labels; binding.colors = colors;
        [bindings addObject:binding];
    }
    adapter = [WTBottomAdapter new]; adapter.bar = bar; adapter.bindings = bindings;
    UIView *panel = [UIView new];
    panel.accessibilityIdentifier = @"Walltok.bottom.panel";
    panel.userInteractionEnabled = NO;
    panel.backgroundColor = [UIColor colorWithRed:0.13 green:0.28 blue:0.42 alpha:0.98];
    panel.layer.cornerRadius = 27; panel.layer.borderWidth = 0.6;
    panel.layer.borderColor = [UIColor colorWithRed:0.50 green:0.75 blue:1 alpha:0.35].CGColor;
    adapter.panel = panel;
    [bar insertSubview:panel atIndex:0];
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.accessibilityIdentifier = @"Walltok.bottom.panel";
    button.titleLabel.numberOfLines = 2;
    button.titleLabel.textAlignment = NSTextAlignmentCenter;
    button.titleLabel.font = [UIFont systemFontOfSize:9 weight:UIFontWeightSemibold];
    [button setTitle:@"Walltok\nmode" forState:UIControlStateNormal];
    [button setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    if (@available(iOS 13.0, *)) {
        [button setImage:[UIImage systemImageNamed:@"cloud.fill"] forState:UIControlStateNormal];
        button.tintColor = [UIColor colorWithRed:0.70 green:0.87 blue:1 alpha:1];
        button.imageEdgeInsets = UIEdgeInsetsMake(-15, 0, 0, -34);
        button.titleEdgeInsets = UIEdgeInsetsMake(20, -20, 0, 0);
    }
    button.accessibilityLabel = @"Walltok mode";
    [button addTarget:adapter action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
    adapter.modeButton = button;
    [bar addSubview:button];
    objc_setAssociatedObject(bar, &WTBottomKey, adapter, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    WTInstallLayoutHook(bar.class);
    [adapter update];
    GGLog(@"Walltok mode: blue six-item bottom navigation attached; native controls retained");
}
- (BOOL)recognizesBottomBar:(UIView *)bar { return [self tabControls:bar].count == 5; }

- (void)rainbowLabel:(UILabel *)label {
    CAGradientLayer *layer = objc_getAssociatedObject(label, &WTRainbowKey);
    if (!GGEnabled() || !GGFlag(@"rainbowNames", NO)) { [layer removeFromSuperlayer]; objc_setAssociatedObject(label, &WTRainbowKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); return; }
    if (!layer) {
        layer = [CAGradientLayer layer];
        layer.colors = @[(id)UIColor.systemRedColor.CGColor, (id)UIColor.orangeColor.CGColor, (id)UIColor.yellowColor.CGColor,
                         (id)UIColor.greenColor.CGColor, (id)UIColor.cyanColor.CGColor, (id)UIColor.purpleColor.CGColor];
        layer.startPoint = CGPointMake(0, 0.5); layer.endPoint = CGPointMake(1, 0.5);
        [label.layer addSublayer:layer];
        objc_setAssociatedObject(label, &WTRainbowKey, layer, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    UILabel *mask = [UILabel new]; mask.frame = label.bounds; mask.text = label.text;
    mask.font = label.font; mask.textAlignment = label.textAlignment; mask.numberOfLines = label.numberOfLines;
    mask.adjustsFontSizeToFitWidth = label.adjustsFontSizeToFitWidth; mask.minimumScaleFactor = label.minimumScaleFactor;
    mask.textColor = UIColor.whiteColor;
    objc_setAssociatedObject(layer, &WTRainbowKey, mask, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    layer.frame = label.bounds; layer.mask = mask.layer;
}

- (void)decorateName:(UILabel *)label {
    UIFont *original = objc_getAssociatedObject(label, &WTFontKey);
    if (!original) { original = label.font; objc_setAssociatedObject(label, &WTFontKey, original, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    NSInteger font = GGEnabled() ? GGInteger(@"profileFont", 0) : 0;
    if (font == 1) {
        label.font = original;
        if (@available(iOS 13.0, *)) { UIFontDescriptor *descriptor = [original.fontDescriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded]; label.font = descriptor ? [UIFont fontWithDescriptor:descriptor size:original.pointSize] : original; }
    } else if (font == 2) label.font = [UIFont fontWithName:@"Menlo-Bold" size:original.pointSize] ?: original;
    else label.font = original;
    [self rainbowLabel:label];
    UILabel *mark = objc_getAssociatedObject(label, &WTMarkKey);
    BOOL badge = GGEnabled() && GGFlag(@"profileBadge", NO), flame = GGEnabled() && GGFlag(@"visualFlame", NO);
    if (!badge && !flame) { [mark removeFromSuperview]; objc_setAssociatedObject(label, &WTMarkKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); return; }
    if (!mark) { mark = [UILabel new]; mark.font = [UIFont systemFontOfSize:9 weight:UIFontWeightBold]; mark.textAlignment = NSTextAlignmentCenter; mark.textColor = GGAccent(); [label addSubview:mark]; objc_setAssociatedObject(label, &WTMarkKey, mark, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    mark.text = badge && flame ? @"✓ WALLTOK  🔥" : badge ? @"✓ WALLTOK" : @"🔥";
    mark.frame = CGRectMake(MAX(0, (label.bounds.size.width - 90)/2), -13, 90, 12);
    mark.accessibilityLabel = @"Локальное украшение Walltok, не статус TikTok";
}

- (void)decorateStatistics:(UIView *)view {
    NSMutableArray<UILabel *> *numbers = [NSMutableArray array]; BOOL likes = NO;
    NSMutableArray *stack = [NSMutableArray arrayWithArray:view.subviews]; NSUInteger scanned = 0;
    while (stack.count && scanned++ < 80) {
        UIView *child = stack.lastObject; [stack removeLastObject];
        if ([child isKindOfClass:UILabel.class]) {
            UILabel *label = (UILabel *)child; NSString *text = label.text.lowercaseString;
            if ([text containsString:@"лайк"] || [text containsString:@"like"]) likes = YES;
            if (text.length && [text rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"0123456789"] invertedSet]].location == NSNotFound) [numbers addObject:label];
        }
        if (stack.count + child.subviews.count < 80) [stack addObjectsFromArray:child.subviews];
    }
    if (!likes || numbers.count != 1) return;
    UILabel *label = numbers.firstObject;
    NSDictionary *saved = objc_getAssociatedObject(label, &WTStatKey);
    NSString *original = saved && [label.text isEqual:saved[@"display"]] ? saved[@"original"] : label.text;
    NSInteger factor = GGEnabled() ? GGInteger(@"visualLikes", 1) : 1;
    if (factor != 2 && factor != 5 && factor != 10) factor = 1;
    unsigned long long value = original.longLongValue;
    if (value > 1000000000000ULL || original.length > 13) return;
    NSString *display = factor == 1 ? original : [NSString stringWithFormat:@"%llu", value * (unsigned long long)factor];
    if (![label.text isEqual:display]) label.text = display;
    objc_setAssociatedObject(label, &WTStatKey, @{@"original": original, @"display": display}, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (void)decorateProfile:(UIViewController *)controller {
    Class home = NSClassFromString(@"TTKProfileHomeViewController"), other = NSClassFromString(@"TTKProfileOtherViewController");
    if (!(home && [controller isKindOfClass:home]) && !(other && [controller isKindOfClass:other])) return;
    UIView *root = controller.view;
    id saved = objc_getAssociatedObject(root, &WTProfileColorKey);
    if (GGEnabled() && !saved) objc_setAssociatedObject(root, &WTProfileColorKey, root.backgroundColor ?: NSNull.null, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (GGEnabled()) root.backgroundColor = [UIColor colorWithRed:0.15 green:0.23 blue:0.29 alpha:1];
    else if (saved) { root.backgroundColor = saved == NSNull.null ? nil : saved; objc_setAssociatedObject(root, &WTProfileColorKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    CAGradientLayer *gradient = objc_getAssociatedObject(root, &WTGradientKey);
    NSInteger gradientStyle = GGEnabled() ? GGInteger(@"profileGradient", 1) : 0;
    if (!gradientStyle) { [gradient removeFromSuperlayer]; objc_setAssociatedObject(root, &WTGradientKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    else {
        if (!gradient) { gradient = [CAGradientLayer layer]; [root.layer insertSublayer:gradient atIndex:0]; objc_setAssociatedObject(root, &WTGradientKey, gradient, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        gradient.colors = @[(id)[UIColor colorWithRed:0.20 green:0.32 blue:0.41 alpha:1].CGColor, (id)[UIColor colorWithRed:0.06 green:0.11 blue:0.16 alpha:1].CGColor];
        gradient.startPoint = CGPointZero; gradient.endPoint = gradientStyle == 2 ? CGPointMake(0, 1) : CGPointMake(1, 1); gradient.frame = root.bounds;
    }
    NSMutableArray *stack = [NSMutableArray arrayWithObject:root]; NSUInteger count = 0;
    while (stack.count && count++ < 800) {
        UIView *view = stack.lastObject; [stack removeLastObject];
        NSString *name = NSStringFromClass(view.class);
        if (view != root && ([view isKindOfClass:UICollectionView.class] || [view isKindOfClass:UITableView.class] || [name isEqual:@"TTKProfileRootView"])) {
            id original = objc_getAssociatedObject(view, &WTCanvasKey);
            if (GGEnabled() && !original) objc_setAssociatedObject(view, &WTCanvasKey, view.backgroundColor ?: NSNull.null, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (GGEnabled()) view.backgroundColor = UIColor.clearColor;
            else if (original) { view.backgroundColor = original == NSNull.null ? nil : original; objc_setAssociatedObject(view, &WTCanvasKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        }
        if ([name isEqual:@"TTKProfileHeaderView"] || [name isEqual:@"TTKProfileHeaderAdaptorView"]) {
            NSDictionary *snapshot = objc_getAssociatedObject(view, &WTHeaderKey);
            if (GGEnabled() && !snapshot) { snapshot = @{@"background": view.backgroundColor ?: NSNull.null, @"radius": @(view.layer.cornerRadius)}; objc_setAssociatedObject(view, &WTHeaderKey, snapshot, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
            if (GGEnabled()) { view.backgroundColor = [UIColor colorWithRed:0.10 green:0.17 blue:0.22 alpha:0.8]; view.layer.cornerRadius = 18; }
            else if (snapshot) { view.backgroundColor = snapshot[@"background"] == NSNull.null ? nil : snapshot[@"background"]; view.layer.cornerRadius = [snapshot[@"radius"] doubleValue]; objc_setAssociatedObject(view, &WTHeaderKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        }
        if ([name isEqual:@"TIKTOKProfileSocialStatisticView"]) [self decorateStatistics:view];
        if ([view isKindOfClass:UILabel.class]) {
            UILabel *label = (UILabel *)view;
            UIColor *original = objc_getAssociatedObject(label, &WTLabelKey);
            if (!original) { original = label.textColor ?: UIColor.blackColor; objc_setAssociatedObject(label, &WTLabelKey, original, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
            label.textColor = GGEnabled() ? (label.font.pointSize <= 13 ? [UIColor colorWithWhite:0.72 alpha:1] : UIColor.whiteColor) : original;
            if ([label.text hasPrefix:@"@"] && label.text.length < 100) [self decorateName:label];
        }
        if ([name isEqual:@"TTKProfileAvatarContainerView"] || [name isEqual:@"TTKProfileAvatarSectionView"]) {
            NSMutableArray *avatars = [NSMutableArray arrayWithArray:view.subviews]; NSUInteger scanned = 0;
            while (avatars.count && scanned++ < 60) {
                UIView *candidate = avatars.lastObject; [avatars removeLastObject];
                CGFloat w = CGRectGetWidth(candidate.bounds), h = CGRectGetHeight(candidate.bounds);
                if ([candidate isKindOfClass:UIImageView.class] && w >= 35 && w <= 180 && fabs(w-h) < 3) {
                    NSDictionary *original = objc_getAssociatedObject(candidate, &WTAvatarKey);
                    if (!original) { original = @{@"radius": @(candidate.layer.cornerRadius), @"clips": @(candidate.clipsToBounds), @"transform": [NSValue valueWithCGAffineTransform:candidate.transform]}; objc_setAssociatedObject(candidate, &WTAvatarKey, original, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
                    if (GGEnabled()) {
                        NSInteger shape = GGInteger(@"avatarShape", 0), size = GGInteger(@"avatarScale", 1);
                        candidate.layer.cornerRadius = shape == 1 ? 12 : shape == 2 ? 0 : w/2;
                        candidate.clipsToBounds = YES;
                        CGFloat scale = size == 0 ? 0.85 : size == 2 ? 1.10 : 1;
                        candidate.transform = CGAffineTransformScale([original[@"transform"] CGAffineTransformValue], scale, scale);
                    } else { candidate.layer.cornerRadius = [original[@"radius"] doubleValue]; candidate.clipsToBounds = [original[@"clips"] boolValue]; candidate.transform = [original[@"transform"] CGAffineTransformValue]; }
                } else if (avatars.count + candidate.subviews.count < 60) [avatars addObjectsFromArray:candidate.subviews];
            }
        }
        if (stack.count + view.subviews.count <= 800) [stack addObjectsFromArray:view.subviews];
    }
}
@end
