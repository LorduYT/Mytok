// Каталог MobileGestalt-твиков из WorkTweaks v10.0 / mond / Nugget.
// Ключи CacheExtra и их значения восстановлены из открытых исходников mond
// (rooootdev, AGPL-3.0), Nugget (leminlimez, GPL-3.0) и строк бинарника WorkTweaks.
import Foundation

enum GestaltValue: Equatable {
    case integer(Int)
    case string(String)
    case integerArray([Int])

    var propertyListValue: Any {
        switch self {
        case .integer(let value): return NSNumber(value: value)
        case .string(let value): return value as NSString
        case .integerArray(let values): return values.map { NSNumber(value: $0) } as NSArray
        }
    }

    func matches(_ raw: Any?) -> Bool {
        switch self {
        case .integer(let expected):
            return (raw as? NSNumber)?.intValue == expected
        case .string(let expected):
            return (raw as? String) == expected
        case .integerArray(let expected):
            guard let numbers = raw as? [NSNumber] else { return false }
            return numbers.map { $0.intValue } == expected
        }
    }
}

enum GestaltSection: String, CaseIterable, Identifiable {
    case display
    case software
    case hardware
    case experimental

    var id: String { rawValue }

    var title: String {
        switch self {
        case .display: return "Dynamic Island и дисплей"
        case .software: return "Программные функции"
        case .hardware: return "Аппаратные функции"
        case .experimental: return "Экспериментальные"
        }
    }

    var icon: String {
        switch self {
        case .display: return "capsule.portrait"
        case .software: return "gearshape"
        case .hardware: return "iphone"
        case .experimental: return "flask"
        }
    }
}

struct GestaltToggle: Identifiable, Equatable {
    let id: String
    let title: String
    let subtitle: String
    let icon: String
    let section: GestaltSection
    /// Ключи CacheExtra, которые выставляются при включённом переключателе.
    let changes: [String: GestaltValue]
    /// true — твик может сломать функции или привести к бутлупу.
    let isHighRisk: Bool
    /// Дополнительное пояснение или требование версии iOS.
    let note: String?

    func isOn(in cacheExtra: [String: Any]) -> Bool {
        changes.allSatisfy { key, value in value.matches(cacheExtra[key]) }
    }
}

enum GestaltCatalog {
    // MARK: - CacheData ключи
    static let ipadOSModeKey = "mtrAoWJ3gsq+I90ZnQ0vQw"
    static let internalFeaturesKeys = [
        "EqrsVvjcYDdxHBiQmGhAWw",
        "Oji6HRoPi7rH7HPdWVakuw",
        "LBJfwOEzExRxzlAnSuI7eg"
    ]
    static let ipadosToggleID = "enable_ipados_mode"
    static let internalFeaturesToggleID = "internal_features"

    // MARK: - Device artwork / subtype
    static let artworkKey = "oPeik/9e8lQWMszEjbPzng"
    static let artworkSubtypeKey = "ArtworkDeviceSubType"
    static let artworkDescriptionKey = "ArtworkDeviceProductDescription"

    // MARK: - Spoofing / region
    static let productTypeKey = "h9jDsbgj7xIVeIQ8S3/X3Q"
    static let modelNumberKey = "zHeENZu+wbg7PUprwNwBWg"
    static let regionSuffixKey = "97JDvERpVwO+GHtthIh7hA"

    // MARK: - Прочие ключи
    static let dynamicIslandCapabilityKey = "YlEtTtHlNesRBMal1CqRaA"
    static let liquidGlassLowPowerKey = "SAGvsp6O6kAQ4fEfDJpC4Q"
    static let appleIntelligenceKey = "A62OafQ85EJAiiqKn4agtg"
    static let chargeLimitToggleID = "charge_limit_menu"

