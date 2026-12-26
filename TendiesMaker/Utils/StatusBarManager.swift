// Status Bar: расширенное редактирование строки состояния через бинарный файл
// /private/var/mobile/Library/SpringBoard/statusBarOverrides
// (binary StatusBarOverrideData, порт Nugget, GPL-3.0: leminlimez/Nugget).
// Полный список полей и индексов — hd_statusbar_apply_options в Hotd0gShim.m.
// Доступ открывает hotd0g; без него запись не выполняется и оригинал не меняется.
import Foundation
import Darwin

enum StatusBarError: LocalizedError {
    case engineNotStarted(String)
    case emptyText(field: String)
    case textTooLong(String, Int)
    case textHasNewline(String)
    case invalidValue(String, String)
    case writeFailed(String, String)
    case verificationFailed(String)
    case restoreIncomplete([String])

    var errorDescription: String? {
        switch self {
        case .engineNotStarted(let reason):
            return "Не удалось открыть доступ hotd0g: \(reason). Проверь Siri и «Быстрые команды» и повтори; системный файл не изменён."
        case .emptyText(let field):
            return "Поле «\(field)» не может быть пустым."
        case .textTooLong(let field, let limit):
            return "«\(field)»: максимум \(limit) символов."
        case .textHasNewline(let field):
            return "«\(field)»: одна строка, без переносов."
        case .invalidValue(let field, let value):
            return "«\(field)»: недопустимое значение «\(value)»."
        case .writeFailed(let path, let reason):
            return "Ошибка записи «\(path)»: \(reason)"
        case .verificationFailed(let path):
            return "Не удалось подтвердить запись «\(path)» после сохранения."
        case .restoreIncomplete(let failures):
            return "Не все файлы восстановлены: " + failures.joined(separator: "; ")
        }
    }
}

struct StatusBarApplyResult {
    let text: String?
    let summary: String
}

struct StatusBarState {
    let appliedText: String?
    let hasBackup: Bool
    let hiddenWifi: Bool
    let hiddenVPN: Bool
    let hiddenBattery: Bool
    let summary: String
}

enum StatusBarText {
    static let maxLength = 99

    static func validate(_ raw: String) throws -> String {
        try validate(raw, field: "Текст", maxLength: maxLength)
    }

    static func validate(_ raw: String, field: String, maxLength limit: Int) throws -> String {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw StatusBarError.emptyText(field: field) }
        guard text.count <= limit else { throw StatusBarError.textTooLong(field, limit) }
        guard !text.contains(where: { $0.isNewline }) else { throw StatusBarError.textHasNewline(field) }
        return text
    }
}

/// Индексы пунктов строки состояния из Nugget (StatusBarItem).
enum StatusBarItemIndex {
    static let time = 0
    static let date = 1
    static let quietMode = 2
    static let cellularService = 6
    static let secondaryCellularService = 7
    static let wifi = 9
    static let battery = 12
    static let bluetooth = 16
    static let alarm = 18
    static let location = 21
    static let rotationLock = 22
    static let airPlay = 24
    static let carPlay = 26
    static let microphone = 28
    static let vpn = 29
    static let screenRecording = 44
}

/// Редактируемые поля бинарного архива. Все "nil" означает «не менять»,
/// пустая строка в текстовом поле — явный текст (если передан enable).
struct StatusBarSettings: Equatable {
    // Текстовые поля
    var carrier: String?
    var secondaryCarrier: String?
    var serviceBadge: String?
    var secondaryServiceBadge: String?
    var batteryDetail: String?
    var timeText: String?
    var dateText: String?
    var breadcrumb: String?
    var activity: String?

    // Числовые поля
    var networkType: Int?
    var secondaryNetworkType: Int?
    var signalBars: Int?
    var secondarySignalBars: Int?
    var wifiBars: Int?
    var batteryCapacity: Int?
    var batteryState: Int?
    var bluetoothBatteryCapacity: Int?
    var bluetoothConnected: Bool?
    var displayRawGSMSignal: Bool?
    var displayRawWifiSignal: Bool?
    var wifiLinkWarning: Bool?
    var secondaryCellularConfigured: Bool?
    var slowActivity: Bool?

