# PocketForge v38 — исправление сборки iOS Simulator (escaping onLog)

Версия **2.8.2**, сборка **38**. Основа — v37; исправлена ошибка из реального лога Codemagic стадии **Build for iOS Simulator**.

## Ошибка

```
TendiesMaker/Views/DraftToolsView.swift:28:64: error: passing non-escaping parameter 'log' to function expecting an '@escaping' closure
TendiesMaker/Views/DraftToolsView.swift:40:56: error: passing non-escaping parameter 'log' to function expecting an '@escaping' closure
```

## Причина

`StatusBarToolModel.runBackground` был объявлен как:

```swift
private func runBackground(reconnect: Bool, work: @escaping ((String) -> Void) throws -> StatusBarApplyResult)
```

Параметр замыкания `log` типа `(String) -> Void` внутри `work` по умолчанию **non-escaping**. В `apply(settings:)` и `restore()` этот `log` передавался в:

- `StatusBarManager.shared.apply(settings, onLog: log)`
- `StatusBarManager.shared.restore(onLog: log)`

где `onLog` объявлен как `@escaping (String) -> Void`. Swift (Xcode 27.2, `-swift-version 5`) запрещает передавать non-escaping параметр в `@escaping`-позицию.

## Исправление

В `TendiesMaker/Views/DraftToolsView.swift` сигнатура изменена на:

```swift
private func runBackground(reconnect: Bool, work: @escaping (@escaping (String) -> Void) throws -> StatusBarApplyResult)
```

Теперь `log` в замыкании `work` — escaping, и обе передачи в `StatusBarManager` корректны. Логика, очереди, UI и поведение Status Bar не изменены. Сигнатура отдельно проверена компилятором Swift (`-typecheck -swift-version 5`): exit 0.

## Прочее

- `MARKETING_VERSION` = `2.8.2`, `CURRENT_PROJECT_VERSION` = `38`.
- Добавлен `scripts/check-v38.py`: все проверки v37 + проверка версии/сборки и регрессия на escaping-сигнатуру `runBackground`.
- `codemagic.yaml` и `.github/workflows/build.yml` вызывают `python3 scripts/check-v38.py` после `xcodegen generate`.
- Все исправления v37 сохранены: корректный `project.yml` для XcodeGen 2.49.1, device-only линковка/встраивание dylib, simulator-safe ветка `LaraBridge.m`, исключения kexploit для симулятора, восстановленные заголовки, `LaraBetaView`/`LaraVarCleanBridge`.
- В `README.md` исправлена кодировка русского текста, повреждённого при подготовке v37 (заменились на `?`).

## Проверка

Локально (Windows, без Xcode/Swift/iOS SDK) выполнены: разбор YAML, `check-v38.py`, `check-resources.py`, `check-runtime-integrity.py`, `check-v34.py`, `test_gestalt_tree.py`, синтаксис Swift (tree-sitter), проверка сигнатуры `runBackground` на Compiler Explorer (Swift 6.4.3 `-typecheck -swift-version 5`, exit 0), пересчёт `SOURCE_SHA256.json` и проверка ZIP.

**Не выполнялось:** полная нативная сборка Xcode/Codemagic после этой правки, XCTest и запуск на устройстве/симуляторе. Следующий шаг — повторить сборку в Codemagic; если появятся новые ошибки, нужен полный лог.
