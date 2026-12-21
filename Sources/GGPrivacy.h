#import <UIKit/UIKit.h>

@interface GGPrivacy : NSObject
+ (instancetype)shared;
- (void)start;
- (void)refresh;
- (void)showManualCurtain;
@end