    // MARK: - Переключатели (полный набор WorkTweaks v10.0)
    static let toggles: [GestaltToggle] = [
        // Dynamic Island и дисплей
        GestaltToggle(
            id: "enable_dynamic_island_capability",
            title: "Dynamic Island: включить возможность",
            subtitle: "Альтернативный способ включить Dynamic Island.",
            icon: "capsule",
            section: .display,
            changes: [dynamicIslandCapabilityKey: .integer(1)],
            isHighRisk: false,
            note: nil
        ),
        GestaltToggle(
            id: "always_on_display",
            title: "Always-On Display",
            subtitle: "Постоянный экран. Может увеличить риск выгорания экрана на устройствах без официальной поддержки.",
            icon: "sun.max",
            section: .display,
            changes: [
                "2OOJf1VhaM7NxfRok3HbWQ": .integer(1),
                "j8/Omm6s1lsmTDFsXjsBfA": .integer(1)
            ],
            isHighRisk: false,
            note: nil
        ),
        GestaltToggle(
            id: "aod_vibrancy",
            title: "AOD Vibrancy",
            subtitle: "Включи, если Always-On Display отображается некорректно.",
            icon: "sparkles",
            section: .display,
            changes: ["ykpu7qyhqFweVMKtxNylWA": .integer(1)],
            isHighRisk: false,
            note: nil
        ),
        GestaltToggle(
            id: "disable_wallpaper_parallax",
            title: "Отключить параллакс обоев",
            subtitle: "Обои перестают двигаться при наклоне устройства.",
            icon: "rectangle.on.rectangle",
            section: .display,
            changes: ["UIParallaxCapability": .integer(0)],
            isHighRisk: false,
            note: nil
        ),

        // Программные функции
        GestaltToggle(
            id: "boot_shutdown_chime",
            title: "Boot & Shutdown Chime",
            subtitle: "Звук при включении и выключении устройства.",
            icon: "bell",
            section: .software,
            changes: ["QHxt+hGLaBPbQJbXiUJX3w": .integer(1)],
            isHighRisk: false,
            note: nil
        ),
        GestaltToggle(
            id: "charge_limit_menu",
            title: "Ограничение заряда до 80%",
            subtitle: "Включает меню «Ограничение зарядки» в Настройках → Аккумулятор → Зарядка. После перезагрузки выбери 80% — iPhone будет останавливать зарядку на 80%.",
            icon: "battery.75",
            section: .software,
            changes: ["37NVydb//GP/GrhuTN+exg": .integer(1)],
            isHighRisk: false,
            note: "Сам процент выставляется в Настройках после полного рестарта: iOS не позволяет приложению задать лимит напрямую. Реальное ограничение зависит от модели и версии iOS."
        ),
        GestaltToggle(
            id: "apple_intelligence",
            title: "Apple Intelligence",
            subtitle: "Включает поддержку Apple Intelligence. Дополнительно включи Siri AI Cache Patch и спуфинг на iPhone 17 Pro.",
            icon: "apple.intelligence",
            section: .software,
            changes: [appleIntelligenceKey: .integer(1)],
            isHighRisk: false,
            note: "После включения спуфинг не выключай: может пропасть доступ к Apple Intelligence."
        ),

        // Аппаратные функции
        GestaltToggle(
            id: "iphone_16_camera_control_settings",
            title: "iPhone 16 Camera Control Settings",
            subtitle: "Открывает настройки Camera Control и связанные возможности.",
            icon: "camera",
            section: .hardware,
            changes: [
                "CwvKxM2cEogD3p+HYgaW0Q": .integer(1),
                "oOV1jhJbdV3AddkcCg0AEA": .integer(1)
            ],
            isHighRisk: false,
            note: nil
        ),
        GestaltToggle(
            id: "apple_pencil_settings",
            title: "Apple Pencil Settings",
            subtitle: "Открывает страницу настроек Apple Pencil.",
            icon: "pencil.and.outline",
            section: .hardware,
            changes: ["yhHcB0iH0d1XzPO/CFd3ow": .integer(1)],
            isHighRisk: false,
            note: nil
        ),
        GestaltToggle(
            id: "action_button_settings",
            title: "Action Button Settings",
            subtitle: "Открывает страницу настроек кнопки Action Button.",
            icon: "button.programmable",
            section: .hardware,
            changes: ["cT44WE1EohiwRzhsZ8xEsw": .integer(1)],
            isHighRisk: false,
            note: nil
        ),
        GestaltToggle(
            id: "collision_sos",
            title: "Collision SOS",
            subtitle: "Открывает обнаружение столкновений в настройках SOS.",
            icon: "car.2",
            section: .hardware,
            changes: ["HCzWusHQwZDea6nNhaKndw": .integer(1)],
            isHighRisk: false,
            note: nil
        ),
        GestaltToggle(
            id: "pulse_width_modulation",
            title: "Pulse Width Modulation",
            subtitle: "Управление ШИМ-регулировкой яркости (PWM).",
            icon: "waveform.path.ecg",
            section: .hardware,
            changes: ["6IejgN+1Fmu5/QrZFOIeNw": .integer(1)],
            isHighRisk: false,
            note: "Предназначено для iOS 26+."
        ),
        GestaltToggle(
            id: "tap_to_wake",
            title: "Tap to Wake",
            subtitle: "Пробуждение касанием экрана. Полезно на iPhone SE и подобных устройствах.",
            icon: "hand.tap",
            section: .hardware,
            changes: ["yZf3GTRMGTuwSV/lD7Cagw": .integer(1)],
            isHighRisk: false,
            note: nil
        ),

        // Экспериментальные
        GestaltToggle(
            id: "security_research_device_mode",
            title: "Security Research Device Mode",
            subtitle: "Помечает устройство как Apple Security Research Device.",
            icon: "lock.shield",
            section: .experimental,
            changes: ["XYlJKKkj2hztRP1NWWnhlw": .integer(1)],
            isHighRisk: false,
            note: nil
        ),
        GestaltToggle(
            id: "allow_ipad_apps",
            title: "Allow iPad Apps",
            subtitle: "Разрешает устанавливать iPad-приложения на iPhone.",
            icon: "square.grid.3x3",
            section: .experimental,
            changes: ["9MZ5AdH43csAUajl/dU+IQ": .integerArray([1, 2])],
            isHighRisk: false,
            note: nil
        ),
        GestaltToggle(
            id: "stage_manager_support",
            title: "Stage Manager Support",
            subtitle: "Помечает устройство как поддерживающее Stage Manager.",
            icon: "rectangle.3.group",
            section: .experimental,
            changes: ["qeaj75wk3HF4DwQ8qbIi7g": .integer(1)],
            isHighRisk: false,
            note: nil
        ),
        GestaltToggle(
            id: "apple_internal_install",
            title: "Apple Internal Install",
            subtitle: "Включает внутренние функции вроде Metal HUD. Некоторые службы могут работать нестабильно.",
            icon: "wrench.and.screwdriver",
            section: .experimental,
            changes: ["EqrsVvjcYDdxHBiQmGhAWw": .integer(1)],
            isHighRisk: true,
            note: nil
        ),
        GestaltToggle(
            id: "internal_storage_view",
            title: "Internal Storage View",
            subtitle: "Показывает внутренние файлы в «Хранилище». Опасно на некоторых iPad.",
            icon: "internaldrive",
            section: .experimental,
            changes: ["LBJfwOEzExRxzlAnSuI7eg": .integer(1)],
            isHighRisk: true,
            note: nil
        ),
        GestaltToggle(
            id: "disable_region_restrictions",
            title: "Disable Region Restrictions",
            subtitle: "Меняет регион на LL (США) и модель региона на LL/A. Может не работать на части версий iOS.",
            icon: "globe.americas",
            section: .experimental,
            changes: [
                "h63QSdBCiT/z0WU6rdQv6Q": .string("LL"),
                "yK+xavymRGZ3xWc1tb8XDg": .string("LL/A")
            ],
            isHighRisk: false,
            note: "Не используй для обхода региональных законов (например, запрета звука затвора камеры)."
        ),
        GestaltToggle(
            id: "enable_ipados_mode",
            title: "Enable iPadOS Mode (CacheExtra-ключи)",
            subtitle: "Включает 5 ключей iPadOS Mode. Полный интерфейс iPadOS дополнительно требует патча CacheData (ниже).",
            icon: "ipad",
            section: .experimental,
            changes: [
                "mG0AnH/Vy1veoqoLRAIgTA": .integer(1),
                "UCG5MkVahJxG1YULbbd5Bg": .integer(1),
                "ZYqko/XM5zD3XBfN5RmaXA": .integer(1),
                "nVh/gwNpy7Jv1NOk00CMrw": .integer(1),
                "uKc7FPnEO++lVhHWHFlGbQ": .integer(1)
            ],
            isHighRisk: true,
            note: "ОЧЕНЬ ОПАСНО. Если включён буквенно-цифровой код-пароль — не используй. Не отключай «Show Dock In Stage Manager»: возможен бутлуп при повороте в ландшафт. Возможны Recovery Mode и потеря данных приложений."
        ),
        GestaltToggle(
            id: "internal_features",
            title: "Internal Features (CacheData-патч)",
            subtitle: "Патчит бинарные слоты CacheData для Eqrs / Oji6 / LBJf: внутренние функции, Internal Settings и Storage View.",
            icon: "gearshape.2",
            section: .experimental,
            changes: [:],
            isHighRisk: true,
            note: "Патч CacheData напрямую. При выключении возвращаются оригинальные значения слотов; для полного отката используй «Откатить всё»."
        )
    ]

