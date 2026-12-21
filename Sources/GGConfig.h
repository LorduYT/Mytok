#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

FOUNDATION_EXPORT NSString *const GGEnabledKey;
FOUNDATION_EXPORT NSString *const GGThemeChangedNotification;
FOUNDATION_EXPORT BOOL GGEnabled(void);
FOUNDATION_EXPORT BOOL GGSupportedHost(void);
FOUNDATION_EXPORT void GGLog(NSString *message);
FOUNDATION_EXPORT UIColor *GGAccent(void);

