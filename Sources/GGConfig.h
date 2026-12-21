#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

FOUNDATION_EXPORT NSString *const GGEnabledKey;
FOUNDATION_EXPORT NSString *const GGThemeChangedNotification;
FOUNDATION_EXPORT BOOL GGEnabled(void);
FOUNDATION_EXPORT BOOL GGSupportedHost(void);
FOUNDATION_EXPORT void GGLog(NSString *message);
FOUNDATION_EXPORT UIColor *GGAccent(void);
FOUNDATION_EXPORT BOOL GGFlag(NSString *key, BOOL fallback);
FOUNDATION_EXPORT NSInteger GGInteger(NSString *key, NSInteger fallback);
FOUNDATION_EXPORT void GGSetPreference(NSString *key, id value);
FOUNDATION_EXPORT NSString *const GGPreferencePrefix;

