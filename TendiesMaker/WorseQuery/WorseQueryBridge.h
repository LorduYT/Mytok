//
//  WorseQueryBridge.h
//  TendiesMaker
//
//  Port of forcequitOS/worse_query (https://github.com/forcequitOS/worse_query),
//  Copyright (C) 2026 Taj C (forcequit), GPL-3.0.
//
//  The escape needs an App Group that the app is entitled to. TendiesMaker uses
//  the group identifier declared in TendiesMaker.entitlements.
//

#ifndef WorseQueryBridge_h
#define WorseQueryBridge_h

#import <Foundation/Foundation.h>
#include <stdint.h>
#include <stdbool.h>

NS_ASSUME_NONNULL_BEGIN

/// Returns YES when Foundation resolves the group container for this process.
/// This is a preflight only: it does not validate the signed entitlements or
/// guarantee that containermanagerd will issue an extension.
BOOL wq_group_available(NSString *group);

/// Acquires a sandbox extension for `target` through a temporary symlink in the
/// App Group's Library/Caches directory. A nonnegative result is the handle
/// returned by sandbox_extension_consume(); it is not proof of file access.
/// Negative results are codes, not errno:
///   -255 lstat(target) failed when createDir == NO (includes missing target)
///     -1 empty input or App Group container unavailable
///     -2 containermanager or sandbox library/function unavailable
///     -3 query or XPC identifier creation failed
///     -4 staging Caches failed (including failure to preserve an existing directory)
///     -5 container_query_get_single_result returned NULL
///     -6 NULL token, negative consume result (returned as-is), or staging remains dirty
/// These codes do not identify the server error or establish that a vulnerability is patched.
int64_t wq_acquire(NSString *target, NSString *group, BOOL altFlags, BOOL createDir);

/// Releases a nonnegative handle returned by wq_acquire. Negative values are ignored.
void wq_release(int64_t handle);

NS_ASSUME_NONNULL_END

#endif /* WorseQueryBridge_h */
