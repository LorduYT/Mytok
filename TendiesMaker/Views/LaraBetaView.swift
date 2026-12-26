import SwiftUI
import UniformTypeIdentifiers

/// Куда записывается выбранный шрифт. Пути и имена резервных копий фиксированы:
/// именно их перезаписывает lara-совместимый VFS-слой.
enum TerminusFontTarget: String, CaseIterable, Identifiable {
    case sfUI
    case sfUIItalic
    case sfUIMono

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sfUI: return "SF UI"
        case .sfUIItalic: return "SF UI Italic"
        case .sfUIMono: return "SF Mono"
        }
    }

    var systemPath: String {
        switch self {
        case .sfUI: return "/System/Library/Fonts/Core/SFUI.ttf"
        case .sfUIItalic: return "/System/Library/Fonts/Core/SFUIItalic.ttf"
        case .sfUIMono: return "/System/Library/Fonts/Core/SFUIMono.ttf"
        }
    }

    var backupName: String {
        switch self {
        case .sfUI: return "SFUI.ttf.orig"
        case .sfUIItalic: return "SFUIItalic.ttf.orig"
        case .sfUIMono: return "SFUIMono.ttf.orig"
        }
    }
}

private enum TerminusFonts {
    static let backupDirectoryName = "TerminusFontBackups"
    static let importDirectoryName = "TerminusFonts"

    static var applicationSupport: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("PocketForge", isDirectory: true)
    }

    static var backupDirectory: URL {
        applicationSupport.appendingPathComponent(backupDirectoryName, isDirectory: true)
    }

    static var importDirectory: URL {
        applicationSupport.appendingPathComponent(importDirectoryName, isDirectory: true)
    }
}

@MainActor
final class TerminusTweaksModel: ObservableObject {
    @Published var statusLine = "Не подготовлено"
    @Published var errorMessage: String?
    @Published var summary: String?
    @Published var logLines: [String] = []
    @Published var status: [String: Any] = [:]
    @Published var fontTarget: TerminusFontTarget = .sfUI
    @Published var fontSourceName: String?
    @Published var fontSourcePath: String?
    @Published var showingFontImporter = false

    @AppStorage("terminus.allowUnsafe") var allowUnsafe = false
    @AppStorage("terminus.dockIcons") var dockIcons = 5
    @AppStorage("terminus.gridCols") var gridCols = 4
    @AppStorage("terminus.gridRows") var gridRows = 6

    private var didStartProfileRefresh = false

    var isBusy: Bool { statusLine.hasPrefix("Выполняется") }

    func refresh() {
        status = (pflara_status() as? [String: Any]) ?? [:]
        if !isBusy {
            statusLine = status["runState"] as? String ?? "idle"
        }
        if let value = status["lastError"] as? String, !value.isEmpty, !isBusy {
            errorMessage = value
        }
    }

    func refreshAsyncProfile() {
        guard !didStartProfileRefresh else { return }
        didStartProfileRefresh = true
        RemoteProfileUpdater.shared.startAsync()
    }

