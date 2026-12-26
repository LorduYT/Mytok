# PocketForge v39 — исправление сборки iOS Simulator (Hotd0g / wifiSearching)

Версия **2.8.3**, сборка **39**. Основа — v38; исправлена ошибка Objective-C из реального лога Codemagic стадии **Build for iOS Simulator**.

## Ошибка

```
TendiesMaker/Hotd0g/Hotd0gShim.m:2115:30: error: no member named 'overrideWifiSearching' in 'HDStatusBarOverrideData'
TendiesMaker/Hotd0g/Hotd0gShim.m:2170:31: error: no member named 'overrideWifiSearching' in 'HDStatusBarOverrideData'
```

Строка 2115 — вызов `HG_NUM(@"wifiSearching", overrideWifiSearching, wifiSearching, 0, 1, unsigned int);` в `hd_statusbar_apply_options`.
Строка 2170 — вызов `HG_READ(@"wifiSearching", overrideWifiSearching, wifiSearching);` в `hd_statusbar_read_options`.

## Причина

Структуры `HDStatusBarRawData` и `HDStatusBarOverrideData` в `Hotd0gShim.m` повторяют бинарный layout Nugget (`status_setter_compiler.py`). В `HDStatusBarRawData` действительно есть сырое поле `wifiSearching : 1`, но в `HDStatusBarOverrideData` для него **нет** отдельного override-бита. Макросы `HG_NUM`/`HG_READ` раскрываются в `data.FLAG`, поэтому обращение к `data.overrideWifiSearching` не компилируется.

Добавлять новый бит в структуру нельзя: это изменило бы бинарный формат `statusBarOverrides` и сместило бы все последующие поля, включая `values` и `overrideLock`.

## Исправление

- `TendiesMaker/Hotd0g/Hotd0gShim.m`: удалены вызовы `HG_NUM`/`HG_READ` для `wifiSearching`; оставлен комментарий о причине. Сырое поле `unsigned int wifiSearching : 1;` в `HDStatusBarRawData` сохранено без изменений.
- `TendiesMaker/Hotd0g/Hotd0gShim.h`: `wifiSearching` убран из списка поддерживаемых ключей `hd_statusbar_apply_options` с пояснением.
- `TendiesMaker/Utils/StatusBarManager.swift`: удалены поле `wifiSearching`, его проверка в `isEmpty` и передача ключа в `options`.
- `TendiesMaker/Views/DraftToolsView.swift`: удалены переключатель «Поиск Wi-Fi», `@AppStorage`-ключ и ветка `wiring("wifi.searching")`.

Логика остальных полей Status Bar не менялась. Статический разбор подтвердил, что все оставшиеся 28 вызовов `HG_NUM`/`HG_READ` (14 + 14) обращаются только к существующим полям `HDStatusBarOverrideData` и `HDStatusBarRawData`.

## Прочее

- `MARKETING_VERSION` = `2.8.3`, `CURRENT_PROJECT_VERSION` = `39`.
- Добавлен `scripts/check-v39.py`: все проверки v38 + разбор структур Hotd0g, сверка каждого `HG_NUM`/`HG_READ` с полями, запрет `overrideWifiSearching` и `@"wifiSearching"` в ObjC-коде, запрет `wifiSearching` в Swift-API/UI, сохранение сырого поля в структуре.
- `codemagic.yaml` и `.github/workflows/build.yml` вызывают `python3 scripts/check-v39.py` после `xcodegen generate`.
- Все исправления v38 и v37 сохранены: escaping-сигнатура `runBackground`, `project.yml` под XcodeGen 2.49.1, device-only линковка/встраивание `libxpf.dylib`/`libgrabkernel2.dylib`, simulator-safe ветка `LaraBridge.m`, исключение 18 kexploit `.m` из симулятора, восстановленные заголовки, `LaraBetaView`/`LaraVarCleanBridge`.

## Проверка

Локально (Windows, без Xcode/Swift/ObjC-компилятора/iOS SDK) выполнены: разбор YAML (`codemagic.yaml`, `.github/workflows/build.yml`, `project.yml`), `check-v39.py`, `check-resources.py`, `check-runtime-integrity.py`, `check-v34.py`, `test_gestalt_tree.py`, синтаксический разбор всех 69 Swift-файлов через tree-sitter (0 ошибок), пересчёт `SOURCE_SHA256.json` и проверка ZIP (целостность и совпадение манифеста).

**Не выполнялось:** нативная сборка Xcode/Codemagic после этой правки, компиляция `Hotd0gShim.m` компилятором Apple Clang, XCTest и запуск на устройстве/симуляторе. Следующий шаг — загрузить содержимое архива в корень репозитория и повторить сборку в Codemagic; при новых ошибках нужен полный лог.
