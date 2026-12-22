#import <UIKit/UIKit.h>
@interface STComments : NSObject
+ (instancetype)shared;
- (void)applyToController:(UIViewController *)controller;
@end
