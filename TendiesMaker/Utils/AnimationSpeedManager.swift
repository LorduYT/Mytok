// Animation Speed: скорость анимаций открытия/закрытия приложений через
// ключ UIAnimationDragCoefficient в пользовательском домене com.apple.UIKit.
// Nugget и Cowabunga Lite пишут этот ключ в /var/Managed Preferences/mobile/
// com.apple.UIKit.plist, но этот каталог вне разрешённых hotd0g путей
// (/private/var/mobile/{Containers,Media,Library}). Поэтому используется
// пользовательская копия домена:
// /private/var/mobile/Library/Preferences/com.apple.UIKit.plist.
// Коэффициент обратен множителю скорости: 2x → 0.5, 3x → 0.3333…, 0.5x → 2.0.
// Оригинал сохраняется в контейнере приложения; после записи сбрасывается кэш
// cfprefsd и перезапускается SpringBoard.
import Foundation

enum AnimationSpeedError: LocalizedError {
    case engineNotStarted
    case invalidSpeed(Double)
    case invalidPlist(String)
    case writeFailed(String, String)
    case verificationFailed

    var errorDescription: String? {
        switch self {
        case .engineNotStarted:
            return "Не удалось запустить hotd0g. Включи Siri и «Быстрые команды» и повтори."
        case .invalidSpeed(let speed):
            return "Недопустимая скорость анимаций: \(speed)."
        case .invalidPlist(let path):
            return "Не удалось прочитать «\(path)»."
        case .writeFailed(let path, let reason):
            return "Ошибка записи «\(path)»: \(reason)"
        case .verificationFailed:
            return "Не удалось подтвердить запись скорости анимаций."
        }
    }
}

struct AnimationSpeedApplyResult {
    let speed: Double
    let summary: String
}

private struct AnimationSpeedManifest: Codable {
    var appliedSpeed: Double? = nil
    var hasBackup = false
    var originalExisted = false

    private enum CodingKeys: String, CodingKey {
        case appliedSpeed, hasBackup, originalExisted
    }

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        appliedSpeed = try container.decodeIfPresent(Double.self, forKey: .appliedSpeed)
        hasBackup = try container.decodeIfPresent(Bool.self, forKey: .hasBackup) ?? false
        originalExisted = try container.decodeIfPresent(Bool.self, forKey: .originalExisted) ?? false
    }
}

final class AnimationSpeedManager {
    static let shared = AnimationSpeedManager()

    static let prefsDirectory = "/private/var/mobile/Library/Preferences"
    static let plistName = "com.apple.UIKit.plist"
    static let plistPath = prefsDirectory + "/" + plistName
    static let dragKey = "UIAnimationDragCoefficient"

    /// Множители скорости, доступные в интерфейсе.
    static let speedOptions: [Double] = [0.5, 1.0, 2.0, 3.0, 4.0, 5.0]
    static let defaultSpeed: Double = 1.0

    static func dragCoefficient(forSpeed speed: Double) -> Double {
        1.0 / speed
    }

    static func speedLabel(_ speed: Double) -> String {
        guard speed.isFinite, speed > 0 else { return "—" }
        // Formatting avoids an Int conversion trap for non-finite or oversized stored values.
        return String(format: speed == speed.rounded() ? "%.0fx" : "%.1fx", speed)
    }

    private let lock = NSRecursiveLock()