    static func toggles(in section: GestaltSection) -> [GestaltToggle] {
        toggles.filter { $0.section == section }
    }

    static func toggle(id: String) -> GestaltToggle? {
        toggles.first { $0.id == id }
    }

    static var chargeLimitToggle: GestaltToggle? {
        toggle(id: chargeLimitToggleID)
    }

    // MARK: - Liquid Glass Low-Performance Mode (трёхпозиционный выбор)
    enum LowPowerChoice: String, CaseIterable, Identifiable {
        case original
        case on
        case off

        var id: String { rawValue }

        var title: String {
            switch self {
            case .original: return "Как в системе"
            case .on: return "Включить"
            case .off: return "Отключить"
            }
        }
    }

    // MARK: - Субтипы изображения устройства (Dynamic Island)
    enum Subtype: String, CaseIterable, Identifiable {
        case original
        case disabled
        case iphone14Pro = "14p"
        case iphone14ProMax = "14pm"
        case iphone15ProMax = "15pm"
        case iphone16Pro = "16p"
        case iphone16ProMax = "16pm"
        case iphoneAir = "air"
        case iphoneDuo = "duo"
        case iphoneX = "x"

        var id: String { rawValue }

        var value: Int? {
            switch self {
            case .original: return nil
            case .disabled: return 0
            case .iphone14Pro: return 2436
            case .iphone14ProMax: return 2796
            case .iphone15ProMax: return 2976
            case .iphone16Pro: return 2622
            case .iphone16ProMax: return 2868
            case .iphoneAir: return 2736
            case .iphoneDuo: return 2088
            case .iphoneX: return 2436
            }
        }

