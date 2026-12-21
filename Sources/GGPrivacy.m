#import "GGPrivacy.h"
#import "GGConfig.h"
#import <LocalAuthentication/LocalAuthentication.h>

@interface GGPrivacy ()
@property(nonatomic, strong) NSMapTable<UIWindow *, UIView *> *covers;
@property(nonatomic, strong) LAContext *authentication;
@property(nonatomic) BOOL started, inactive, locked, manual, authenticating, attempted;
@property(nonatomic) NSTimeInterval backgroundTime;
@property(nonatomic, copy) NSString *authError;
@end

@implementation GGPrivacy
+ (instancetype)shared {
    static GGPrivacy *value;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ value = [GGPrivacy new]; value.covers = [NSMapTable weakToStrongObjectsMapTable]; });
    return value;
}

- (void)start {
    if (self.started) return;
    self.started = YES;
    self.inactive = UIApplication.sharedApplication.applicationState != UIApplicationStateActive;
    self.locked = GGFlag(@"authLock", NO);
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserver:self selector:@selector(resigned:) name:UIApplicationWillResignActiveNotification object:nil];
    [center addObserver:self selector:@selector(backgrounded:) name:UIApplicationDidEnterBackgroundNotification object:nil];
    [center addObserver:self selector:@selector(foregrounded:) name:UIApplicationWillEnterForegroundNotification object:nil];
    [center addObserver:self selector:@selector(activated:) name:UIApplicationDidBecomeActiveNotification object:nil];
    [center addObserver:self selector:@selector(changed:) name:UIScreenCapturedDidChangeNotification object:nil];
    [center addObserver:self selector:@selector(changed:) name:UIWindowDidBecomeVisibleNotification object:nil];
    [center addObserver:self selector:@selector(changed:) name:GGThemeChangedNotification object:nil];
    [self refresh];
    if (!self.inactive && self.locked) [self authenticate];
}

- (void)resigned:(NSNotification *)note { self.inactive = YES; [self refresh]; }
- (void)backgrounded:(NSNotification *)note { self.backgroundTime = NSProcessInfo.processInfo.systemUptime; }
- (void)foregrounded:(NSNotification *)note {
    NSInteger delay = GGInteger(@"lockDelay", 0);
    if (delay != 0 && delay != 30 && delay != 60 && delay != 300) delay = 0;
    NSTimeInterval elapsed = NSProcessInfo.processInfo.systemUptime - self.backgroundTime;
    if (GGFlag(@"authLock", NO) && self.backgroundTime > 0 && elapsed >= delay) {
        self.locked = YES;
        self.attempted = NO;
    }
    [self refresh];
}
- (void)activated:(NSNotification *)note {
    self.inactive = NO;
    [self refresh];
    if (self.locked && !self.authenticating && !self.attempted) [self authenticate];
}
- (void)changed:(NSNotification *)note { [self refresh]; }
- (void)showManualCurtain { self.manual = YES; [self refresh]; }

- (void)authenticate {
    if (self.authenticating || self.inactive || !self.locked) return;
    self.attempted = YES;
    LAContext *context = [LAContext new];
    context.localizedCancelTitle = @"Отмена";
    NSError *error = nil;
    if (![context canEvaluatePolicy:LAPolicyDeviceOwnerAuthentication error:&error]) {
        self.authError = @"Настройте код-пароль в настройках iOS и повторите попытку.";
        [self refresh];
        return;
    }
    self.authentication = context;
    self.authenticating = YES;
    [context evaluatePolicy:LAPolicyDeviceOwnerAuthentication localizedReason:@"Открыть TikTok" reply:^(BOOL success, NSError *failure) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (self.authentication != context) return;
            self.authentication = nil;
            self.authenticating = NO;
            self.locked = !success;
            self.authError = success ? nil : @"Разблокировка отменена. Нажмите, чтобы повторить.";
            [self refresh];
        });
    }];
}

- (void)coverTapped:(UIButton *)button {
    if (self.inactive || (GGFlag(@"recordingShield", NO) && button.window.screen.isCaptured)) return;
    if (self.locked) { [self authenticate]; return; }
    self.manual = NO;
    [self refresh];
}

- (UIView *)newCover {
    UIView *cover = [UIView new];
    cover.backgroundColor = [UIColor colorWithRed:0.025 green:0.035 blue:0.05 alpha:1];
    cover.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    cover.layer.zPosition = 100000;
    cover.accessibilityViewIsModal = YES;
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.tag = 71;
    button.titleLabel.numberOfLines = 0;
    button.titleLabel.textAlignment = NSTextAlignmentCenter;
    button.titleLabel.font = [UIFont systemFontOfSize:20 weight:UIFontWeightSemibold];
    [button setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    button.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [button addTarget:self action:@selector(coverTapped:) forControlEvents:UIControlEventTouchUpInside];
    [cover addSubview:button];
    return cover;
}

- (void)refresh {
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(), ^{ [self refresh]; }); return; }
    if (!GGFlag(@"authLock", NO) && self.locked) {
        self.locked = NO;
        [self.authentication invalidate];
        self.authentication = nil;
        self.authenticating = NO;
    }
    // Hide the content before app-switcher snapshots. Recording protection is
    // reactive to iOS capture notifications; it cannot promise zero leaked frames.
    for (UIWindow *window in UIApplication.sharedApplication.windows) {
        if (!window.rootViewController || window.windowLevel != UIWindowLevelNormal) continue;
        BOOL captured = GGFlag(@"recordingShield", NO) && window.screen.isCaptured;
        BOOL hide = self.manual || self.locked || captured || (self.inactive && GGFlag(@"switcherShield", YES));
        UIView *cover = [self.covers objectForKey:window];
        if (!hide) { [cover removeFromSuperview]; [self.covers removeObjectForKey:window]; continue; }
        if (!cover) { cover = [self newCover]; [self.covers setObject:cover forKey:window]; }
        if (cover.superview != window) [window addSubview:cover];
        cover.frame = window.bounds;
        UIButton *button = (UIButton *)[cover viewWithTag:71];
        button.frame = CGRectInset(cover.bounds, 28, 28);
        NSString *text = captured ? @"GHOST MODE\n\nЭкран скрыт во время записи или трансляции" :
            self.locked ? [@"TikTok заблокирован\n\n" stringByAppendingString:self.authError ?: @"Нажмите для разблокировки"] :
            self.inactive ? @"GHOST MODE\n\nСодержимое скрыто" : @"Шторка приватности\n\nНажмите, чтобы вернуться";
        [button setTitle:text forState:UIControlStateNormal];
    }
}
@end