    private var toolsDirectoryURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("TendiesTools/AnimationSpeed", isDirectory: true)
    }
    private var backupURL: URL {
        toolsDirectoryURL.appendingPathComponent("com.apple.UIKit.plist.original")
    }
    private var manifestURL: URL {
        toolsDirectoryURL.appendingPathComponent("manifest.json")
    }

    /// Скорость, применённая этим приложением; 1x по умолчанию.
    var currentSpeed: Double {
        lock.lock()
        defer { lock.unlock() }
        let saved = loadManifest().appliedSpeed ?? Self.defaultSpeed
        return Self.speedOptions.contains(saved) ? saved : Self.defaultSpeed
    }

    func apply(speed: Double, onLog: (String) -> Void = { _ in }) throws -> AnimationSpeedApplyResult {
        guard speed.isFinite, Self.speedOptions.contains(speed) else { throw AnimationSpeedError.invalidSpeed(speed) }
        if speed == Self.defaultSpeed {
            return try restore(onLog: onLog)
        }

        lock.lock()
        defer { lock.unlock() }

        try ensureEngine(onLog: onLog)
        var manifest = loadManifest()
        let coefficient = Self.dragCoefficient(forSpeed: speed)

        do {
            try Hotd0gEngine.withAccess(path: Self.prefsDirectory, createDir: true, requireWritable: true) { dir in
                let path = (dir as NSString).appendingPathComponent(Self.plistName)
                let fm = FileManager.default
                let existed = fm.fileExists(atPath: path)
                var dict: [String: Any] = [:]

                if existed {
                    let data = try Data(contentsOf: URL(fileURLWithPath: path))
                    guard let object = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
                          let existing = object as? [String: Any] else {
                        throw AnimationSpeedError.invalidPlist(path)
                    }
                    dict = existing
                    if !manifest.hasBackup {
                        try fm.createDirectory(at: toolsDirectoryURL, withIntermediateDirectories: true)
                        try data.write(to: backupURL, options: .atomic)
                    }
                } else if !manifest.hasBackup {
                    try fm.createDirectory(at: toolsDirectoryURL, withIntermediateDirectories: true)
                }
                if !manifest.hasBackup {
                    manifest.hasBackup = true
                    manifest.originalExisted = existed
                    try saveManifest(manifest)
                }

                dict[Self.dragKey] = coefficient
                let out: Data
                do {
                    out = try PropertyListSerialization.data(fromPropertyList: dict, format: .binary, options: 0)
                } catch {
                    throw AnimationSpeedError.writeFailed(path, error.localizedDescription)
                }
                do {
                    try out.write(to: URL(fileURLWithPath: path), options: .atomic)
                } catch {
                    try out.write(to: URL(fileURLWithPath: path), options: [])
                }
                guard let readBack = try? Data(contentsOf: URL(fileURLWithPath: path)),
                      let object = try? PropertyListSerialization.propertyList(from: readBack, options: [], format: nil),
                      let saved = object as? [String: Any],
                      let savedNumber = saved[Self.dragKey] as? NSNumber,
                      abs(savedNumber.doubleValue - coefficient) < 1e-9 else {
                    throw AnimationSpeedError.verificationFailed
                }
                onLog("UIKit: \(Self.dragKey) = \(coefficient) (скорость \(Self.speedLabel(speed))).")
            }
        } catch let error as AnimationSpeedError {
            throw error
        } catch {
            throw AnimationSpeedError.writeFailed(Self.plistPath, error.localizedDescription)
        }

        manifest.appliedSpeed = speed
        try saveManifest(manifest)
        onLog("Сбрасываю кэш настроек и перезапускаю SpringBoard…")
        ResolutionManager.flushPreferencesCache(onLog: onLog)
        ResolutionManager.restartSpringBoard(onLog: onLog)
        return AnimationSpeedApplyResult(
            speed: speed,
            summary: "Скорость анимаций \(Self.speedLabel(speed)) применена. Respring запрошен…"
        )
    }

    func restore(onLog: (String) -> Void = { _ in }) throws -> AnimationSpeedApplyResult {
        lock.lock()
        defer { lock.unlock() }

        var manifest = loadManifest()
        guard manifest.hasBackup else {
            manifest.appliedSpeed = nil
            try? saveManifest(manifest)
            return AnimationSpeedApplyResult(
                speed: Self.defaultSpeed,
                summary: "Стандартная скорость анимаций уже активна: резервной копии нет."
            )
        }

        try ensureEngine(onLog: onLog)
        do {
            try Hotd0gEngine.withAccess(path: Self.prefsDirectory, createDir: true, requireWritable: true) { dir in
                let path = (dir as NSString).appendingPathComponent(Self.plistName)
                let fm = FileManager.default
                if manifest.originalExisted {
                    let data = try Data(contentsOf: backupURL)
                    do {
                        try data.write(to: URL(fileURLWithPath: path), options: .atomic)
                    } catch {
                        try data.write(to: URL(fileURLWithPath: path), options: [])
                    }
                    guard let readBack = try? Data(contentsOf: URL(fileURLWithPath: path)), readBack == data else {
                        throw AnimationSpeedError.verificationFailed
                    }
                } else if fm.fileExists(atPath: path) {
                    try fm.removeItem(atPath: path)
                }
                onLog("Оригинальный com.apple.UIKit.plist восстановлен.")
            }
        } catch let error as AnimationSpeedError {
            throw error
        } catch {
            throw AnimationSpeedError.writeFailed(Self.plistPath, error.localizedDescription)
        }

        try? FileManager.default.removeItem(at: backupURL)
        manifest = AnimationSpeedManifest()
        try? saveManifest(manifest)
        onLog("Сбрасываю кэш настроек и перезапускаю SpringBoard…")
        ResolutionManager.flushPreferencesCache(onLog: onLog)
        ResolutionManager.restartSpringBoard(onLog: onLog)
        return AnimationSpeedApplyResult(
            speed: Self.defaultSpeed,
            summary: "Стандартная скорость анимаций (1x) восстановлена. Respring запрошен…"
        )
    }

    private func loadManifest() -> AnimationSpeedManifest {
        guard let data = try? Data(contentsOf: manifestURL),
              let manifest = try? JSONDecoder().decode(AnimationSpeedManifest.self, from: data) else {
            return AnimationSpeedManifest()
        }
        return manifest
    }

    private func saveManifest(_ manifest: AnimationSpeedManifest) throws {
        try FileManager.default.createDirectory(at: toolsDirectoryURL, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(manifest)
        try data.write(to: manifestURL, options: .atomic)
    }

    private func ensureEngine(onLog: (String) -> Void) throws {
        if !Hotd0gEngine.isReady {
            onLog("Запуск hotd0g…")
            do { try Hotd0gEngine.prepare() } catch { throw AnimationSpeedError.engineNotStarted }
        }
        guard Hotd0gEngine.isReady else { throw AnimationSpeedError.engineNotStarted }
    }
}