    private func launch(_ label: String, _ work: @escaping @Sendable () -> (Bool, String)) {
        guard !isBusy else { return }
        errorMessage = nil
        summary = nil
        statusLine = "Выполняется: \(label)…"
        logLines.append("[terminus] \(label)")
        SystemBackgroundAssertion.begin()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = work()
            SystemBackgroundAssertion.finish()
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.logLines.append(result.1)
                    self.summary = result.1
                    self.refresh()
                    self.errorMessage = result.0 ? nil : result.1
                    if !result.0 {
                        let detail = (pfterm_last_error() ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                        if !detail.isEmpty, !result.1.contains(detail) {
                            self.errorMessage = "\(result.1) \(detail)"
                        }
                    }
                }
            }
        }
    }

    // MARK: - Terminus lifecycle

    func updateProfile() {
        let allowUnsafe = self.allowUnsafe
        launch("обновление подписанного профиля") {
            let fetched = RemoteProfileUpdater.shared.ensureProfileForStartup()
            if allowUnsafe {
                let ok = pflara_prepare(allowUnsafe)
                let status = (pflara_status() as? [String: Any]) ?? [:]
                if ok {
                    return (true, "Профиль готов: \(status["machine"] ?? "?") / \(status["build"] ?? "?"), источник \(status["profileSource"] ?? "?")")
                }
                let error = status["lastError"] as? String ?? "Подготовка не удалась."
                return (false, error)
            }
            return (fetched, fetched ? "Подписанный профиль загружен и проверен." : "Не удалось получить профиль (нет сети или нет пары «модель + сборка»).")
        }
    }

    func prepare() {
        let allowUnsafe = self.allowUnsafe
        launch("подготовка Terminus") {
            guard pflara_prepare(allowUnsafe) else {
                let status = (pflara_status() as? [String: Any]) ?? [:]
                return (false, status["lastError"] as? String ?? "Подготовка не удалась.")
            }
            let status = (pflara_status() as? [String: Any]) ?? [:]
            return (true, "Профиль применён: \(status["machine"] ?? "?") / \(status["build"] ?? "?"), источник \(status["profileSource"] ?? "?")")
        }
    }

    func runExploit() {
        launch("запуск Terminus (ANE kernel R/W)") {
            guard pflara_run_exploit() else {
                let status = (pflara_status() as? [String: Any]) ?? [:]
                return (false, status["lastError"] as? String ?? "Эксплоит не запустился.")
            }
            return (true, "Terminus запущен: kernel R/W готов. Теперь можно включить sandbox + VFS.")
        }
    }

    func enableSandboxAndVFS() {
        launch("sandbox + VFS") {
            let result = (pflara_step(true, true) as? [String: Any]) ?? [:]
            let sbx = (result["sbx"] as? Bool) == true
            let vfs = (result["vfs"] as? Bool) == true
            if sbx && vfs {
                return (true, "Sandbox расширен, VFS готов: можно менять шрифт и layout.")
            }
            var parts: [String] = []
            if !sbx { parts.append("sandbox не расширен") }
            if !vfs { parts.append("VFS не инициализирована") }
            let error = result["error"] as? String
            return (false, "Не удалось: \(parts.joined(separator: ", "))" + (error.map { " — \($0)" } ?? ""))
        }
    }

    func shutdown() {
        launch("остановка Terminus") {
            pflara_shutdown()
            return (true, "Terminus остановлен, RemoteCall и ядро освобождены.")
        }
    }

    // MARK: - Font overwrite (VFS)

    func chooseFontFile(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let ext = url.pathExtension.lowercased()
        guard ext == "ttf" || ext == "otf" else {
            errorMessage = "Нужен файл .ttf или .otf. Коллекции .ttc и другие форматы не поддерживаются."
            return
        }
        do {
            let fm = FileManager.default
            try fm.createDirectory(at: TerminusFonts.importDirectory, withIntermediateDirectories: true)
            if let old = fontSourcePath { try? fm.removeItem(atPath: old) }
            let destination = TerminusFonts.importDirectory.appendingPathComponent("selected-\(UUID().uuidString).\(ext)")
            try fm.copyItem(at: url, to: destination)
            fontSourcePath = destination.path
            fontSourceName = url.lastPathComponent
            errorMessage = nil
            summary = "Шрифт выбран: \(url.lastPathComponent). Нажми «Применить»."
        } catch {
            errorMessage = "Не удалось скопировать шрифт: \(error.localizedDescription)"
        }
    }

    nonisolated private static func backupURL(for target: TerminusFontTarget) -> URL {
        TerminusFonts.backupDirectory.appendingPathComponent(target.backupName)
    }

    nonisolated private static func ensureBackup(for target: TerminusFontTarget) -> (url: URL, size: Int)? {
        let fm = FileManager.default
        let backup = Self.backupURL(for: target)
        if fm.fileExists(atPath: backup.path) {
            let size = ((try? fm.attributesOfItem(atPath: backup.path))?[.size] as? NSNumber)?.intValue ?? 0
            return size > 0 ? (backup, size) : nil
        }
        guard let original = pfterm_read_vfs_file(target.systemPath) else { return nil }
        do {
            try fm.createDirectory(at: TerminusFonts.backupDirectory, withIntermediateDirectories: true)
            try original.write(to: backup, options: .atomic)
            return (backup, original.count)
        } catch {
            return nil
        }
    }

    func applyFont() {
        guard let sourcePath = fontSourcePath, let sourceName = fontSourceName else {
            errorMessage = "Сначала выбери .ttf или .otf."
            return
        }
        let target = fontTarget
        launch("шрифт \(sourceName) → \(target.title)") {
            let fm = FileManager.default
            guard let sourceSize = ((try? fm.attributesOfItem(atPath: sourcePath))?[.size] as? NSNumber)?.intValue, sourceSize > 0 else {
                return (false, "Исходный шрифт пропал. Выбери файл ещё раз.")
            }
            guard let backup = TerminusTweaksModel.ensureBackup(for: target) else {
                return (false, "Не удалось прочитать и сохранить оригинал \(target.systemPath). Нужны запущенный Terminus и VFS.")
            }
            guard sourceSize <= backup.size else {
                return (false, "Шрифт \(sourceSize) байт больше системного \(target.title) (\(backup.size) байт). VFS-перезапись не может увеличить файл — возьми шрифт меньшего размера.")
            }
            guard pfterm_overwrite_file(target.systemPath, sourcePath) else {
                return (false, "VFS не смогла перезаписать \(target.title).")
            }
            return (true, "Шрифт \(sourceName) записан вместо \(target.title). Перезапусти SpringBoard (respring) или устройство. Оригинал сохранён.")
        }
    }

    func restoreFont(_ target: TerminusFontTarget) {
        launch("восстановление \(target.title)") {
            let fm = FileManager.default
            let backup = TerminusTweaksModel.backupURL(for: target)
            guard fm.fileExists(atPath: backup.path) else {
                return (false, "Резервная копия для \(target.title) не найдена — восстанавливать нечего.")
            }
            guard pfterm_overwrite_file(target.systemPath, backup.path) else {
                return (false, "Не удалось вернуть оригинал \(target.title) через VFS.")
            }
            return (true, "Оригинал \(target.title) восстановлен. Перезапусти SpringBoard или устройство.")
        }
    }

    // MARK: - SpringBoard RemoteCall

    func applyDock() {
        let count = dockIcons
        launch("док: \(count) иконок") {
            guard pfterm_set_dock_icons(count) else {
                return (false, "RemoteCall не изменил док.")
            }
            return (true, "Док: запрошено \(count) колонок. Если SpringBoard не перестроился — сделай respring.")
        }
    }

    func applyGrid() {
        let cols = gridCols
        let rows = gridRows
        launch("сетка иконок \(cols)×\(rows)") {
            guard pfterm_set_home_grid(cols, rows) else {
                return (false, "RemoteCall не изменил сетку.")
            }
            return (true, "Сетка домашнего экрана: \(cols) колонок × \(rows) строк. Док также получает новый gridSize — при необходимости заново примени количество иконок дока.")
        }
    }
}

