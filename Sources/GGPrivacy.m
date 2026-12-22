#import "GGPrivacy.h"
#import "GGConfig.h"
#include "WTPrivacyState.h"
#import <LocalAuthentication/LocalAuthentication.h>
#import <AVFoundation/AVFoundation.h>

@interface GGPrivacy () <UIGestureRecognizerDelegate>
@property(nonatomic, strong) NSMapTable<UIWindow *, UIView *> *covers;
@property(nonatomic, strong) LAContext *authentication;
@property(nonatomic) BOOL started, inactive, locked, manual, authenticating, attempted;
@property(nonatomic) NSTimeInterval backgroundTime;
@property(nonatomic, copy) NSString *authError;
@property(nonatomic, strong) NSHashTable<UIWindow *> *gestureWindows;
@property(nonatomic, strong) NSMapTable<AVPlayer *, NSNumber *> *mutedPlayers;
@property(nonatomic, strong) NSHashTable<AVPlayer *> *observedPlayers;
@property(nonatomic, strong) NSTimer *idleTimer;
@property(nonatomic) NSTimeInterval lastActivity;
@property(nonatomic) BOOL authenticationEnabled, forcedLock;
@end

@implementation GGPrivacy
+ (instancetype)shared {
    static GGPrivacy *value;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ value = [GGPrivacy new]; value.covers = [NSMapTable weakToStrongObjectsMapTable];
        value.gestureWindows = [NSHashTable weakObjectsHashTable];
        value.mutedPlayers = [NSMapTable weakToStrongObjectsMapTable];
        value.observedPlayers = [NSHashTable weakObjectsHashTable]; });
    return value;
}

