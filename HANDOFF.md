# Current handoff: v41

Based on v40. Main focus: new functionality, not Tweaks. Replaced the DarkSword kexploit with the Terminus/lara-f2 ANE F2 backend for iOS 27.0–27.2.1. `TendiesMaker/kexploit/` now contains 47 lara-f2 files (21 `.m`); `darksword.h/.m` removed. Added signed-profile bundle fallback in `offsets_profile.m` (verified cache -> bundled `Resources/OffsetsProfiles/<machine>-<build>.signed.json` via embedded Ed25519 key -> fail closed); 49 signed envelopes available from lara-f2.pages.dev as of 2026-12-26 are bundled (24A437 only for iPhone12,1, iPad12,1, iPad12,2). `Utils/RemoteProfileUpdater.swift` is the upstream Swift fetch/cache/verify implementation with simulator stub. `Utils/LaraBridge.h/.m` rewritten: device branch calls offsets_init/init_offsets, ds_run, sbx_escape, vfs_init, vfs_read, vfs_overwritefile, SpringBoard RemoteCall, set_dock_icon_count and patch_homescreen_grid; simulator stubs keep host build free of iOS-only code. Three user-visible functions live in Tools -> "Terminus · iOS 27" (`Views/LaraBetaView.swift`): Font Overwrite (SFUI/SFUIItalic/SFUIMono, VFS + backup/restore), dock icon count 4–10 (`set_dock_icon_count`), and icon grid 2–8 x 3–12 (`patch_homescreen_grid`, explicitly labelled the closest equivalent to "gravity"; lara/lara-f2 has no shake-to-gravity feature). `project.yml`: version 2.8.5/build 41, IOKit + libcompression, OffsetsProfiles/HWX resources, all 21 kexploit .m excluded from simulator, device-only dylib flags/embed preserved. `TendiesMaker/Views/ReferenceHomeView.swift` entry renamed, `LaraFunctionCatalog.swift` updated, `NOTICE.md` adds lara-f2 (AGPL-3.0). Added `scripts/check-v41.py`, wired into codemagic.yaml and GitHub workflow. MobileGestalt/SystemGroup `-5` issue in Tweaks was intentionally NOT worked on; v40 fallback code is preserved unchanged and still unverified on device. Static checks pass (check-v41, check-resources, check-runtime-integrity, check-v34, test_gestalt_tree, YAML, tree-sitter Swift 71 files 0 errors). No native Xcode/Codemagic build, XCTest, simulator or device verification was possible locally. See UPDATE-v41.md.

---

# Current handoff: v40

Based on v39. Targets the Tweaks preparation failure on iOS 27.0 (24A437): `containermanagerd не вернул контейнер App Group (код -5)`. In `WorseQueryBridge.m`, `-5` means `container_query_get_single_result` returned NULL after the App Group check and symlink staging succeeded; the exact device-side cause is not established without logs, and re-signing alone is not guaranteed to fix it. `MobileGestaltManager` now accesses `.../Library/Caches` through `withSystemGroupAccess`: it tries `WorseQueryEngine.withAccess`, catches any `WorseQueryError` (`-5`, `-6`, `-1`, `-255`, etc.), logs it, and falls back to `Hotd0gEngine.withAccess(path: cachesDirectory, createDir: false, requireWritable: true)` (PhotosFileProvider/Shortcuts route, no App Group required). Load, apply and revert all use this helper. `Hotd0gEngine.swift` allows `/private/var/containers/Shared/SystemGroup`; `Hotd0gShim.m` `hd_photos_grant` maps that root and its children to `../../../../../../containers/Shared/SystemGroup...` (six levels up from the PhotosFileProvider tree). Tweaks notice describes the fallback when App Group is unavailable. Version 2.8.4, build 40. Added `scripts/check-v40.py` (v39 checks + fallback helper usage, hotd0g SystemGroup route, no `-255` skip, Tweaks notice), wired into `codemagic.yaml` and `.github/workflows/build.yml`. Static checks, YAML, tree-sitter Swift parse, manifest and ZIP pass; no native Xcode/Codemagic build, XCTest, simulator or device runtime validation was possible locally, so the fallback route remains device-unverified. See UPDATE-v40.md.

