#import "LaraBridge.h"
#import <UIKit/UIKit.h>
#import <TargetConditionals.h>

static NSString *const kPFLastError = @"pflara.lastError";
static NSString *const kPFRunState = @"pflara.runState";
static NSString *const kPFPrepared = @"pflara.prepared";

#if TARGET_OS_SIMULATOR

// The F2/ANE kernel backend contains only iOS device code and is excluded
// from the simulator target. Keep the same public bridge so the host app and
// XCTest bundle link without the device-only sources or HWX templates.
static NSString *const kPFSimulatorMessage = @"Terminus недоступен в iOS Simulator: эксплоит и профили собраны только для iPhone.";

long pflara_device_supported(void) {
    return 0;
}

NSDictionary *_Nullable pflara_status(void) {
    return @{
        @"ios27": @NO,
        @"supported": @NO,
        @"machine": @"ios-simulator",
        @"build": @"simulator",
        @"profileReady": @NO,
        @"profileSource": @"unavailable",
        @"prepared": @NO,
        @"kernelReady": @NO,
        @"vfsReady": @NO,
        @"lastError": kPFSimulatorMessage,
        @"runState": @"unavailable",
    };
}

BOOL pflara_prepare(BOOL allowUnsafe) {
    (void)allowUnsafe;
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    [d setObject:kPFSimulatorMessage forKey:kPFLastError];
    [d setObject:@"unavailable" forKey:kPFRunState];
    [d removeObjectForKey:kPFPrepared];
    return NO;
}

BOOL pflara_run_exploit(void) {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    [d setObject:kPFSimulatorMessage forKey:kPFLastError];
    [d setObject:@"unavailable" forKey:kPFRunState];
    [d removeObjectForKey:kPFPrepared];
    return NO;
}

NSDictionary *_Nullable pflara_step(BOOL sbx, BOOL vfs) {
    (void)sbx;
    (void)vfs;
    return @{ @"ok": @NO, @"error": kPFSimulatorMessage };
}

void pflara_shutdown(void) {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    [d setObject:@"idle" forKey:kPFRunState];
    [d removeObjectForKey:kPFPrepared];
    [d removeObjectForKey:kPFLastError];
}

NSData *_Nullable pfterm_read_vfs_file(NSString *path) {
    (void)path;
    return nil;
}

BOOL pfterm_overwrite_file(NSString *target, NSString *source) {
    (void)target;
    (void)source;
    return NO;
}

BOOL pfterm_set_dock_icons(NSInteger count) {
    (void)count;
    return NO;
}

BOOL pfterm_set_home_grid(NSInteger cols, NSInteger rows) {
    (void)cols;
    (void)rows;
    return NO;
}

NSString *_Nullable pfterm_last_error(void) {
    return kPFSimulatorMessage;
}

void pfterm_rc_shutdown(void) {
}

#else

#import <sys/sysctl.h>
#import "krw_bridge.h"
#import "offsets.h"
#import "offsets_profile.h"
#import "utils.h"
#import "pe/sbx.h"
#import "pe/vfs.h"
#import "pe/rc.h"
#import "RemoteCall.h"

static NSString *gPFTermLastError = nil;
static RemoteCall *gPFTermRemote = nil;

static void pfterm_set_error(NSString *message) {
    gPFTermLastError = [message copy];
}

static void pfterm_clear_error(void) {
    gPFTermLastError = nil;
}

static NSString *pflara_sysctl_string(const char *name, NSString *fallback) {
    char buf[128] = {0};
    size_t len = sizeof(buf);
    if (sysctlbyname(name, buf, &len, NULL, 0) != 0) return fallback;
    return [NSString stringWithUTF8String:buf] ?: fallback;
}

static NSString *pflara_machine(void) {
    return pflara_sysctl_string("hw.machine", @"unknown");
}

static NSString *pflara_build(void) {
    return pflara_sysctl_string("kern.osversion", @"unknown");
}

/// Terminus/ANE plane-ID bug is present in iOS 27.0 through 27.2.1 and fixed
/// in 27.3 beta 1. Profiles are also required: they are signed and fail closed.
static BOOL pflara_ios27_supported(void) {
    NSArray<NSString *> *parts = [[[UIDevice currentDevice] systemVersion] componentsSeparatedByString:@"."];
    static NSInteger const majorTarget = 27;
    NSInteger major = parts.count > 0 ? parts[0].integerValue : 0;
    NSInteger minor = parts.count > 1 ? parts[1].integerValue : 0;
    NSInteger patch = parts.count > 2 ? parts[2].integerValue : 0;
    if (major != majorTarget) return NO;
    if (minor > 2) return NO;
    if (minor == 2 && patch > 1) return NO;
    return YES;
}