    // Скрытие значков
    var hiddenItems: Set<Int> = []

    var isEmpty: Bool {
        carrier == nil && secondaryCarrier == nil && serviceBadge == nil
            && secondaryServiceBadge == nil && batteryDetail == nil
            && timeText == nil && dateText == nil && breadcrumb == nil && activity == nil
            && networkType == nil && secondaryNetworkType == nil && signalBars == nil
            && secondarySignalBars == nil && wifiBars == nil && batteryCapacity == nil
            && batteryState == nil && bluetoothBatteryCapacity == nil && bluetoothConnected == nil
            && displayRawGSMSignal == nil && displayRawWifiSignal == nil && wifiLinkWarning == nil
            && secondaryCellularConfigured == nil && slowActivity == nil
            && hiddenItems.isEmpty
    }

    var options: [String: Any] {
        var options: [String: Any] = ["hiddenItems": hiddenItems.sorted()]
        func text(_ value: String?, _ key: String) { if let value { options[key] = value } }
        func number(_ value: Int?, _ key: String) { if let value { options[key] = value } }
        func flag(_ value: Bool?, _ key: String) { if let value { options[key] = value ? 1 : 0 } }
        text(carrier, "carrier")
        text(secondaryCarrier, "secondaryCarrier")
        text(serviceBadge, "serviceBadge")
        text(secondaryServiceBadge, "secondaryServiceBadge")
        text(batteryDetail, "batteryDetail")
        text(timeText, "time")
        text(dateText, "date")
        text(breadcrumb, "breadcrumb")
        text(activity, "activity")
        number(networkType, "networkType")
        number(secondaryNetworkType, "secondaryNetworkType")
        number(signalBars, "signalBars")
        number(secondarySignalBars, "secondarySignalBars")
        number(wifiBars, "wifiBars")
        number(batteryCapacity, "batteryCapacity")
        number(batteryState, "batteryState")
        number(bluetoothBatteryCapacity, "bluetoothBatteryCapacity")
        flag(bluetoothConnected, "bluetoothConnected")
        flag(displayRawGSMSignal, "displayRawGSMSignal")
        flag(displayRawWifiSignal, "displayRawWifiSignal")
        flag(wifiLinkWarning, "wifiLinkWarning")
        flag(secondaryCellularConfigured, "secondaryCellularConfigured")
        flag(slowActivity, "slowActivity")
        return options
    }
}

struct StatusBarPreset: Identifiable, Equatable {
    let id: String
    let title: String
    let text: String
    let hidden: [Int]

    static let standard = StatusBarPreset(id: "standard", title: "Стандарт", text: "1", hidden: [])

    /// Готовые конфигурации: каждый пресет полностью задаёт набор скрытых пунктов,
    /// поэтому применяется поверх чистого оригинала, а не поверх прежних настроек.
    static let all: [StatusBarPreset] = [
        standard,
        StatusBarPreset(id: "clean", title: "Чистая",
                        text: "1",
                        hidden: [StatusBarItemIndex.vpn, StatusBarItemIndex.airPlay,
                                 StatusBarItemIndex.bluetooth, StatusBarItemIndex.screenRecording]),
        StatusBarPreset(id: "minimal", title: "Минимал",
                        text: "1",
                        hidden: Array(0...45)),
        StatusBarPreset(id: "gamer", title: "Геймерская",
                        text: "1",
                        hidden: [StatusBarItemIndex.wifi, StatusBarItemIndex.cellularService,
                                 StatusBarItemIndex.secondaryCellularService, StatusBarItemIndex.vpn,
                                 StatusBarItemIndex.carPlay]),
    ]
}

private struct StatusBarManifest: Codable {
    var appliedText: String? = nil
    var hiddenWifi = false
    var hiddenVPN = false
    var hiddenBattery = false
    var hasBackup = false
    var originalExisted = false
    var summary = ""

