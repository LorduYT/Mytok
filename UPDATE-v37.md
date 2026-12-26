# PocketForge v37 — исправление XcodeGen/Codemagic и сборки под iOS Simulator / устройство

Версия **2.8.1**, сборка **37**. Основа — присланный архив v36; бета-функции Lara, существующий русский интерфейс, ресурсы, тесты, `codemagic.yaml` и `.github/workflows/build.yml` сохранены. Настройки XcodeGen исправлены под схему `project.yml` версии 2.49.1.

## 1. Причина ошибки из Codemagic

В v36 в `dependencies` были записаны dylib-объекты вида:

```yaml
- path: TendiesMaker/lib/libxpf.dylib
  embed: true
  codeSign: true
  copyFiles:
    destination: Frameworks
```

XcodeGen 2.49.1 в `dependencies` принимает только `target`, `framework`, `carthage`, `sdk`, `package` и `bundle`. Ключей `path`, `copyFiles`, `embed`, `codeSign` там нет, поэтому `xcodegen generate` падал с `Unknown Target dependency` ещё до стадии сборки.

## 2. Что исправлено в `project.yml` и скриптах

- Удалены недопустимые dylib-зависимости. В `dependencies` остались только системные `sdk`-зависимости (`FileProvider.framework`, `Vision.framework`, `CoreML.framework`, `libz.tbd`) и зависимость тестов от приложения.
- `libxpf.dylib` и `libgrabkernel2.dylib` содержат только device-срезы (`arm64` и `arm64e`); симуляторных срезов в них нет. Поэтому:
  - для `iphoneos` добавлены `OTHER_LDFLAGS[sdk=iphoneos*]` с `-lxpf` и `-lgrabkernel2`, а также `LIBRARY_SEARCH_PATHS` на `TendiesMaker/lib`;
  - для `iphonesimulator` эти флаги пустые — симулятор ничего не линкует с device-библиотеками;
  - добавлен `postBuildScripts` «Embed Lara dylibs (device only)»: только при `PLATFORM_NAME == iphoneos` он копирует обе библиотеки в `${TARGET_BUILD_DIR}/${FRAMEWORKS_FOLDER_PATH}`, выставляет `chmod 755` и подписывает их `codesign` (ad-hoc `-`, если `EXPANDED_CODE_SIGN_IDENTITY` пуст). На симуляторе скрипт сразу завершается без действий;
  - `LD_RUNPATH_SEARCH_PATHS` содержит `@executable_path/Frameworks`, что закрывает `@rpath/libgrabkernel2.dylib`.
- Убран дублирующий `TendiesMaker/project.yml`: единственный источник настроек — `project.yml` в корне репозитория.
- `scripts/build-v35-lara.sh` теперь запускает XcodeGen из корня и собирает корневой `TendiesMaker.xcodeproj`; сборка устройства идёт с `-sdk iphoneos`, `ARCHS=arm64`, `CODE_SIGNING_ALLOWED=NO`, поиск `.app` не зависит от `head`/`pipefail`.
- Из автоматического обхода исходников приложения исключены `LaraReference/**`, `lib/**`, `Resources/**`, `**/*.md`, `FUNCTIONS-v34.md`, `.gitignore`, bridging header и entitlements. Раньше `LaraReference` (включая лишние Swift/ObjC-файлы Upstream), dylib и markdown могли попасть в компиляцию или Copy Bundle Resources. Ресурсы (`GhostReference.jpg`, папка `Devices`, `LaraVarCleanRules.json`, `Lara-LICENSE.txt`) подключаются явно; `Assets.xcassets` остаётся в цели.
- В `HEADER_SEARCH_PATHS` добавлены `TendiesMaker`, `headers`, `kexploit`, `kexploit/pe`, `kexploit/TaskRop`, `lib/choma`.

## 3. Исправления для стадии «Build for iOS Simulator»

