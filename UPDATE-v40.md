# PocketForge v40 — работа Tweaks на iOS 27.0–27.2.1 через резервный доступ hotd0g

Версия **2.8.4**, сборка **40**. Основа — v39; исправлена ситуация, когда на iOS 27.0 (24A437) экран Tweaks не мог подготовить MobileGestalt из-за ошибки `containermanagerd не вернул контейнер App Group (код -5)`.

## Что происходит

В `TendiesMaker/WorseQuery/WorseQueryBridge.m` функция `wq_acquire` возвращает:

- `-1` — не найден контейнер App Group (`containerURLForSecurityApplicationGroupIdentifier` вернул `nil`);
- `-5` — запрос `container_query_get_single_result` не вернул результат;
- `-6` — не получен sandbox-токен или `sandbox_extension_consume` вернул отрицательный код.

Код `-5` из скриншота означает, что проверка App Group и установка временной ссылки `Caches` уже прошли, но `containermanagerd` не выдал результат по запросу с class `7`, part `3` и обоими наборами флагов. Поэтому без журнала устройства нельзя точно назвать причину отказа (подпись/права, особенность iOS 27.0 или поведение `containermanagerd`). Одна только переподпись IPA с App Groups не гарантирует устранение `-5`.

## Исправление

- `TendiesMaker/Utils/MobileGestaltManager.swift`: добавлен общий помощник `withSystemGroupAccess(onLog:body:)`. Сначала он пытается получить доступ через `WorseQueryEngine.withAccess`; при **любом** `WorseQueryError` (включая `-5`, `-6`, `-1` и `-255`) пишет причину в журнал и автоматически переходит на `Hotd0gEngine.withAccess(path: cachesDirectory, createDir: false, requireWritable: true)`. Через этот помощник теперь работают загрузка снимка MobileGestalt, применение твиков и откат к резервной копии.
- `TendiesMaker/Utils/Hotd0gEngine.swift`: корень `/private/var/containers/Shared/SystemGroup` добавлен в разрешённые пути (`isAllowed`), чтобы резервный маршрут мог проверить и получить доступ к `.../Library/Caches`.
- `TendiesMaker/Hotd0g/Hotd0gShim.m`: `hd_photos_grant` для путей внутри `/private/var/containers/Shared/SystemGroup` формирует обход из дерева PhotosFileProvider: `../../../../../../containers/Shared/SystemGroup` плюс нужный суффикс (шесть уровней `..` поднимают из глубины дерева провайдера к `/private/var`).
- `TendiesMaker/Views/TweaksView.swift`: предупреждение при недоступной App Group теперь сообщает, что включён резервный доступ hotd0g (PhotosFileProvider), а для основного маршрута желательно переподписать IPA с App Groups.

Резервный маршрут hotd0g не использует App Group и уже применяется в приложении для других системных путей через PhotosFileProvider/Shortcuts. Резервное копирование оригинала MobileGestalt, проверка сериализации plist, чтение после записи и откат из резервной копии сохранены без ослабления проверок.

## Версия и проверки

- `MARKETING_VERSION` = `2.8.4`, `CURRENT_PROJECT_VERSION` = `40`.
- Добавлен `scripts/check-v40.py`: все проверки v39 плюс контроль помощника `withSystemGroupAccess` в load/apply/revert, вызов `Hotd0gEngine.withAccess` с `requireWritable: true`, отсутствие пропуска fallback при `-255`, разрешение SystemGroup в `Hotd0gEngine`, маршрут `../../../../../../containers/Shared/SystemGroup` в `Hotd0gShim.m` и текст предупреждения в `TweaksView`.
- `codemagic.yaml` и `.github/workflows/build.yml` вызывают `python3 scripts/check-v40.py` после `xcodegen generate`.
- Все исправления v39–v37 сохранены: отсутствие неподдерживаемого `wifiSearching` в API/UI, соответствие `HG_NUM`/`HG_READ` структурам, escaping-сигнатура `runBackground`, корректный `project.yml` для XcodeGen 2.49.1, device-only линковка и встраивание `libxpf.dylib`/`libgrabkernel2.dylib`, simulator-safe `LaraBridge.m`, исключение kexploit-файлов из симулятора, восстановленные заголовки, исправления `LaraBetaView`/`LaraVarCleanBridge`.

## Проверка

Локально (Windows, без Xcode/Swift/Apple Clang/iOS SDK) выполнены: разбор YAML (`codemagic.yaml`, `.github/workflows/build.yml`, `project.yml`), `check-v40.py`, `check-resources.py`, `check-runtime-integrity.py`, `check-v34.py`, `test_gestalt_tree.py`, синтаксический разбор Swift-файлов через tree-sitter, пересчёт `SOURCE_SHA256.json` и проверка ZIP (целостность и совпадение манифеста).

**Не выполнялось:** нативная сборка Xcode/Codemagic, компиляция `Hotd0gShim.m` Apple Clang, XCTest, запуск на устройстве или симуляторе. Резервный маршрут hotd0g к SystemGroup на iOS 27.0–27.2.1 не проверен на реальном устройстве; если PhotosFileProvider на конкретной сборке тоже откажет, приложение покажет ошибку hotd0g, а для диагностики понадобится журнал устройства. Следующий шаг — загрузить содержимое архива в корень репозитория, пересобрать IPA и проверить Tweaks на iOS 27.0–27.2.1.
