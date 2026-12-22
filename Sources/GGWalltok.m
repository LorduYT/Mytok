#import "GGWalltok.h"
#import "GGConfig.h"
#import "GGSettings.h"
#include "WTLayout.h"
#import <objc/runtime.h>
#import <QuartzCore/QuartzCore.h>

static char WTBottomKey, WTProfileColorKey, WTAvatarKey, WTRainbowKey, WTLayoutHookKey, WTHeaderKey, WTMarkKey, WTFontKey, WTStatKey, WTLabelKey, WTGradientKey, WTCanvasKey, WTBackgroundPartsKey, WTInvisibleKey, WTIconKey, WTStatsCardKey, WTWaveKey;
#include <math.h>

@interface WTModeButton : UIButton
@end
@implementation WTModeButton
- (void)layoutSubviews {
    [super layoutSubviews];
    self.imageView.frame = CGRectMake((self.bounds.size.width-22)/2, 4, 22, 22);
    self.imageView.contentMode = UIViewContentModeScaleAspectFit;
    self.titleLabel.frame = CGRectMake(0, 29, self.bounds.size.width, 13);
}
@end

static BOOL WTIsSelected(UIView *view) {
    SEL selector = @selector(isSelected);
    NSMethodSignature *signature = [view methodSignatureForSelector:selector];
    if (!signature || signature.numberOfArguments != 2 || signature.methodReturnLength != sizeof(BOOL) || (signature.methodReturnType[0] != 'B' && signature.methodReturnType[0] != 'c')) return NO;
    NSInvocation *invocation = [NSInvocation invocationWithMethodSignature:signature]; invocation.target = view; invocation.selector = selector;
    [invocation invoke]; BOOL selected = NO; [invocation getReturnValue:&selected]; return selected;
}

@interface WTTabBinding : NSObject
@property(nonatomic, weak) UIView *native;
@property(nonatomic) CGRect frame;
@property(nonatomic, strong) NSArray<UILabel *> *labels;
@property(nonatomic, strong) UIView *art;
@end
@implementation WTTabBinding
@end