- Все 18 kexploit-файлов `.m` (`darksword.m`, `decrypt.m`, `offsets.m`, `ota.m`, `persistence.m`, `screentime.m`, `utils.m`, `pe/apfs.m`, `pe/rc.m`, `pe/sbx.m`, `pe/vfs.m`, `pe/vnode.m`, `TaskRop/exc.m`, `TaskRop/findcachedataoff.m`, `TaskRop/pac.m`, `TaskRop/RemoteCall.m`, `TaskRop/thread.m`, `TaskRop/vm.m`) исключены из компиляции симулятора через `EXCLUDED_SOURCE_FILE_NAMES[sdk=iphonesimulator*]`. Они используют ядровые API и device-only библиотеки.
- `TendiesMaker-Bridging-Header.h` включает `<TargetConditionals.h>`; импорты kexploit-заголовков и declarations ядровых функций закрыты `#if !TARGET_OS_SIMULATOR`. `Utils/LaraBridge.h` остаётся доступен Swift в обеих конфигурациях.
- `Utils/LaraBridge.m` разделён на `#if TARGET_OS_SIMULATOR ... #else ... #endif`: для симулятора определены те же `pflara_*`, но они возвращают состояние «недоступно» и `NO`, не вызывая ядровой код; device-ветка сохранена.
- `Utils/LaraVarCleanBridge.m` больше не импортирует несуществующий `lara-Bridging-Header.h`; создан `Utils/LaraVarCleanBridge.h` с корректными объявлениями `VarCleanBridge`.
- Восстановлены отсутствовавшие в v36 заголовки upstream, без которых не собирались исходники kexploit: `TendiesMaker/kexploit/pe/vnode.h`, `TendiesMaker/kexploit/pe/xpaci.h` и 21 заголовок `TendiesMaker/lib/choma/*.h` (из Lara commit `879e3fa`).

## 4. Исправления компиляции Swift/ObjC

- `DraftToolScreen` в `Views/DraftToolsView.swift` и `forgeFeatureLifecycle()` в `Views/ReferenceHomeView.swift` сделаны internal: их используют новые `LaraBetaView.swift` и `TweaksView.swift` из других файлов, а `private` делал их недоступными.
- `LaraBetaModel.run` в `Views/LaraBetaView.swift`: убраны ошибки изоляции `@MainActor` — значение `allowUnsafe` считывается до перехода в фоновую очередь, `switch` получил ветку `default`, обновление UI выполняется в `Task { @MainActor in ... }`; `SystemBackgroundAssertion.finish()` вызывается в фоне.
- Проверены все локальные `#import "..."` / `#include "..."` в компилируемых `.m/.h`: недостающих нет.
- Добавлен `scripts/check-v37.py` (только стандартная библиотека Python) и подключён после `xcodegen generate` в `codemagic.yaml` и `.github/workflows/build.yml`. Он проверяет допустимые ключи зависимостей, device-only флаги/встраивание, исключения симулятора, guard'ы моста и (если проект уже сгенерирован) содержимое `project.pbxproj`.

## 5. Честные ограничения и что именно проверено

**Проверено локально (Windows, без Xcode/Swift/iOS SDK):**

- YAML `project.yml`, `codemagic.yaml`, `.github/workflows/build.yml` разбирается;
- `scripts/check-v37.py`, `check-resources.py`, `check-runtime-integrity.py`, `check-v34.py`, `test_gestalt_tree.py` — exit 0;
- синтаксис всех компилируемых Swift-файлов (tree-sitter-swift) — 0 ошибок; единственный найденный дефект синтаксиса находится в `TendiesMaker/LaraReference/lara/views/tweaks/FontPicker.swift`, но эта папка-референс полностью исключена из цели и не компилируется;
- состав файлов цели после исключений: 69 Swift, 22 `.m` (18 kexploit + Hotd0g + WorseQuery + LaraBridge + LaraVarCleanBridge), только нужные ресурсы; `LaraReference`, `lib`, `.dylib`, `.md` и `.gitignore` в неё не попадают;
- Mach-O разбор библиотек: обе — fat с device-срезами `arm64` (subtype 0) и `arm64e`-совместимым (subtype 2), `LC_BUILD_VERSION platform 2` (iOS), minos 15.0/14.0; экспортируются нужные `xpf_*`/`gXPF` и `grab_kernelcache*`; симуляторных срезов нет.

**НЕ проверялось:**

- `xcodegen generate` и `xcodebuild` на macOS не запускались; нативная компиляция, линковка, XCTest и запуск IPA на iPhone не выполнялись. Утверждать успешную сборку в Xcode/Codemagic или работу на устройстве по статическим проверкам нельзя;
- на реальном iOS 18 устройстве Lara не проверялась; запуск DarkSword и операции с ядром могут вызвать kernel panic/загрузочную петлю. Обязательны резервная копия и тестовое устройство;
- неподписанный IPA из Codemagic не содержит действующего профиля/App Groups: для `Tweaks` (worse_query) приложение нужно переподписать своим сертификатом с сохранением bundle ID `com.tendiesmaker.app` и entitlement `com.apple.security.application-groups` (или использовать подписанную сборку из Xcode с командой);
- как и в v35/v36, подключены только кнопки подготовки/запуска DarkSword/sandbox/VFS; остальные пункты каталога Lara в UI не имеют отдельных экранов.