---

# Current handoff: v39

Based on v38. Fixes the real Codemagic "Build for iOS Simulator" Objective-C failure in `TendiesMaker/Hotd0g/Hotd0gShim.m:2115` and `:2170`: `no member named 'overrideWifiSearching' in 'HDStatusBarOverrideData'`. Nugget's `HDStatusBarRawData` has a raw `wifiSearching : 1` field, but `HDStatusBarOverrideData` has no override bit for it. Removed the unsupported `wifiSearching` option from `hd_statusbar_apply_options` / `hd_statusbar_read_options` (`HG_NUM`/`HG_READ`), from `Hotd0gShim.h` comment, from `StatusBarSettings.options` (`StatusBarManager.swift`), and from the experimental toggles in `DraftToolsView.swift`. Raw field kept so the binary layout is unchanged. Static audit confirms all remaining 28 `HG_NUM`/`HG_READ` uses refer to real struct members. Version 2.8.3, build 39. Added `scripts/check-v39.py` (v38 checks + Hotd0g macro/struct consistency + no unsupported `wifiSearching` in API/UI), wired into `codemagic.yaml` and `.github/workflows/build.yml`. YAML, all static checks, tree-sitter Swift parse pass; no native Xcode/Codemagic build, XCTest or device/simulator runtime was possible locally. See UPDATE-v39.md.

---

# Current handoff: v38

Based on v37. Fixes the real Codemagic "Build for iOS Simulator" failure from the full Xcode log: `TendiesMaker/Views/DraftToolsView.swift:28` and `:40`, "passing non-escaping parameter 'log' to function expecting an '@escaping' closure". `StatusBarToolModel.runBackground` now declares `work: @escaping (@escaping (String) -> Void) throws -> StatusBarApplyResult`, so the forwarded `log` is escaping for `StatusBarManager.apply(_:onLog:)` / `restore(onLog:)`. No behavior/UI changes. Version 2.8.2, build 38. Added `scripts/check-v38.py` (v37 checks + version + runBackground escaping regression) and wired it in `codemagic.yaml` and `.github/workflows/build.yml`; `README.md` Cyrillic encoding restored. All v37 fixes preserved (XcodeGen 2.49.1 dependency schema, device-only dylib link/embed script, simulator bridge stubs and kexploit exclusions, restored headers, LaraBetaView/LaraVarCleanBridge fixes). Signature verified with standalone Swift `-typecheck -swift-version 5`; full native simulator/device build and tests still pending. See UPDATE-v38.md.

---

# Current handoff: v37

Based on user v36 archive. Fixes the Codemagic `Generate project and verify resources` failure: removed invalid dylib dependency objects (`path`/`copyFiles`/`embed`/`codeSign` are not accepted by XcodeGen 2.49.1 `Dependency`; only `target`, `framework`, `carthage`, `sdk`, `package`, `bundle` remain). `libxpf.dylib`/`libgrabkernel2.dylib` are device-only: linked through `OTHER_LDFLAGS[sdk=iphoneos*]` and copied/codesigned by a `postBuildScripts` phase only when `PLATFORM_NAME == iphoneos`; simulator `OTHER_LDFLAGS` is empty and `LD_RUNPATH_SEARCH_PATHS` contains `@executable_path/Frameworks`. `TendiesMaker/project.yml` duplicate removed; `scripts/build-v35-lara.sh` builds from repo root with `-sdk iphoneos ARCHS=arm64`. Simulator: all 18 kexploit `.m` basenames excluded via `EXCLUDED_SOURCE_FILE_NAMES[sdk=iphonesimulator*]`, kexploit bridging imports wrapped in `#if !TARGET_OS_SIMULATOR`, `LaraBridge.m` simulator branch supplies `pflara_*` unavailable stubs. Restored missing upstream headers (`kexploit/pe/vnode.h`, `xpaci.h`, 21 `lib/choma/*.h`); `LaraVarCleanBridge.m` now imports its own `LaraVarCleanBridge.h`; `LaraBetaView.swift` concurrency/switch fixed; `DraftToolScreen` and `forgeFeatureLifecycle()` made internal; sources exclude `LaraReference/**`, `lib/**`, `Resources/**`, markdown, `.gitignore`, bridging header and entitlements, with the four resource paths re-added explicitly. Added `scripts/check-v37.py` and wired it after `xcodegen generate` in Codemagic/GitHub Actions. Build 37, version 2.8.1. See UPDATE-v37.md. Static checks only; no local Xcode/XCTest/simulator/device validation.

