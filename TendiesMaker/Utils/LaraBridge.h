#ifndef PocketForgeLaraBridge_h
#define PocketForgeLaraBridge_h
#import <Foundation/Foundation.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

// Состояние и натив-элементы Terminus/lara-f2 для iOS 27.0–27.2.1.
NSDictionary *_Nullable pflara_status(void);
BOOL pflara_prepare(BOOL allowUnsafe);
BOOL pflara_run_exploit(void);
NSDictionary *_Nullable pflara_step(BOOL sbx, BOOL vfs);
void pflara_shutdown(void);
long pflara_device_supported(void);

// Три инструмента поверх Terminus: шрифт (VFS), док и сетка (RemoteCall).
NSData *_Nullable pfterm_read_vfs_file(NSString *path);
BOOL pfterm_overwrite_file(NSString *target, NSString *source);
BOOL pfterm_set_dock_icons(NSInteger count);
BOOL pfterm_set_home_grid(NSInteger cols, NSInteger rows);
NSString *_Nullable pfterm_last_error(void);
void pfterm_rc_shutdown(void);

#ifdef __cplusplus
}
#endif
#endif
