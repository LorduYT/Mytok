# v19 — вкладка «Tweaks» (MobileGestalt) в «Инструментах»

В разделе «Инструменты» добавлена новая карточка **Tweaks** (`slider.horizontal.3`) с подписью «MobileGestalt: Dynamic Island, AOD, Internal и спуфинг». Она открывает полноэкранный `TweaksView` в стиле остальных инструментов PocketForge.

## Что умеет вкладка

- **Dynamic Island и дисплей**: `Dynamic Island: включить возможность`, `Always-On Display`, `AOD Vibrancy`, `Отключить параллакс обоев`.
- **Субтип устройства (Dynamic Island)**: выбор `ArtworkDeviceSubType` в `oPeik/9e8lQWMszEjbPzng`, в том числе **«Dynamic Island от iPhone Air (2736)»**, iPhone 14 Pro / Pro Max, 15 Pro Max, 16 Pro / Pro Max, iPhone Duo и «Отключить (0)». Рядом — своё имя устройства (`ArtworkDeviceProductDescription`).
- **Программные функции**: `Boot & Shutdown Chime`, `Charge Limit Menu`, `Apple Intelligence`, `Liquid Glass Low-Performance Mode` (трёхпозиционный выбор: как в системе / включить / отключить).
- **Аппаратные функции**: `iPhone 16 Camera Control Settings`, `Apple Pencil Settings`, `Action Button Settings`, `Collision SOS`, `Pulse Width Modulation`, `Tap to Wake`.
- **Экспериментальные**: `Security Research Device Mode`, `Allow iPad Apps`, `Stage Manager Support`, `Apple Internal Install`, `Internal Storage View`, `Disable Region Restrictions`, `Enable iPadOS Mode` (CacheExtra + CacheData) и `Internal Features` (CacheData: Eqrs / Oji6 / LBJf). Опасные переключатели помечены «РИСК» и требуют отдельного подтверждения.
- **Спуфинг модели и региона**: список `ProductType` (iPhone 15 Pro … iPhone 18 Pro / Pro Max / Duo, iPad Pro 11-inch M4 / 4th Gen), ручной номер модели (`zHeENZu+wbg7PUprwNwBWg`) и суффикс региона (`97JDvERpVwO+GHtthIh7hA`).
- **Применить / Откатить**: перед первой записью оригинальный `com.apple.MobileGestalt.plist` сохраняется в `Application Support/TendiesTools/MobileGestalt/Original-MobileGestalt.plist`, рядом пишется `manifest.json`. После записи файл проверяется чтением; кнопка «Откатить» возвращает оригинал из резервной копии. По умолчанию используется in-place запись в тот же inode (переключатель «Persist after reboot»), при ошибке — атомарная замена с откатом.
- **Журнал операции** и понятные русские ошибки (нет App Group, нет доступа worse_query, не найден ключ CacheData, неожиданное значение слота и т. п.).

## Как это работает

Доступ к `/private/var/containers/Shared/SystemGroup/systemgroup.com.apple.mobilegestaltcache/Library/Caches/com.apple.MobileGestalt.plist` даёт `worse_query` (ForceQuit OS, GPL-3.0): в `TendiesMaker/WorseQuery/WorseQueryBridge.{h,m}` портирован upstream-код, создающий символическую ссылку `Library/Caches` в контейнере App Group и получающий sandbox-extension через `containermanagerd`. Для этого в `TendiesMaker/TendiesMaker.entitlements` добавлено право `com.apple.security.application-groups` с группой `group.com.tendiesmaker.app`; `project.yml` подключает этот файл через `CODE_SIGN_ENTITLEMENTS`.

Ключи CacheExtra и значения взяты из открытых исходников mond (rooootdev, AGPL-3.0), Nugget (leminlimez, GPL-3.0) и строк бинарника WorkTweaks v10.0. Смещения значений в бинарном `CacheData` ищутся так же, как в mond: строка ключа в `__TEXT,__cstring` `libMobileGestalt.dylib`, затем указатель на неё в `__AUTH_CONST/__DATA_CONST,__const` (сравнение с PAC-маской на arm64e), номер слота читается по смещению `0x9a`, итоговое смещение — `slot << 3`.