@interface WTBottomAdapter : NSObject
@property(nonatomic, weak) UIView *bar;
@property(nonatomic, strong) UIView *panel;
@property(nonatomic, strong) UIButton *modeButton;
@property(nonatomic, strong) NSArray<WTTabBinding *> *bindings;
@property(nonatomic) NSInteger materialStyle;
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
        if ([binding.native isDescendantOfView:self.bar]) { binding.native.frame = binding.frame; }
        [binding.art removeFromSuperview];
    }
    for (UIView *part in self.bar.subviews) {
        NSNumber *opacity = objc_getAssociatedObject(part, &WTBackgroundPartsKey);
        if (opacity) { part.layer.opacity = opacity.floatValue; objc_setAssociatedObject(part, &WTBackgroundPartsKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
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
    NSInteger radius = GGInteger(@"radius", 0); self.panel.layer.cornerRadius = radius == 1 ? 18 : radius == 2 ? 8 : 27;
    if ([self.panel isKindOfClass:UIVisualEffectView.class]) {
        UIVisualEffectView *glass = (UIVisualEffectView *)self.panel;
        NSInteger style = GGInteger(@"material", 0) + (UIAccessibilityIsReduceTransparencyEnabled() ? 100 : 0);
        if (self.materialStyle != style) {
            UIBlurEffectStyle effect = UIBlurEffectStyleDark;
            if (@available(iOS 13.0, *)) effect = style % 100 == 1 ? UIBlurEffectStyleSystemMaterialDark : style % 100 == 2 ? UIBlurEffectStyleSystemThickMaterialDark : UIBlurEffectStyleSystemThinMaterialDark;
            glass.effect = style >= 100 ? nil : [UIBlurEffect effectWithStyle:effect];
            glass.contentView.backgroundColor = [UIColor colorWithRed:0.10 green:0.25 blue:0.39 alpha:style >= 100 ? 1 : 0.78];
            self.materialStyle = style;
        }
    }
    CGRect panelFrame = CGRectMake(box.x, box.y, box.width, box.height);
    if (!CGRectEqualToRect(self.panel.frame, panelFrame)) self.panel.frame = panelFrame;
    for (NSUInteger index = 0; index < self.bindings.count; ++index) {
        UIView *control = self.bindings[index].native;
        if (!control || ![control isDescendantOfView:bar]) continue;

        NSUInteger slot = index == 4 ? 5 : index;
        WTBox item = WTSlotBox(width, height, (unsigned int)slot);
        CGRect frame = CGRectMake(item.x, item.y, item.width, item.height);
        frame = [bar convertRect:frame toView:control.superview];
        if (!CGRectEqualToRect(control.frame, frame)) control.frame = frame;
        WTTabBinding *binding = self.bindings[index];
        // An opaque, non-interactive artwork view covers the old glyphs.
        // Never hide original descendants: some carry the real tap targets.
        UIView *art = binding.art;
        art.frame = control.bounds;
        UIImageView *icon = [art viewWithTag:91]; UILabel *title = [art viewWithTag:92];
        BOOL selected = WTIsSelected(control);
        icon.tintColor = selected ? [UIColor colorWithRed:0.65 green:0.86 blue:1 alpha:1] : UIColor.whiteColor;
        title.textColor = icon.tintColor;
        art.backgroundColor = selected ? [UIColor colorWithRed:0.18 green:0.36 blue:0.51 alpha:1] : [UIColor colorWithRed:0.10 green:0.25 blue:0.39 alpha:1]; art.layer.cornerRadius = 16;
        icon.frame = CGRectMake((art.bounds.size.width-22)/2, 4, 22, 22);
        title.frame = CGRectMake(0, 29, art.bounds.size.width, 13);
        UILabel *badge = [art viewWithTag:93]; NSString *count = nil;
        for (UILabel *label in binding.labels) {
            NSString *text = label.text;
            if (text.length && text.length <= 4 && [text rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"0123456789+"] invertedSet]].location == NSNotFound && text.integerValue > 0) count = text;
        }
        badge.hidden = !count; badge.text = count;
        badge.frame = CGRectMake(art.bounds.size.width*0.56, 1, 21, 14);
        [control bringSubviewToFront:art];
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

@interface GGWalltok ()
@property(nonatomic, strong) NSHashTable<UIView *> *bars;
@property(nonatomic, weak) UIView *profileRoot;
@property(nonatomic, strong) NSMutableSet<NSString *> *profileFeatures;
@end

@implementation GGWalltok
+ (instancetype)shared {
    static GGWalltok *value;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ value = [GGWalltok new]; value.bars = [NSHashTable weakObjectsHashTable]; value.profileFeatures = [NSMutableSet set]; });
    return value;
}

