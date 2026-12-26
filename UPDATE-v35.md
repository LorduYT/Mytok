# PocketForge v2.8.0 (build 36) — Lara beta, iOS 18

## ⚠️ Шаг начат, но НЕ завершён: это частичная интеграция, а не весь функционал Lara

Основа — v34 (Status Bar v2, hotd0g, worse_query). Поверх добавлен репозиторий Lara (rooootdev/lara, commit 879e3fa) и подключен экран **Lara · бета (только iOS 18)** в «Инструменты».

### Что добавлено в коде

| Файл | Назначение |
|---|---|
| `TendiesMaker/Views/LaraBetaView.swift` | Экран бета-функций: подготовка оффсетов, запуск DarkSword, расширение sandbox/VFS, список функций Lara |
| `TendiesMaker/Utils/LaraFunctionCatalog.swift` | Каталог 27 пунктов функций Lara для отображения |
| `TendiesMaker/Utils/LaraBridge.m/.h` | Objective-C мост pflara_*: проверка iOS 18 / MIE, init_offsets, ds_run, sbx_escape, vfs_init |
| `TendiesMaker/kexploit/**` | Исходники ядровой эксплуатации Lara (darksword, offsets, utils, TaskRop, pe, decrypt, ota, screentime, persistence) |
| `TendiesMaker/lib/libxpf.dylib`, `libgrabkernel2.dylib` | Готовые библиотеки Lara; подключены в `project.yml` как embed в Frameworks |
| `TendiesMaker/Resources/LaraVarCleanRules.json` | Правила VarClean |
| `TendiesMaker/Utils/LaraVarCleanBridge.m` | Мост VarClean, скопирован из Lara |
| `scripts/build-v35-lara.sh` | Скрипт сборки на macOS |

### Что реально работает через кнопки
- «Подготовить» — `init_offsets()` (таблица смещений; на iOS 18 коды сборок без готовой таблицы могут не совпасть).
- «Запустить DarkSword» — `ds_run()`.
- «Расширить sandbox» — `sbx_escape(ds_get_our_proc())`.
- «Виртуальная ФС» — `vfs_init()`.
- Список функций Lara отображается на экране, но **кнопок для каждой из 27 функций пока нет** — это следующий слой работы, требующий сборки на macOS и проверки на реальном устройстве iOS 18.

### Что НЕ добавлено (честно)
- Отдельные экраны Lara: SpringBoard Customizer, Font Overwrite, Card Overwrite, File Manager, OTA, Screen Time, 3 App Bypass, App Decrypt, JIT Enabler, Passcode Theme, SystemColor, Whitelist, Hidden Icons, Widgets — есть исходники в `LaraReference/`, но в UI PocketForge они не включены.
- Публичные Swift-классы Lara (`laramgr`, `CloudManager`, PartyUI) не скомпилированы: их зависимости (PartyUI, Notification, SwiftGen, зависимые наборы) инициализацией не проверены.
- Полный функционал Lara не «подтверждён»: без Xcode-сборки и устройства нельзя утверждать, что все функции работают.

### Три прохода проверки (статически, на Windows)
1. Аудит добавленных файлов: баланс скобок, UTF-8/BOM, фактические вызовы.
2. Сверка рёбер: ID/строки действий совпадают с ветвями модели, все pflara_* имеют объявление и определение, таблицы референса целы.
3. Починка найденных дефектов: неоднозначные касты `as NSDictionary? as? [String: Any]` заменены на `flatMap`; восстановлена кодировка русских строк `project.yml`; убраны ошибки в проектных настройках (содержимое блока зависимостей/флагов линковки).
4. Финальный сводный прогон статических проверок: `check-resources.py`, `check-runtime-integrity.py`, `check-v34.py`, `test_gestalt_tree.py` — exit 0, YAML — ok, библиотеки на месте.

### Ограничения
- Нет Apple SDK (Windows): Swift/Clang — нет компиляции, сборки, запуска XCTest, проверки слинкованных dylibs на arm64/arm64e.
- Не проверено на iPhone iOS 18; операции с ядром могут привести к panic/циклу загрузки. Обязательно бэкап.
- В `project.yml` пути поиска заголовков для kexploit добавлены (`headers`, `kexploit`, `kexploit/pe`, `kexploit/TaskRop`).
- Собранный IPA возможен только на macOS через XcodeGen/CI; в Codemagic `project.yml` и `.github` обновлены.

### Исправление `Check repository layout` (Codemagic)
Ошибка `Missing project.yml in repository root` возникала потому, что
`project.yml` был только внутри `TendiesMaker/`. Он перенесён в **корень**
репозитория и теперь единственный источник настроек. В `TendiesMaker/project.yml`
оставлена обёртка `include: [../project.yml]` для локального `scripts/build-v35-lara.sh`.
Поднимите в репозиторий содержимое ЭТОЙ папки (где лежат `codemagic.yaml`, `project.yml`,
`TendiesMaker/` и `scripts/`), а не вложенную `TendiesMaker/`.
