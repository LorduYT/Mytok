// Работа с системным /private/var/containers/Shared/SystemGroup/systemgroup.com.apple.mobilegestaltcache/Library/Caches/com.apple.MobileGestalt.plist
// через worse_query. Ключи CacheExtra и логика применения соответствуют
// WorkTweaks v10.0 / mond / Nugget (GPL-3.0 / AGPL-3.0).
import Foundation
import Darwin
import MachO

enum MobileGestaltError: LocalizedError {
    case unsupportedOS(String)
    case fileMissing(String)
    case invalidPlist
    case missingCacheExtra
    case missingCacheData
    case missingBackup
    case backupFailed(String)
    case invalidBackup(String)
    case cacheDataOffsetUnavailable(String)
    case cacheDataUnexpectedValue(key: String, value: Int)
    case writeFailed(String)
    case verificationFailed(String)

    var errorDescription: String? {
        switch self {
        case .unsupportedOS(let message):
            return message
        case .fileMissing(let path):
            return "Файл не найден: \(path)."
        case .invalidPlist:
            return "MobileGestalt.plist не удалось разобрать как список свойств. Ничего не записано."
        case .missingCacheExtra:
            return "В MobileGestalt.plist отсутствует CacheExtra. Ничего не записано."
        case .missingCacheData:
            return "В MobileGestalt.plist отсутствует CacheData. Патч CacheData недоступен."
        case .missingBackup:
            return "Резервная копия оригинала ещё не создана. Сначала загрузи MobileGestalt."
        case .backupFailed(let reason):
            return "Не удалось сохранить резервную копию: \(reason)."
        case .invalidBackup(let reason):
            return "Резервная копия повреждена или неполна: \(reason). Ничего не записано."
        case .cacheDataOffsetUnavailable(let key):
            return "CacheData: не найдено смещение для ключа \(key). Патч не поддерживается на этой версии iOS/устройстве."
        case .cacheDataUnexpectedValue(let key, let value):
            return "CacheData: неожиданное текущее значение \(value) для \(key). Запись отменена для безопасности."
        case .writeFailed(let reason):
            return "Ошибка записи MobileGestalt.plist: \(reason)"
        case .verificationFailed(let reason):
            return "Проверка записанных данных не пройдена: \(reason)"
        }
    }
}

struct GestaltManifest: Codable {
    var originalSaved = false
    var lastApplied: Date?
    var enabledToggleIDs: [String] = []
    var lowPower: String = GestaltCatalog.LowPowerChoice.original.rawValue
    var subtype: String = GestaltCatalog.Subtype.original.rawValue
    var customDeviceName: String?
    var productType: String?
    var modelNumber: String?
    var regionSuffix: String?
    var ipadosMode = false
    var internalFeatures = false
}

struct GestaltSelection {
    var enabledToggleIDs: Set<String>
    var lowPower: GestaltCatalog.LowPowerChoice
    var subtype: GestaltCatalog.Subtype
    var customDeviceName: String?
    var productType: String?
    var modelNumber: String?
    var regionSuffix: String?
    var inPlaceWrite: Bool

    /// iPadOS Mode и Internal Features — это переключатели каталога,
    /// но применять их нужно бинарным патчем CacheData.
    var ipadosMode: Bool {
        get { enabledToggleIDs.contains(GestaltCatalog.ipadosToggleID) }
        set {
            if newValue { enabledToggleIDs.insert(GestaltCatalog.ipadosToggleID) }
            else { enabledToggleIDs.remove(GestaltCatalog.ipadosToggleID) }
        }
    }

    var internalFeatures: Bool {
        get { enabledToggleIDs.contains(GestaltCatalog.internalFeaturesToggleID) }
        set {
            if newValue { enabledToggleIDs.insert(GestaltCatalog.internalFeaturesToggleID) }
            else { enabledToggleIDs.remove(GestaltCatalog.internalFeaturesToggleID) }
        }
    }
}

struct GestaltSnapshot {
    let cacheExtra: [String: Any]
    let originalCacheExtra: [String: Any]
    let manifest: GestaltManifest
    let originalSaved: Bool
    let backupSavedThisLoad: Bool
    let ipadosCachePatchAvailable: Bool
    let internalFeaturesCachePatchAvailable: Bool
}

struct GestaltApplyResult {
    let summary: String
    let logLines: [String]
}

enum PlistFileWriter {
    /// Inode записи проверяется по байтам. Ошибка write, fsync, read/verify означает,
    /// что живой файл мог измениться; вызывающий не должен сразу повторять запись.
    private struct VerificationError: LocalizedError {
        let reason: String
        var errorDescription: String? { reason }
    }

    /// Атомарная замена через staging в том же каталоге; старые права переносятся до replace.
    static func writeAtomic(_ data: Data, to path: String) throws {
        let fm = FileManager.default
        let target = URL(fileURLWithPath: path)
        let temp = target.deletingLastPathComponent()
            .appendingPathComponent(".\(target.lastPathComponent).\(UUID().uuidString).tmp")
        try data.write(to: temp, options: [.withoutOverwriting])
        do {
            if let attrs = try? fm.attributesOfItem(atPath: path),
               let permissions = attrs[.posixPermissions] {
                try fm.setAttributes([.posixPermissions: permissions], ofItemAtPath: temp.path)
            }
            if fm.fileExists(atPath: path) {
                _ = try fm.replaceItemAt(target, withItemAt: temp)
            } else {
                try fm.moveItem(at: temp, to: target)
            }
        } catch {
            try? fm.removeItem(at: temp)
            throw error
        }
    }

