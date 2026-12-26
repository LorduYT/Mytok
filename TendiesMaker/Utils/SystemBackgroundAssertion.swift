import Foundation
import UIKit

/// Удержание процесса в фоне на время короткой системной записи.
/// iOS даёт около 30 секунд после сворачивания; запись в statusBarOverrides и
/// preferences короткая, но без этого флага система могла выгрузить приложение
/// посреди записи, и пользователь видел вылет/недописанный файл.
final class SystemBackgroundAssertion {
    private static let lock = NSLock()
    private static var shared: SystemBackgroundAssertion?

    /// Удерживает фон, пока хотя бы одна запись выполняется.
    static func begin() {
        lock.lock()
        defer { lock.unlock() }
        if shared == nil { shared = SystemBackgroundAssertion() }
    }

    static func finish() {
        lock.lock()
        let instance = shared
        shared = nil
        lock.unlock()
        instance?.end()
    }

    private var identifier: UIBackgroundTaskIdentifier = .invalid

    init(reason: String = "PocketForge system write") {
        identifier = UIApplication.shared.beginBackgroundTask(withName: reason) { [weak self] in
            self?.end()
        }
    }

    func end() {
        guard identifier != .invalid else { return }
        let current = identifier
        identifier = .invalid
        UIApplication.shared.endBackgroundTask(current)
    }

    deinit { end() }
}