struct LaraBetaView: View {
    var onClose: () -> Void
    @StateObject private var model = TerminusTweaksModel()

    var body: some View {
        DraftToolScreen(
            title: "Terminus · iOS 27",
            icon: "flame",
            onClose: onClose,
            isBusy: model.isBusy,
            statusLine: model.statusLine,
            summary: model.summary,
            errorMessage: model.errorMessage,
            logLines: model.logLines,
            onApply: { model.refresh() }
        ) {
            VStack(alignment: .leading, spacing: 18) {
                warningCard
                statusCard
                exploitCard
                fontCard
                dockCard
                gridCard
            }
        }
        .onAppear {
            model.refresh()
            model.refreshAsyncProfile()
        }
        .fileImporter(
            isPresented: $model.showingFontImporter,
            allowedContentTypes: [.font],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first { model.chooseFontFile(url) }
            case .failure(let error):
                model.errorMessage = "Выбор шрифта отменён: \(error.localizedDescription)"
            }
        }
    }

    private var warningCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                Text("Только iOS 27.0–27.2.1 · профиль обязателен").font(.system(size: 15, weight: .bold)).foregroundStyle(.orange)
            }
            Text("Terminus использует ANE-эксплоит (kernel R/W только данные) и слой lara-f2: VFS/SBX и RemoteCall к SpringBoard. В iOS 27.3 баг исправлен, на других версиях кнопки не работают.")
                .font(.system(size: 12)).foregroundStyle(.secondary)
            Text("Нужен подписанный профиль ровно для пары «модель + сборка». Без него подготовка остановится. Шрифт и layout меняются в живой системе: возможны panic, чёрный экран или нечитаемый интерфейс. Резервная копия шрифта создаётся автоматически, но полностью полагаться на неё без проверки не стоит.")
                .font(.system(size: 11)).foregroundStyle(.secondary)
        }.padding(18).forgeSurface()
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Состояние").font(.system(size: 15, weight: .semibold))
            row("Устройство", "\(model.status["machine"] as? String ?? "—") · \(model.status["build"] as? String ?? "—")")
            row("iOS 27.0–27.2.1", (model.status["ios27"] as? Bool) == true ? "да" : "нет")
            row("Профиль", (model.status["supported"] as? Bool) == true ? "есть" : "нет")
            row("Источник", model.status["profileSource"] as? String ?? "none")
            row("Ядро", (model.status["kernelReady"] as? Bool) == true ? "готово" : "нет")
            row("VFS", (model.status["vfsReady"] as? Bool) == true ? "готова" : "нет")
        }.padding(18).forgeSurface()
    }

    private var exploitCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Запуск Terminus").font(.system(size: 15, weight: .semibold))
            Text("Порядок: обновить/подготовить профиль → запустить эксплоит → включить sandbox + VFS. Кнопки ниже сами проверяют готовность и не запускают ядро повторно.")
                .font(.system(size: 11)).foregroundStyle(.secondary)
            actionButton("Обновить подписанный профиль", "arrow.down.doc", "Загружает профиль с lara-f2.pages.dev и проверяет подпись Ed25519.") {
                model.updateProfile()
            }
            actionButton("Подготовить", "checkmark.seal", "Применяет проверенный профиль и инициализирует смещения.") {
                model.prepare()
            }
            actionButton("Запустить Terminus", "bolt.shield", "ANE kernel R/W: чтение/запись ядра только для данных.") {
                model.runExploit()
            }
            actionButton("Sandbox + VFS", "lock.open", "sbx_escape и vfs_init для доступа к системным файлам.") {
                model.enableSandboxAndVFS()
            }
            actionButton("Остановить", "stop.circle", "Освобождает RemoteCall и закрывает ANE-сессию.") {
                model.shutdown()
            }
            Toggle(isOn: $model.allowUnsafe) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Разрешить работу с ядром").font(.system(size: 14, weight: .semibold))
                    Text("Без этого подготовка и эксплоит заблокированы. Включай только если понимаешь риск kernel panic.")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }.tint(Color(white: 0.45))
        }.padding(18).forgeSurface()
    }

    private var fontCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Системный шрифт (VFS)").font(.system(size: 15, weight: .semibold))
            Text("Шрифт перезаписывается в /System/Library/Fonts/Core через vfs_overwritefile — как Font Overwrite в lara. Новый файл должен быть .ttf/.otf и не больше оригинала; иначе клавиатура или интерфейс могут перестать отрисовываться.")
                .font(.system(size: 11)).foregroundStyle(.secondary)
            Picker("Что менять", selection: $model.fontTarget) {
                ForEach(TerminusFontTarget.allCases) { target in
                    Text(target.title).tag(target)
                }
            }.pickerStyle(.segmented)
            HStack(spacing: 8) {
                Text("Файл:").font(.system(size: 12)).foregroundStyle(.secondary)
                Text(model.fontSourceName ?? "не выбран").font(.system(size: 12, weight: .semibold)).lineLimit(1)
                Spacer(minLength: 0)
            }
            actionButton("Выбрать .ttf / .otf", "doc.badge.plus", "Копирует выбранный шрифт во внутреннюю папку приложения.") {
                model.showingFontImporter = true
            }
            HStack(spacing: 10) {
                Button {
                    model.applyFont()
                } label: {
                    Label("Применить к \(model.fontTarget.title)", systemImage: "textformat")
                        .font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 14))
                }.buttonStyle(.plain)
                Menu {
                    ForEach(TerminusFontTarget.allCases) { target in
                        Button("Вернуть \(target.title)") { model.restoreFont(target) }
                    }
                } label: {
                    Label("Восстановить", systemImage: "arrow.uturn.backward")
                        .font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 14))
                }
            }
            Text("Оригиналы сохраняются в Application Support/PocketForge/TerminusFontBackups до первой замены. После применения нужен respring или перезагрузка.")
                .font(.system(size: 10)).foregroundStyle(.secondary)
        }.padding(18).forgeSurface()
    }

    private var dockCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Иконки в доке (RemoteCall)").font(.system(size: 15, weight: .semibold))
            Text("lara-функция set_dock_icon_count: меняет gridSize дока и numberOfPortraitColumns через SBIconController → iconManager → dockListView. На iOS 27 селекторы SpringBoard могут отличаться — проверяй на устройстве.")
                .font(.system(size: 11)).foregroundStyle(.secondary)
            Stepper(value: $model.dockIcons, in: 4...10) {
                row("Иконок в доке", "\(model.dockIcons)")
            }
            actionButton("Применить док", "square.grid.3x3.bottom.filled", "Больше 4 иконок: от 4 до 10 колонок.") {
                model.applyDock()
            }
        }.padding(18).forgeSurface()
    }

    private var gridCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Сетка иконок (аналог «гравитации»)").font(.system(size: 15, weight: .semibold))
            Text("В lara нет отдельной функции icon gravity. Ближайшее, что она умеет, — patch_homescreen_grid: новая сетка домашнего экрана и дока через RemoteCall. Это меняет раскладку, а не добавляет отдельный алгоритм размещения.")
                .font(.system(size: 11)).foregroundStyle(.secondary)
            Stepper(value: $model.gridCols, in: 2...8) {
                row("Колонок", "\(model.gridCols)")
            }
            Stepper(value: $model.gridRows, in: 3...12) {
                row("Строк", "\(model.gridRows)")
            }
            actionButton("Применить сетку", "square.grid.3x3", "Меняет layoutConfiguration и gridSize моделей страниц и дока.") {
                model.applyGrid()
            }
        }.padding(18).forgeSurface()
    }

    private func actionButton(_ title: String, _ icon: String, _ detail: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).frame(width: 26).foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 15, weight: .semibold))
                    Text(detail).font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))
        }.buttonStyle(.plain)
        .disabled(model.isBusy)
    }

    private func row(_ name: String, _ value: String) -> some View {
        HStack {
            Text(name).font(.system(size: 13)).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(value).font(.system(size: 13, weight: .semibold, design: .monospaced))
                .multilineTextAlignment(.trailing)
                .lineLimit(2).minimumScaleFactor(0.75)
        }
    }
}