    /// Запись в тот же inode (open/ftruncate/write/fsync) с проверкой чтением и
    /// откатом к исходным байтам при ошибке. Так iOS реже пересоздаёт кэш.
    static func writeInPlace(_ data: Data, to path: String) throws {
        let original = try Data(contentsOf: URL(fileURLWithPath: path))
        let fd = path.withCString { open($0, O_RDWR | O_CLOEXEC | O_NOFOLLOW) }
        guard fd >= 0 else {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno), userInfo: [NSLocalizedDescriptionKey: "open: errno \(errno)"])
        }
        defer { close(fd) }

        do {
            guard ftruncate(fd, 0) == 0 else {
                throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno), userInfo: [NSLocalizedDescriptionKey: "ftruncate: errno \(errno)"])
            }
            try writeAll(fd, data)
            guard fsync(fd) == 0 else {
                throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno), userInfo: [NSLocalizedDescriptionKey: "fsync: errno \(errno)"])
            }
            guard lseek(fd, 0, SEEK_SET) >= 0 else {
                throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno), userInfo: [NSLocalizedDescriptionKey: "lseek: errno \(errno)"])
            }
            let verify = try readAll(fd)
            guard verify == data else {
                throw VerificationError(reason: "прочитанные байты не совпали с предназначенными для записи (до замены backup)")
            }
        } catch {
            // Откат к исходным байтам.
            if ftruncate(fd, 0) == 0, lseek(fd, 0, SEEK_SET) >= 0 {
                try? writeAll(fd, original)
                _ = fsync(fd)
            }
            throw error
        }
    }

    private static func writeAll(_ fd: Int32, _ data: Data) throws {
        guard !data.isEmpty else { return }
        try data.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            var offset = 0
            while offset < data.count {
                let n = write(fd, base.advanced(by: offset), data.count - offset)
                if n > 0 {
                    offset += n
                    continue
                }
                if n < 0 && errno == EINTR { continue }
                throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno), userInfo: [NSLocalizedDescriptionKey: "write: errno \(errno)"])
            }
        }
    }

    private static func readAll(_ fd: Int32) throws -> Data {
        var result = Data()
        var buffer = [UInt8](repeating: 0, count: 64 * 1024)
        while true {
            let n = buffer.withUnsafeMutableBytes { read(fd, $0.baseAddress, $0.count) }
            if n > 0 {
                result.append(buffer, count: n)
                continue
            }
            if n == 0 { return result }
            if errno == EINTR { continue }
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno), userInfo: [NSLocalizedDescriptionKey: "read: errno \(errno)"])
        }
    }
}

/// Находит смещения значений ключей внутри CacheData так же, как mond:
/// ключ ищется в __TEXT,__cstring libMobileGestalt.dylib, затем в __AUTH_CONST/
/// __DATA_CONST __const ищется указатель на строку ключа; младшие 16 бит слова
/// по смещению 0x9a от указателя дают номер слота (смещение = slot << 3).
final class GestaltCacheDataLocator {
    static let shared = GestaltCacheDataLocator()

    private var cache: [String: Int] = [:]
    private let lock = NSLock()

    func offset(for key: String) -> Int? {
        lock.lock()
        defer { lock.unlock() }
        if let cached = cache[key] { return cached == 0 ? nil : cached }
        let value = resolve(key) ?? 0
        cache[key] = value
        return value == 0 ? nil : value
    }

    private func resolve(_ key: String) -> Int? {
        let libPath = "/usr/lib/libMobileGestalt.dylib"
        dlopen(libPath, RTLD_GLOBAL)

        var header: UnsafePointer<mach_header_64>?
        let imageCount = _dyld_image_count()
        if imageCount > 0 {
            for index in 0..<imageCount {
                guard let name = _dyld_get_image_name(index) else { continue }
                let path = String(cString: name)
                if path == libPath || path.hasSuffix("/libMobileGestalt.dylib") {
                    header = unsafeBitCast(_dyld_get_image_header(index), to: UnsafePointer<mach_header_64>.self)
                    break
                }
            }
        }
        guard let header else { return nil }

        var textSize: UInt = 0
        guard let cstring = getsectiondata(header, "__TEXT", "__cstring", &textSize), textSize > 0 else { return nil }
        let text = UnsafeRawBufferPointer(start: UnsafeRawPointer(cstring), count: Int(textSize))
        let keyBytes = Array(key.utf8)

        // v27: bounded scan. The old code used String(cString:) on a raw pointer
        // and could read past the section if the last string was not terminated;
        // the following const scan also read 2 bytes at +0x9a without checking
        // that the index was still inside the section. Both could crash on a
        // different iOS build with a differently sized __cstring/__const.
        var keyOffset: Int?
        var cursor = 0
        while cursor < text.count {
            var length = 0
            while cursor + length < text.count, text[cursor + length] != 0 { length += 1 }
            // Unterminated tail: stop instead of reading beyond the section.
            guard cursor + length < text.count else { break }
            if length == keyBytes.count {
                var equal = true
                for i in 0..<length where text[cursor + i] != keyBytes[i] {
                    equal = false
                    break
                }
                if equal {
                    keyOffset = cursor
                    break
                }
            }
            cursor += length + 1
        }
        guard let keyOffset else { return nil }

        var constSize: UInt = 0
        var constData = getsectiondata(header, "__AUTH_CONST", "__const", &constSize)
        if constData == nil {
            constData = getsectiondata(header, "__DATA_CONST", "__const", &constSize)
        }
        guard let constData, constSize >= MemoryLayout<UInt>.size else { return nil }

        let constBytes = UnsafeRawBufferPointer(start: UnsafeRawPointer(constData), count: Int(constSize))
        let entries = Int(constSize) / MemoryLayout<UInt>.size
        let wanted = UInt(bitPattern: cstring) + UInt(keyOffset)
        // На arm64e указатели в __AUTH_CONST подписаны PAC; адрес лежит
        // в младших 48 битах. Сравниваем и напрямую, и по маске.
        let pacMask: UInt = 0x0000_FFFF_FFFF_FFFF
        let wantedMasked = wanted & pacMask
        let slotOffset = 0x9a
        let slotEnd = slotOffset + MemoryLayout<UInt16>.size

        for index in 0..<entries {
            let base = index * MemoryLayout<UInt>.size
            // Need both the pointer word and the 2-byte slot word inside the section.
            guard base + slotEnd <= Int(constSize) else { break }
            let candidate = constBytes.loadUnaligned(fromByteOffset: base, as: UInt.self)
            let matches = candidate == wanted || (candidate & pacMask) == wantedMasked
            guard matches else { continue }
            let slot = constBytes.loadUnaligned(fromByteOffset: base + slotOffset, as: UInt16.self)
            let value = Int(slot) << 3
            // Sanity limit: CacheData is far smaller than 64 MiB.
            if value > 0, value < 64 * 1024 * 1024 { return value }
        }
        return nil
    }
}

