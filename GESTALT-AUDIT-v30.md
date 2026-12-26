# 🧪 MobileGestaltManager — аудит PocketForge (iOS 27.0 / 27.2.1)

Статус: **исправлено в `MobileGestaltManager.swift` по статическому контракту; native iOS/XPC/APFS и Swift-компиляция не проверены.** Это не подтверждение конкретной причины падения на «части устройств» и не результат теста на iPhone.

## 📍 Что до правок было root cause

| Приоритет | Наблюдение в исходнике до правок | Последствие и правка |
|---|---|---|
| ✅ 1 | `writeInPlace` после `verificationFailed` сразу шёл в catch `write` и перезаписывал файл через `writeAtomic`; причина терялась до `writeFailed`, а возврат `ftruncate`/rollback не проверялся. | Сбой verify больше не маскируется первым механизмом; причина попытки in-place теперь в `writeFailed` и UI-логе, а failover выполняется отдельно, только после возврата `writeInPlace`. Если замены нет — `verificationFailed` загрузки реального файла остаётся. Это не обещание атомарности уже начатой in-place записи. |
| ✅ 2 | `applyWithCacheData`/`finishApplyWithoutCacheData` при ошибке чтения или parse существующей backup молча брали текущий `currentDict`. | Так уже изменённый файл мог стать «оригиналом» для будущих restore. Теперь существующая backup читается без `try?`-fallback, должна быть plist с `CacheExtra`; ошибка остановит apply до записи. |
| ✅ 3 | `revert`: `try? Data(contentsOf:)` + только `parsePlist`, затем `writeInPlace`, при ошибке `writeAtomic`. | Отказ чтения выглядел как `missingBackup`; успешная замена уже изменённого файла не создавала `writeAtomic`, который мог вернуть оригинал, а ошибка in-place могла перейти в сам live rewrite. Теперь ошибка чтения/invalid plist → `invalidBackup`, проверено `CacheExtra`; restore идёт **только через staging + replace + побaйтовая проверка**, без live-fd fallback. |
| ✅ 4 | В обеих ветках apply `Data.write(.atomic)` создавал backup, но не проверял readback, а loadSnapshot игнорировал `try? saveManifest`. | Первый backup теперь пишется во временный файл `withoutOverwriting`, побaйтово читается и переносится под финальным именем; `originalSaved` в снимке не рапортует успех только из-за manifest. Существующая backup не перезаписывается. |
| ⚠️ 5 | `NSRecursiveLock` один на экземпляр `shared` в процессе; `loadSnapshot` и `apply` удерживают его через весь `withAccess`. | Это сериализует операции только одного экземпляра в одном процессе, не межпроцессно. Внешнее изменение файла или другой процесс остаются вне этой гарантии; in-place — не ACID transaction. |
| ⚠️ 6 | Состояние `writeInPlace` между `ftruncate` и `fsync`/rollback временно не атомарно. Сам rollback не подтверждает полноту исходных данных; очистить `errno` до POSIX-вызовов не добавлено. | Остаётся возможный ущерб при аппаратном сбое/ODR/других процессах. Нужен тест на APFS: fsync, подмена или ODR, права, inode, SMB. |
| 🔎 7 | Природа разницы 27.0/27.2.1 не доказана по коду менеджера. | Не меняю offsets, ключи, разделитель CacheData, scan/PAC-чтения и worse_query вслепую. |

## 🚧 Проверки и пробелы

- **Windows 10 build 19045, x64.** `swiftc --version`, `swiftc -parse`, `swiftc -typecheck` (включая `-target arm64-apple-ios17.0`), `clang --version` и отдельный C compile `clang-probe.c` немедленно завершились `-1073741502` (`0xC0000142`) до выдачи диагностики. Нет ни результата успешной Swift-компиляции, ни результата C-test.
- Windows SDK этой платформы не даёт `Foundation`/`Darwin`/`MachO`, iOS SDK, Xcode, симулятора iPhone и APFS live sandbox. **Не проверено**: native compile/typecheck, iOS runtime, ODR, fsync/replace, права, inode, лимит 64 MiB, большие данные, память, iPhone-поведение.
- `scripts/test_gestalt_tree.py`: **Python `unittest` — 4 статических контракта, прошли.** Не исполняют Swift-логику. Проверяют наличие staging без `.atomic`, чтение/перемещение без overwrite fallback, обязательный readback/check, явные ошибки backup, отсутствие `writeInPlace(backup` и swallowed read, порядок сохранения ошибки in-place до fallback, `VerificationError` в writer, scoped release в `WorseQueryEngine`. Никакой сторонний код не менялся.
- `scripts/test-ios.sh` / xcodebuild не запускались: нет Xcode; это ограничивает вывод статикой.
- Референс: [WorkTweaks main](https://github.com/adnan120hz/WorkTweaks/tree/a082e4ccd6a92b2959f9d0cdbf562825a8668175) — UI/worse_query-примеры, не Gestalt backup/atomic contract; [swiss-knife main](https://github.com/werpon2k16/swiss-knife/tree/ceb68a13ab79f39c696de4ffca6c647f6441d7d6) — есть WorseQuery/overwrite primitives, но не мой manager. Не приравниваю их низкоуровневую перезапись к атомарной замене APFS и не переношу offsets.

## 🔐 Минимальные ожидания перед тем, как считать исправление подтвержденным

1. На macOS с Xcode: сборка приложения + unit-test контрактных helpers, Review Diff, затем песочница для copy-on-write plist, read-only backup, нехватка места, прерывание readback и staging cleanup.
2. На тестовом изменяемом dev-девайсе: только после сохранения отдельной доверенной копии; проверить rollback, FAIL → повтор, успешный apply → revert, обновление manifest, gid/owner/mode/inode и поведение после полного перезапуска. Не писать в продовый кэш на рабочих устройствах.
3. Сравнить native падение на 27.0 и 27.2.1: `worse_query` handle, ошибки POSIX, фактическое семейство/живость файла после `replace` на APFS/SystemGroup. Без такого лога нельзя сказать, вызвано ли оно именно этим менеджером.
