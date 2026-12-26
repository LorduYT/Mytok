# PocketForge v41 — Terminus (lara-f2) для iOS 27.0–27.2.1: шрифт, док >4 и сетка иконок

Версия **2.8.5**, сборка **41**. Основа — v40. Задача v41 — новые функции, а не доработка MobileGestalt/Tweaks: ошибка `containermanagerd`/SystemGroup в Tweaks **не исправлялась** и на устройстве по-прежнему не подтверждена.

## Что нового

В разделе «Инструменты» пункт «Lara · бета» заменён на **«Terminus · iOS 27»** (подзаголовок: «Шрифт, док >4 и сетка иконок: ANE kernel R/W, iOS 27.0–27.2.1»). Экран работает только на iOS 27.0–27.2.1 и только при наличии подписанного профиля ровно для пары «модель + сборка».

Порядок работы: включить «Разрешить работу с ядром» → при необходимости «Обновить подписанный профиль» → «Подготовить» → «Запустить Terminus» → «Sandbox + VFS» → применять функции.

Три новые функции:

1. **Системный шрифт (VFS)** — аналог Font Overwrite из lara. Выбор `.ttf`/`.otf`, запись через `vfs_overwritefile` в один из фиксированных путей:
   - `/System/Library/Fonts/Core/SFUI.ttf`;
   - `/System/Library/Fonts/Core/SFUIItalic.ttf`;
   - `/System/Library/Fonts/Core/SFUIMono.ttf`.
   Перед первой заменой оригинал читается через VFS и сохраняется в `Application Support/PocketForge/TerminusFontBackups/SFUI.ttf.orig` (и аналогично для двух других). Новый файл не может быть больше оригинала — VFS-перезапись не увеличивает файл. Кнопка «Восстановить» возвращает оригинал из резервной копии. После применения нужен respring или перезагрузка.
2. **Иконки в доке (RemoteCall)** — `set_dock_icon_count` через `RemoteCall` к SpringBoard (`SBIconController → iconManager/dockListView → gridSize` и `numberOfPortraitColumns`). В UI доступно 4–10 иконок (в мосте ограничение 4–50).
3. **Сетка иконок (аналог «гравитации»)** — `patch_homescreen_grid` через `RemoteCall`: колонки 2–8, строки 3–12, меняет `layoutConfiguration` и `gridSize` страниц и дока. **Отдельной функции «гравитация иконок при тряске телефона» в lara/lara-f2 нет** — это не акселерометр и не встряхивание; UI и каталог прямо называют функцию аналогом сетки.

## Бэкенд

- `TendiesMaker/kexploit/` заменён на `lara-f2` (ANE F2 / Terminus): `krw_bridge`, `libkrw`, `offsets`, `offsets_profile`, `offsets_pubkey`, `rctest`, `TaskRop/RemoteCall`, `pe/sbx`, `pe/vfs`, `pe/rc`, `pe/apfs`, `pe/vnode` и остальные файлы (47 файлов, 21 `.m`). `darksword.h`/`darksword.m` удалены.
- Новые заголовки/библиотеки уже совпадали с `lara-f2`: `TendiesMaker/headers/{xpf,libgrabkernel2,fileport,IconServices}.h`, `lib/libxpf.dylib`, `lib/libgrabkernel2.dylib`, `lib/choma/*`.
- `project.yml`: добавлены `IOKit.framework`, `libcompression.tbd`, ресурсы `TendiesMaker/Resources/OffsetsProfiles` (folder), `f2leak_tpl.hwx`, `leak23.hwx`; все 21 `kexploit/*.m` исключены из симулятора; `libxpf`/`libgrabkernel2` по-прежнему линкуются и встраиваются только для `iphoneos`.
- `TendiesMaker-Bridging-Header.h` импортирует `krw_bridge.h`, `offsets_profile.h`, `utils.h`, `pe/*`, `TaskRop/RemoteCall.h` только вне симулятора.
- `Utils/LaraBridge.h/.m` переписаны. Device-ветка вызывает `offsets_init()` + `init_offsets()`, `ds_run()`, `sbx_escape()`, `vfs_init()`, `vfs_read()`, `vfs_overwritefile()`, `RemoteCall` к SpringBoard, `set_dock_icon_count()`, `patch_homescreen_grid()`. Simulator-ветка содержит заглушки всех `pflara_*`/`pfterm_*` и не тянет iOS-only код. `RemoteCall` освобождается при остановке и при повторном запуске.
- `Utils/RemoteProfileUpdater.swift` — апстримный загрузчик/кэш подписанных профилей `https://lara-f2.pages.dev/v1/profile/<machine>/<build>.json` с проверкой Ed25519 (`CryptoKit`, `@_cdecl("lara_swift_ed25519_verify")`), ETag и атомарной записью в `Library/Caches/offsets_profiles`; для симулятора — заглушка.

