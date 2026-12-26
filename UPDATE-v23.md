# v23 — Animation Speed и скрытие значков Status Bar

Основа — v22. Все изменения v20–v22 сохранены: Codemagic, прокрутка «Инструментов», переходы Tendies Maker, карточка «Ограничение заряда до 80%», Tweaks без ручной загрузки MobileGestalt, системные менеджеры. Версия 2.5.4, сборка 25.

## Что нового

### 1. Инструмент «Animation Speed» (вкладка «Инструменты»)

- Новая карточка **Animation Speed** с выбором множителя скорости анимаций открытия и закрытия приложений: **0.5x, 1x (стандарт), 2x, 3x, 4x, 5x**.
- Механизм: ключ `UIAnimationDragCoefficient` в пользовательском plist домена `com.apple.UIKit` — `/private/var/mobile/Library/Preferences/com.apple.UIKit.plist`. Коэффициент обратен множителю скорости: `1 / множитель` (2x → 0.5, 3x → 0.3333…, 0.5x → 2.0).
- Оригинальный `com.apple.UIKit.plist` сохраняется в контейнере приложения при первом применении; перед записью и после неё выполняется проверка чтением. Затем сбрасывается кэш `cfprefsd` и запрашивается respring SpringBoard.
- Выбор **1x** или возврат восстанавливает оригинальный файл (или удаляет созданный) и перезапускает SpringBoard.
- В интерфейсе показывается текущая применённая скорость, если она отличается от выбранной.

**Важное ограничение механизма.** Nugget и Cowabunga Lite записывают `UIAnimationDragCoefficient` в `/var/Managed Preferences/mobile/com.apple.UIKit.plist` (managed-домен). Этот каталог находится вне разрешённых hotd0g путей (`/private/var/mobile/{Containers,Media,Library}`), поэтому TendiesMaker пишет пользовательскую копию домена в `Library/Preferences`. Если на конкретной сборке iOS 27 managed-переопределение для `com.apple.UIKit` уже существует или UIKit перестал читать этот ключ, скорость анимаций не изменится. Это не проверено на устройстве.

### 2. Status Bar: скрытие значков Wi-Fi, VPN и батареи

- В существующем инструменте **Status Bar** (`StatusBarDraftView`) добавлены три переключателя: **«Скрыть значок Wi-Fi»**, **«Скрыть значок VPN»**, **«Скрыть иконку батареи»**.
- Используются индексы `StatusBarItem` из Nugget: Wi-Fi — 9 (`CellularDataNetworkStatusBarItem`), батарея — 12 (`MainBatteryStatusBarItem`), VPN — 29 (`VPNStatusBarItem`). Скрытие: `overrideItemIsEnabled[index] = 1` и `values.itemIsEnabled[index] = 0`; показ: `overrideItemIsEnabled[index] = 0`.
- В `Hotd0gShim.h/.m` добавлены `hd_statusbar_set_item_hidden` и `hd_statusbar_is_item_hidden` (порт логики Nugget `status_bar_tweak.py`, GPL-3.0).
- Применение стало декларативным: каждое применение собирается из сохранённого оригинала, поэтому снятие любого переключателя убирает только его изменение. Название оператора и скрытие значков можно комбинировать. Если все переключатели выключены, «Применить» возвращает оригинальный `statusBarOverrides`.
- Манифест `TendiesTools/StatusBar/manifest.json` дополнен полями `hiddenWifi`, `hiddenVPN`, `hiddenBattery`; старые манифесты читаются (недостающие поля считаются `false`).
- После записи проверяется чтением и текст оператора, и все три флага скрытия; затем запрашивается respring.

## Изменённые и новые файлы

- `TendiesMaker/Utils/AnimationSpeedManager.swift` — новый менеджер скорости анимаций.
- `TendiesMaker/Utils/StatusBarManager.swift` — комбинированное применение, скрытие значков, обратная совместимость манифеста.
- `TendiesMaker/Hotd0g/Hotd0gShim.h`, `TendiesMaker/Hotd0g/Hotd0gShim.m` — C-хелперы скрытия пунктов Status Bar.
- `TendiesMaker/Views/DraftToolsView.swift` — модель и экран `AnimationSpeedDraftView`, три переключателя в `StatusBarDraftView`.
- `TendiesMaker/Views/ReferenceHomeView.swift` — маршрут и карточка `AnimationSpeed` в «Инструментах».
- `TendiesMakerTests/CoreTests.swift` — тесты индексов Status Bar и расчёта коэффициента/подписей скорости.
- `project.yml` — версия 2.5.4, сборка 25.
- `README.md`, `HANDOFF.md`, `NOTICE.md`, `SOURCE_SHA256.json`, новый `UPDATE-v23.md`.

## Проверка

Локально проверены синтаксис Swift-файлов (tree-sitter-swift), `scripts/check-resources.py`, YAML `project.yml` и `codemagic.yaml`, баланс скобок и наличие новых функций в `Hotd0gShim.m`, целостность ZIP и манифест SHA-256. Xcode, XCTest, Codemagic-сборка и проверка на реальном iPhone не запускались; успешность сборки, работу скрытия значков и изменения скорости анимаций на устройстве не заявляю.
