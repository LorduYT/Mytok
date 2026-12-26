// Обёртка над worse_query (https://github.com/forcequitOS/worse_query, GPL-3.0).
// Даёт приложению доступ к /private/var/containers/Shared/SystemGroup/* на iOS 27,
// используя App Group из TendiesMaker.entitlements.
import Foundation

enum WorseQueryError: LocalizedError {
    case appGroupUnavailable
    case targetMissing(String)
    case functionsMissing
    case queryCreateFailed
    case symlinkFailed
    case queryRejected
    case sandboxRefused
    case handleNegative(Int64)

    var errorDescription: String? {
        switch self {
        case .appGroupUnavailable:
            return "App Group group.com.tendiesmaker.app недоступна. При подписи IPA должно быть включено право App Groups (entitlements com.apple.security.application-groups)."
        case .targetMissing(let path):
            return "Целевой путь не существует: \(path)."
        case .functionsMissing:
            return "Системные функции containermanagerd не найдены. Эта версия iOS не поддерживается."
        case .queryCreateFailed:
            return "containermanagerd не создал запрос доступа."
        case .symlinkFailed:
            return "Не удалось создать временную символическую ссылку в контейнере App Group."
        case .queryRejected:
            return "containermanagerd не вернул контейнер App Group (код -5). Проверено оба набора флагов. Проверь, что подписанный IPA сохранил право App Groups для group.com.tendiesmaker.app; точная причина отказа без журнала устройства не определяется."
        case .sandboxRefused:
            return "Не удалось получить или использовать sandbox-расширение (код -6). Проверено оба набора флагов. Возможны отказ ядра, пустой токен или незавершённое восстановление Caches в App Group."
        case .handleNegative(let code):
            return "worse_query завершился с кодом \(code)."
        }
    }
}

enum WorseQueryEngine {
    /// Должен совпадать с массивом com.apple.security.application-groups в TendiesMaker.entitlements.
    static let appGroupID = "group.com.tendiesmaker.app"

    private static let lock = NSRecursiveLock()

    /// Известные версии:
    /// - iOS 27.0–27.2.x: worse_query работает (supported);
    /// - iOS 27.3: работает до beta 2, начиная с 27.3 beta 2 Apple закрыла дыру (partial);
    /// - iOS 26.x: worse_query работает (по данным Erosion/WQFiles), но запись
    ///   MobileGestalt на iOS 26 может не применяться (partial);
    /// - остальные версии: не блокируем заранее, а пробуем — точную причину
    ///   отказа покажет сам движок (untested). Раньше любая версия кроме 27
    ///   сразу помечалась «неподдерживаемая iOS», из-за чего Tweaks нельзя было
    ///   даже попробовать.
    enum SupportState: Equatable {
        case supported
        case partial
        case untested
        case unsupported
    }

    static var supportState: SupportState {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        if v.majorVersion == 27 {
            if v.minorVersion <= 2 { return .supported }
            if v.minorVersion == 3 { return .partial }
            return .untested
        }
        if v.majorVersion == 26 { return .partial }
        if v.majorVersion < 15 { return .unsupported }
        return .untested
    }

    static var isSupported: Bool {
        supportState != .unsupported
    }

    static var osVersionLabel: String {
        "iOS \(ProcessInfo.processInfo.operatingSystemVersionString.replacingOccurrences(of: "Version ", with: ""))"
    }

    /// Краткое описание состояния для карточки-предупреждения в Tweaks.
    static var supportNotice: (title: String, text: String, isWarning: Bool) {
        switch supportState {
        case .supported:
            return ("", "", false)
        case .partial:
            let v = ProcessInfo.processInfo.operatingSystemVersion
            if v.majorVersion == 26 {
                return (
                    "iOS 26 — без гарантии записи",
                    "worse_query на iOS 26 работает, но Apple ограничила запись MobileGestalt: применение может быть отклонено или не дать эффекта. Попытка безопасна — оригинал сохраняется в резервную копию, откат доступен.",
                    true
                )
            }
            return (
                "iOS 27.3 — без гарантии",
                "worse_query работает на iOS 27.0–27.2.x и 27.3 beta 1. Начиная с 27.3 beta 2 Apple закрыла уязвимость: запрос может быть отклонён, тогда изменения не применятся. Попытка всё равно выполняется.",
                true
            )
        case .untested:
            let v = ProcessInfo.processInfo.operatingSystemVersion
            if v.majorVersion == 27 {
                return (
                    "iOS 27.4+ — вероятно закрыто",
                    "Начиная с 27.3 beta 2 Apple закрыла worse_query. Применение, скорее всего, будет отклонено, но приложение не блокирует попытку и покажет точную ошибку движка.",
                    true
                )
            }
            return (
                "Версия iOS не проверялась",
                "\(osVersionLabel): приложение не блокирует применение и попробует выполнить запрос через worse_query. Если движок или система недоступны, появится точная ошибка; оригинальный MobileGestalt сохраняется в резервную копию.",
                true
            )
        case .unsupported:
            return (
                "Неподдерживаемая версия iOS",
                "Нужна iOS 15 или новее. Текущая версия: \(osVersionLabel).",
                true
            )
        }
    }


    static var isAppGroupAvailable: Bool {
        wq_group_available(appGroupID)
    }

    /// Даёт доступ к `target` через sandbox-расширение worse_query и вызывает
    /// `body`. Пока body выполняется, доступ к target (и его подпутям) открыт.
    static func withAccess<T>(
        target: String,
        altFlags: Bool = false,
        createDir: Bool = false,
        body: (String) throws -> T
    ) throws -> T {
        lock.lock()
        defer { lock.unlock() }

        // v33 слал только один набор флагов. Автор worse_query и swiss-knife
        // подбирают флаг запроса; при отказе пробуем второй набор до входа в body.
        var handle = wq_acquire(target, appGroupID, altFlags, createDir)
        if handle < 0 && (handle == -5 || handle == -6) && !target.isEmpty {
            handle = wq_acquire(target, appGroupID, !altFlags, createDir)
        }
        if handle < 0 {
            switch handle {
            case -255: throw WorseQueryError.targetMissing(target)
            case -1: throw WorseQueryError.appGroupUnavailable
            case -2: throw WorseQueryError.functionsMissing
            case -3: throw WorseQueryError.queryCreateFailed
            case -4: throw WorseQueryError.symlinkFailed
            case -5: throw WorseQueryError.queryRejected
            case -6: throw WorseQueryError.sandboxRefused
            default: throw WorseQueryError.handleNegative(handle)
            }
        }
        defer { wq_release(handle) }
        return try body(target)
    }
}
