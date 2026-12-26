# PocketForge v36 — поддержка iOS, функции и исправления сборки

## Поддержка iOS (от и до)

| Компонент | Диапазон | Примечание |
|---|---|---|
| Приложение PocketForge (обычные функции: статус-бар, обои, редактор, tweaks через hotd0g) | **iOS 17.0 – iOS 27.x** | Минимальная цель сборки: iOS 17.0. Заявлялась работа на iOS 18 и 26–27.x, но проверку на устройствах не проходили. |
| Твики через **worse_query** (вкладка Tweaks) | **iOS 26.0 – iOS 27.2.x** | Известно как работоспособное на 27.0–27.2.1 по версии; фактический результат зависит от подписи App Groups и сборки iOS. На iOS 18 не используется. |
| Твики через **hotd0g** (Status Bar, анимации, обои, разрешение, Dynamic Island) | **iOS 15 – iOS 27.3 (RC)** по заявлению движка | В этом проекте вынесены в интерфейс без жёсткой проверки версии; на iOS 18 их можно пробовать без DarkSword. |
| **Lara (бета)** | **Только iOS 18.0 – 18.7.1** (исключение: M5, iPhone18/A19 — не поддерживаются) | Каждый запуск проверяет major == 18; остальным возвращает ошибку. Требует DarkSword и совместимую таблицу оффсетов. |
| Lara на iOS 26 | не в этой сборке | Официальный Lara поддерживает только iOS 26.0–26.0.1, но код проверки здесь намеренно ограничен iOS 18. |

## Что добавлено в этой итерации (v36)

- 📦 `project.yml` перенесён в корень репозитория; в `TendiesMaker/project.yml` — `include: ../project.yml` для локального скрипта. Это исправляет `Missing project.yml in repository root`.
- 🧪 `scripts/build-v35-lara.sh` ищет библиотеки и собирает IPA через XcodeGen + xcodebuild.
- 🧰 Добавлены `LaraBetaView.swift` и `LaraFunctionCatalog.swift` — экран «Lara · бета (только iOS 18)».
- 🔌 Добавлен `LaraBridge.m/.h` — мост pflara_prepare / pflara_run_exploit / pflara_step / pflara_status.
- 📚 В `TendiesMaker/kexploit` и `TendiesMaker/lib` — исходники и dylibs Lara (`libxpf.dylib`, `libgrabkernel2.dylib`).
- 🎨 `LaraVarCleanBridge.m`, `LaraVarCleanRules.json` и лицензия Lara включены в ресурсы.
- 🛠 В `project.yml`: линковка `-lxpf`, `-lgrabkernel2`, пути поиска заголовков для kexploit, фреймворки Vision/CoreML/libz.

## Честные ограничения (важно)

- ❌ Это частичный перенос: **не весь функционал Lara** подключён к UI. На экране доступны только подготовка оффсетов, запуск DarkSword, sandbox и VFS; остальные функции Lara (SpringBoard Customizer, Font/Card overwrite, File Manager, OTA, Screen Time, App Decrypt, JIT и др.) есть в исходниках и каталоге, но без отдельных кнопок/экранов.
- ❌ Полноценная сборка Xcode и запуск на устройстве iOS 18 не выполнялись — Windows без Apple SDK. В Codemagic возможны дальнейшие ошибки компиляции/линковки.
- ⚠️ Операции Lara изменяют ядро: возможны kernel panic и загрузочная петля; делайте бэкап и проверяйте на тестовом устройстве.
- 🐞 Ошибка `missing argument for parameter 'compact'` из лога v30 в текущем v35 исправлена: оба вызова `LoopingVideo` передают `compact: false`. Если CI показывает её снова — он собирает старый архив.
