#import <UIKit/UIKit.h>

@interface GGTheme : NSObject
+ (instancetype)shared;
- (void)prepareController:(UIViewController *)controller;
- (void)applyToController:(UIViewController *)controller;
- (void)controllerDidAppear:(UIViewController *)controller;
- (void)refresh;
@end
