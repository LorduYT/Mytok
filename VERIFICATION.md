# Проверка Walltok 9.0, 22 декабря 2026

## Файлы

Изменены `Sources/GGSettings.m`, `GGWalltok.h/.m`, `GGPrivacy.h/.m`, `GGTheme.m`, `GGEntry.m`, `WTLayout.h`. Добавлены `WTPrivacyState.h` и `tests/test_ui_logic.c`. Обновлены build.sh, оба CI workflow, версия и документация. Полный каталог содержит 39 уникальных пунктов с реализацией/действием, до 15 в приватности. Их наличие в коде не равно проверке в TikTok.

## Компиляция и сборка

Восемь `.m` скомпилированы в ARM64 Mach-O object файлы, каждый exit 0. Все точные команды, SHA-256 исходников/объектов и stderr записаны в `verification/walltok-v9-compile-results.json`.

Использован Windows Clang 21.1.6 через `clang-cpp.exe --driver-mode=gcc`, публичный iPhoneOS16.5.sdk, target `arm64-apple-ios12.0`, `-fobjc-arc -fblocks -O2 -Wall -Wextra -Wno-unused-parameter -Werror -c`. Это настоящая компиляция объектов, но не Apple toolchain и не линковка модуля.

**Новый dylib и IPA локально не собраны.** На Windows нет Apple linker / codesign; v9 не запускался в Codemagic. В исходниках CI оставлены Apple Clang, Apple linker и штатная строгая проверка подписи. Старый Zig-linked модуль в новый архив не включён.

## Изолированные проверки

- `python -m unittest discover -s tests -v` из корня проекта: 43 tests, OK, exit 0.
- `work/tooling/zig-windows-x86_64-0.13.0/zig.exe cc -std=c11 -Wall -Wextra -Werror outputs/GorillaGlass/tests/test_ui_logic.c -o work/test_ui_logic_v9.exe`: exit 0.
- `work/test_ui_logic_v9.exe`: exit 0, `UI logic passed: privacy boundaries and 27840 navigation slots`.
- C проверяет границы таймера, нулевые/неизвестные значения, неактивное/заблокированное состояние, NaN/Inf, обратный монотонный отсчёт; геометрию шести вкладок, непересечение, минимум 44 pt, обычный и уже исключённый safe area.
- `C:/Program Files/Git/bin/bash.exe -n outputs/GorillaGlass/scripts/build.sh`: exit 0.
- Обе YAML разобраны; проверены один workflow, шаг упаковки IPA и публикация модуля для диагностики: exit 0. Свежая валидация удалённой схемой Codemagic не проводилась.

В CI C проверки теперь дополнительно собираются и выполняются нативным macOS Clang.

## Реальное устройство

v9 на iPhone не запускался. Присланные пользователем скриншоты подтверждают проблемы предыдущего интерфейса, но не работу нового. Новые жесты, Face ID, медиапауза, сохранение нативных касаний, все состояния профиля и внешний вид требуют фактической проверки. Точного совпадения с AI-референсом 1:1 пока нет подтверждения.

Скрытие прочтений/онлайна/набора текста, серверных просмотров и удалённые сообщения не реализованы. Их пунктов в меню v9 нет. Локальная шторка и блокировка не заменяют эти функции.

Старые файлы verification с v8/v8.1 относятся к прежним версиям и не являются доказательством работы v9.
