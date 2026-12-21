#import <UIKit/UIKit.h>

@interface GGTheme : NSObject
+ (instancetype)shared;
- (void)applyToController:(UIViewController *)controller;
- (void)controllerDidAppear:(UIViewController *)controller;
- (void)refresh;
@end