private enum GestaltCacheData {
    static func intValue(in data: Data, at offset: Int) -> Int? {
        guard offset >= 0, offset + MemoryLayout<Int>.size <= data.count else { return nil }
        return data.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return nil }
            var value: Int = 0
            memcpy(&value, base.advanced(by: offset), MemoryLayout<Int>.size)
            return value
        }
    }

    @discardableResult
    static func setInt(_ value: Int, in data: inout Data, at offset: Int) -> Bool {
        guard offset >= 0, offset + MemoryLayout<Int>.size <= data.count else { return false }
        var copy = value
        data.withUnsafeMutableBytes { raw in
            guard let base = raw.baseAddress else { return }
            memcpy(base.advanced(by: offset), &copy, MemoryLayout<Int>.size)
        }
        return true
    }
}

final class MobileGestaltManager {
    static let shared = MobileGestaltManager()

    static let cachesDirectory = "/private/var/containers/Shared/SystemGroup/systemgroup.com.apple.mobilegestaltcache/Library/Caches"
    static let plistPath = cachesDirectory + "/com.apple.MobileGestalt.plist"

    private let lock = NSRecursiveLock()

    /// Доступ к SystemGroup: сначала worse_query через App Group, при отказе
    /// containermanagerd (код -5, -1 и т. п., например у непереподписанного IPA)
    /// автоматически используется резервный маршрут hotd0g через PhotosFileProvider.
    private func withSystemGroupAccess<T>(
        onLog: (String) -> Void,
        body: (String) throws -> T
    ) throws -> T {
        do {
            return try WorseQueryEngine.withAccess(target: Self.cachesDirectory) { path in
                onLog("Доступ worse_query к SystemGroup получен.")
                return try body(path)
            }
        } catch let error as WorseQueryError {
            // Пробуем hotd0g при любом отказе worse_query, включая -255:
            // песочница может скрывать существующий путь SystemGroup, а
            // резервный маршрут сам проверит наличие и доступ.
            onLog("worse_query не сработал: \(error.localizedDescription)")
            onLog("Пробую резервный доступ hotd0g к SystemGroup (PhotosFileProvider)…")
            return try Hotd0gEngine.withAccess(
                path: Self.cachesDirectory,
                createDir: false,
                requireWritable: true
            ) { path in
                onLog("Доступ hotd0g к SystemGroup подтверждён.")
                return try body(path)
            }
        }
    }

