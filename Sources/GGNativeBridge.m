#import "GGNativeBridge.h"
#import "GGConfig.h"
#import <objc/runtime.h>
#import <objc/message.h>
#include <stdlib.h>

@protocol GGNativeFactory <NSObject>
- (instancetype)initWithData:(id)data reuseIdentifier:(NSString *)identifier viewController:(UIViewController *)controller;
@end

@implementation GGNativeFeature
@end

static NSString *GGNativeString(id object, NSString *name) {
    SEL selector = NSSelectorFromString(name);
    NSMethodSignature *signature = [object methodSignatureForSelector:selector];
    if (!signature || signature.numberOfArguments != 2 || signature.methodReturnType[0] != '@') return nil;
    id value = ((id (*)(id, SEL))objc_msgSend)(object, selector);
    return [value isKindOfClass:NSString.class] && [value length] < 300 ? value : nil;
}

@interface GGNativeBridge ()
@property(nonatomic, strong, readwrite) UIViewController *controller;
@property(nonatomic, strong, readwrite) NSArray<GGNativeFeature *> *features;
@property(nonatomic, strong) NSMutableDictionary<NSString *, id> *models;
@end

@implementation GGNativeBridge
+ (instancetype)shared {
    static GGNativeBridge *bridge;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ bridge = [GGNativeBridge new]; bridge.features = @[]; });
    return bridge;
}

- (void)collect:(id)object depth:(NSUInteger)depth budget:(NSUInteger *)budget {
    if (!object || !*budget || depth > 6) return;
    --*budget;
    Class cls = NSClassFromString(@"DarkTikCell");
    if (cls && [object isKindOfClass:cls]) {
        NSString *key = GGNativeString(object, @"prefKey");
        if (key.length) self.models[key] = object;
    } else if ([object isKindOfClass:NSArray.class]) {
        for (id child in object) { if (!*budget) break; [self collect:child depth:depth + 1 budget:budget]; }
    } else if ([object isKindOfClass:NSDictionary.class]) {
        for (id key in object) { if (!*budget) break; [self collect:object[key] depth:depth + 1 budget:budget]; }
    }
}

- (void)load {
    if (self.controller || !NSThread.isMainThread) return;
    Class owner = NSClassFromString(@"DarkAppTikSettingsViewController");
    Class cell = NSClassFromString(@"DarkTikCelTable");
    if (!owner || ![owner isSubclassOfClass:UIViewController.class] || ![cell isSubclassOfClass:UITableViewCell.class]) return;
    NSMethodSignature *signature = [cell instanceMethodSignatureForSelector:@selector(initWithData:reuseIdentifier:viewController:)];
    if (!signature || signature.numberOfArguments != 5 || signature.methodReturnType[0] != '@') return;
    for (NSUInteger i = 2; i < 5; ++i) if ([signature getArgumentTypeAtIndex:i][0] != '@') return;
    self.controller = [[owner alloc] init];
    [self.controller loadViewIfNeeded];
    self.models = [NSMutableDictionary dictionary];
    NSUInteger budget = 2000;
    for (Class c = owner; c && [NSStringFromClass(c) hasPrefix:@"Dark"]; c = class_getSuperclass(c)) {
        unsigned int count = 0;
        Ivar *ivars = class_copyIvarList(c, &count);
        for (unsigned int i = 0; i < count && budget; ++i) {
            const char *type = ivar_getTypeEncoding(ivars[i]);
            if (type && type[0] == '@') [self collect:object_getIvar(self.controller, ivars[i]) depth:0 budget:&budget];
        }
        free(ivars);
    }
    // Only classification, not implementation or a claim that the preference works.
    NSDictionary *categories = @{@"noads": @"ads", @"SkipLiving": @"feed", @"autoPlayNextVideo": @"feed",
        @"showProgressBar": @"feed", @"canHideUI": @"feed", @"canHideUICo": @"feed",
        @"downloadButton": @"downloads", @"downloadstory": @"downloads", @"downloadWithoutWatermark": @"downloads",
        @"downloadWithoutWatermarkw": @"downloads", @"downloadWithoutWatermarke": @"downloads",
        @"LikeConfirmation": @"interaction", @"enableFavoritesCollections": @"profile"};
    NSMutableArray *result = [NSMutableArray array];
    for (NSString *key in [self.models.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        GGNativeFeature *feature = [GGNativeFeature new];
        feature.key = key;
        feature.model = self.models[key];
        feature.title = GGNativeString(feature.model, @"label") ?: key;
        feature.category = categories[key] ?: @"other";
        [result addObject:feature];
    }
    self.features = result;
    GGLog([NSString stringWithFormat:@"Discovered %lu native preference models", (unsigned long)result.count]);
}

- (UISwitch *)controlForFeature:(GGNativeFeature *)feature {
    // A separate native cell per visible wrapper avoids moving one UISwitch
    // between search results, category pages and favorites.
    feature.control = nil;
    Class cls = NSClassFromString(@"DarkTikCelTable");
    if (!self.controller || !cls) return nil;
    id object = [(id<GGNativeFactory>)[cls alloc] initWithData:feature.model reuseIdentifier:[@"GG-" stringByAppendingString:feature.key] viewController:self.controller];
    if (![object isKindOfClass:UITableViewCell.class]) return nil;
    feature.nativeCell = object;
    NSMutableArray *stack = [NSMutableArray arrayWithObject:feature.nativeCell];
    if (feature.nativeCell.accessoryView) [stack addObject:feature.nativeCell.accessoryView];
    NSUInteger count = 0;
    while (stack.count && count++ < 100) {
        UIView *view = stack.lastObject;
        [stack removeLastObject];
        if ([view isKindOfClass:UISwitch.class]) { feature.control = (UISwitch *)view; return feature.control; }
        if (stack.count + view.subviews.count <= 100) [stack addObjectsFromArray:view.subviews];
    }
    return nil;
}
@end