        var title: String {
            switch self {
            case .original: return "Оригинал"
            case .disabled: return "Отключить Dynamic Island (0)"
            case .iphone14Pro: return "iPhone 14 Pro (2436)"
            case .iphone14ProMax: return "iPhone 14 Pro Max (2796)"
            case .iphone15ProMax: return "iPhone 15 Pro Max (2976)"
            case .iphone16Pro: return "iPhone 16 Pro (2622)"
            case .iphone16ProMax: return "iPhone 16 Pro Max (2868)"
            case .iphoneAir: return "Dynamic Island от iPhone Air (2736)"
            case .iphoneDuo: return "iPhone Duo (2088)"
            case .iphoneX: return "iPhone X / жесты (2436)"
            }
        }

        static func from(subtypeValue: Int?) -> Subtype? {
            guard let subtypeValue else { return nil }
            switch subtypeValue {
            case 0: return .disabled
            case 2436: return (DeviceIdentity.hardware == "iPhone10,3" || DeviceIdentity.hardware == "iPhone10,6") ? .iphoneX : .iphone14Pro
            case 2796: return .iphone14ProMax
            case 2976: return .iphone15ProMax
            case 2622: return .iphone16Pro
            case 2868: return .iphone16ProMax
            case 2736: return .iphoneAir
            case 2088: return .iphoneDuo
            default: return nil
            }
        }
    }