    private enum CodingKeys: String, CodingKey {
        case appliedText, hiddenWifi, hiddenVPN, hiddenBattery, hasBackup, originalExisted, summary
    }

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        appliedText = try container.decodeIfPresent(String.self, forKey: .appliedText)
        hiddenWifi = try container.decodeIfPresent(Bool.self, forKey: .hiddenWifi) ?? false
        hiddenVPN = try container.decodeIfPresent(Bool.self, forKey: .hiddenVPN) ?? false
        hiddenBattery = try container.decodeIfPresent(Bool.self, forKey: .hiddenBattery) ?? false
        hasBackup = try container.decodeIfPresent(Bool.self, forKey: .hasBackup) ?? false
        originalExisted = try container.decodeIfPresent(Bool.self, forKey: .originalExisted) ?? false
        summary = try container.decodeIfPresent(String.self, forKey: .summary) ?? ""
    }
}

final class StatusBarManager {
    static let shared = StatusBarManager()

    static let overridesDirectory = "/private/var/mobile/Library/SpringBoard"
    static let overridesName = "statusBarOverrides"
    static let overridesPath = overridesDirectory + "/" + overridesName

    /// Совместимость с прежним интерфейсом (Wi-Fi/VPN/батарея).
    static func legacySettings(carrier: String?, wifi: Bool = false, vpn: Bool = false, battery: Bool = false) -> StatusBarSettings {
        var settings = StatusBarSettings()
        settings.carrier = carrier
        if wifi { settings.hiddenItems.insert(StatusBarItemIndex.wifi) }
        if vpn { settings.hiddenItems.insert(StatusBarItemIndex.vpn) }
        if battery { settings.hiddenItems.insert(StatusBarItemIndex.battery) }
        return settings
    }

    private let lock = NSRecursiveLock()

