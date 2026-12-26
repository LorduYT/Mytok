import SwiftUI
import UIKit

enum PocketForgeRuntime {
    private static var previousExceptionHandler: NSUncaughtExceptionHandler?
    private static var crashHandlerInstalled = false
    static func installCrashHandlers() {
        guard !crashHandlerInstalled else { return }
        crashHandlerInstalled = true
        previousExceptionHandler = NSGetUncaughtExceptionHandler()
        NSSetUncaughtExceptionHandler { exception in
            let diagnostics = """
            [PocketForge] Uncaught \(exception.name.rawValue)
            \(exception.reason ?? "unknown exception")
            \(exception.callStackSymbols.joined(separator: "\n"))
            \(Thread.callStackSymbols.joined(separator: "\n"))
            """
            NSLog("%@", diagnostics)
            PocketForgeRuntime.previousExceptionHandler?(exception)
        }
    }
}

@main
struct TendiesMakerApp: App {
    init() { PocketForgeRuntime.installCrashHandlers() }
    var body: some Scene {
        WindowGroup {
            AppRootView()
                .preferredColorScheme(.dark)
        }
    }
}