## Поддержка iOS

- **iOS 27.0–27.2.x** — поддерживаемый диапазон `worse_query`.
- **iOS 27.3** — разрешено попробовать с предупреждением: WorkTweaks v10.0 поддерживает 27.3 beta 1, но начиная с 27.3 beta 2 Apple могла закрыть уязвимость; при отказе `containermanagerd`/ядра изменения не применятся.
- Другие версии iOS — вкладка блокирует загрузку и запись с сообщением о неподдерживаемой версии.

## Важно про подпись

Артефакт CI (`TendiesMaker-unsigned.ipa`, сборка `CODE_SIGNING_ALLOWED=NO`) не содержит прав подписи, поэтому App Group в нём недоступна и `worse_query` вернёт ошибку. Для работы Tweaks IPA нужно подписать профилем с включённым App Groups для `group.com.tendiesmaker.app` (или собрать в Xcode с командой разработки и переопределить `CODE_SIGNING_ALLOWED=YES CODE_SIGNING_REQUIRED=YES`), сохранив entitlement `com.apple.security.application-groups`. Без этого остальные функции приложения продолжат работать, а вкладка Tweaks покажет предупреждение «Нет доступа к App Group».

## Риски и ограничения

- Изменяется системный кэш MobileGestalt; возможны сломанные функции, Recovery Mode и бутлуп. Полный эффект большинства ключей появляется только после полной перезагрузки iPhone, respring недостаточен.
- Если после применения что-то пошло не так — сначала «Откатить», и только потом перезагружать.
- `Siri AI Cache Patch` (ручная правка одного символа в CacheData на строке ~104) намеренно не автоматизирован: в интерфейсе есть пошаговая инструкция для Apple Intelligence, но сам патч остаётся ручным (Filza), как и в WorkTweaks.
- `Lock Screen Footnote` также не является твиком MobileGestalt и не добавлен.
- Спуфинг `ProductType` может сломать Face ID; после включения Apple Intelligence спуфинг на iPhone 17 Pro не отключайте.
- `iPadOS Mode` и `Internal Features` требуют валидных смещений CacheData и ожидаемых исходных значений слотов (иначе запись отменяется до изменения файла).

## Изменённые и новые файлы

- `TendiesMaker/WorseQuery/WorseQueryBridge.h`, `WorseQueryBridge.m` — порт worse_query.
- `TendiesMaker/TendiesMaker.entitlements` — App Groups.
- `TendiesMaker/TendiesMaker-Bridging-Header.h` — импорт моста.
- `TendiesMaker/Utils/WorseQueryEngine.swift` — обёртка доступа и проверка версии iOS.
- `TendiesMaker/Models/MobileGestaltCatalog.swift` — каталог переключателей, субтипов и моделей.
- `TendiesMaker/Utils/MobileGestaltManager.swift` — загрузка/бэкап/применение/проверка/откат.
- `TendiesMaker/Views/TweaksView.swift` — модель и русский интерфейс вкладки.
- `TendiesMaker/Views/ReferenceHomeView.swift` — карточка Tweaks и маршрут.
- `project.yml` — версия 2.5.0, сборка 21, entitlements и исключение файла из ресурсов.
- `README.md`, `HANDOFF.md`, `NOTICE.md`, `UPDATE-v19.md`.

## Проверка

Локально проверены: синтаксис всех Swift-файлов (tree-sitter-swift), синтаксис `TendiesMaker.entitlements` (plistlib), `scripts/check-resources.py`, согласованность имён моста и вызовов. Xcode/XCTest, Codemagic-сборка и проверка на реальном iPhone с iOS 27 недоступны в этой среде и **не выполнялись**; успешность сборки и работы на устройстве не заявляется.