    private var toolsDirectoryURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("TendiesTools/StatusBar", isDirectory: true)
    }
    private func backupURL(isolated: Bool = false) -> URL {
        toolsDirectoryURL.appendingPathComponent(isolated ? "statusBarOverrides.original.next" : "statusBarOverrides.original")
    }
    private var manifestURL: URL { toolsDirectoryURL.appendingPathComponent("manifest.json") }

    // MARK: - Состояние

    func currentState() -> StatusBarState {
        lock.lock()
        defer { lock.unlock() }
        let manifest = loadManifest()
        return StatusBarState(
            appliedText: manifest.appliedText,
            hasBackup: manifest.hasBackup,
            hiddenWifi: manifest.hiddenWifi,
            hiddenVPN: manifest.hiddenVPN,
            hiddenBattery: manifest.hiddenBattery,
            summary: manifest.summary
        )
    }

    /// Читает текущий непустой файл override-полей (для восстановления формы в UI).
    func readCurrentOverride() -> Data? {
        lock.lock()
        defer { lock.unlock() }
        guard Hotd0gEngine.isReady else { return nil }
        return try? Hotd0gEngine.withAccess(path: Self.overridesDirectory, requireWritable: false) { dir in
            let path = (dir as NSString).appendingPathComponent(Self.overridesName)
            guard FileManager.default.fileExists(atPath: path) else { return nil as Data? }
            return try? Data(contentsOf: URL(fileURLWithPath: path))
        }
    }

    // MARK: - Валидация полей

    func validated(_ raw: StatusBarSettings) throws -> StatusBarSettings {
        var s = raw
        func text(_ field: String?, limit: Int, name: String) throws -> String? {
            guard let field else { return nil }
            return try StatusBarText.validate(field, field: name, maxLength: limit)
        }
        s.carrier = try text(s.carrier, limit: 99, name: "Оператор")
        s.secondaryCarrier = try text(s.secondaryCarrier, limit: 99, name: "Второй оператор")
        s.serviceBadge = try text(s.serviceBadge, limit: 16, name: "Бейдж оператора")
        s.secondaryServiceBadge = try text(s.secondaryServiceBadge, limit: 16, name: "Бейдж второй SIM")
        s.batteryDetail = try text(s.batteryDetail, limit: 32, name: "Подпись батареи")
        s.timeText = try text(s.timeText, limit: 32, name: "Время")
        s.dateText = try text(s.dateText, limit: 64, name: "Дата")
        s.breadcrumb = try text(s.breadcrumb, limit: 80, name: "Хлебная крошка")
        s.activity = try text(s.activity, limit: 32, name: "Активность")
        try Self.check(s.networkType, 0...15, "Сеть")
        try Self.check(s.secondaryNetworkType, 0...15, "Сеть второй SIM")
        try Self.check(s.signalBars, 0...5, "Сигнал сотовой сети")
        try Self.check(s.secondarySignalBars, 0...5, "Сигнал второй SIM")
        try Self.check(s.wifiBars, 0...3, "Сигнал Wi-Fi")
        try Self.check(s.batteryCapacity, 0...100, "Заряд")
        try Self.check(s.batteryState, 0...3, "Состояние зарядки")
        try Self.check(s.bluetoothBatteryCapacity, 0...100, "Заряд Bluetooth")
        return s
    }

    private static func check(_ value: Int?, _ range: ClosedRange<Int>, _ name: String) throws {
        guard let value else { return }
        guard range.contains(value) else { throw StatusBarError.invalidValue(name, "\(value)") }
    }

    // MARK: - Применение

    /// Каждое применение собирается из сохранённого оригинала: переключатели и
    /// поля, которых нет в `settings`, возвращают исходное состояние. Оригинал
    /// сохраняется один раз, до первой записи, и не перезаписывается.
    func apply(_ input: StatusBarSettings, onLog: @escaping (String) -> Void = { _ in }) throws -> StatusBarApplyResult {
        let settings = try validated(input)
        if settings.isEmpty {
            return try restore(onLog: onLog)
        }

        lock.lock()
        defer { lock.unlock() }

        var manifest = loadManifest()
        try ensureEngine(onLog: onLog)

        do {
            try Hotd0gEngine.withAccess(path: Self.overridesDirectory, createDir: true, requireWritable: true) { dir in
                let path = (dir as NSString).appendingPathComponent(Self.overridesName)
                let fm = FileManager.default
                let existing = fm.fileExists(atPath: path) ? try? Data(contentsOf: URL(fileURLWithPath: path)) : nil

                if !manifest.hasBackup {
                    try fm.createDirectory(at: toolsDirectoryURL, withIntermediateDirectories: true)
                    let destination = backupURL()
                    if let existing {
                        let staging = backupURL(isolated: true)
                        try? fm.removeItem(at: staging)
                        do {
                            try (existing as NSData).write(to: staging, options: [])
                            let staged = try Data(contentsOf: staging)
                            guard staged == existing else { throw StatusBarError.verificationFailed(staging.path) }
                            try fm.moveItem(at: staging, to: destination)
                        } catch let error as StatusBarError {
                            try? fm.removeItem(at: staging)
                            throw error
                        } catch {
                            try? fm.removeItem(at: staging)
                            throw StatusBarError.writeFailed(destination.path, "не удалось сохранить оригинал: \(error.localizedDescription)")
                        }
                        manifest.originalExisted = true
                    } else {
                        manifest.originalExisted = false
                    }
                    manifest.hasBackup = true
                    try saveManifest(manifest)
                }

                let originalRecord = StatusBarManager.loadBackupSync(fm: fm)
                let original: Data? = try Self.unwrap(originalRecord, path: backupURL().path)
                if manifest.originalExisted && original == nil {
                    throw StatusBarError.restoreIncomplete(["резервная копия \(backupURL().path) отсутствует"])
                }
                let base: Data? = manifest.originalExisted ? original : nil
                guard var updated = hd_statusbar_apply_options(base, settings.options) else {
                    throw StatusBarError.writeFailed(path, "не удалось сформировать данные")
                }
                guard let readOptions = hd_statusbar_read_options(updated) else {
                    throw StatusBarError.verificationFailed(path)
                }
                try Self.verify(readOptions, matches: settings)
                updated = try StatusBarManager.writeAndVerify(updated, to: path, fm: fm)
            }
        } catch let error as StatusBarError {
            throw error
        } catch {
            throw StatusBarError.writeFailed(Self.overridesPath, error.localizedDescription)
        }

        manifest.appliedText = settings.carrier
        manifest.hiddenWifi = settings.hiddenItems.contains(StatusBarItemIndex.wifi)
        manifest.hiddenVPN = settings.hiddenItems.contains(StatusBarItemIndex.vpn)
        manifest.hiddenBattery = settings.hiddenItems.contains(StatusBarItemIndex.battery)
        let detail = Self.describe(settings)
        manifest.summary = detail
        try saveManifest(manifest)

        onLog("Status Bar: \(detail). Перезапускаю SpringBoard…")
        ResolutionManager.restartSpringBoard(onLog: onLog)
        return StatusBarApplyResult(text: settings.carrier, summary: "Применено: \(detail). Respring запрошен…")
    }

    /// Выключает все изменения: возвращает сохранённый оригинальный
    /// statusBarOverrides либо удаляет созданный файл.
    func restore(onLog: @escaping (String) -> Void = { _ in }) throws -> StatusBarApplyResult {
        lock.lock()
        defer { lock.unlock() }

        var manifest = loadManifest()
        guard manifest.hasBackup else {
            manifest = StatusBarManifest()
            try? saveManifest(manifest)
            return StatusBarApplyResult(text: nil, summary: "Оригинал уже активен: резервной копии нет.")
        }

        try ensureEngine(onLog: onLog)
        let record = StatusBarManager.loadBackupSync(fm: .default)
        let original: Data? = try Self.unwrap(record, path: backupURL().path)

        do {
            try Hotd0gEngine.withAccess(path: Self.overridesDirectory, createDir: true, requireWritable: true) { dir in
                let path = (dir as NSString).appendingPathComponent(Self.overridesName)
                let fm = FileManager.default
                if let original {
                    _ = try StatusBarManager.writeAndVerify(original, to: path, fm: fm)
                } else if fm.fileExists(atPath: path) {
                    try fm.removeItem(atPath: path)
                }
            }
        } catch let error as StatusBarError {
            throw error
        } catch {
            throw StatusBarError.restoreIncomplete(["\(Self.overridesPath): \(error.localizedDescription)"])
        }

        try? FileManager.default.removeItem(at: backupURL())
        manifest = StatusBarManifest()
        try? saveManifest(manifest)
        onLog("Оригинальный statusBarOverrides восстановлен. Перезапускаю SpringBoard…")
        ResolutionManager.restartSpringBoard(onLog: onLog)
        return StatusBarApplyResult(text: nil, summary: "Оригинальное состояние строки состояния восстановлено. Respring запрошен…")
    }

    // MARK: - Файловые операции

    /// .some(nil) — оригинального файла не было; nil — файл есть, но не читается.
    private static func loadBackupSync(fm: FileManager) -> Data?? {
        let path = Self.staticBackupPath
        guard fm.fileExists(atPath: path) else { return .some(nil) }
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else { return nil }
        return .some(data)
    }

    private static func unwrap(_ record: Data??, path: String) throws -> Data? {
        guard let record else {
            throw StatusBarError.restoreIncomplete(["не читается \(path)"])
        }
        return record
    }

    /// Сверяет прочитанное из только что созданных байтов с ожидаемыми полями.
    private static func verify(_ read: [String: Any], matches settings: StatusBarSettings) throws {
        func text(_ key: String, _ expected: String?) throws {
            guard let expected else { return }
            guard (read[key] as? String) == expected else { throw StatusBarError.verificationFailed("поле \(key)") }
        }
        func number(_ key: String, _ expected: Int?) throws {
            guard let expected else { return }
            guard (read[key] as? Int) == expected else { throw StatusBarError.verificationFailed("поле \(key)") }
        }
        try text("carrier", settings.carrier)
        try text("secondaryCarrier", settings.secondaryCarrier)
        try text("serviceBadge", settings.serviceBadge)
        try text("secondaryServiceBadge", settings.secondaryServiceBadge)
        try text("batteryDetail", settings.batteryDetail)
        try text("time", settings.timeText)
        try text("date", settings.dateText)
        try text("breadcrumb", settings.breadcrumb)
        try text("activity", settings.activity)
        try number("networkType", settings.networkType)
        try number("secondaryNetworkType", settings.secondaryNetworkType)
        try number("signalBars", settings.signalBars)
        try number("secondarySignalBars", settings.secondarySignalBars)
        try number("wifiBars", settings.wifiBars)
        try number("batteryCapacity", settings.batteryCapacity)
        try number("batteryState", settings.batteryState)
        try number("bluetoothBatteryCapacity", settings.bluetoothBatteryCapacity)
        let hidden = (read["hiddenItems"] as? [Int]) ?? []
        guard Set(hidden) == settings.hiddenItems else { throw StatusBarError.verificationFailed("hiddenItems") }
    }

    private static var staticBackupPath: String {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("TendiesTools/StatusBar/statusBarOverrides.original").path
    }

    @discardableResult
    private static func writeAndVerify(_ data: Data, to path: String, fm: FileManager) throws -> Data {
        do {
            try data.write(to: URL(fileURLWithPath: path), options: .atomic)
        } catch {
            try data.write(to: URL(fileURLWithPath: path), options: [])
        }
        guard let readBack = try? Data(contentsOf: URL(fileURLWithPath: path)), readBack == data else {
            throw StatusBarError.verificationFailed(path)
        }
        return readBack
    }

    // MARK: - Манифест и движок

    private func loadManifest() -> StatusBarManifest {
        guard let data = try? Data(contentsOf: manifestURL),
              let manifest = try? JSONDecoder().decode(StatusBarManifest.self, from: data) else {
            return StatusBarManifest()
        }
        return manifest
    }

    private func saveManifest(_ manifest: StatusBarManifest) throws {
        try FileManager.default.createDirectory(at: toolsDirectoryURL, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(manifest)
        try data.write(to: manifestURL, options: .atomic)
    }

    private func ensureEngine(onLog: @escaping (String) -> Void) throws {
        if !Hotd0gEngine.isReady {
            onLog("Запуск hotd0g…")
            do {
                try Hotd0gEngine.prepare()
            } catch {
                throw StatusBarError.engineNotStarted(error.localizedDescription)
            }
        }
        guard Hotd0gEngine.isReady else {
            throw StatusBarError.engineNotStarted("движок не запущен")
        }
    }

    static func describe(_ settings: StatusBarSettings) -> String {
        var parts: [String] = []
        if let carrier = settings.carrier { parts.append("оператор «\(carrier)»") }
        if let secondary = settings.secondaryCarrier { parts.append("второй оператор «\(secondary)»") }
        if let badge = settings.serviceBadge { parts.append("бейдж «\(badge)»") }
        if let network = settings.networkType { parts.append("сеть \(network)") }
        if let secondaryNetwork = settings.secondaryNetworkType { parts.append("вторая сеть \(secondaryNetwork)") }
        if let bars = settings.signalBars { parts.append("сигнал \(bars)/5") }
        if let secondaryBars = settings.secondarySignalBars { parts.append("сигнал SIM2 \(secondaryBars)/5") }
        if let wifi = settings.wifiBars { parts.append("Wi-Fi \(wifi)/3") }
        if let capacity = settings.batteryCapacity { parts.append("заряд \(capacity)%") }
        if let state = settings.batteryState { parts.append("состояние заряда \(state)") }
        if let detail = settings.batteryDetail { parts.append("подпись батареи «\(detail)»") }
        if let time = settings.timeText { parts.append("время «\(time)»") }
        if let date = settings.dateText { parts.append("дата «\(date)»") }
        if let crumb = settings.breadcrumb { parts.append("крошка «\(crumb)»") }
        if !settings.hiddenItems.isEmpty { parts.append("скрыто значков: \(settings.hiddenItems.count)") }
        return parts.isEmpty ? "без изменений" : parts.joined(separator: ", ")
    }
}