---

# Current handoff: v28

Based on USER v27. Fix only WorseQueryEngine.supportNotice tuple arity: add true in five warning branches, retain supported false. All user app/system updates preserved. Original valid codemagic.yaml unchanged. Build 29/version 2.5.8. Full project archive. Read UPDATE-v28.md. Native build validation pending.

---

# Current handoff: v27

Based on user v26 archive. Custom Display now backs up the complete original `com.apple.iokit.IOMobileGraphicsFamily.plist` before the first write and `restoreOriginal` writes those bytes back (verifies read-back, clears CFPreferences keys and cfprefsd cache, restarts display stack); the backup is kept so restore can be repeated. Tweaks: `WorseQueryEngine.supportState` now returns supported on 27.0–27.2, partial on 26.x and 27.3, untested on other iOS versions instead of hard-blocking with “unsupported iOS”; Apply is no longer gated by version. Hardened GestaltCacheDataLocator bounds/alignment, added pre-write round-trip plist validation, fixed an XPC object leak in WorseQueryBridge.m, and allow Revert whenever a backup exists. Build 28/version 2.5.7. See UPDATE-v27.md. Native build/device crash reproduction not verified.

---

# Current handoff: v26

Visible Telegram credit links under app name: by tg @velykodnna and collaboration @recplaylive_official. Native iOS 26 glassEffect for bottom dock, material fallback on older iOS and opaque Reduce Transparency support. Only two visual source files changed; system code/compiler fixes preserved from v25. Build 27/version 2.5.6. Full source archive with codemagic.yaml. See UPDATE-v26.md. Xcode/device validation pending.

---

# Current handoff: v25

Based on NEW user C:/Users/admin/TendiesMaker-v23-source.zip, not old outputs v23. Preserves Animation Speed, new Status Bar hide toggles and updated Tweaks UI. MobileGestalt matches v24 fixes. Animation Speed formatting/validation hardened; 2 regressions added. Complete CI/source archive, build 26/version 2.5.5. Read UPDATE-v25.md. Native build/device validation pending.

---

# Current handoff: v23