long pflara_device_supported(void) {
    if (!pflara_ios27_supported()) return 0;
    NSString *machine = pflara_machine();
    NSString *build = pflara_build();
    if (!lara_profile_supported(machine.UTF8String, build.UTF8String)) return 0;
    return 1;
}

NSDictionary *_Nullable pflara_status(void) {
    BOOL prepared = [[NSUserDefaults standardUserDefaults] boolForKey:kPFPrepared];
    @try {
        return @{
            @"ios27": @(pflara_ios27_supported()),
            @"supported": @(pflara_device_supported() == 1),
            @"machine": pflara_machine(),
            @"build": pflara_build(),
            @"profileReady": @(lara_profile_ready()),
            @"profileSource": [NSString stringWithUTF8String:lara_profile_selected_source()] ?: @"none",
            @"prepared": @(prepared),
            @"kernelReady": @(ds_is_ready()),
            @"vfsReady": @(vfs_isready()),
            @"lastError": [[NSUserDefaults standardUserDefaults] stringForKey:kPFLastError] ?: @"",
            @"runState": [[NSUserDefaults standardUserDefaults] stringForKey:kPFRunState] ?: @"idle",
        };
    } @catch (NSException *ex) {
        return @{
            @"ios27": @NO, @"supported": @NO, @"machine": @"unknown", @"build": @"unknown",
            @"profileReady": @NO, @"profileSource": @"none", @"prepared": @NO,
            @"kernelReady": @NO, @"vfsReady": @NO,
            @"lastError": ex.reason ?: ex.name, @"runState": @"failed",
        };
    }
}

BOOL pflara_prepare(BOOL allowUnsafe) {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    NSString *machine = pflara_machine();
    NSString *build = pflara_build();
    pfterm_clear_error();
    if (!pflara_ios27_supported()) {
        [d setObject:@"Terminus поддерживает только iOS 27.0–27.2.1 (в 27.3 баг ANE исправлен)." forKey:kPFLastError];
        return NO;
    }
    if (!allowUnsafe) {
        [d setObject:@"Включи разрешение на работу с ядром: без него эксплоит не запускается." forKey:kPFLastError];
        return NO;
    }
    if (!lara_profile_supported(machine.UTF8String, build.UTF8String)) {
        [d setObject:[NSString stringWithFormat:@"Нет подписанного профиля для %@ / %@. Обнови профиль при наличии сети или выбери поддерживаемое устройство.", machine, build]
              forKey:kPFLastError];
        return NO;
    }
    @try {
        // Apply the verified cached/bundled profile, then publish its struct
        // offsets into the legacy ds_* helpers used by SBX/VFS/RemoteCall.
        offsets_init();
        if (!lara_profile_ready()) {
            [d setObject:[NSString stringWithFormat:@"Профиль %@ / %@ не прошёл проверку подписи.", machine, build]
                  forKey:kPFLastError];
            return NO;
        }
        init_offsets();
    } @catch (NSException *ex) {
        [d setObject:[NSString stringWithFormat:@"init_offsets: %@", ex.reason ?: ex.name] forKey:kPFLastError];
        return NO;
    }
    [d setObject:@YES forKey:kPFPrepared];
    [d setObject:@"prepared" forKey:kPFRunState];
    [d removeObjectForKey:kPFLastError];
    [d synchronize];
    return YES;
}