## Подписанные профили

- `kexploit/offsets_profile.m`: к встроенному fallback добавлен поиск `OffsetsProfiles/<machine>-<build>.signed.json` в main bundle. Порядок выбора: проверенный кэш → встроенный профиль → отказ. И кэш, и встроенный файл проверяются одной и той же подписью Ed25519 встроенным ключом `offsets_pubkey.h`; неподписанные/битые/чужие профили отклоняются. В статусе источник отображается как `cached-signed` или `bundled-signed`.
- В архив вложены **49** подписанных профилей, доступных в `https://lara-f2.pages.dev/v1/index.json` на 2026-12-26 (около 0,9 МБ). Для сборки `24A437` доступны только `iPhone12,1`, `iPad12,1`, `iPad12,2`; для `iPhone17,5`/`iPhone18,x` и большинства других моделей на `24A437` профиля нет, и приложение честно остановится с сообщением «Нет подписанного профиля…». Для других сборок из списка профиль может найтись.
- Профили — данные, подписанные ключом lara-f2; подлинность на устройстве проверяет Ed25519-код. В офлайн-окружении здесь подписи не проверялись, проверены только имена/JSON/наличие полей.

## Проверки и ограничения

- `scripts/check-v41.py` (проверки v37–v40 + новые контракты v41: зависимости/ресурсы/исключения симулятора, устройство моста, вызовы VFS/SBX/RemoteCall, встроенные профили и порядок «кэш → bundle», Ed25519-загрузчик, UI и честные подписи, отсутствие DarkSword). Подключён в `codemagic.yaml` и `.github/workflows/build.yml` вместо `check-v40.py`.
- Версия `MARKETING_VERSION = 2.8.5`, `CURRENT_PROJECT_VERSION = 41`.
- Локально (Windows, без Xcode/Swift/Apple Clang/iOS SDK/устройства) выполнены: YAML, `check-v41.py`, `check-resources.py`, `check-runtime-integrity.py`, `check-v34.py`, `test_gestalt_tree.py`, tree-sitter Swift (71 файл, 0 ошибок), JSON, манифест и ZIP.
- **Не выполнялось:** нативная сборка Xcode/Codemagic, компиляция ObjC/Swift Apple Clang, XCTest, запуск на устройстве или симуляторе. Не проверены на устройстве: работа ANE F2 на конкретной сборке, выбор селекторов SpringBoard на iOS 27.0–27.2.1 для дока и сетки, чтение/запись шрифтов через VFS и восстановление, поведение после respring. Возможны kernel panic, чёрный экран или нечитаемый интерфейс при неудачном шрифте/сетке.
- `TendiesMaker/Utils/LaraFunctionCatalog.swift` остаётся справочным каталогом (в v41 интерактивно доступны только три функции выше). Старые функции iOS 18/DarkSword в новом экране не подключены.
- `NOTICE.md` дополнен строкой о lara-f2 (AGPL-3.0, `Ping-2o/lara-f2`).

## Файл

`PocketForge-v41-source.zip` — содержимое в корне репозитория. Загрузи с заменой файлов, пересобери через Codemagic/GitHub Actions и проверь на устройстве; при ошибке сборки нужен лог Xcode (файл/строка/сообщение), при ошибке на устройстве — модель, сборка iOS и журнал из приложения.
