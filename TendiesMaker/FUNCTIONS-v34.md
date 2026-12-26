# PocketForge FUNCTIONS-v34: что реально сделано

## ✅ Реализовано в коде (не проверено на устройстве)

### Status Bar (инструменты → Status Bar)
| # | Функция | Где |
|---|---|---|
| 1 | Свой текст оператора (99 байт) | StatusBarManager, hd_statusbar_apply_options |
| 2 | Оператор второй SIM | то же |
| 3 | Бейдж основного и второго оператора | то же |
| 4 | Тип сети: 5G, 5G+, 5G UC, 5G SA, LTE, 4G, 3G, 2G, Satellite, нет сети | `networkType`, `secondaryNetworkType` (0–15) |
| 5 | Уровень сотового сигнала 0–5 | `signalBars` |
| 6 | Уровень сигнала второй SIM 0–5 | `secondarySignalBars` |
| 7 | Уровень Wi-Fi 0–3 | `wifiBars` |
| 8 | Поддельный заряд 0–100 % | `batteryCapacity` |
| 9 | Состояние зарядки 0–3 | `batteryState` |
| 10 | Подпись батареи до 32 байт | `batteryDetail` |
| 11 | Заряд Bluetooth 0–100 % | `bluetoothBatteryCapacity` |
| 12 | Своё время | `timeText` |
| 13 | Своя дата | `dateText` |
| 14 | Хлебная крошка | `breadcrumb` |
| 15 | Текст активности | `activity` |
| 16 | Скрыть VPN | `hiddenItems` (29) |
| 17 | Скрыть Wi-Fi | 9 |
| 18 | Скрыть сотовую сеть | 6 |
| 19 | Скрыть вторую SIM | 7 |
| 20 | Скрыть батарею | 12 |
| 21 | Скрыть Bluetooth | 16 |
| 22 | Скрыть будильник | 18 |
| 23 | Скрыть геолокацию | 21 |
| 24 | Скрыть поворот экрана | 22 |
| 25 | Скрыть AirPlay | 24 |
| 26 | Скрыть CarPlay | 26 |
| 27 | Скрыть микрофон | 28 |
| 28 | Скрыть беззвучный/Focus | 2 |
| 29 | Скрыть запись экрана | 44 |
| 30 | Скрыть часы | 0 |
| 31 | Скрыть дату | 1 |
| 32 | Пресеты «Стандарт», «Чистая», «Минимал», «Геймерская» | StatusBarPreset |
| 33 | Бэкап оригинала до первой записи и откат | StatusBarManager.apply/restore |
| 34 | Проверка записанных байтов после сохранения | verify + writeAndVerify |
| 35 | Экспериментальные поля: сырой сигнал сотовой/Wi-Fi, предупреждение Wi-Fi, поиск Wi-Fi, вторая SIM сконфигурирована, медленная активность | experimentalCard |

### Доступ и устойчивость
| # | Функция | Где |
|---|---|---|
| 36 | Перебор обоих наборов флагов worse_query при -5/-6 | WorseQueryEngine.withAccess |
| 37 | Точные ошибки вместо ложной «уязвимость закрыта» | WorseQueryError |
| 38 | Удержание фона на время системной записи | SystemBackgroundAssertion (Status Bar, Animation Speed) |
| 39 | Отмена только действия в UI без обрыва записи | TweaksView cancel |
| 40 | Подробный лог и защита от повторного обработчика исключений | App.swift, Hotd0gEngine |

## ❌ Не реализовано (честно)
- **iOS 27 NSKeyedArchiver StatusBarOverrides.archive** — формат и структура не подтверждены публичными исходниками WorkTweaks (публичная копия v10.0 — UI-заглушки). Бинарный `StatusBarOverrideData` остаётся рабочим форматом Nugget.
- **NeoSpring respring**, тумблер Reduce Motion, профили твиков, экспорт/импорт ZIP, «паника», файловый менеджер, SQLite/hex-редактор, очистка кэшей, диагностика батареи, локализация — требуют отдельных менеджеров и проверки на устройстве.
- **Ключи SpringBoard.com.apple.accessibility/camera/Liquid Glass, MobileAsset, Safari, AirDrop, Wallet, профили ограничений** — не добавлены: пути и ключи не подтверждены на iOS 27 и могут привести к управляемому домену/петле перезагрузки.
- **Shortcuts/App Intents/widжеты** — не добавлены.
- **Таймлайн live-обоев, случайные обои, кастомные иконки, бейджи приложений** — не добавлены.

## ⚠️ Проверка
Windows без Apple SDK: Swift/Clang не запускаются. Выполнены статические проверки `scripts/check-runtime-integrity.py`, `scripts/check-v34.py`, `scripts/test_gestalt_tree.py`, `scripts/check-resources.py`. Сборка Xcode/Codemagic и поведение на iOS 27.0/27.2/18 — не проверялись.
