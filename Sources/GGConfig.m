#import "GGConfig.h"

NSString *const GGEnabledKey = @"dev.gorilla.glass.enabled";
NSString *const GGThemeChangedNotification = @"dev.gorilla.glass.changed";
NSString *const GGPreferencePrefix = @"dev.gorilla.glass.";

BOOL GGFlag(NSString *key, BOOL fallback) {
    id value = [NSUserDefaults.standardUserDefaults objectForKey:[GGPreferencePrefix stringByAppendingString:key]];
    return [value isKindOfClass:NSNumber.class] ? [value boolValue] : fallback;
}

NSInteger GGInteger(NSString *key, NSInteger fallback) {
    id value = [NSUserDefaults.standardUserDefaults objectForKey:[GGPreferencePrefix stringByAppendingString:key]];
    return [value isKindOfClass:NSNumber.class] ? [value integerValue] : fallback;
}

void GGSetPreference(NSString *key, id value) {
    [NSUserDefaults.standardUserDefaults setObject:value forKey:[GGPreferencePrefix stringByAppendingString:key]];
    [NSNotificationCenter.defaultCenter postNotificationName:GGThemeChangedNotification object:nil];
}

BOOL GGEnabled(void) {
    return GGFlag(@"enabled", YES);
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
    if (GGFlag(@"logging", YES)) NSLog(@"[GorillaGlass] %@", message);
}

UIColor *GGAccent(void) {
    switch (GGInteger(@"accent", 0)) {
        case 1: return [UIColor colorWithRed:1 green:0.25 blue:0.46 alpha:1];
        case 2: return [UIColor colorWithRed:0.68 green:0.48 blue:1 alpha:1];
        case 3: return [UIColor colorWithRed:0.46 green:0.90 blue:0.65 alpha:1];
        default: return [UIColor colorWithRed:0.36 green:0.88 blue:0.91 alpha:1];
    }
}
