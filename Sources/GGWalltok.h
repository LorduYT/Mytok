#import <UIKit/UIKit.h>

@interface GGWalltok : NSObject
+ (instancetype)shared;
- (void)decorateBottomBar:(UIView *)bar;
- (BOOL)recognizesBottomBar:(UIView *)bar;
- (void)decorateProfile:(UIViewController *)controller;
- (BOOL)supportsFeature:(NSString *)identifier;
- (NSString *)interfaceDiagnostics;
@end