    private var toolsDirectoryURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("TendiesTools/MobileGestalt", isDirectory: true)
    }

    private var backupURL: URL {
        toolsDirectoryURL.appendingPathComponent("Original-MobileGestalt.plist")
    }

    private var manifestURL: URL {
        toolsDirectoryURL.appendingPathComponent("manifest.json")
    }

    var hasBackup: Bool {
        FileManager.default.fileExists(atPath: backupURL.path)
    }

    // MARK: - Manifest

    private func loadManifest() -> GestaltManifest {
        guard let data = try? Data(contentsOf: manifestURL),
              let manifest = try? JSONDecoder().decode(GestaltManifest.self, from: data) else {
            return GestaltManifest()
        }
        return manifest
    }

    private func saveManifest(_ manifest: GestaltManifest) throws {
        try FileManager.default.createDirectory(at: toolsDirectoryURL, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(manifest)
        try data.write(to: manifestURL, options: .atomic)
    }

    private func parsePlist(_ data: Data) throws -> [String: Any] {
        guard let object = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let dict = object as? [String: Any] else {
            throw MobileGestaltError.invalidPlist
        }
        return dict
    }

    private func loadCurrentFile() throws -> Data {
        guard FileManager.default.fileExists(atPath: Self.plistPath) else {
            throw MobileGestaltError.fileMissing(Self.plistPath)
        }
        return try Data(contentsOf: URL(fileURLWithPath: Self.plistPath))
    }

    private func parsedBackup(_ data: Data) throws -> [String: Any] {
        let object: Any
        do {
            object = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
        } catch {
            throw MobileGestaltError.invalidBackup("не удалось разобрать plist резервной копии: \(error.localizedDescription)")
        }
        guard let dict = object as? [String: Any] else {
            throw MobileGestaltError.invalidBackup("корневой объект резервной копии не словарь")
        }
        return dict
    }

    private func parsedBackupExtra(_ data: Data) throws -> [String: Any] {
        guard let extra = try parsedBackup(data)["CacheExtra"] as? [String: Any] else {
            throw MobileGestaltError.invalidBackup("в резервной копии отсутствует словарь CacheExtra")
        }
        return extra
    }

    /// Существующую копию не удаляем и не перезаписываем. Staging создаётся без
    /// overwrite, читается обратно и переносится под финальным именем.
    private func prepareOriginalBackup(
        from data: Data,
        cacheExtra: [String: Any],
        onLog: (String) -> Void
    ) throws -> (data: Data, created: Bool) {
        guard data.count > 0, data.count < 64 * 1024 * 1024 else {
            throw MobileGestaltError.invalidPlist
        }
        if FileManager.default.fileExists(atPath: backupURL.path) {
            let backup: Data
            do {
                backup = try Data(contentsOf: backupURL)
            } catch {
                throw MobileGestaltError.invalidBackup("чтение резервной копии: \(error.localizedDescription)")
            }
            _ = try parsedBackupExtra(backup)
            return (backup, false)
        }
        let staging = toolsDirectoryURL.appendingPathComponent(".Original-MobileGestalt.\(UUID().uuidString).tmp")
        do {
            try FileManager.default.createDirectory(at: toolsDirectoryURL, withIntermediateDirectories: true)
            try data.write(to: staging, options: [.withoutOverwriting])
            let saved = try Data(contentsOf: staging)
            guard saved == data else {
                throw MobileGestaltError.backupFailed("прочитанные байты резервной копии не совпали с оригиналом")
            }
            // Не заменяем уже существующий backup при гонке создания.
            try FileManager.default.moveItem(at: staging, to: backupURL)
        } catch {
            try? FileManager.default.removeItem(at: staging)
            if case MobileGestaltError.backupFailed = error { throw error }
            throw MobileGestaltError.backupFailed(Self.describe(error))
        }
        onLog("Оригинальный MobileGestalt сохранён в резервную копию.")
        return (data, true)
    }

    // MARK: - Load

    func loadSnapshot(onLog: (String) -> Void = { _ in }) throws -> GestaltSnapshot {
        lock.lock()
        defer { lock.unlock() }

        return try withSystemGroupAccess(onLog: onLog) { _ in
            let data = try loadCurrentFile()
            let dict = try parsePlist(data)
            guard let cacheExtra = dict["CacheExtra"] as? [String: Any] else {
                throw MobileGestaltError.missingCacheExtra
            }

            let (originalData, savedBackup) = try prepareOriginalBackup(
                from: data, cacheExtra: cacheExtra, onLog: onLog
            )
            var manifest = loadManifest()
            if !manifest.originalSaved {
                manifest.originalSaved = true
                do { try saveManifest(manifest) } catch { onLog("Предупреждение: не удалось сохранить manifest.json: \(error.localizedDescription)") }
            }

            let originalCacheExtra = try parsedBackupExtra(originalData)

            let locator = GestaltCacheDataLocator.shared
            let ipadosAvailable = locator.offset(for: GestaltCatalog.ipadOSModeKey) != nil
            let internalAvailable = GestaltCatalog.internalFeaturesKeys.allSatisfy { locator.offset(for: $0) != nil }

            onLog("MobileGestalt загружен: ключей CacheExtra — \(cacheExtra.count).")
            return GestaltSnapshot(
                cacheExtra: cacheExtra,
                originalCacheExtra: originalCacheExtra,
                manifest: manifest,
                originalSaved: savedBackup || manifest.originalSaved,
                backupSavedThisLoad: savedBackup,
                ipadosCachePatchAvailable: ipadosAvailable,
                internalFeaturesCachePatchAvailable: internalAvailable
            )
        }
    }

    // MARK: - Apply

    func apply(selection: GestaltSelection, onLog: @escaping (String) -> Void = { _ in }) throws -> GestaltApplyResult {
        lock.lock()
        defer { lock.unlock() }

        guard WorseQueryEngine.supportState != .unsupported else {
            throw MobileGestaltError.unsupportedOS(Self.unsupportedMessage)
        }

        var logs: [String] = []
        let emit: (String) -> Void = { line in
            logs.append(line)
            onLog(line)
        }

        if WorseQueryEngine.supportState == .partial {
            emit("Внимание: на iOS 27.3 worse_query может быть закрыт Apple (начиная с 27.3 beta 2).")
        }
        if selection.ipadosMode {
            emit("iPadOS Mode: применяю CacheExtra-ключи и CacheData-патч. Высокий риск!")
        }
        if selection.internalFeatures {
            emit("Internal Features: применяю CacheData-патч. Высокий риск!")
        }

        return try withSystemGroupAccess(onLog: emit) { _ in
            let currentData = try loadCurrentFile()
            let currentDict = try parsePlist(currentData)
            guard let currentExtra = currentDict["CacheExtra"] as? [String: Any] else {
                throw MobileGestaltError.missingCacheExtra
            }
            guard let currentCacheData = currentDict["CacheData"] as? Data else {
                if selection.ipadosMode || selection.internalFeatures {
                    throw MobileGestaltError.missingCacheData
                }
                return try finishApplyWithoutCacheData(
                    selection: selection,
                    currentData: currentData,
                    currentDict: currentDict,
                    currentExtra: currentExtra,
                    emit: emit,
                    logs: { logs }
                )
            }
            return try applyWithCacheData(
                selection: selection,
                currentData: currentData,
                currentDict: currentDict,
                currentExtra: currentExtra,
                currentCacheData: currentCacheData,
                emit: emit,
                logs: { logs }
            )
        }
    }

    private func applyWithCacheData(
        selection: GestaltSelection,
        currentData: Data,
        currentDict: [String: Any],
        currentExtra: [String: Any],
        currentCacheData: Data,
        emit: (String) -> Void,
        logs: () -> [String]
    ) throws -> GestaltApplyResult {
        // Повреждённую копию не подменяем текущим (уже изменённым) состоянием.
        var manifest = loadManifest()
        let (originalData, _) = try prepareOriginalBackup(from: currentData, cacheExtra: currentExtra, onLog: emit)
        let originalDict = try parsedBackup(originalData)
        if !manifest.originalSaved {
            manifest.originalSaved = true
        }
        let originalExtra = try parsedBackupExtra(originalData)
        let originalCacheData = originalDict["CacheData"] as? Data

        var updatedExtra = currentExtra
        var updatedCacheData = currentCacheData

        // 1. Переключатели CacheExtra. Выключенный переключатель возвращает
        // оригинальное значение ключа (или удаляет ключ, если его не было).
        for toggle in GestaltCatalog.toggles {
            if selection.enabledToggleIDs.contains(toggle.id) {
                for (key, value) in toggle.changes {
                    updatedExtra[key] = value.propertyListValue
                }
            } else {
                for key in toggle.changes.keys {
                    if let original = originalExtra[key] {
                        updatedExtra[key] = original
                    } else {
                        updatedExtra.removeValue(forKey: key)
                    }
                }
            }
        }
        emit("Обработано переключателей: \(selection.enabledToggleIDs.count) из \(GestaltCatalog.toggles.count).")

        // 2. Liquid Glass Low-Performance Mode.
        let lowPowerKey = GestaltCatalog.liquidGlassLowPowerKey
        switch selection.lowPower {
        case .original:
            restoreKey(lowPowerKey, in: &updatedExtra, from: originalExtra)
        case .on:
            updatedExtra[lowPowerKey] = NSNumber(value: 1)
        case .off:
            updatedExtra[lowPowerKey] = NSNumber(value: 0)
        }

        // 3. Субтип изображения устройства (Dynamic Island) и имя устройства.
        let artworkKey = GestaltCatalog.artworkKey
        let subtypeKey = GestaltCatalog.artworkSubtypeKey
        let descriptionKey = GestaltCatalog.artworkDescriptionKey
        var artwork = updatedExtra[artworkKey] as? [String: Any] ?? [:]
        let originalArtwork = originalExtra[artworkKey] as? [String: Any] ?? [:]
        if let subtypeValue = selection.subtype.value {
            artwork[subtypeKey] = NSNumber(value: subtypeValue)
        } else if let original = originalArtwork[subtypeKey] {
            artwork[subtypeKey] = original
        } else {
            artwork.removeValue(forKey: subtypeKey)
        }
        let customName = (selection.customDeviceName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !customName.isEmpty {
            artwork[descriptionKey] = customName
        } else if let original = originalArtwork[descriptionKey] {
            artwork[descriptionKey] = original
        } else {
            artwork.removeValue(forKey: descriptionKey)
        }
        if artwork.isEmpty {
            if let original = originalExtra[artworkKey] {
                updatedExtra[artworkKey] = original
            } else {
                updatedExtra.removeValue(forKey: artworkKey)
            }
        } else {
            updatedExtra[artworkKey] = artwork
        }

        // 4. Спуфинг модели, номера модели и региона.
        applyOverride(GestaltCatalog.productTypeKey, value: selection.productType, extra: &updatedExtra, original: originalExtra)
        applyOverride(GestaltCatalog.modelNumberKey, value: selection.modelNumber, extra: &updatedExtra, original: originalExtra)
        applyOverride(GestaltCatalog.regionSuffixKey, value: selection.regionSuffix, extra: &updatedExtra, original: originalExtra)

        // 5. CacheData-патчи: iPadOS Mode и Internal Features.
        let locator = GestaltCacheDataLocator.shared
        if selection.ipadosMode {
            guard let offset = locator.offset(for: GestaltCatalog.ipadOSModeKey) else {
                throw MobileGestaltError.cacheDataOffsetUnavailable(GestaltCatalog.ipadOSModeKey)
            }
            guard let currentValue = GestaltCacheData.intValue(in: updatedCacheData, at: offset) else {
                throw MobileGestaltError.cacheDataOffsetUnavailable(GestaltCatalog.ipadOSModeKey)
            }
            guard currentValue == 1 || currentValue == 3 else {
                throw MobileGestaltError.cacheDataUnexpectedValue(key: GestaltCatalog.ipadOSModeKey, value: currentValue)
            }
            guard GestaltCacheData.setInt(3, in: &updatedCacheData, at: offset) else {
                throw MobileGestaltError.cacheDataOffsetUnavailable(GestaltCatalog.ipadOSModeKey)
            }
            emit("CacheData: iPadOS Mode = 3.")
        } else if let offset = locator.offset(for: GestaltCatalog.ipadOSModeKey) {
            // Возвращаем исходное значение слота iPadOS Mode.
            if let originalValue = originalCacheData.flatMap({ GestaltCacheData.intValue(in: $0, at: offset) }) {
                _ = GestaltCacheData.setInt(originalValue, in: &updatedCacheData, at: offset)
            } else if let currentValue = GestaltCacheData.intValue(in: updatedCacheData, at: offset), currentValue == 3 {
                _ = GestaltCacheData.setInt(1, in: &updatedCacheData, at: offset)
            }
        }

        for key in GestaltCatalog.internalFeaturesKeys {
            guard let offset = locator.offset(for: key) else {
                if selection.internalFeatures {
                    throw MobileGestaltError.cacheDataOffsetUnavailable(key)
                }
                continue
            }
            if selection.internalFeatures {
                guard let currentValue = GestaltCacheData.intValue(in: updatedCacheData, at: offset) else {
                    throw MobileGestaltError.cacheDataOffsetUnavailable(key)
                }
                guard currentValue == 0 || currentValue == 1 else {
                    throw MobileGestaltError.cacheDataUnexpectedValue(key: key, value: currentValue)
                }
                guard GestaltCacheData.setInt(1, in: &updatedCacheData, at: offset) else {
                    throw MobileGestaltError.cacheDataOffsetUnavailable(key)
                }
            } else if let originalValue = originalCacheData.flatMap({ GestaltCacheData.intValue(in: $0, at: offset) }) {
                _ = GestaltCacheData.setInt(originalValue, in: &updatedCacheData, at: offset)
            } else if let currentValue = GestaltCacheData.intValue(in: updatedCacheData, at: offset), currentValue == 1 {
                _ = GestaltCacheData.setInt(0, in: &updatedCacheData, at: offset)
            }
        }
        if selection.internalFeatures {
            emit("CacheData: Internal Features = 1.")
        }

        // 6. Сборка и запись plist.
        var updatedDict = currentDict
        updatedDict["CacheExtra"] = updatedExtra
        updatedDict["CacheData"] = updatedCacheData
        let newData: Data
        do {
            newData = try PropertyListSerialization.data(fromPropertyList: updatedDict, format: .binary, options: 0)
        } catch {
            throw MobileGestaltError.writeFailed("сериализация plist: \(error.localizedDescription)")
        }
        // v27: round-trip check before the system file is touched. If the new
        // plist cannot be parsed back with the same CacheExtra keys, the old
        // file must stay intact instead of being overwritten with a broken one.
        guard newData.count < 64 * 1024 * 1024,
              let roundTrip = try? parsePlist(newData),
              let roundTripExtra = roundTrip["CacheExtra"] as? [String: Any],
              roundTripExtra.count == updatedExtra.count else {
            throw MobileGestaltError.writeFailed("проверка сериализации перед записью не пройдена — системный файл не изменён")
        }
        try write(data: newData, inPlace: selection.inPlaceWrite, emit: emit)

        // 7. Проверка записанного файла.
        let verifyData = try loadCurrentFile()
        let verifyDict = try parsePlist(verifyData)
        guard let verifyExtra = verifyDict["CacheExtra"] as? [String: Any] else {
            throw MobileGestaltError.verificationFailed("CacheExtra отсутствует после записи")
        }
        for key in expectedExtraKeys(selection: selection) {
            if let expected = updatedExtra[key] {
                let actual = verifyExtra[key]
                if !plistValuesEqual(expected, actual) {
                    throw MobileGestaltError.verificationFailed("ключ \(key) не совпал после записи")
                }
            } else if verifyExtra[key] != nil {
                throw MobileGestaltError.verificationFailed("ключ \(key) должен был быть удалён")
            }
        }
        if let artwork = updatedExtra[artworkKey] as? [String: Any],
           let verifyArtwork = verifyExtra[artworkKey] as? [String: Any] {
            for (subkey, value) in artwork {
                if !plistValuesEqual(value, verifyArtwork[subkey]) {
                    throw MobileGestaltError.verificationFailed("\(artworkKey).\(subkey) не совпал после записи")
                }
            }
        }
        if selection.ipadosMode || selection.internalFeatures {
            guard let verifyCacheData = verifyDict["CacheData"] as? Data, verifyCacheData == updatedCacheData else {
                throw MobileGestaltError.verificationFailed("CacheData не совпал после записи")
            }
        }

        // 8. Манифест.
        manifest.lastApplied = Date()
        manifest.enabledToggleIDs = Array(selection.enabledToggleIDs).sorted()
        manifest.lowPower = selection.lowPower.rawValue
        manifest.subtype = selection.subtype.rawValue
        manifest.customDeviceName = customName.isEmpty ? nil : customName
        manifest.productType = trimmedOrNil(selection.productType)
        manifest.modelNumber = trimmedOrNil(selection.modelNumber)
        manifest.regionSuffix = trimmedOrNil(selection.regionSuffix)
        manifest.ipadosMode = selection.ipadosMode
        manifest.internalFeatures = selection.internalFeatures
        do {
            try saveManifest(manifest)
        } catch {
            emit("Предупреждение: не удалось обновить manifest.json: \(error.localizedDescription)")
        }

        emit("MobileGestalt.plist успешно перезаписан и проверен чтением.")
        var summary = "Твики записаны в MobileGestalt.plist. Полностью перезагрузи iPhone (Respring недостаточно)."
        if WorseQueryEngine.supportState == .partial {
            summary += " На iOS 27.3 изменения могут не примениться, если Apple закрыла worse_query."
        }
        return GestaltApplyResult(summary: summary, logLines: logs())
    }

    private func finishApplyWithoutCacheData(
        selection: GestaltSelection,
        currentData: Data,
        currentDict: [String: Any],
        currentExtra: [String: Any],
        emit: (String) -> Void,
        logs: () -> [String]
    ) throws -> GestaltApplyResult {
        // CacheData не затрагивается, но CacheExtra и backup валидируются так же.
        var manifest = loadManifest()
        let (originalData, _) = try prepareOriginalBackup(from: currentData, cacheExtra: currentExtra, onLog: emit)
        let originalExtra = try parsedBackupExtra(originalData)
        if !manifest.originalSaved { manifest.originalSaved = true }
        var updatedExtra = currentExtra

        for toggle in GestaltCatalog.toggles {
            if selection.enabledToggleIDs.contains(toggle.id) {
                for (key, value) in toggle.changes {
                    updatedExtra[key] = value.propertyListValue
                }
            } else {
                for key in toggle.changes.keys {
                    if let original = originalExtra[key] {
                        updatedExtra[key] = original
                    } else {
                        updatedExtra.removeValue(forKey: key)
                    }
                }
            }
        }

        let lowPowerKey = GestaltCatalog.liquidGlassLowPowerKey
        switch selection.lowPower {
        case .original: restoreKey(lowPowerKey, in: &updatedExtra, from: originalExtra)
        case .on: updatedExtra[lowPowerKey] = NSNumber(value: 1)
        case .off: updatedExtra[lowPowerKey] = NSNumber(value: 0)
        }

        let artworkKey = GestaltCatalog.artworkKey
        let subtypeKey = GestaltCatalog.artworkSubtypeKey
        let descriptionKey = GestaltCatalog.artworkDescriptionKey
        var artwork = updatedExtra[artworkKey] as? [String: Any] ?? [:]
        let originalArtwork = originalExtra[artworkKey] as? [String: Any] ?? [:]
        if let subtypeValue = selection.subtype.value {
            artwork[subtypeKey] = NSNumber(value: subtypeValue)
        } else if let original = originalArtwork[subtypeKey] {
            artwork[subtypeKey] = original
        } else {
            artwork.removeValue(forKey: subtypeKey)
        }
        let customName = (selection.customDeviceName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !customName.isEmpty {
            artwork[descriptionKey] = customName
        } else if let original = originalArtwork[descriptionKey] {
            artwork[descriptionKey] = original
        } else {
            artwork.removeValue(forKey: descriptionKey)
        }
        if artwork.isEmpty {
            if let original = originalExtra[artworkKey] {
                updatedExtra[artworkKey] = original
            } else {
                updatedExtra.removeValue(forKey: artworkKey)
            }
        } else {
            updatedExtra[artworkKey] = artwork
        }
        applyOverride(GestaltCatalog.productTypeKey, value: selection.productType, extra: &updatedExtra, original: originalExtra)
        applyOverride(GestaltCatalog.modelNumberKey, value: selection.modelNumber, extra: &updatedExtra, original: originalExtra)
        applyOverride(GestaltCatalog.regionSuffixKey, value: selection.regionSuffix, extra: &updatedExtra, original: originalExtra)

        var updatedDict = currentDict
        updatedDict["CacheExtra"] = updatedExtra
        let newData: Data
        do {
            newData = try PropertyListSerialization.data(fromPropertyList: updatedDict, format: .binary, options: 0)
        } catch {
            throw MobileGestaltError.writeFailed("сериализация plist: \(error.localizedDescription)")
        }
        guard newData.count < 64 * 1024 * 1024,
              let roundTrip = try? parsePlist(newData),
              let roundTripExtra = roundTrip["CacheExtra"] as? [String: Any],
              roundTripExtra.count == updatedExtra.count else {
            throw MobileGestaltError.writeFailed("проверка сериализации перед записью не пройдена — системный файл не изменён")
        }
        try write(data: newData, inPlace: selection.inPlaceWrite, emit: emit)

        let verifyData = try loadCurrentFile()
        let verifyDict = try parsePlist(verifyData)
        guard let verifyExtra = verifyDict["CacheExtra"] as? [String: Any] else {
            throw MobileGestaltError.verificationFailed("CacheExtra отсутствует после записи")
        }
        for key in expectedExtraKeys(selection: selection) {
            if let expected = updatedExtra[key] {
                if !plistValuesEqual(expected, verifyExtra[key]) {
                    throw MobileGestaltError.verificationFailed("ключ \(key) не совпал после записи")
                }
            } else if verifyExtra[key] != nil {
                throw MobileGestaltError.verificationFailed("ключ \(key) должен был быть удалён")
            }
        }

        manifest.lastApplied = Date()
        manifest.enabledToggleIDs = Array(selection.enabledToggleIDs).sorted()
        manifest.lowPower = selection.lowPower.rawValue
        manifest.subtype = selection.subtype.rawValue
        manifest.customDeviceName = customName.isEmpty ? nil : customName
        manifest.productType = trimmedOrNil(selection.productType)
        manifest.modelNumber = trimmedOrNil(selection.modelNumber)
        manifest.regionSuffix = trimmedOrNil(selection.regionSuffix)
        manifest.ipadosMode = false
        manifest.internalFeatures = false
        do { try saveManifest(manifest) } catch { emit("Предупреждение: не удалось сохранить manifest.json: \(error.localizedDescription)") }

        emit("MobileGestalt.plist успешно перезаписан и проверен чтением.")
        return GestaltApplyResult(
            summary: "Твики записаны в MobileGestalt.plist. Полностью перезагрузи iPhone (Respring недостаточно).",
            logLines: logs()
        )
    }

    // MARK: - Revert

    func revert(onLog: @escaping (String) -> Void = { _ in }) throws -> GestaltApplyResult {
        lock.lock()
        defer { lock.unlock() }

        guard WorseQueryEngine.supportState != .unsupported else {
            throw MobileGestaltError.unsupportedOS(Self.unsupportedMessage)
        }
        guard FileManager.default.fileExists(atPath: backupURL.path) else {
            throw MobileGestaltError.missingBackup
        }
        let backup: Data
        do {
            backup = try Data(contentsOf: backupURL)
        } catch {
            throw MobileGestaltError.invalidBackup("чтение резервной копии: \(error.localizedDescription)")
        }
        _ = try parsedBackupExtra(backup)

        var logs: [String] = []
        let emit: (String) -> Void = { line in
            logs.append(line)
            onLog(line)
        }

        try withSystemGroupAccess(onLog: emit) { _ in
            // Не смешивать fallback с live rewrite и не маскировать несовпадение чтения.
            // Staging + replace не переписывает живой кэш по частям при неудачном readback.
            try PlistFileWriter.writeAtomic(backup, to: Self.plistPath)
            emit("Восстановление выполнено атомарной заменой файла.")
            let verify = try loadCurrentFile()
            guard verify == backup else {
                throw MobileGestaltError.verificationFailed("файл после восстановления не совпал с резервной копией")
            }
            emit("Оригинальный MobileGestalt.plist восстановлен и проверен.")
        }

        var manifest = GestaltManifest()
        manifest.originalSaved = true
        try? saveManifest(manifest)

        return GestaltApplyResult(
            summary: "Оригинальный MobileGestalt восстановлен. Полностью перезагрузи iPhone, чтобы изменения вступили в силу.",
            logLines: logs
        )
    }

    // MARK: - Helpers

    static var unsupportedMessage: String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        let label = "iOS \(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
        return "worse_query работает на iOS 26.x–27.2.x и 27.3 beta 1; начиная с 27.3 beta 2 Apple закрыла уязвимость. Приложение не блокирует попытку заранее и показывает точную ошибку движка. Текущая версия: \(label)."
    }

    private func write(data: Data, inPlace: Bool, emit: (String) -> Void) throws {
        do {
            if inPlace {
                do {
                    try PlistFileWriter.writeInPlace(data, to: Self.plistPath)
                    emit("Запись выполнена in-place (тот же inode).")
                    return
                } catch {
                    // Причина важна и после успешной замены: откат мог вернуть только данные.
                    emit("In-place запись не подтверждена (\(Self.describe(error))), пробую атомарную замену.")
                }
            }
            do {
                try PlistFileWriter.writeAtomic(data, to: Self.plistPath)
                emit("Запись выполнена атомарной заменой файла.")
            } catch {
                throw MobileGestaltError.writeFailed(Self.describe(error))
            }
        } catch {
            throw error
        }
    }

    private static func describe(_ error: Error) -> String {
        if let error = error as? MobileGestaltError { return error.errorDescription ?? String(describing: error) }
        return (error as NSError).localizedDescription
    }

    private func restoreKey(_ key: String, in extra: inout [String: Any], from original: [String: Any]) {
        if let value = original[key] {
            extra[key] = value
        } else {
            extra.removeValue(forKey: key)
        }
    }

    private func applyOverride(_ key: String, value: String?, extra: inout [String: Any], original: [String: Any]) {
        let trimmed = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            restoreKey(key, in: &extra, from: original)
        } else {
            extra[key] = trimmed
        }
    }

    private func trimmedOrNil(_ value: String?) -> String? {
        let trimmed = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func expectedExtraKeys(selection: GestaltSelection) -> [String] {
        var keys = Set<String>()
        for toggle in GestaltCatalog.toggles {
            if selection.enabledToggleIDs.contains(toggle.id) {
                keys.formUnion(toggle.changes.keys)
            } else {
                keys.formUnion(toggle.changes.keys)
            }
        }
        keys.insert(GestaltCatalog.liquidGlassLowPowerKey)
        keys.insert(GestaltCatalog.productTypeKey)
        keys.insert(GestaltCatalog.modelNumberKey)
        keys.insert(GestaltCatalog.regionSuffixKey)
        keys.insert(GestaltCatalog.artworkKey)
        return Array(keys)
    }

    private func plistValuesEqual(_ lhs: Any?, _ rhs: Any?) -> Bool {
        switch (lhs, rhs) {
        case (nil, nil):
            return true
        case (let l?, let r?):
            if let l = l as? NSObject, let r = r as? NSObject {
                return l.isEqual(r)
            }
            return false
        default:
            return false
        }
    }
}
