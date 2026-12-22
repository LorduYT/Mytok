#import <UIKit/UIKit.h>

@interface GGPrivacy : NSObject
+ (instancetype)shared;
- (void)start;
- (void)refresh;
- (void)showManualCurtain;
- (BOOL)lockNow;
- (BOOL)hasSupportedPlayer;
@end