- (NSArray<UIView *> *)tabControls:(UIView *)bar {
    NSMutableArray *result = [NSMutableArray array];
    NSMutableArray *stack = [NSMutableArray arrayWithArray:bar.subviews];
    NSUInteger visited = 0;
    while (stack.count && visited++ < 150) {
        UIView *view = stack.lastObject;
        [stack removeLastObject];
        if ([view.accessibilityIdentifier isEqual:@"Walltok.bottom.panel"]) continue;
        Class nativeButton = NSClassFromString(@"AWETabBarButton"), plusButton = NSClassFromString(@"AWETabBarPlusButton");
        BOOL candidate = [bar isKindOfClass:UITabBar.class] || (nativeButton && [view isKindOfClass:nativeButton]) || (plusButton && [view isKindOfClass:plusButton]);
        if (candidate && ([view isKindOfClass:UIControl.class] || (nativeButton && [view isKindOfClass:nativeButton]) || (plusButton && [view isKindOfClass:plusButton])) && CGRectGetWidth(view.bounds) >= 24 && CGRectGetHeight(view.bounds) >= 24) {
            [result addObject:view];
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
    NSArray<UIView *> *controls = [self tabControls:bar];
    if (adapter) {
        BOOL same = controls.count == adapter.bindings.count;
        for (NSUInteger i = 0; same && i < controls.count; ++i) same = adapter.bindings[i].native == controls[i];
        if (same) { [adapter update]; return; }
        [adapter restore];
        objc_setAssociatedObject(bar, &WTBottomKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (controls.count != 5) return;
    for (UIView *ancestor = bar.superview; ancestor; ancestor = ancestor.superview) if (objc_getAssociatedObject(ancestor, &WTBottomKey)) return;
    if (WTPanelBox(CGRectGetWidth(bar.bounds), WTContentHeight(CGRectGetHeight(bar.bounds), bar.safeAreaInsets.bottom)).width == 0) return;
    NSMutableArray *bindings = [NSMutableArray array];
    for (UIView *control in controls) {
        WTTabBinding *binding = [WTTabBinding new];
        binding.native = control; binding.frame = control.frame;
        NSMutableArray *labels = [NSMutableArray array], *stack = [NSMutableArray arrayWithArray:control.subviews];
        NSUInteger visited = 0;
        while (stack.count && visited++ < 60) { UIView *child = stack.lastObject; [stack removeLastObject]; if ([child isKindOfClass:UILabel.class]) { [labels addObject:child]; } if (stack.count + child.subviews.count < 60) [stack addObjectsFromArray:child.subviews]; }
        binding.labels = labels;
        UIView *art = [UIView new]; art.userInteractionEnabled = NO;
        art.accessibilityIdentifier = @"Walltok.bottom.panel";
        UIImageView *icon = [UIImageView new]; icon.tag = 91; icon.contentMode = UIViewContentModeScaleAspectFit;
        UILabel *title = [UILabel new]; title.tag = 92; title.textAlignment = NSTextAlignmentCenter;
        title.font = [UIFont systemFontOfSize:8 weight:UIFontWeightMedium]; title.adjustsFontSizeToFitWidth = YES; title.minimumScaleFactor = 0.7;
        NSUInteger position = bindings.count;
        NSArray *symbols = @[@"house", @"person.2", @"plus.app.fill", @"bubble.left.and.bubble.right", @"person.crop.circle"];
        NSArray *titles = @[@"Главная", @"Друзья", @"", @"Входящие", @"Профиль"];
        if (@available(iOS 13.0, *)) icon.image = [UIImage systemImageNamed:symbols[position]];
        title.text = titles[position]; [art addSubview:icon]; [art addSubview:title];
        UILabel *badge = [UILabel new]; badge.tag = 93; badge.font = [UIFont systemFontOfSize:8 weight:UIFontWeightBold]; badge.textColor = UIColor.whiteColor; badge.textAlignment = NSTextAlignmentCenter;
        badge.backgroundColor = [UIColor colorWithRed:1 green:0.16 blue:0.34 alpha:1]; badge.layer.cornerRadius = 7; badge.clipsToBounds = YES; badge.hidden = YES; [art addSubview:badge];
        binding.art = art;
        [control addSubview:art];
        [bindings addObject:binding];
    }
    adapter = [WTBottomAdapter new]; adapter.bar = bar; adapter.bindings = bindings;
    UIView *panel = [[UIVisualEffectView alloc] initWithEffect:nil];
    adapter.materialStyle = -1;
    panel.accessibilityIdentifier = @"Walltok.bottom.panel";
    panel.userInteractionEnabled = NO;
    panel.backgroundColor = UIColor.clearColor; panel.clipsToBounds = YES;
    panel.layer.shadowColor = UIColor.blackColor.CGColor; panel.layer.shadowOpacity = 0.25; panel.layer.shadowRadius = 12; panel.layer.shadowOffset = CGSizeMake(0, 4);
    panel.layer.cornerRadius = 27; panel.layer.borderWidth = 0.6;
    panel.layer.borderColor = [UIColor colorWithRed:0.50 green:0.75 blue:1 alpha:0.35].CGColor;
    adapter.panel = panel;
    for (UIView *part in bar.subviews) {
        BOOL ownsControl = NO;
        for (UIView *control in controls) if (control == part || [control isDescendantOfView:part]) ownsControl = YES;
        if (!ownsControl) { objc_setAssociatedObject(part, &WTBackgroundPartsKey, @(part.layer.opacity), OBJC_ASSOCIATION_RETAIN_NONATOMIC); part.layer.opacity = 0; }
    }
    [bar insertSubview:panel atIndex:0];
    UIButton *button = [WTModeButton new];
    button.accessibilityIdentifier = @"Walltok.bottom.panel";
    button.titleLabel.numberOfLines = 1;
    button.titleLabel.textAlignment = NSTextAlignmentCenter;
    button.titleLabel.font = [UIFont systemFontOfSize:8 weight:UIFontWeightSemibold];
    button.titleLabel.adjustsFontSizeToFitWidth = YES; button.titleLabel.minimumScaleFactor = 0.7;
    [button setTitle:@"Walltok mode" forState:UIControlStateNormal];
    [button setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    if (@available(iOS 13.0, *)) {
        [button setImage:[UIImage systemImageNamed:@"cloud.fill"] forState:UIControlStateNormal];
        button.tintColor = [UIColor colorWithRed:0.70 green:0.87 blue:1 alpha:1];

    }
    button.accessibilityLabel = @"Walltok mode";
    [button addTarget:adapter action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
    adapter.modeButton = button;
    [bar addSubview:button];
    objc_setAssociatedObject(bar, &WTBottomKey, adapter, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    WTInstallLayoutHook(bar.class);
    [adapter update];
    [self.bars addObject:bar];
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

- (BOOL)decorateStatistics:(UIView *)view {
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
    if (!likes || numbers.count != 1) return NO;
    UILabel *label = numbers.firstObject;
    NSDictionary *saved = objc_getAssociatedObject(label, &WTStatKey);
    NSString *original = saved && [label.text isEqual:saved[@"display"]] ? saved[@"original"] : label.text;
    NSInteger factor = GGEnabled() ? GGInteger(@"visualLikes", 1) : 1;
    if (factor != 2 && factor != 5 && factor != 10) factor = 1;
    unsigned long long value = original.longLongValue;
    if (value > 1000000000000ULL || original.length > 13) return NO;
    NSString *display = factor == 1 ? original : [NSString stringWithFormat:@"%llu", value * (unsigned long long)factor];
    if (![label.text isEqual:display]) label.text = display;
    objc_setAssociatedObject(label, &WTStatKey, @{@"original": original, @"display": display}, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return YES;
}

// Save every visual property before touching native views; disable restores it.
- (void)hideView:(UIView *)view preference:(NSString *)key {
    NSNumber *original = objc_getAssociatedObject(view, &WTInvisibleKey);
    if (!original) { original = @(view.layer.opacity); objc_setAssociatedObject(view, &WTInvisibleKey, original, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    view.layer.opacity = GGEnabled() && GGFlag(key, NO) ? 0 : original.floatValue;
}
- (void)clearCanvas:(UIView *)view enabled:(BOOL)enabled {
    id saved = objc_getAssociatedObject(view, &WTCanvasKey);
    if (enabled) {
        CGFloat red=0, green=0, blue=0, alpha=0;
        BOOL light = [view.backgroundColor getRed:&red green:&green blue:&blue alpha:&alpha] && red > 0.65 && green > 0.65 && blue > 0.65 && alpha > 0.05;
        if (light && !saved) { saved = view.backgroundColor; objc_setAssociatedObject(view, &WTCanvasKey, saved, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        if (saved) view.backgroundColor = UIColor.clearColor;
    } else if (saved) { view.backgroundColor = saved; objc_setAssociatedObject(view, &WTCanvasKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
}
- (void)decorateProfile:(UIViewController *)controller {
    Class home = NSClassFromString(@"TTKProfileHomeViewController"), other = NSClassFromString(@"TTKProfileOtherViewController");
    if (!(home && [controller isKindOfClass:home]) && !(other && [controller isKindOfClass:other])) return;
    UIView *root = controller.view;
    self.profileRoot = root; [self.profileFeatures removeAllObjects]; [self.profileFeatures addObject:@"profileGradient"];
    BOOL enabled = GGEnabled();
    id saved = objc_getAssociatedObject(root, &WTProfileColorKey);
    if (enabled && !saved) objc_setAssociatedObject(root, &WTProfileColorKey, root.backgroundColor ?: NSNull.null, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (enabled) root.backgroundColor = [UIColor colorWithRed:0.09 green:0.15 blue:0.20 alpha:1];
    else if (saved) { root.backgroundColor = saved == NSNull.null ? nil : saved; objc_setAssociatedObject(root, &WTProfileColorKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    CAGradientLayer *gradient = objc_getAssociatedObject(root, &WTGradientKey);
    NSInteger gradientStyle = enabled ? GGInteger(@"profileGradient", 1) : 0;
    if (!gradientStyle) { [gradient removeFromSuperlayer]; objc_setAssociatedObject(root, &WTGradientKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    else {
        if (!gradient) { gradient = [CAGradientLayer layer]; [root.layer insertSublayer:gradient atIndex:0]; objc_setAssociatedObject(root, &WTGradientKey, gradient, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        gradient.colors = @[(id)[UIColor colorWithRed:0.20 green:0.29 blue:0.37 alpha:1].CGColor, (id)[UIColor colorWithRed:0.07 green:0.12 blue:0.17 alpha:1].CGColor];
        gradient.startPoint = CGPointZero; gradient.endPoint = gradientStyle == 2 ? CGPointMake(0, 1) : CGPointMake(1, 1); gradient.frame = root.bounds;
    }
    CAShapeLayer *wave = objc_getAssociatedObject(root, &WTWaveKey);
    if (!enabled || !gradientStyle) { [wave removeFromSuperlayer]; objc_setAssociatedObject(root, &WTWaveKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    else {
        if (!wave) { wave = [CAShapeLayer layer]; wave.fillColor = [UIColor colorWithRed:0.39 green:0.62 blue:0.77 alpha:0.09].CGColor; if (gradient) [root.layer insertSublayer:wave above:gradient]; else [root.layer insertSublayer:wave atIndex:0]; objc_setAssociatedObject(root, &WTWaveKey, wave, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        CGFloat w = root.bounds.size.width, h = root.bounds.size.height;
        UIBezierPath *path = [UIBezierPath bezierPath]; [path moveToPoint:CGPointMake(0, 0)]; [path addLineToPoint:CGPointMake(w*0.68, 0)];
        [path addCurveToPoint:CGPointMake(0, h*0.46) controlPoint1:CGPointMake(w*0.95, h*0.15) controlPoint2:CGPointMake(-w*0.18, h*0.13)]; [path closePath]; wave.path = path.CGPath;
    }
    NSMutableArray *statistics = [NSMutableArray array];
    NSMutableArray *stack = [NSMutableArray arrayWithObject:root]; NSUInteger count = 0;
    while (stack.count && count++ < 1600) {
        UIView *view = stack.lastObject; [stack removeLastObject];
        if ([view.accessibilityIdentifier hasPrefix:@"Walltok."]) continue;
        NSString *name = NSStringFromClass(view.class);
        if (view != root && ![name isEqual:@"TTKProfileHeaderView"] && ![name isEqual:@"TTKProfileHeaderAdaptorView"]) [self clearCanvas:view enabled:enabled];
        if ([name isEqual:@"TTKProfileHeaderView"] || [name isEqual:@"TTKProfileHeaderAdaptorView"]) {
            NSDictionary *snapshot = objc_getAssociatedObject(view, &WTHeaderKey);
            if (enabled && !snapshot) { snapshot = @{@"background": view.backgroundColor ?: NSNull.null, @"radius": @(view.layer.cornerRadius)}; objc_setAssociatedObject(view, &WTHeaderKey, snapshot, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
            if (enabled) { view.backgroundColor = UIColor.clearColor; view.layer.cornerRadius = 0; }
            else if (snapshot) { view.backgroundColor = snapshot[@"background"] == NSNull.null ? nil : snapshot[@"background"]; view.layer.cornerRadius = [snapshot[@"radius"] doubleValue]; objc_setAssociatedObject(view, &WTHeaderKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        }
        if ([name isEqual:@"TIKTOKProfileSocialStatisticView"]) {
            [statistics addObject:view];
            [self.profileFeatures addObject:@"hideProfileStats"];
            if ([self decorateStatistics:view]) [self.profileFeatures addObject:@"visualLikes"];
            [self hideView:view preference:@"hideProfileStats"];
        }
        if ([view isKindOfClass:UILabel.class]) {
            UILabel *label = (UILabel *)view;
            UIColor *original = objc_getAssociatedObject(label, &WTLabelKey);
            if (!original) { original = label.textColor ?: UIColor.blackColor; objc_setAssociatedObject(label, &WTLabelKey, original, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
            label.textColor = enabled ? (label.font.pointSize <= 13 ? [UIColor colorWithRed:0.70 green:0.77 blue:0.82 alpha:1] : UIColor.whiteColor) : original;
            if ([label.text hasPrefix:@"@"] && label.text.length < 100) { [self.profileFeatures addObjectsFromArray:@[@"profileFont", @"rainbowNames", @"profileBadge", @"visualFlame", @"hideProfileName"]]; [self decorateName:label]; [self hideView:label preference:@"hideProfileName"]; }
            else { NSNumber *opacity = objc_getAssociatedObject(label, &WTInvisibleKey); if (opacity) label.layer.opacity = opacity.floatValue; }
        }
        // Template small interface glyphs only. Photos, avatars and thumbnails retain their pixels.
        if ([view isKindOfClass:UIImageView.class] && view.bounds.size.width <= 32 && view.bounds.size.height <= 36 && (((UIImageView *)view).image.renderingMode == UIImageRenderingModeAlwaysTemplate || [name containsString:@"Icon"])) {
            UIImageView *icon = (UIImageView *)view;
            NSDictionary *original = objc_getAssociatedObject(icon, &WTIconKey);
            if (enabled && !original) { original = @{@"image": icon.image ?: NSNull.null, @"tint": icon.tintColor ?: NSNull.null}; objc_setAssociatedObject(icon, &WTIconKey, original, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
            if (enabled && icon.image) { icon.image = [icon.image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate]; icon.tintColor = UIColor.whiteColor; }
            else if (original) { icon.image = original[@"image"] == NSNull.null ? nil : original[@"image"]; icon.tintColor = original[@"tint"] == NSNull.null ? nil : original[@"tint"]; objc_setAssociatedObject(icon, &WTIconKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
        }
        if ([name isEqual:@"TTKProfileAvatarContainerView"] || [name isEqual:@"TTKProfileAvatarSectionView"]) {
            NSMutableArray *avatars = [NSMutableArray arrayWithArray:view.subviews]; NSUInteger scanned = 0;
            while (avatars.count && scanned++ < 60) {
                UIView *candidate = avatars.lastObject; [avatars removeLastObject];
                CGFloat w = CGRectGetWidth(candidate.bounds), h = CGRectGetHeight(candidate.bounds);
                if ([candidate isKindOfClass:UIImageView.class] && w >= 35 && w <= 180 && fabs(w-h) < 3) {
                    NSDictionary *original = objc_getAssociatedObject(candidate, &WTAvatarKey);
                    if (!original) { original = @{@"radius": @(candidate.layer.cornerRadius), @"clips": @(candidate.clipsToBounds), @"transform": [NSValue valueWithCGAffineTransform:candidate.transform]}; objc_setAssociatedObject(candidate, &WTAvatarKey, original, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
                    if (enabled) {
                        NSInteger shape = GGInteger(@"avatarShape", 0), size = GGInteger(@"avatarScale", 1);
                        candidate.layer.cornerRadius = shape == 1 ? 12 : shape == 2 ? 0 : w/2; candidate.clipsToBounds = YES;
                        CGFloat scale = size == 0 ? 0.85 : size == 2 ? 1.10 : 1;
                        candidate.transform = CGAffineTransformScale([original[@"transform"] CGAffineTransformValue], scale, scale);
                    } else { candidate.layer.cornerRadius = [original[@"radius"] doubleValue]; candidate.clipsToBounds = [original[@"clips"] boolValue]; candidate.transform = [original[@"transform"] CGAffineTransformValue]; }
                    [self.profileFeatures addObjectsFromArray:@[@"avatarShape", @"avatarScale", @"hideProfileAvatar"]];
                    [self hideView:candidate preference:@"hideProfileAvatar"];
                } else if (avatars.count + candidate.subviews.count < 60) [avatars addObjectsFromArray:candidate.subviews];
            }
        }
        if (stack.count + view.subviews.count <= 1600) [stack addObjectsFromArray:view.subviews];
    }
    UIView *card = objc_getAssociatedObject(root, &WTStatsCardKey);
    if (!enabled || statistics.count != 3) { [card removeFromSuperview]; objc_setAssociatedObject(root, &WTStatsCardKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    else {
        UIView *parent = ((UIView *)statistics.firstObject).superview;
        while (parent && parent != root) {
            BOOL common = YES; for (UIView *stat in statistics) common &= [stat isDescendantOfView:parent];
            if (common) break; parent = parent.superview;
        }
        CGRect frame = CGRectNull;
        for (UIView *stat in statistics) frame = CGRectUnion(frame, [stat convertRect:stat.bounds toView:parent]);
        if (parent && frame.size.width > root.bounds.size.width*0.4 && frame.size.height < 130 && frame.size.height > 15) {
            if (!card) { card = [UIView new]; card.userInteractionEnabled = NO; card.accessibilityIdentifier = @"Walltok.profile.statistics"; objc_setAssociatedObject(root, &WTStatsCardKey, card, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
            if (card.superview != parent) { [card removeFromSuperview]; [parent insertSubview:card atIndex:0]; }
            card.backgroundColor = [UIColor colorWithRed:0.035 green:0.09 blue:0.13 alpha:0.70]; card.layer.cornerRadius = 18;
            card.frame = CGRectInset(frame, -8, -8);
        } else { [card removeFromSuperview]; objc_setAssociatedObject(root, &WTStatsCardKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
    }
}
- (BOOL)supportsFeature:(NSString *)identifier {
    if ([@[@"modeIcon", @"material", @"radius"] containsObject:identifier]) {
        for (UIView *bar in self.bars) if (objc_getAssociatedObject(bar, &WTBottomKey)) return YES;
        return NO;
    }
    if ([@[@"profileGradient", @"profileFont", @"rainbowNames", @"profileBadge", @"visualFlame", @"hideProfileName", @"avatarShape", @"avatarScale", @"hideProfileAvatar", @"hideProfileStats", @"visualLikes"] containsObject:identifier]) return self.profileRoot && [self.profileFeatures containsObject:identifier];
    return YES;
}
- (NSString *)interfaceDiagnostics {
    NSMutableString *text = [NSMutableString stringWithFormat:@"Bound bottom bars: %lu\nProfile view observed: %@\nAvailable profile options: %@\n", (unsigned long)self.bars.allObjects.count, self.profileRoot ? @"yes" : @"no", [[self.profileFeatures.allObjects sortedArrayUsingSelector:@selector(compare:)] componentsJoinedByString:@", "]];
    NSUInteger budget = 1200;
    for (UIWindow *window in UIApplication.sharedApplication.windows) {
        if (window.windowLevel != UIWindowLevelNormal) continue;
        NSMutableArray *stack = [NSMutableArray arrayWithObject:window];
        while (stack.count && budget) {
            --budget; UIView *view = stack.lastObject; [stack removeLastObject];
            NSString *name = NSStringFromClass(view.class);
            if ([name rangeOfString:@"tabbar" options:NSCaseInsensitiveSearch].location != NSNotFound) {
                [text appendFormat:@"%@ frame=%@ hidden=%d alpha=%.2f buttons=%lu\n", name, NSStringFromCGRect([view convertRect:view.bounds toView:window]), view.hidden, view.alpha, (unsigned long)[self tabControls:view].count];
            }
            if (stack.count + view.subviews.count <= budget) [stack addObjectsFromArray:view.subviews];
        }
    }
    return text;
}

@end
