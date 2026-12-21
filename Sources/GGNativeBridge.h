#import <UIKit/UIKit.h>

@interface GGNativeFeature : NSObject
@property(nonatomic, copy) NSString *key, *title, *category;
@property(nonatomic, strong) id model;
@property(nonatomic, strong) UITableViewCell *nativeCell;
@property(nonatomic, strong) UISwitch *control;
@end

@interface GGNativeBridge : NSObject
@property(nonatomic, strong, readonly) UIViewController *controller;
@property(nonatomic, strong, readonly) NSArray<GGNativeFeature *> *features;
+ (instancetype)shared;
- (void)load;
- (UISwitch *)controlForFeature:(GGNativeFeature *)feature;
@end
