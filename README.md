# PocketForge / TendiesMaker v41 — Terminus (lara-f2) для iOS 27.0–27.2.1: шрифт, док >4 и сетка иконок

Версия **2.8.5**, сборка **41**. Основа — v40. Главное в v41 — три новые функции в разделе «Инструменты» → **«Terminus · iOS 27»** (бывший пункт «Lara · бета»):

- **Системный шрифт (VFS)** — Font Overwrite в стиле lara: выбор `.ttf`/`.otf`, перезапись `SFUI.ttf`, `SFUIItalic.ttf` или `SFUIMono.ttf` в `/System/Library/Fonts/Core/` через `vfs_overwritefile`. Перед первой заменой оригинал сохраняется в `Application Support/PocketForge/TerminusFontBackups`, доступно восстановление. Файл больше оригинала не принимается.
- **Иконки в доке (RemoteCall)** — `set_dock_icon_count` к SpringBoard: в UI от 4 до 10 иконок.
- **Сетка иконок (аналог «гравитации»)** — `patch_homescreen_grid` через RemoteCall: 2–8 колонок × 3–12 строк. Отдельной «гравитации иконок при тряске телефона» в lara/lara-f2 нет — это именно сетка, а не акселерометр.

Условия работы: iOS 27.0–27.2.1 (в 27.3 баг ANE исправлен), подписанный профиль ровно для пары «модель + сборка», включённый тумблер «Разрешить работу с ядром» и порядок «Подготовить → Запустить Terminus → Sandbox + VFS».

Бэкенд заменён со старого DarkSword на **lara-f2 (ANE F2 / Terminus)**: 47 файлов в `TendiesMaker/kexploit/`, `RemoteProfileUpdater.swift` (Ed25519 через CryptoKit), новые `LaraBridge.h/.m` (device-ветка вызывает `offsets_init`, `ds_run`, `sbx_escape`, `vfs_init`, `vfs_overwritefile`, `RemoteCall`, `set_dock_icon_count`, `patch_homescreen_grid`; simulator-ветка — заглушки), `IOKit.framework` и `libcompression.tbd`, ресурсы `OffsetsProfiles` и `.hwx`. Все 21 `kexploit/*.m` исключены из симулятора, `libxpf`/`libgrabkernel2` линкуются и встраиваются только для устройства.

Подписанные профили: в архив вложены **49** профилей, доступных на `lara-f2.pages.dev` на 2026-12-26 (~0,9 МБ). Порядок выбора в `offsets_profile.m`: проверенный кэш → встроенный профиль → отказ; и кэш, и встроенный файл проверяются подписью Ed25519. Для сборки `24A437` доступны только `iPhone12,1`, `iPad12,1`, `iPad12,2`; для остальных моделей на `24A437` профиля нет — приложение честно остановится.

Ошибка MobileGestalt/SystemGroup в Tweaks (`containermanagerd`, `-5`/`unreadable`) в v41 **не исправлялась**; код v40 в Tweaks сохранён без изменений и на устройстве по-прежнему не подтверждён.

Добавлен `scripts/check-v41.py` (проверки v37–v40 + контракты v41), подключён в `codemagic.yaml` и `.github/workflows/build.yml` вместо `check-v40.py`. Проверено статически: YAML, `check-v41.py`, `check-resources.py`, `check-runtime-integrity.py`, `check-v34.py`, `test_gestalt_tree.py`, tree-sitter Swift (71 файл, 0 ошибок), JSON, манифест и ZIP. Нативная сборка Xcode/Codemagic, XCTest и запуск на устройстве/симуляторе здесь не выполнялись; работа ANE F2, селекторы SpringBoard и VFS-шрифт на устройстве не проверены. Возможны kernel panic, чёрный экран или нечитаемый интерфейс.

Файл: `PocketForge-v41-source.zip`. Загрузи СОДЕРЖИМОЕ архива в корень репозитория с заменой файлов и пересобери. Подробности: `UPDATE-v41.md`.

---

# PocketForge / TendiesMaker v40 — резервный доступ к MobileGestalt через hotd0g (iOS 27.0–27.2.1)

На iOS 27.0 (24A437) при открытии Tweaks подготовка падала с ошибкой `containermanagerd не вернул контейнер App Group (код -5). Проверено оба набора флагов…`, поэтому твики нельзя было применить. Код `-5` возвращается в `wq_acquire`, когда `container_query_get_single_result` не дал результата. До этого проверка `containerURLForSecurityApplicationGroupIdentifier` уже прошла, а символическая ссылка `Caches` была установлена. Поэтому без журнала устройства нельзя утверждать, что причина только в подписи IPA, и одна лишь переподпись не гарантирует исправление.

Исправление: `MobileGestaltManager` теперь получает доступ к `.../Library/Caches` через общий помощник `withSystemGroupAccess`. Сначала он пробует `worse_query`; при любом отказе (`WorseQueryError`, включая `-5`, `-6`, `-1` и `-255`) автоматически переходит на уже встроенный движок `hotd0g` (PhotosFileProvider → маршрут Shortcuts), которому App Group не нужна. В `Hotd0gShim.m` добавлен обход из дерева PhotosFileProvider к `/private/var/containers/Shared/SystemGroup` (шесть уровней `..`), а в `Hotd0gEngine.swift` этот корень разрешён. Загрузка, применение и откат MobileGestalt используют новый помощник; при недоступной App Group экран Tweaks показывает предупреждение о включённом резервном доступе.