BOOL pflara_run_exploit(void) {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    if (!pflara_ios27_supported()) return NO;
    if (![d boolForKey:kPFPrepared]) {
        [d setObject:@"Сначала подготовь Terminus кнопкой «Подготовить»." forKey:kPFLastError];
        return NO;
    }
    if (ds_is_ready()) {
        [d setObject:@"ready" forKey:kPFRunState];
        [d removeObjectForKey:kPFLastError];
        return YES;
    }
    [d setObject:@"running" forKey:kPFRunState];
    pfterm_rc_shutdown();
    int result = -1;
    @try {
        result = ds_run();
    } @catch (NSException *ex) {
        [d setObject:[NSString stringWithFormat:@"ds_run: %@", ex.reason ?: ex.name] forKey:kPFLastError];
        [d setObject:@"failed" forKey:kPFRunState];
        @try { ds_fini(); } @catch (NSException *ignored) {}
        return NO;
    }
    BOOL ok = result == 0 && ds_is_ready();
    [d setObject:(ok ? @"ready" : @"failed") forKey:kPFRunState];
    if (!ok) {
        [d setObject:[NSString stringWithFormat:@"ds_run возвратил %d", result] forKey:kPFLastError];
        @try { ds_fini(); } @catch (NSException *ignored) {}
    } else {
        [d removeObjectForKey:kPFLastError];
    }
    [d synchronize];
    return ok;
}

static BOOL pfterm_ensure_vfs(void) {
    if (vfs_isready()) return YES;
    int v = vfs_init();
    if (v != 0 || !vfs_isready()) {
        pfterm_set_error([NSString stringWithFormat:@"vfs_init возвратил %d", v]);
        return NO;
    }
    return YES;
}

NSDictionary *_Nullable pflara_step(BOOL sbx, BOOL vfs) {
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    if (!ds_is_ready()) {
        out[@"ok"] = @NO;
        out[@"error"] = @"Ядро ещё не готово: сначала выполни запуск Terminus.";
        return out;
    }
    BOOL ok = YES;
    if (sbx) {
        @try {
            uint64_t selfProc = ds_get_our_proc();
            int r = selfProc ? sbx_escape(selfProc) : -1;
            out[@"sbx"] = @(r == 0);
            ok = ok && (r == 0);
            if (r != 0) pfterm_set_error([NSString stringWithFormat:@"sbx_escape возвратил %d", r]);
        } @catch (NSException *ex) {
            out[@"sbx"] = @NO;
            ok = NO;
            pfterm_set_error([NSString stringWithFormat:@"sbx_escape: %@", ex.reason ?: ex.name]);
        }
    }
    if (vfs) {
        @try {
            BOOL vfsOK = pfterm_ensure_vfs();
            out[@"vfs"] = @(vfsOK);
            ok = ok && vfsOK;
        } @catch (NSException *ex) {
            out[@"vfs"] = @NO;
            ok = NO;
            pfterm_set_error([NSString stringWithFormat:@"vfs_init: %@", ex.reason ?: ex.name]);
        }
    }
    out[@"ok"] = @(ok);
    if (!ok) {
        NSString *message = gPFTermLastError ?: @"Не удалось расширить доступ (см. журнал).";
        [d setObject:message forKey:kPFLastError];
    } else {
        pfterm_clear_error();
    }
    return out;
}

NSData *_Nullable pfterm_read_vfs_file(NSString *path) {
    if (!ds_is_ready()) {
        pfterm_set_error(@"Сначала запусти Terminus.");
        return nil;
    }
    if (path.length == 0) {
        pfterm_set_error(@"Пустой путь.");
        return nil;
    }
    @try {
        if (!pfterm_ensure_vfs()) return nil;
        int64_t size = vfs_filesize(path.UTF8String);
        if (size <= 0) {
            pfterm_set_error([NSString stringWithFormat:@"Не удалось определить размер %@ (%lld)", path, (long long)size]);
            return nil;
        }
        // UI fonts are tens of MB at most; refuse absurd reads from kernel VFS.
        if (size > 96 * 1024 * 1024) {
            pfterm_set_error([NSString stringWithFormat:@"Файл слишком большой для резервной копии: %lld байт", (long long)size]);
            return nil;
        }
        NSMutableData *data = [NSMutableData dataWithLength:(NSUInteger)size];
        int64_t read = vfs_read(path.UTF8String, data.mutableBytes, (size_t)size, 0);
        if (read != size) {
            pfterm_set_error([NSString stringWithFormat:@"vfs_read прочитал %lld из %lld байт", (long long)read, (long long)size]);
            return nil;
        }
        return [data copy];
    } @catch (NSException *ex) {
        pfterm_set_error([NSString stringWithFormat:@"Чтение через VFS: %@", ex.reason ?: ex.name]);
        return nil;
    }
}