- (void)start {
    if (self.started) return;
    self.started = YES;
    self.inactive = UIApplication.sharedApplication.applicationState != UIApplicationStateActive;
    self.locked = GGFlag(@"authLock", NO);
    self.authenticationEnabled = self.locked;
    self.lastActivity = NSProcessInfo.processInfo.systemUptime;
    self.idleTimer = [NSTimer scheduledTimerWithTimeInterval:1 target:self selector:@selector(tick:) userInfo:nil repeats:YES];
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

- (void)resigned:(NSNotification *)note {
    self.inactive = YES;
    if (GGFlag(@"authLock", NO) && GGFlag(@"lockOnExit", NO) && !self.authenticating) {
        self.locked = YES; self.attempted = NO;
    }
    [self refresh];
}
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
    self.lastActivity = NSProcessInfo.processInfo.systemUptime;
    [self refresh];
    if (self.locked && !self.authenticating && !self.attempted) [self authenticate];
}
- (void)changed:(NSNotification *)note { [self refresh]; }
- (void)showManualCurtain { self.manual = YES; [self refresh]; }
- (BOOL)lockNow {
    if (![[LAContext new] canEvaluatePolicy:LAPolicyDeviceOwnerAuthentication error:nil]) return NO;
    self.forcedLock = YES; self.locked = YES; self.attempted = NO;
    [self refresh]; [self authenticate];
    return YES;
}
- (void)activity:(UIGestureRecognizer *)gesture { self.lastActivity = NSProcessInfo.processInfo.systemUptime; }
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldReceiveTouch:(UITouch *)touch {
    self.lastActivity = NSProcessInfo.processInfo.systemUptime;
    return YES;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other { return YES; }
- (void)curtainGesture:(UITapGestureRecognizer *)gesture {
    if (gesture.state == UIGestureRecognizerStateRecognized && GGFlag(@"curtainGesture", NO) && !self.manual && !self.locked) [self showManualCurtain];
}
- (void)installGestures:(UIWindow *)window {
    if ([self.gestureWindows containsObject:window]) return;
    [self.gestureWindows addObject:window];
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(activity:)];
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(activity:)];
    UITapGestureRecognizer *curtain = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(curtainGesture:)];
    curtain.numberOfTouchesRequired = 3;
    for (UIGestureRecognizer *gesture in @[tap, pan, curtain]) {
        gesture.cancelsTouchesInView = NO; gesture.delaysTouchesBegan = NO; gesture.delaysTouchesEnded = NO; gesture.delegate = self;
        [window addGestureRecognizer:gesture];
    }
}
- (void)tick:(NSTimer *)timer {
    NSInteger timeout = GGInteger(@"idleCurtain", 0);
    if (WTIdleExpired(timeout, NSProcessInfo.processInfo.systemUptime, self.lastActivity, self.inactive, self.locked, self.manual)) self.manual = YES;
    // Also covers newly visible windows / AVPlayerLayers while a curtain is up.
    [self refresh];
}
- (void)updatePlayers:(BOOL)covered {
    BOOL mute = covered && GGFlag(@"muteCovered", NO), pause = covered && GGFlag(@"pauseCovered", NO);
    if (!mute) {
        for (AVPlayer *player in self.mutedPlayers.keyEnumerator) player.muted = [[self.mutedPlayers objectForKey:player] boolValue];
        [self.mutedPlayers removeAllObjects];
    }
    NSUInteger budget = 1200;
    for (UIWindow *window in UIApplication.sharedApplication.windows) {
        if (window.windowLevel != UIWindowLevelNormal) continue;
        NSMutableArray<CALayer *> *layers = [NSMutableArray arrayWithObject:window.layer];
        while (layers.count && budget) {
            --budget;
            CALayer *layer = layers.lastObject; [layers removeLastObject];
            if ([layer isKindOfClass:AVPlayerLayer.class]) {
                AVPlayer *player = ((AVPlayerLayer *)layer).player;
                if (player && self.observedPlayers.allObjects.count < 256) [self.observedPlayers addObject:player];
            }
            if (layer.sublayers.count && layers.count + layer.sublayers.count < budget) [layers addObjectsFromArray:layer.sublayers];
        }
    }
    for (AVPlayer *player in self.observedPlayers) {
        if (mute) {
            if (![self.mutedPlayers objectForKey:player]) [self.mutedPlayers setObject:@(player.muted) forKey:player];
            player.muted = YES;
        }
        if (pause) [player pause];
    }
}
- (BOOL)hasSupportedPlayer { return self.observedPlayers.allObjects.count > 0; }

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
            if (success) self.forcedLock = NO;
            self.authError = success ? nil : @"Разблокировка отменена. Нажмите, чтобы повторить.";
            [self refresh];
        });
    }];
}

- (void)coverTapped:(UIButton *)button {
    if (self.inactive || (GGFlag(@"recordingShield", NO) && button.window.screen.isCaptured)) return;
    if (self.locked) { [self authenticate]; return; }
    self.manual = NO;
    self.lastActivity = NSProcessInfo.processInfo.systemUptime;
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
    BOOL enabled = GGFlag(@"authLock", NO);
    if (enabled && !self.authenticationEnabled) { self.locked = YES; self.attempted = NO; }
    self.authenticationEnabled = enabled;
    if (!enabled && !self.forcedLock && self.locked) {
        self.locked = NO;
        [self.authentication invalidate];
        self.authentication = nil;
        self.authenticating = NO;
    }
    // Hide the content before app-switcher snapshots. Recording protection is
    // reactive to iOS capture notifications; it cannot promise zero leaked frames.
    BOOL anyCovered = NO;
    for (UIWindow *window in UIApplication.sharedApplication.windows) {
        if (!window.rootViewController || window.windowLevel != UIWindowLevelNormal) continue;
        [self installGestures:window];
        BOOL captured = GGFlag(@"recordingShield", NO) && window.screen.isCaptured;
        BOOL hide = self.manual || self.locked || captured || (self.inactive && GGFlag(@"switcherShield", YES));
        anyCovered |= hide;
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
    [self updatePlayers:anyCovered];
    if (self.locked && !self.inactive && !self.authenticating && !self.attempted) [self authenticate];
}
@end
