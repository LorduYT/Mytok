#import "GGConfig.h"

NSString *const GGEnabledKey = @"dev.gorilla.glass.enabled";
NSString *const GGThemeChangedNotification = @"dev.gorilla.glass.changed";

BOOL GGEnabled(void) {
    id stored = [NSUserDefaults.standardUserDefaults objectForKey:GGEnabledKey];
    return stored ? [stored boolValue] : YES;
}

BOOL GGSupportedHost(void) {
    // The packager pins the actual binary hashes. Runtime validation also accepts
    // bundle identifier changes performed by normal sideload signing tools.
    NSDictionary *info = NSBundle.mainBundle.infoDictionary;
    return [info[@"CFBundleExecutable"] isEqual:@"TikTok"] &&
           [info[@"CFBundleShortVersionString"] isEqual:@"34.1.0"] &&
           [info[@"CFBundleVersion"] isEqual:@"341018"];
}

void GGLog(NSString *message) {
    NSLog(@"[GorillaGlass] %@", message);
}

UIColor *GGAccent(void) {
    return [UIColor colorWithRed:0.36 green:0.88 blue:0.91 alpha:1.0];
}