Версия **2.8.4**, сборка **40**. Все исправления v39–v37 сохранены: отсутствие неподдерживаемого `wifiSearching` в API/UI Hotd0g, сверка `HG_NUM`/`HG_READ` со структурами, escaping-сигнатура `runBackground`, корректный `project.yml` для XcodeGen 2.49.1, device-only линковка/встраивание `libxpf.dylib`/`libgrabkernel2.dylib`, simulator-safe заглушки `LaraBridge.m`, исключения kexploit для симулятора, восстановленные заголовки, исправления `LaraBetaView`/`LaraVarCleanBridge`.

Добавлен `scripts/check-v40.py` (проверки v39 + использование резервного помощника в load/apply/revert, маршрут hotd0g к SystemGroup, отсутствие пропуска fallback при `-255`, предупреждение в Tweaks), подключён в `codemagic.yaml` и `.github/workflows/build.yml`.

Проверено статически: YAML, `check-v40.py`, `check-resources.py`, `check-runtime-integrity.py`, `check-v34.py`, `test_gestalt_tree.py`, синтаксис Swift-файлов (tree-sitter), манифест и ZIP. Нативная сборка Xcode/Codemagic, XCTest и реальный запуск резервного маршрута на iOS 27.0–27.2.1 здесь не выполнялись — это остаётся проверить на устройстве.

Файл: `PocketForge-v40-source.zip`. Загрузи СОДЕРЖИМОЕ архива в корень репозитория с заменой файлов и пересобери. Подробности: `UPDATE-v40.md`.

---

# PocketForge / TendiesMaker v39 — исправление сборки iOS Simulator (Hotd0g / wifiSearching)

Исправлена ошибка компиляции Objective-C на стадии **Build for iOS Simulator**, полученная из реального лога Codemagic:

```
TendiesMaker/Hotd0g/Hotd0gShim.m:2115:30: error: no member named 'overrideWifiSearching' in 'HDStatusBarOverrideData'
TendiesMaker/Hotd0g/Hotd0gShim.m:2170:31: error: no member named 'overrideWifiSearching' in 'HDStatusBarOverrideData'
```

Причина: в бинарном layout `HDStatusBarOverrideData` (порт Nugget) есть только сырое поле `wifiSearching` внутри `HDStatusBarRawData`; отдельного override-бита для него нет. Макросы `HG_NUM` и `HG_READ` в `Hotd0gShim.m` обращались к несуществующему `data.overrideWifiSearching`.

Исправление: неподдерживаемое поле `wifiSearching` убрано из `hd_statusbar_apply_options`/`hd_statusbar_read_options`, комментария `Hotd0gShim.h`, настроек `StatusBarSettings` и экспериментального UI (`DraftToolsView`). Сырое поле `wifiSearching` в `HDStatusBarRawData` оставлено без изменений, чтобы не менять бинарный формат. Все оставшиеся вызовы `HG_NUM`/`HG_READ` (28 шт.) статически сверены с реальными полями структур.

Версия **2.8.3**, сборка **39**. Все исправления v38 и v37 сохранены: escaping-сигнатура `runBackground`, корректный `project.yml` для XcodeGen 2.49.1, device-only линковка/встраивание `libxpf.dylib`/`libgrabkernel2.dylib`, simulator-safe заглушки `LaraBridge.m`, исключения kexploit для симулятора, восстановленные заголовки, исправления `LaraBetaView`/`LaraVarCleanBridge`.

Добавлен `scripts/check-v39.py` (проверки v38 + регрессия соответствия полей Hotd0g и отсутствия `wifiSearching` в ObjC/Swift API), подключён в `codemagic.yaml` и `.github/workflows/build.yml`.

Проверено статически: YAML, `check-v39.py`, `check-resources.py`, `check-runtime-integrity.py`, `check-v34.py`, `test_gestalt_tree.py`, синтаксис всех 69 Swift-файлов (tree-sitter). Полная нативная сборка Xcode/Codemagic, XCTest и запуск на устройстве/симуляторе здесь по-прежнему не выполнялись.

Файл: `PocketForge-v39-source.zip`. Загрузи СОДЕРЖИМОЕ архива в корень репозитория с заменой файлов и пересобери. Подробности: `UPDATE-v39.md`.

---

---

# PocketForge / TendiesMaker v28 — полный проект

Исправлена ошибка компиляции WorseQueryEngine: во всех ветках supportNotice теперь есть третий элемент isWarning. Все функции пользовательского v27 сохранены. Версия 2.5.8, сборка 29. Подробности: UPDATE-v28.md.

В архив включён codemagic.yaml. Загрузи содержимое внешней папки TendiesMaker в корень репозитория с заменой файлов и повтори сборку. Конфигурация и синтаксис проверены; Xcode/XCTest локально не запускались.

---

# PocketForge / TendiesMaker v27 — полный проект

Custom Display: перед первой записью оригинальный `com.apple.iokit.IOMobileGraphicsFamily.plist` сохраняется целиком, а «Вернуть всё как было» записывает его обратно и сбрасывает кэш (раньше восстановление только удаляло файл и могло оставлять неверный размер). Tweaks: убрано преждевременное «Неподдерживаемая версия iOS» — на iOS 26 и нетестированных версиях приложение пробует применить твики и показывает точную ошибку; укреплён разбор CacheData и запись plist, чтобы снизить риск вылета при применении.

Прочее из v26 сохранено: Telegram-подписи, стеклянная нижняя панель, Animation Speed, Status Bar, обои, код-пароль, respring. Версия 2.5.7, сборка 28. Подробнее: UPDATE-v27.md.

Архив полный, с codemagic.yaml. Загрузи СОДЕРЖИМОЕ внешней папки TendiesMaker в корень репозитория с заменой файлов, затем собери IPA через прежний workflow.

Проверены синтаксис 67 Swift-файлов, YAML, ресурсы и целостность архива. Нативная компиляция, XCTest и проверка на iPhone здесь не выполнялись.
