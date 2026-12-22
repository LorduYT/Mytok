# Проверка Startok 10.0

## Файлы

Добавлены STWelcome, STStreaks, STComments, STNotificationArchive и STStreakInput.h. Обновлены оформление профиля, тема, вход, меню, пакетировщик и список модулей CI. CFBundleDisplayName устанавливается в Startok без изменения исполняемого имени/версии исходного приложения.

## Компиляция

12 Objective-C файлов скомпилированы в ARM64 Mach-O object файлы, каждый exit 0. Точные команды и SHA-256 исходников/объектов: `verification/startok-v10-compile-results.json`.

Использован Windows Clang через clang-cpp.exe --driver-mode=gcc, iPhoneOS16.5.sdk, target arm64-apple-ios12.0, -fobjc-arc -fblocks -O2 -Wall -Wextra -Wno-unused-parameter -Werror -c.

Новый dylib и IPA не собраны: на этой Windows-машине нет Apple linker и Apple codesign. CI настроен на Xcode и включает UserNotifications. Старый бинарный модуль в архив не включён.

## Изолированные проверки

`python -m unittest discover -s tests -v`: 43 tests, OK, exit 0. Проверка синтетической упаковки также подтверждает CFBundleDisplayName=Startok.

`work/tooling/zig-windows-x86_64-0.13.0/zig.exe cc -std=c11 -Wall -Wextra -Werror outputs/GorillaGlass/tests/test_ui_logic.c -o work/test_ui_logic_v10.exe`: exit 0.

`work/test_ui_logic_v10.exe`: exit 0; privacy, streak input boundaries and 27840 navigation slots. Проверены нормализация @юзернейма, предельная длина, запрещённые символы, диапазон количества, таймер и геометрия панели. Это не проверка UIKit или доставки уведомлений.

Bash/YAML и целостность архива проверяются при упаковке. Старые отчёты v9/v8 относятся к прежним версиям.

## Реальное приложение

На iPhone v10 не запускался. Белые вспышки, положение кнопок/карточек профиля, комментарии, welcome, доставка/сохранение уведомлений и отображение огонька ещё не проверены. Совпадение с референсом 1:1 не доказано. Скрытие прочтений/онлайна и полная история удалённых сообщений не реализованы.