Based on v22. Added the «Animation Speed» tool (Tools tab) with speed multipliers 0.5x, 1x (default), 2x, 3x, 4x, 5x. It writes `UIAnimationDragCoefficient = 1 / multiplier` to the user-domain `/private/var/mobile/Library/Preferences/com.apple.UIKit.plist` via hotd0g (Nugget/Cowabunga write the managed-domain `/var/Managed Preferences/mobile/com.apple.UIKit.plist`, which is outside hotd0g's allowed roots); it backs up the original plist, verifies read-back, flushes the cfprefsd cache and requests a SpringBoard respring. Choosing 1x restores the original file. Unverified risk: if a managed `com.apple.UIKit` override exists or iOS 27 no longer reads this key, animation speed will not change.

Status Bar (`StatusBarDraftView`) now also has three hide toggles: Wi-Fi (index 9), VPN (29) and Battery (12), implemented in `Hotd0gShim.m` (`hd_statusbar_set_item_hidden` / `hd_statusbar_is_item_hidden`, ported from Nugget) with declarative re-application from the saved original and manifest fields `hiddenWifi`, `hiddenVPN`, `hiddenBattery` (old manifests still decode). Build 25, version 2.5.4. Read UPDATE-v23.md. Native Xcode/Codemagic build and on-device checks pending.

---

# Current handoff: v22

Based on v21. Removed the manual «Загрузить MobileGestalt» card from Tweaks. Opening the tab still auto-loads the snapshot in the background; the toggle sections and «Применить» are visible immediately and become active as soon as preparation finishes. Only a compact «Подготовка твиков…» row or an error with «Повторить» is shown; there is no load button. The underlying mechanism is unchanged (MobileGestalt.plist via worse_query + App Group). Build 24, version 2.5.3. Read UPDATE-v22.md. Native Xcode/Codemagic build and on-device checks pending.

---

# Current handoff: v21

Based on user v20. Tweaks now has a dedicated «Ограничение заряда до 80%» card in Software: toggle enables MobileGestalt key `37NVydb//GP/GrhuTN+exg` (Charge Limit Menu) and shows the 3-step guide (Apply → full restart → Settings → Battery → Charging → Charging Limit → 80%). The percentage itself stays in iOS's protected power subsystem and cannot be written from the app; the card states this honestly. Existing toggle ID `charge_limit_menu` is reused for manifest compatibility. Build 23, version 2.5.2. Read UPDATE-v21.md. Native Xcode/Codemagic build and on-device checks pending.

---

# Current handoff: v20

Based on user v19. Canonical Codemagic YAML validates against official schema (original did too; exact reported invalid cause not reproduced). Direct ScrollView dock inset fixes bottom reachability. WallpaperTransitionView provides interactive continuous preview transitions, not new system CAML transitions. User tweaks/engines/models unchanged. Build 22; see UPDATE-v20.md. Native build/UI validation pending.

---

# Current handoff: v19

«Tweaks» tab added to Tools: MobileGestalt on/off toggles (Dynamic Island + subtype picker incl. iPhone Air 2736, Always-On Display, AOD Vibrancy, Camera Control and the rest of the WorkTweaks v10.0 catalog, Liquid Glass low-power mode, iPadOS Mode / Internal Features CacheData patches, ProductType/model/region spoofing), apply with backup + read-back verification + revert. Uses a port of worse_query (`TendiesMaker/WorseQuery/`) with App Group `group.com.tendiesmaker.app` declared in `TendiesMaker.entitlements`; iOS 27.0–27.2.x supported, iOS 27.3 attempted with warning. Build 21, version 2.5.0. Signed IPA must preserve App Groups entitlement — unsigned CI artifact cannot use Tweaks. Read UPDATE-v19.md. Native Xcode/Codemagic build and on-device checks pending, not verified.

---

# Current handoff: v18

Selected icon family 08 now implemented with native scalable Path/Canvas in ForgeActionIcon.swift and wired to ten wallpaper/passcode menu actions. Includes v17 blue creator badge. System behavior unchanged from v16. Build 20. Read UPDATE-v18.md. Native build/UI validation pending.

---

# Current handoff: v17

Blue creator badge on home hero: by tg @velykodnna. Icon family exploration is preview-only, waiting for user selection. All system behavior and existing icons unchanged from v16. Build 19. Read UPDATE-v17.md.

---

# Current handoff: v16

Based on user v15. Tool-only respring uses a retained UIWindow containing the existing unmodified RespringView. Therminal apply is connected too. No respring added to wallpaper/passcode/Editor; CustomDisplay path unchanged. Attempt bounded to 8 seconds; no verified-device success claim. Build 18; see UPDATE-v16.md. Native validation pending.

---

﻿# Current handoff: v15

Status Bar Apply writes carrier text to /private/var/mobile/Library/SpringBoard/statusBarOverrides; Therminal Apply toggles SBSuppressDynamicIslandCompletely in com.apple.springboard.plist. Both restart SpringBoard via hotd0g. Build 16, version 2.3.0. See UPDATE-v15.md.

---

# Current handoff: v14

Two presentation-only tools: Status Bar and Therminal. Apply buttons deliberately do nothing. Local draft settings only. All v13 system logic preserved. Build 15. See UPDATE-v14.md.

---

# Current handoff: v13

Based on USER v12 source. Read UPDATE-v13.md first. New native menu + Custom Display visual layer. Runtime resolution model/system code and tests preserved. Only DisplayPreset.catalog sort changed in backend file to fix the reported XCTest. Build 14, version 2.2.0, bundle ID unchanged, display name PocketForge. Xcode/device validation pending.

---

# Current handoff: v12

Custom Display now has the resolution editor (presets, manual width/height, aspect lock, apply/restore via hotd0g). Build 13, version 2.1.0. See UPDATE-v12.md. Native build/device validation pending; see the warning about black screen risk.

---

# Current handoff: v11

Selected icon concept 12 is connected via Assets.xcassets/AppIcon. Build 12. Name unchanged. See UPDATE-v11.md. Native build/device validation pending.

---

# Current handoff: v10

Custom Display is an empty native screen reached from the home menu. Build number 11. PocketForge is a proposed identity; the app name and bundled icon are not changed. See UPDATE-v10.md.

---

# Current handoff: v9

Read README.md and UPDATE-v9.md first. Build number 10. Native build/device validation is pending CI and an iPhone; local checks are syntax and resources only. Wallpaper hub, real descriptor import/export, managed poster registry, and home-menu background fix are in v9.

---

# Handoff v5

## Что это

TendiesMaker v5 (2.0.0, сборка 5) применяет пользовательскую тему к **настоящему
системному экрану код-пароля iPhone** на iOS 26–27 без джейлбрейка и TrollStore:

- PNG-кружки клавиш (с фото внутри) и подписи — в кэш `TelephonyUI` через sandbox
  escape **hotd0g** (порт движка и low-level shim из swiss-knife; hotd0g © Simon
  Münch / lostfnm, GPL-3.0-or-later; swiss-knife © werpon2k16, AGPL-3.0);
- обои — новый descriptor «Tendies Maker» в хранилище **PosterBoard**
  (`ParameterizedCA`, `.tendies`-формат swiss-knife / подход PosterLab, MIT ©
  gerdaroot);
- вкладка «Пасскод» — редактор фото (8 фильтров, цветокоррекция, зум, fit/fill,
  поворот 90°, отражение, 4 крутилки, жесты) и живой предпросмотр макета.

Собственная блокировка приложения из v4 удалена: она системный экран не меняла.

## Состояние кода

Новые/переработанные файлы:

- `TendiesMaker/Hotd0g/Hotd0gShim.h`, `Hotd0gShim.m` — shim hotd0g + добавленные
  примитивы `hd_mkdir`, `hd_write`, `hd_delete`, `hd_open_posterboard`.
- `TendiesMaker/TendiesMaker-Bridging-Header.h` — импортирует `Hotd0g/Hotd0gShim.h`.
- `TendiesMaker/Utils/Hotd0gEngine.swift` — порт движка: `withAccess`, `prepare`,
  `findContainer`, кэш грантов/контейнеров, маршруты PhotosFileProvider → bookmark → fid.
- `TendiesMaker/Models/PasscodeThemeSettings.swift` — `PasscodeKeypadLayout`,
  `PasscodePhotoFilter` (8), `PasscodePhotoFit`, `PasscodePhotoSettings`,
  `PasscodeTelephony`, `PasscodeBackupRecord`, `PasscodeThemeManifest`.
- `TendiesMaker/Utils/PasscodePhotoRenderer.swift` — Core Image (цвет/фильтры) +
  UIKit-геометрия, рендер обоев, 10 PNG-клавиш, `keypadCanvasSize`.
- `TendiesMaker/Utils/PasscodePosterBuilder.swift` — `.tendies`-дескриптор
  (`Wallpaper.plist`, `userInfo`, CAML `main.caml`/`index.xml`/`assetManifest.caml`,
  `assets/lock.png`/`home.png`, `NSKeyedArchiver`-plist'ы).
- `TendiesMaker/Utils/PasscodeWallpaperInstaller.swift` — поиск
  `PRBPosterExtensionDataStore/<версия>/Extensions/CollectionsPoster/descriptors`,
  установка папки UUID, проверка чтением, чистка кэша и открытие PosterBoard.
- `TendiesMaker/Utils/PasscodeThemeEngine.swift` — `@MainActor ObservableObject`,
  `runApply`/`runRestore` на фоновой очереди: рендер, поиск целей (общий grant
  на Caches → fallback по каталогам), бэкапы, запись, read-back, манифест;
  восстановление оригиналов, удаление созданных файлов (через доступ к
  родительскому каталогу), удаление обоев.
- `TendiesMaker/Views/PasscodeView.swift` — превью, фильтры, цвет, геометрия,
  применение/восстановление, прогресс, лог, сводка, ошибки, кредиты.
- `TendiesMakerTests/CoreTests.swift` — 19 XCTest (12 прежних + 7 новых v5).
- `project.yml` — 2.0.0 / 5, bridging header, `FileProvider.framework`, без
  `LocalAuthentication`; `README.md`, `NOTICE.md`, `UPDATE-v5.txt`, `LICENSE`
  (AGPL-3.0), `LICENSES/GPL-3.0.txt`.

Удалены: `Models/PasscodeLockStore.swift`, `Models/PasscodeLockController.swift`,
`Views/PasscodeLockScreen.swift`, `Utils/PasscodeRenderer.swift`.

## Исправление после первой сборки в Codemagic

Первая сборка симулятора упала на `PasscodePosterBuilder.swift`: внутри
`PasscodePosterBuilder` вложенный тип `File` из `PasscodePoster` не виден без
квалификации (`cannot find 'File' in scope`). Добавлен
`private typealias File = PasscodePoster.File`. После этого
`PasscodePosterBuilder.swift` (с заглушкой `CGSize`) проходит `swiftc -typecheck
-swift-version 5` (Swift 6.4.2) без ошибок.

## Что проверено

Статические проверки на Windows (`python verify_v5.py`,
`python scripts/check-resources.py`): синтаксис Swift через tree-sitter-swift
(0 ошибок), YAML, состав `project.yml`, отсутствие символов v4, наличие
`hd_*` и баланс скобок в `Hotd0gShim.m`, 19 тестовых методов.

Дополнительно после ошибки Codemagic: `swiftc -typecheck -swift-version 5`
(Swift 6.4.2, Linux, через Compiler Explorer) с заглушками `UIKit`/`Combine`/
`Hotd0gEngine`/`PasscodePhotoRenderer` — `PasscodeThemeSettings.swift`,
`PasscodePosterBuilder.swift`, `PasscodeWallpaperInstaller.swift` и
`PasscodeThemeEngine.swift` проходят без ошибок (2 предупреждения о `weak self`
в `@Sendable`-замыканиях, которые станут ошибками только в Swift 6 mode).
`PasscodeView.swift` и `PasscodePhotoRenderer.swift` требуют SwiftUI/UIKit и
через этот компилятор не проверялись.

Полной сборки Xcode, проверки SwiftUI-кода, линковки, запуска XCTest и
проверки на устройстве **не было**.

## Что не проверено и риски

- Сборка Xcode/Codemagic, SwiftUI/ObjC bridging, `@MainActor`-изоляция движка,
  компиляция `Hotd0gShim.m` под симулятор и устройство.
- Работа hotd0g на конкретной iOS 26/27 (версия и сборка неизвестны; на iOS
  27.2+ Apple может отклонять grant на `Library/Caches` — движок пробует
  каталоги TelephonyUI по отдельности и пишет ошибку в лог).
- Совместимость формата `.tendies`/PosterBoard с конкретной версией iOS.
- Маршрут PhotosFileProvider через «Быстрые команды»/Shortcuts на устройстве.
- Что системный экран код-пароля подхватит новые PNG (кэш должен существовать;
  заголовок, точки, SOS и «Отменить» рисует сама iOS).

## Следующие шаги

1. Запушить архив в GitHub, прогнать Codemagic `tendies-maker-unsigned`
   (Xcode latest). При ошибке сборки прислать лог Xcode (файл/строка/сообщение).
2. Добиться зелёных 19 XCTest в `scripts/test-ios.sh`.
3. На iPhone: открыть системный экран ввода кода один раз → выбрать фото →
   «Применить тему» → посмотреть лог → Настройки → Обои → выбрать «Tendies
   Maker» → проверить клавиши и обои → «Восстановить оригиналы».
4. При проблеме на устройстве прислать версию/сборку iOS и лог из приложения.

