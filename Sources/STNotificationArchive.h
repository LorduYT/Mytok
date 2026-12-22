#import <UIKit/UIKit.h>
@interface STNotificationArchive : NSObject
+ (instancetype)shared;
- (void)start;
- (void)refreshDelivered;
@end
@interface STArchiveView : UITableViewController
@end
