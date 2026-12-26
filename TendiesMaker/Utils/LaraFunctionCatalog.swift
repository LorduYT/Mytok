import Foundation

/// Справочный каталог функций Lara/lara-f2 для экрана «Terminus · iOS 27».
/// Сам по себе ничего не выполняет и не меняет настройки. В v41 интерактивно
/// доступны только три функции: Font Overwrite (VFS), док >4 и сетка иконок
/// (RemoteCall к SpringBoard); остальные пункты — справочное описание.
struct LaraFunction: Identifiable {
    let id: String
    let title: String
    let detail: String
    let requiresKernel: Bool
}

enum LaraFunctionCatalog {
    static let library = "lara-f2 · Terminus (ANE F2) · iOS 27.0–27.2.1"
    static let all: [LaraFunction] = [
        .init(id: "top-section", title: "Top Section: индикатор времени и SpringBoard", detail: "Справочно: в v41 не подключено. Требует RemoteCall.", requiresKernel: true),
        .init(id: "customizer", title: "SpringBoard Customizer: Dock, Home Bar, Folder Background, Folder Blur, App Switcher Blur, CC Module Background, Library Pod Background, Notification Banner Background, Notification Banner Shadow", detail: "Справочно: в v41 не подключено. Требует RemoteCall и профиль сборки.", requiresKernel: true),
        .init(id: "passcode", title: "Lock Screen: Passcode Theme: Gallery, Explore, Repo, редактор, применение темы на системный экран", detail: "Справочно: в v41 не подключено. Требует VFS/SpringBoard.", requiresKernel: true),
        .init(id: "card", title: "Apps: Card Overwrite: список лиц карт, выбор изображения, номер карты, восстановление, respring; Apps: overwriting пути приложений", detail: "Справочно: в v41 не подключено. Требует VFS.", requiresKernel: true),
        .init(id: "apps", title: "Three App Bypass: сканирование .app, снятие com.apple.installd.validatedByFreeProfile через apfsown", detail: "Справочно: в v41 не подключено. Требует VFS и Sandbox.", requiresKernel: true),
        .init(id: "jit", title: "JIT Enabler: разрешение get-task-allow для выбранных приложений", detail: "Справочно: в v41 не подключено. Требует RemoteCall и sandbox.", requiresKernel: true),
        .init(id: "ota", title: "OTA Updates: отключение и включение обновлений", detail: "Справочно: в v41 не подключено. Требует RemoteCall к launchd.", requiresKernel: true),
        .init(id: "screentime", title: "Screen Time: Disable/Enable: четыре демона, бэкап предпочтений, отметка в launchd", detail: "Справочно: в v41 не подключено. Требует RemoteCall к launchd.", requiresKernel: true),
        .init(id: "decrypt", title: "App Decrypt: расшифровка IPA/бинарников с выбором приложений", detail: "Справочно: в v41 не подключено. Требует ядро и sandbox.", requiresKernel: true),
        .init(id: "gestalt", title: "MobileGestalt: редактор, спуф модели/региона, предупреждения, бэкап, restore; уже есть в Tweaks", detail: "В v41 доступно в разделе Tweaks (iOS 27: требуется проверка на устройстве).", requiresKernel: false),
        .init(id: "font", title: "Font Overwrite: замена SF UI / SF UI Italic / SF Mono через VFS", detail: "Доступно в v41: экран «Terminus · iOS 27» → «Системный шрифт (VFS)». Требует Terminus, Sandbox и VFS; оригинал сохраняется для отката.", requiresKernel: true),
        .init(id: "colors", title: "SystemColor Patcher: изменение цветов системного интерфейса", detail: "Справочно: в v41 не подключено. Требует VFS и Sandbox.", requiresKernel: true),
        .init(id: "varclean", title: "VarClean: очистка файлов по правилам; правила и VarCleanBridge включены", detail: "Справочно: в v41 не подключено. Требует Sandbox.", requiresKernel: true),
        .init(id: "overwrite", title: "Custom Overwrite: замена данных по произвольному системному пути", detail: "Справочно: в v41 не подключено. Требует VFS.", requiresKernel: true),
        .init(id: "dock", title: "Dock: количество иконок в доке от 4 до 50 (в UI 4–10)", detail: "Доступно в v41: set_dock_icon_count через RemoteCall к SpringBoard; на iOS 27 селекторы не проверены на устройстве.", requiresKernel: true),
        .init(id: "grid", title: "Сетка домашнего экрана: patch_homescreen_grid (аналог «гравитации»)", detail: "Доступно в v41: колонки и строки домашнего экрана и дока через RemoteCall. Отдельной «гравитации иконок» при тряске телефона в lara нет.", requiresKernel: true),
        .init(id: "file", title: "File Manager: просмотр, чтение, запись, удаление, переименование, свойства файлов", detail: "Справочно: в v41 не подключено. Требует VFS.", requiresKernel: true),
        .init(id: "hidden", title: "Show Hidden Icons: SBIconVisibility в GlobalPreferences и сброс", detail: "Справочно: в v41 не подключено. Требует Sandbox и пересборку кэша SpringBoard.", requiresKernel: true),
        .init(id: "unblacklist", title: "Unblacklist: разблокировка запрещённых приложений", detail: "Справочно: в v41 не подключено. Требует Sandbox.", requiresKernel: true),
        .init(id: "inspect", title: "JIT и Inspect: проверка энтайтлментов, get-task-allow, JIT и системных путей", detail: "Справочно: в v41 не подключено. Требует Sandbox.", requiresKernel: true),
        .init(id: "debug", title: "Отладочная консоль: тумблеры RemoteCall, выполнение функции процесса с аргументами", detail: "Справочно: в v41 не подключено. Требует RemoteCall.", requiresKernel: true),
        .init(id: "remote", title: "RemoteCall Customizer: произвольные вызовы функций в SpringBoard", detail: "Справочно: в v41 не подключено. Требует RemoteCall.", requiresKernel: true),
        .init(id: "theme", title: "Icon Themes: применение пользовательских иконок в SpringBoard", detail: "Справочно: в v41 не подключено. Требует RemoteCall.", requiresKernel: true),
        .init(id: "dirtyzero", title: "dirtyZero: переопределение системных UI-параметров", detail: "Справочно: в v41 не подключено. Требует VFS.", requiresKernel: true),
        .init(id: "glass", title: "Liquid Glass: предпросмотр и применение на iOS 26", detail: "Справочно: в v41 не подключено. Требует VFS.", requiresKernel: true),
        .init(id: "log", title: "Logs: захват журнала работы эксплоита и встроенных функций", detail: "Работает локально (журнал на экране Terminus).", requiresKernel: false),
        .init(id: "offset", title: "Offset Management: подписанные профили lara-f2 для пары «модель + сборка»", detail: "Доступно в v41: кэш, встроенные подписанные профили и загрузка с lara-f2.pages.dev с проверкой Ed25519.", requiresKernel: true),
        .init(id: "root", title: "kexploit: Terminus (ANE F2) — data-only kernel R/W, KASLR, RemoteCall, SBX/VFS", detail: "Доступно в v41 только на iOS 27.0–27.2.1 и только при наличии подписанного профиля для текущей модели и сборки. Нет kcall, записи RO/SPTM, PAC-подписи и персистентности.", requiresKernel: true),
    ]

    static var availableForiOS27: [LaraFunction] { all }
}