    // MARK: - Спуфинг модели (ProductType)
    struct SpoofModel: Identifiable, Equatable {
        let id: String
        let title: String
        let productType: String
    }

    static let spoofModels: [SpoofModel] = [
        SpoofModel(id: "iPhone16,1", title: "iPhone 15 Pro", productType: "iPhone16,1"),
        SpoofModel(id: "iPhone16,2", title: "iPhone 15 Pro Max", productType: "iPhone16,2"),
        SpoofModel(id: "iPhone17,3", title: "iPhone 16", productType: "iPhone17,3"),
        SpoofModel(id: "iPhone17,4", title: "iPhone 16 Plus", productType: "iPhone17,4"),
        SpoofModel(id: "iPhone17,1", title: "iPhone 16 Pro", productType: "iPhone17,1"),
        SpoofModel(id: "iPhone17,2", title: "iPhone 16 Pro Max", productType: "iPhone17,2"),
        SpoofModel(id: "iPhone18,3", title: "iPhone 17", productType: "iPhone18,3"),
        SpoofModel(id: "iPhone18,1", title: "iPhone 17 Pro", productType: "iPhone18,1"),
        SpoofModel(id: "iPhone18,2", title: "iPhone 17 Pro Max", productType: "iPhone18,2"),
        SpoofModel(id: "iPhone18,4", title: "iPhone Air", productType: "iPhone18,4"),
        SpoofModel(id: "iPhone19,2", title: "iPhone 18 Pro (iOS 27.0.1+)", productType: "iPhone19,2"),
        SpoofModel(id: "iPhone19,7", title: "iPhone 18 Pro Max (iOS 27.0.1+)", productType: "iPhone19,7"),
        SpoofModel(id: "iPhone19,4", title: "iPhone Duo (iOS 27.3+)", productType: "iPhone19,4"),
        SpoofModel(id: "iPad16,3", title: "iPad Pro 11-inch (M4, Wi-Fi)", productType: "iPad16,3"),
        SpoofModel(id: "iPad16,4", title: "iPad Pro 11-inch (M4, Cellular)", productType: "iPad16,4"),
        SpoofModel(id: "iPad14,3", title: "iPad Pro 11-inch (4th Gen, Wi-Fi)", productType: "iPad14,3"),
        SpoofModel(id: "iPad14,4", title: "iPad Pro 11-inch (4th Gen, Cellular)", productType: "iPad14,4")
    ]

    static func spoofModel(productType: String?) -> SpoofModel? {
        guard let productType, !productType.isEmpty else { return nil }
        return spoofModels.first { $0.productType == productType }
    }
}

extension Dictionary where Key == String, Value == Any {
    /// Возвращает словарь CacheExtra, если он есть в MobileGestalt.plist.
    var cacheExtra: [String: Any]? {
        self["CacheExtra"] as? [String: Any]
    }
}