BOOL pfterm_overwrite_file(NSString *target, NSString *source) {
    if (!ds_is_ready()) {
        pfterm_set_error(@"Сначала запусти Terminus.");
        return NO;
    }
    if (target.length == 0 || source.length == 0) {
        pfterm_set_error(@"Не указан исходный или целевой файл.");
        return NO;
    }
    if (![[NSFileManager defaultManager] fileExistsAtPath:source]) {
        pfterm_set_error([NSString stringWithFormat:@"Исходный файл не найден: %@", source]);
        return NO;
    }
    @try {
        if (!pfterm_ensure_vfs()) return NO;
        int r = vfs_overwritefile(target.UTF8String, source.UTF8String);
        if (r != 0) {
            pfterm_set_error([NSString stringWithFormat:@"vfs_overwritefile возвратил %d (файл может быть больше целевого)", r]);
            return NO;
        }
        pfterm_clear_error();
        return YES;
    } @catch (NSException *ex) {
        pfterm_set_error([NSString stringWithFormat:@"Запись через VFS: %@", ex.reason ?: ex.name]);
        return NO;
    }
}

static RemoteCall *pfterm_remote(void) {
    if (gPFTermRemote) return gPFTermRemote;
    if (!ds_is_ready()) {
        pfterm_set_error(@"Сначала запусти Terminus.");
        return nil;
    }
    @try {
        RemoteCall *rc = [[RemoteCall alloc] initWithProcess:@"SpringBoard" useMigFilterBypass:NO];
        if (!rc) {
            NSString *reason = [RemoteCall lastInitError] ?: @"неизвестная ошибка";
            pfterm_set_error([NSString stringWithFormat:@"RemoteCall к SpringBoard не создан: %@", reason]);
            return nil;
        }
        gPFTermRemote = rc;
        return rc;
    } @catch (NSException *ex) {
        pfterm_set_error([NSString stringWithFormat:@"RemoteCall: %@", ex.reason ?: ex.name]);
        return nil;
    }
}

BOOL pfterm_set_dock_icons(NSInteger count) {
    if (count < 4) count = 4;
    if (count > 50) count = 50;
    RemoteCall *rc = pfterm_remote();
    if (!rc) return NO;
    @try {
        int r = set_dock_icon_count(rc, (int)count);
        if (r != 0) {
            pfterm_set_error([NSString stringWithFormat:@"set_dock_icon_count возвратил %d", r]);
            return NO;
        }
        pfterm_clear_error();
        return YES;
    } @catch (NSException *ex) {
        pfterm_set_error([NSString stringWithFormat:@"Док: %@", ex.reason ?: ex.name]);
        return NO;
    }
}

BOOL pfterm_set_home_grid(NSInteger cols, NSInteger rows) {
    if (cols < 2) cols = 2;
    if (cols > 8) cols = 8;
    if (rows < 3) rows = 3;
    if (rows > 12) rows = 12;
    RemoteCall *rc = pfterm_remote();
    if (!rc) return NO;
    @try {
        BOOL ok = patch_homescreen_grid(rc, (int)cols, (int)rows);
        if (!ok) {
            pfterm_set_error(@"patch_homescreen_grid не нашёл SBIconController/rootFolderController.");
            return NO;
        }
        pfterm_clear_error();
        return YES;
    } @catch (NSException *ex) {
        pfterm_set_error([NSString stringWithFormat:@"Сетка иконок: %@", ex.reason ?: ex.name]);
        return NO;
    }
}

NSString *_Nullable pfterm_last_error(void) {
    return gPFTermLastError ?: @"";
}

void pfterm_rc_shutdown(void) {
    RemoteCall *rc = gPFTermRemote;
    gPFTermRemote = nil;
    if (!rc) return;
    @try {
        [rc destroyRemoteCall];
    } @catch (NSException *ex) {
        NSLog(@"[PocketForge] RemoteCall shutdown: %@", ex.reason ?: ex.name);
    }
}

void pflara_shutdown(void) {
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    pfterm_rc_shutdown();
    @try {
        if (ds_is_ready()) ds_fini();
    } @catch (NSException *ex) {
        NSLog(@"[PocketForge] Terminus shutdown: %@", ex.reason ?: ex.name);
    }
    pfterm_clear_error();
    [d setObject:@"idle" forKey:kPFRunState];
    [d removeObjectForKey:kPFPrepared];
    [d removeObjectForKey:kPFLastError];
}

#endif
