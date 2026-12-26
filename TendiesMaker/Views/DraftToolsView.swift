import SwiftUI

@MainActor
final class StatusBarToolModel: ObservableObject {
    @Published var isBusy = false
    @Published var statusLine = ""
    @Published var summary: String?
    @Published var errorMessage: String?
    @Published var logLines: [String] = []

    func apply(enabled: Bool, text: String, hideWifi: Bool, hideVPN: Bool, hideBattery: Bool) {
        apply(settings: StatusBarManager.legacySettings(
            carrier: enabled ? text : nil,
            wifi: hideWifi,
            vpn: hideVPN,
            battery: hideBattery
        ))
    }

    func apply(settings: StatusBarSettings) {
        guard !isBusy else { return }
        isBusy = true
        summary = nil
        errorMessage = nil
        statusLine = "Подготовка hotd0g…"
        logLines.removeAll()
        runBackground(reconnect: true) { log in
            try StatusBarManager.shared.apply(settings, onLog: log)
        }
    }

    func restore() {
        guard !isBusy else { return }
        isBusy = true
        summary = nil
        errorMessage = nil
        statusLine = "Откат Status Bar…"
        logLines.removeAll()
        runBackground(reconnect: true) { log in
            try StatusBarManager.shared.restore(onLog: log)
        }
    }

    private func runBackground(reconnect: Bool, work: @escaping (@escaping (String) -> Void) throws -> StatusBarApplyResult) {
        let log: (String) -> Void = { [weak self] line in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.logLines.append(line)
                    if self.logLines.count > 160 { self.logLines.removeFirst(self.logLines.count - 160) }
                    if self.isBusy { self.statusLine = line }
                }
            }
        }
        SystemBackgroundAssertion.begin()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            // Запись системного файла не должна обрываться при сворачивании.
            do {
                if reconnect {
                    log("hotd0g: подготовка соединения…")
                    try Hotd0gEngine.prepare()
                }
                let result = try work(log)
                SystemBackgroundAssertion.finish()
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        self.isBusy = false
                        self.statusLine = "Готово"
                        self.summary = result.summary
                    }
                }
            } catch {
                SystemBackgroundAssertion.finish()
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        self.isBusy = false
                        self.statusLine = "Ошибка"
                        self.errorMessage = error.localizedDescription
                        self.logLines.append("Ошибка: \(error.localizedDescription)")
                    }
                }
            }
        }
    }
}

@MainActor
final class AnimationSpeedToolModel: ObservableObject {
    @Published var isBusy = false
    @Published var statusLine = ""
    @Published var summary: String?
    @Published var errorMessage: String?
    @Published var logLines: [String] = []
    @Published var currentSpeed: Double = AnimationSpeedManager.shared.currentSpeed

    func refresh() {
        currentSpeed = AnimationSpeedManager.shared.currentSpeed
    }

    func apply(speed: Double) {
        guard !isBusy else { return }
        isBusy = true
        summary = nil
        errorMessage = nil
        statusLine = "Подготовка hotd0g…"
        logLines.removeAll()
        let log: (String) -> Void = { [weak self] line in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.logLines.append(line)
                    if self.logLines.count > 120 { self.logLines.removeFirst(self.logLines.count - 120) }
                    if self.isBusy { self.statusLine = line }
                }
            }
        }
        SystemBackgroundAssertion.begin()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            defer { SystemBackgroundAssertion.finish() }
            do {
                log("hotd0g: подготовка соединения…")
                try Hotd0gEngine.prepare()
                let result = try AnimationSpeedManager.shared.apply(speed: speed, onLog: log)
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        self.isBusy = false
                        self.statusLine = "Готово"
                        self.summary = result.summary
                        self.currentSpeed = result.speed
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        self.isBusy = false
                        self.statusLine = "Ошибка"
                        self.errorMessage = error.localizedDescription
                        self.logLines.append("Ошибка: \(error.localizedDescription)")
                    }
                }
            }
        }
    }
}

/// Модель встроенного терминала Therminal.
@MainActor
final class TherminalToolModel: ObservableObject {
    @Published var isBusy = false
    @Published var isRunningCommand = false
    @Published var statusLine = ""
    @Published var summary: String?
    @Published var errorMessage: String?
    @Published var logLines: [String] = []
    @Published var terminalEnabled = false
    @Published var workingDirectory = TherminalManager.homePath
    @Published var commandInput = ""
    @Published var transcript: [String] = []

    private static let welcome = "Therminal — встроенный терминал. Введи help для списка команд."

    init() {
        terminalEnabled = TherminalManager.shared.isEnabled
        if terminalEnabled {
            transcript = [Self.welcome]
        }
    }

    var prompt: String { "mobile:\(workingDirectory.replacingOccurrences(of: "/private/var/mobile", with: "~"))$" }

    /// Включает или выключает терминал (реальное состояние сохраняется в UserDefaults).
    func apply(enabled: Bool) {
        guard !isBusy else { return }
        isBusy = true
        summary = nil
        errorMessage = nil
        logLines.removeAll()
        do {
            try TherminalManager.shared.apply(enabled: enabled, onLog: { [weak self] line in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        self.logLines.append(line)
                        if self.logLines.count > 120 { self.logLines.removeFirst(self.logLines.count - 120) }
                    }
                }
            })
            terminalEnabled = enabled
            workingDirectory = TherminalManager.homePath
            if enabled {
                transcript = [Self.welcome]
                statusLine = "Терминал включён"
                summary = "Терминал включён. Respring запрошен; после него снова открой приложение."
            } else {
                transcript = []
                commandInput = ""
                statusLine = "Терминал выключен"
                summary = "Терминал выключен, сессия завершена. Respring запрошен."
            }
        } catch {
            errorMessage = error.localizedDescription
            statusLine = "Ошибка"
        }
        isBusy = false
    }

    func runCommand() {
        guard terminalEnabled, !isRunningCommand else { return }
        let raw = commandInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return }
        commandInput = ""
        transcript.append("\(prompt) \(raw)")
        if transcript.count > 300 { transcript.removeFirst(transcript.count - 300) }
        isRunningCommand = true
        let log: (String) -> Void = { [weak self] line in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.logLines.append(line)
                    if self.logLines.count > 120 { self.logLines.removeFirst(self.logLines.count - 120) }
                }
            }
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var output = ""
            var closed = false
            do {
                let result = try TherminalManager.shared.execute(raw, onLog: log)
                output = result.output
                closed = result.closesTerminal
                if closed { output = "Нажми «Применить», чтобы выключить терминал." }
            } catch {
                output = "Ошибка: \(error.localizedDescription)"
            }
            let directory = TherminalManager.shared.currentDirectory
            let isEnabled = TherminalManager.shared.isEnabled
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.isRunningCommand = false
                    self.workingDirectory = directory
                    if output == "__CLEAR__" {
                        self.transcript.removeAll()
                    } else if !output.isEmpty {
                        self.transcript.append(output)
                    }
                    if self.transcript.count > 300 { self.transcript.removeFirst(self.transcript.count - 300) }
                    if closed || !isEnabled {
                        self.terminalEnabled = TherminalManager.shared.isEnabled
                    }
                }
            }
        }
    }
}

@MainActor
final class DynamicIslandToolModel: ObservableObject {
    @Published var isBusy = false
    @Published var statusLine = ""
    @Published var summary: String?
    @Published var errorMessage: String?
    @Published var logLines: [String] = []

    func apply(suppress: Bool) {
        guard !isBusy else { return }
        isBusy = true
        summary = nil
        errorMessage = nil
        statusLine = "Подготовка hotd0g…"
        logLines.removeAll()
        let log: (String) -> Void = { [weak self] line in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.logLines.append(line)
                    if self.logLines.count > 120 { self.logLines.removeFirst(self.logLines.count - 120) }
                    if self.isBusy { self.statusLine = line }
                }
            }
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            do {
                log("hotd0g: подготовка соединения…")
                try Hotd0gEngine.prepare()
                let result = try DynamicIslandManager.shared.apply(suppress: suppress, onLog: log)
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        self.isBusy = false
                        self.statusLine = "Готово"
                        self.summary = result.summary
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        self.isBusy = false
                        self.statusLine = "Ошибка"
                        self.errorMessage = error.localizedDescription
                        self.logLines.append("Ошибка: \(error.localizedDescription)")
                    }
                }
            }
        }
    }
}

struct StatusBarDraftView: View {
    var onClose: () -> Void
    @AppStorage("draft.statusbar.carrier.enabled") private var enabled = false
    @AppStorage("draft.statusbar.carrier.text") private var carrierText = ""
    @StateObject private var model = StatusBarToolModel()
    @FocusState private var editing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @AppStorage("draft.statusbar.secondary.carrier.enabled") private var secondaryEnabled = false
    @AppStorage("draft.statusbar.secondary.carrier.text") private var secondaryCarrierText = ""
    @AppStorage("draft.statusbar.badge.enabled") private var badgeEnabled = false
    @AppStorage("draft.statusbar.badge.text") private var badgeText = ""
    @AppStorage("draft.statusbar.secondary.badge.enabled") private var secondaryBadgeEnabled = false
    @AppStorage("draft.statusbar.secondary.badge.text") private var secondaryBadgeText = ""
    @AppStorage("draft.statusbar.network.enabled") private var networkEnabled = false
    @AppStorage("draft.statusbar.network.type") private var networkType = 15
    @AppStorage("draft.statusbar.network.secondary.enabled") private var secondaryNetworkEnabled = false
    @AppStorage("draft.statusbar.network.secondary.type") private var secondaryNetworkType = 15
    @AppStorage("draft.statusbar.bars.enabled") private var barsEnabled = false
    @AppStorage("draft.statusbar.bars.value") private var bars = 4
    @AppStorage("draft.statusbar.bars.secondary.enabled") private var secondaryBarsEnabled = false
    @AppStorage("draft.statusbar.bars.secondary.value") private var secondaryBars = 4
    @AppStorage("draft.statusbar.wifi.bars.enabled") private var wifiBarsEnabled = false
    @AppStorage("draft.statusbar.wifi.bars.value") private var wifiBars = 3
    @AppStorage("draft.statusbar.battery.capacity.enabled") private var batteryCapacityEnabled = false
    @AppStorage("draft.statusbar.battery.capacity.value") private var batteryCapacity = 95
    @AppStorage("draft.statusbar.battery.state.enabled") private var batteryStateEnabled = false
    @AppStorage("draft.statusbar.battery.state.value") private var batteryState = 1
    @AppStorage("draft.statusbar.battery.detail.enabled") private var batteryDetailEnabled = false
    @AppStorage("draft.statusbar.battery.detail.text") private var batteryDetail = ""
    @AppStorage("draft.statusbar.time.enabled") private var timeEnabled = false
    @AppStorage("draft.statusbar.time.text") private var timeText = ""
    @AppStorage("draft.statusbar.date.enabled") private var dateEnabled = false
    @AppStorage("draft.statusbar.date.text") private var dateText = ""
    @AppStorage("draft.statusbar.crumb.enabled") private var crumbEnabled = false
    @AppStorage("draft.statusbar.crumb.text") private var crumbText = ""
    @AppStorage("draft.statusbar.activity.enabled") private var activityEnabled = false
    @AppStorage("draft.statusbar.activity.text") private var activityText = ""
    @AppStorage("draft.statusbar.bt.battery.enabled") private var btBatteryEnabled = false
    @AppStorage("draft.statusbar.bt.battery.value") private var btBattery = 100
    @AppStorage("draft.statusbar.hidden.items") private var hiddenItemsRaw = ""
    @AppStorage("draft.statusbar.hide.experimental") private var experimental = false

    var body: some View {
        DraftToolScreen(
            title: "Status Bar",
            icon: "antenna.radiowaves.left.and.right",
            onClose: onClose,
            isBusy: model.isBusy,
            statusLine: model.statusLine,
            summary: model.summary,
            errorMessage: model.errorMessage,
            logLines: model.logLines,
            onApply: {
                editing = false
                model.apply(settings: draft)
            }
        ) {
            statusBarControls
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Готово") { editing = false }
            }
        }
    }

    private static let networkTypes: [(Int, String)] = [
        (15, "5G"), (14, "5G+"), (13, "5G UC"), (16, "5G SA"),
        (11, "LTE"), (10, "4G"), (9, "3G"), (8, "2G"),
        (24, "Satellite"), (0, "Нет сети"),
    ]

    static let iconToggles: [(Int, String, String)] = [
        (StatusBarItemIndex.vpn, "VPN", "lock.shield"),
        (StatusBarItemIndex.wifi, "Wi-Fi", "wifi"),
        (StatusBarItemIndex.cellularService, "Сотовая сеть", "antenna.radiowaves.left.and.right"),
        (StatusBarItemIndex.secondaryCellularService, "Вторая SIM", "simcard"),
        (StatusBarItemIndex.battery, "Батарея", "battery.100"),
        (StatusBarItemIndex.bluetooth, "Bluetooth", "dot.radiowaves.right"),
        (StatusBarItemIndex.alarm, "Будильник", "alarm"),
        (StatusBarItemIndex.location, "Геолокация", "location"),
        (StatusBarItemIndex.rotationLock, "Поворот", "lock.rotation"),
        (StatusBarItemIndex.airPlay, "AirPlay", "airplayvideo"),
        (StatusBarItemIndex.carPlay, "CarPlay", "car"),
        (StatusBarItemIndex.microphone, "Микрофон", "mic"),
        (StatusBarItemIndex.quietMode, "Беззвучный / Focus", "moon"),
        (StatusBarItemIndex.screenRecording, "Запись экрана", "record.circle"),
        (StatusBarItemIndex.time, "Часы", "clock"),
        (StatusBarItemIndex.date, "Дата", "calendar"),
    ]

    private var hiddenSet: Set<Int> {
        Set(hiddenItemsRaw.split(separator: ",").compactMap { Int($0) })
    }

    private func bindHidden(_ index: Int) -> Binding<Bool> {
        Binding(
            get: { hiddenSet.contains(index) },
            set: { on in
                var set = hiddenSet
                if on { set.insert(index) } else { set.remove(index) }
                hiddenItemsRaw = set.sorted().map(String.init).joined(separator: ",")
            }
        )
    }

    private func optionToggle(_ isOn: Binding<Bool>, title: String, detail: String) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.system(size: 16, weight: .semibold))
                Text(detail).font(.system(size: 12)).foregroundStyle(.secondary)
            }
        }.tint(Color(white: 0.45)).disabled(model.isBusy)
    }

    private func textField(_ title: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
            TextField(placeholder, text: text, axis: .vertical)
                .lineLimit(1...2).keyboardType(.default).textInputAutocapitalization(.never)
                .autocorrectionDisabled().focused($editing).disabled(model.isBusy)
                .font(.system(size: 15)).padding(12)
                .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 13))
                .accessibilityLabel(title)
        }
    }

    private func stepper(_ title: String, value: Binding<Int>, range: ClosedRange<Int>) -> some View {
        Stepper(value: value, in: range) {
            HStack {
                Text(title).font(.system(size: 15))
                Spacer()
                Text("\(value.wrappedValue)").font(.system(size: 15, weight: .semibold)).foregroundStyle(.secondary)
            }
        }.disabled(model.isBusy)
    }

    private var draft: StatusBarSettings {
        var settings = StatusBarSettings()
        if enabled { settings.carrier = carrierText }
        if secondaryEnabled { settings.secondaryCarrier = secondaryCarrierText }
        if badgeEnabled { settings.serviceBadge = badgeText }
        if secondaryBadgeEnabled { settings.secondaryServiceBadge = secondaryBadgeText }
        if batteryDetailEnabled { settings.batteryDetail = batteryDetail }
        if timeEnabled { settings.timeText = timeText }
        if dateEnabled { settings.dateText = dateText }
        if crumbEnabled { settings.breadcrumb = crumbText }
        if activityEnabled { settings.activity = activityText }
        if networkEnabled { settings.networkType = networkType }
        if secondaryNetworkEnabled { settings.secondaryNetworkType = secondaryNetworkType }
        if barsEnabled { settings.signalBars = bars }
        if secondaryBarsEnabled { settings.secondarySignalBars = secondaryBars }
        if wifiBarsEnabled { settings.wifiBars = wifiBars }
        if batteryCapacityEnabled { settings.batteryCapacity = batteryCapacity }
        if batteryStateEnabled { settings.batteryState = batteryState }
        if btBatteryEnabled { settings.bluetoothBatteryCapacity = btBattery }
        if experimental {
            if let on = wiring("raw.cellular") { settings.displayRawGSMSignal = on }
            if let on = wiring("raw.wifi") { settings.displayRawWifiSignal = on }
            if let on = wiring("wifi.warning") { settings.wifiLinkWarning = on }
            if let on = wiring("sim2.configured") { settings.secondaryCellularConfigured = on }
            if let on = wiring("slow.activity") { settings.slowActivity = on }
        }
        settings.hiddenItems = hiddenSet
        return settings
    }

    @AppStorage("draft.statusbar.wiring.raw.cellular") private var rawCellular = false
    @AppStorage("draft.statusbar.wiring.raw.wifi") private var rawWifi = false
    @AppStorage("draft.statusbar.wiring.wifi.warning") private var wifiWarning = false
    @AppStorage("draft.statusbar.wiring.sim2.configured") private var sim2Configured = false
    @AppStorage("draft.statusbar.wiring.slow.activity") private var slowActivityWiring = false

    private func wiringValue(_ key: String) -> Bool? {
        switch key {
        case "raw.cellular": return rawCellular
        case "raw.wifi": return rawWifi
        case "wifi.warning": return wifiWarning
        case "sim2.configured": return sim2Configured
        case "slow.activity": return slowActivityWiring
        default: return nil
        }
    }

    private func wiring(_ key: String) -> Bool? {
        experimental ? wiringValue(key) : nil
    }

    private var anyEnabled: Bool { !draft.isEmpty }

    private var statusBarControls: some View {
        VStack(alignment: .leading, spacing: 20) {
            presetsCard
            carrierCard
            networkCard
            batteryCard
            timeCard
            iconsCard
            experimentalCard
            Text(anyEnabled ? "«Применить» записывает выбранные поля в системный statusBarOverrides и перезапускает SpringBoard. Незаполненное поле оставляет систему как есть." : "«Применить» без единого изменения вернёт оригинал строки состояния.")
                .font(.system(size: 11)).foregroundStyle(.secondary)
        }
    }

    private var presetsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Пресеты").font(.system(size: 16, weight: .semibold))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(StatusBarPreset.all) { preset in
                        Button(preset.title) {
                            hiddenItemsRaw = preset.hidden.sorted().map(String.init).joined(separator: ",")
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .background(.white.opacity(0.08), in: Capsule())
                        .disabled(model.isBusy)
                    }
                }
            }
            Text("Пресет заменяет набор скрытых значков целиком; тексты и подписи не меняет.").font(.system(size: 11)).foregroundStyle(.secondary)
        }.padding(18).forgeSurface()
    }

    private var carrierCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Оператор и бейдж").font(.system(size: 16, weight: .semibold))
            optionToggle($enabled, title: "Своё название оператора", detail: "Первый SIM: буквы, эмоджи, до 99 байт")
            if enabled { textField("Текст оператора", placeholder: "PocketForge", text: $carrierText) }
            optionToggle($secondaryEnabled, title: "Второй оператор", detail: "Вторая SIM / вторая строка")
            if secondaryEnabled { textField("Текст второй SIM", placeholder: "Вторая линия", text: $secondaryCarrierText) }
            optionToggle($badgeEnabled, title: "Бейдж оператора", detail: "Короткая подпись после имени, до 16 байт")
            if badgeEnabled { textField("Бейдж", placeholder: "5G+", text: $badgeText) }
            optionToggle($secondaryBadgeEnabled, title: "Бейдж второй SIM", detail: "Подпись рядом со вторым оператором")
            if secondaryBadgeEnabled { textField("Бейдж второй SIM", placeholder: "VoLTE", text: $secondaryBadgeText) }
            optionToggle($crumbEnabled, title: "Хлебная крошка", detail: "Строка «← Назад в …» в верхнем левом углу")
            if crumbEnabled { textField("Хлебная крошка", placeholder: "Назад в Настройки", text: $crumbText) }
            optionToggle($activityEnabled, title: "Активность", detail: "Текст индикатора фоновой активности")
            if activityEnabled { textField("Активность", placeholder: "Копирование", text: $activityText) }
        }.padding(18).forgeSurface()
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: enabled)
            .onChange(of: enabled) { _, isOn in if !isOn { editing = false } }
    }

    private var networkCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Сеть и сигнал").font(.system(size: 16, weight: .semibold))
            optionToggle($networkEnabled, title: "Тип сети", detail: "Подпись основной сети (5G, 5G+, LTE, Satellite и т. д.)")
            if networkEnabled {
                Picker("Тип сети", selection: $networkType) {
                    ForEach(Self.networkTypes, id: \.0) { item in Text(item.1).tag(item.0) }
                }.pickerStyle(.menu).disabled(model.isBusy)
            }
            optionToggle($secondaryNetworkEnabled, title: "Тип сети второй SIM", detail: "Свой тип для второй линии")
            if secondaryNetworkEnabled {
                Picker("Тип сети второй SIM", selection: $secondaryNetworkType) {
                    ForEach(Self.networkTypes, id: \.0) { item in Text(item.1).tag(item.0) }
                }.pickerStyle(.menu).disabled(model.isBusy)
            }
            optionToggle($barsEnabled, title: "Уровень сотового сигнала", detail: "Показывает заданное число «палочек», а не реальный сигнал")
            if barsEnabled { stepper("Сотовый сигнал", value: $bars, range: 0...5) }
            optionToggle($secondaryBarsEnabled, title: "Уровень сигнала второй SIM", detail: "Второй набор полосок")
            if secondaryBarsEnabled { stepper("Сигнал второй SIM", value: $secondaryBars, range: 0...5) }
            optionToggle($wifiBarsEnabled, title: "Уровень Wi-Fi", detail: "Показывает заданное число полосок Wi-Fi")
            if wifiBarsEnabled { stepper("Wi-Fi", value: $wifiBars, range: 0...3) }
        }.padding(18).forgeSurface()
    }

    private var batteryCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Батарея").font(.system(size: 16, weight: .semibold))
            optionToggle($batteryCapacityEnabled, title: "Поддельный заряд", detail: "Процент в строке состояния, 0–100")
            if batteryCapacityEnabled { stepper("Заряд, %", value: $batteryCapacity, range: 0...100) }
            optionToggle($batteryStateEnabled, title: "Состояние зарядки", detail: "0 — обычный, 1 — заряжается, 2 — полностью")
            if batteryStateEnabled { stepper("Состояние", value: $batteryState, range: 0...3) }
            optionToggle($batteryDetailEnabled, title: "Подпись под батареей", detail: "Свой текст: «95% • MagSafe», до 32 байт")
            if batteryDetailEnabled { textField("Подпись батареи", placeholder: "95% • MagSafe", text: $batteryDetail) }
            optionToggle($btBatteryEnabled, title: "Заряд Bluetooth", detail: "Процент для подключённого аксессуара")
            if btBatteryEnabled { stepper("Bluetooth, %", value: $btBattery, range: 0...100) }
        }.padding(18).forgeSurface()
    }

    private var timeCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Время и дата").font(.system(size: 16, weight: .semibold))
            optionToggle($timeEnabled, title: "Своё время", detail: "Текст вместо текущего времени в строке состояния")
            if timeEnabled { textField("Время", placeholder: "12:34", text: $timeText) }
            optionToggle($dateEnabled, title: "Своя дата", detail: "Строка даты рядом с часами")
            if dateEnabled { textField("Дата", placeholder: "Сб, 20 дек.", text: $dateText) }
        }.padding(18).forgeSurface()
    }

    private var iconsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Значки строки состояния").font(.system(size: 16, weight: .semibold))
                Spacer()
                Text("\(hiddenSet.count) скрыто").font(.system(size: 11)).foregroundStyle(.secondary)
            }
            ForEach(Self.iconToggles, id: \.0) { item in
                Toggle(isOn: bindHidden(item.0)) {
                    HStack(spacing: 10) {
                        Image(systemName: item.2).frame(width: 22).foregroundStyle(.secondary)
                        Text(item.1).font(.system(size: 15))
                    }
                }.tint(Color(white: 0.45)).disabled(model.isBusy)
            }
        }.padding(18).forgeSurface()
    }

    private var experimentalCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Экспериментальные поля").font(.system(size: 16, weight: .semibold))
            optionToggle($experimental, title: "Показать рискованные поля", detail: "Некоторые ключи iOS 27 могут игнорироваться; проверяй после respring")
            if experimental {
                optionToggle($rawCellular, title: "Сырой сигнал сотовой сети", detail: "displayRawGSMSignal вместо полосок")
                optionToggle($rawWifi, title: "Сырой сигнал Wi-Fi", detail: "displayRawWifiSignal вместо полосок")
                optionToggle($wifiWarning, title: "Предупреждение Wi-Fi", detail: "Значок слабого соединения")
                optionToggle($sim2Configured, title: "Вторая SIM сконфигурирована", detail: "Показывает слот второй SIM")
                optionToggle($slowActivityWiring, title: "Медленная активность", detail: "Индикатор фоновой активности")
            }
        }.padding(18).forgeSurface()
    }
}

struct AnimationSpeedDraftView: View {
    var onClose: () -> Void
    @AppStorage("draft.animationspeed.multiplier") private var storedSpeed = 1.0
    @StateObject private var model = AnimationSpeedToolModel()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let options = AnimationSpeedManager.speedOptions

    var body: some View {
        DraftToolScreen(
            title: "Animation Speed",
            icon: "timer",
            onClose: onClose,
            isBusy: model.isBusy,
            statusLine: model.statusLine,
            summary: model.summary,
            errorMessage: model.errorMessage,
            logLines: model.logLines,
            onApply: { model.apply(speed: storedSpeed) }
        ) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Скорость открытия и закрытия приложений")
                    .font(.system(size: 17, weight: .semibold))
                Text("Выбери множитель: 2x — быстрее в два раза, 0.5x — медленнее в два раза. Стандартная скорость — 1x.")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 88), spacing: 10)], spacing: 10) {
                    ForEach(options, id: \.self) { speed in
                        Button {
                            storedSpeed = speed
                        } label: {
                            VStack(spacing: 4) {
                                Text(AnimationSpeedManager.speedLabel(speed))
                                    .font(.system(size: 18, weight: .bold))
                                Text(speed == 1 ? "Стандарт" : (speed < 1 ? "Медленнее" : "Быстрее"))
                                    .font(.system(size: 10)).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity).padding(.vertical, 14)
                            .background(storedSpeed == speed ? Color.white : Color.white.opacity(0.08),
                                        in: RoundedRectangle(cornerRadius: 15))
                            .foregroundStyle(storedSpeed == speed ? Color.black : Color.white)
                            .overlay(RoundedRectangle(cornerRadius: 15)
                                .stroke(.white.opacity(storedSpeed == speed ? 0 : 0.18), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .disabled(model.isBusy)
                        .accessibilityLabel("Скорость \(AnimationSpeedManager.speedLabel(speed))")
                        .accessibilityValue(storedSpeed == speed ? "Выбрано" : "Не выбрано")
                    }
                }
                Text(storedSpeed == 1
                     ? "«Применить» вернёт стандартную скорость анимаций и перезапустит SpringBoard."
                     : "«Применить» установит скорость \(AnimationSpeedManager.speedLabel(storedSpeed)) и перезапустит SpringBoard.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
                if model.currentSpeed != storedSpeed {
                    Text("Последняя настройка: \(AnimationSpeedManager.speedLabel(model.currentSpeed))")
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(.orange)
                }
            }.padding(20).forgeSurface()
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: storedSpeed)
        }
        .onAppear {
            if !options.contains(storedSpeed) { storedSpeed = AnimationSpeedManager.defaultSpeed }
            model.refresh()
        }
    }
}

struct TherminalDraftView: View {
    var onClose: () -> Void
    @AppStorage("draft.therminal.enabled") private var enabled = false
    @StateObject private var model = TherminalToolModel()
    @FocusState private var commandFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        DraftToolScreen(
            title: "Therminal",
            icon: "terminal",
            onClose: onClose,
            isBusy: model.isBusy || model.isRunningCommand,
            statusLine: model.statusLine,
            summary: model.summary,
            errorMessage: model.errorMessage,
            logLines: model.logLines,
            onApply: {
                commandFocused = false
                model.apply(enabled: enabled)
            }
        ) {
            VStack(alignment: .leading, spacing: 14) {
                Toggle("Therminal on", isOn: $enabled)
                    .font(.system(size: 17, weight: .semibold)).tint(Color(white: 0.45))
                    .disabled(model.isBusy)
                Text(enabled ? "«Применить» включает встроенный терминал приложения: команды ls, cat, cd, pwd, echo, uname, respring и другие." : "«Применить» выключает терминал и завершает его сессию. Включённый ранее терминал остаётся доступным, пока переключатель включён.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }.padding(20).forgeSurface()
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: enabled)

            if model.terminalEnabled {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        Circle().fill(.green).frame(width: 8, height: 8)
                        Text("Терминал включён").font(.system(size: 13, weight: .semibold))
                        Spacer()
                        if model.terminalEnabled && !enabled {
                            Text("переключатель выключен").font(.system(size: 10)).foregroundStyle(.secondary)
                        }
                    }
                    ScrollViewReader { proxy in
                        ScrollView {
                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(Array(model.transcript.enumerated()), id: \.offset) { index, line in
                                    Text(line.isEmpty ? " " : line)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(line.hasPrefix("mobile:") ? Color.green : Color.white.opacity(0.88))
                                        .textSelection(.enabled)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .id(index)
                                }
                                if model.isRunningCommand {
                                    HStack(spacing: 6) {
                                        ProgressView().controlSize(.mini).tint(.white)
                                        Text("выполняется…").font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary)
                                    }
                                }
                            }.padding(12)
                        }
                        .frame(minHeight: 180, maxHeight: 300)
                        .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 14))
                        .onChange(of: model.transcript.count) { _, _ in
                            if let last = model.transcript.indices.last {
                                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.15)) {
                                    proxy.scrollTo(last, anchor: .bottom)
                                }
                            }
                        }
                    }
                    HStack(spacing: 8) {
                        Text(model.prompt)
                            .font(.system(size: 11, design: .monospaced)).foregroundStyle(.green)
                            .lineLimit(1).minimumScaleFactor(0.6)
                        TextField("Команда", text: $model.commandInput)
                            .font(.system(size: 12, design: .monospaced))
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            .submitLabel(.send).focused($commandFocused)
                            .onSubmit { model.runCommand() }
                            .disabled(model.isRunningCommand)
                        Button {
                            commandFocused = false
                            model.runCommand()
                        } label: {
                            Image(systemName: "return").font(.system(size: 14, weight: .semibold))
                                .frame(width: 36, height: 34)
                                .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                        }.buttonStyle(.plain).disabled(model.isRunningCommand || model.commandInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            .accessibilityLabel("Выполнить команду")
                    }
                    Text("Команды с файлами работают через hotd0g в /private/var/mobile/Library, Media и Containers.")
                        .font(.system(size: 10)).foregroundStyle(.secondary)
                }.padding(18).forgeSurface()
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Готово") { commandFocused = false }
            }
        }
    }
}

struct DynamicIslandDraftView: View {
    var onClose: () -> Void
    @AppStorage("draft.dynamicisland.suppress") private var suppress = false
    @StateObject private var model = DynamicIslandToolModel()

    var body: some View {
        DraftToolScreen(
            title: "Dynamic Island",
            icon: "capsule.portrait",
            onClose: onClose,
            warning: "Есть риск бутлупа. Использовать на свой страх и риск!",
            isBusy: model.isBusy,
            statusLine: model.statusLine,
            summary: model.summary,
            errorMessage: model.errorMessage,
            logLines: model.logLines,
            onApply: { model.apply(suppress: suppress) }
        ) {
            VStack(alignment: .leading, spacing: 14) {
                Toggle("Отключить Dynamic Island", isOn: $suppress)
                    .font(.system(size: 17, weight: .semibold)).tint(Color(white: 0.45))
                    .disabled(model.isBusy)
                Text(suppress ? "«Применить» записывает SBSuppressDynamicIslandCompletely = true в com.apple.springboard.plist и перезапускает SpringBoard." : "«Применить» возвращает оригинальный com.apple.springboard.plist и включает Dynamic Island обратно.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }.padding(20).forgeSurface()
        }
    }
}

struct DraftToolScreen<Content: View>: View {
    let title: String
    let icon: String
    let onClose: () -> Void
    let warning: String?
    let isBusy: Bool
    let statusLine: String
    let summary: String?
    let errorMessage: String?
    let logLines: [String]
    let onApply: () -> Void
    let content: Content
    @State private var respringMessage: String?

    init(
        title: String,
        icon: String,
        onClose: @escaping () -> Void,
        warning: String? = nil,
        isBusy: Bool = false,
        statusLine: String = "",
        summary: String? = nil,
        errorMessage: String? = nil,
        logLines: [String] = [],
        onApply: @escaping () -> Void = {},
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.icon = icon
        self.onClose = onClose
        self.warning = warning
        self.isBusy = isBusy
        self.statusLine = statusLine
        self.summary = summary
        self.errorMessage = errorMessage
        self.logLines = logLines
        self.onApply = onApply
        self.content = content()
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    VStack(alignment: .leading, spacing: 16) {
                        Image(systemName: icon).font(.system(size: 31, weight: .light))
                            .frame(width: 64, height: 64).forgeSurface(radius: 21).accessibilityHidden(true)
                        Text(title).font(.system(size: 34, weight: .bold)).tracking(-1)
                    }
                    content
                    if isBusy || summary != nil || errorMessage != nil || !logLines.isEmpty {
                        VStack(alignment: .leading, spacing: 14) {
                            if isBusy {
                                HStack(spacing: 10) {
                                    ProgressView().tint(.white)
                                    Text(statusLine.isEmpty ? "Выполняю…" : statusLine)
                                        .font(.system(size: 12)).foregroundStyle(.secondary)
                                }
                            }
                            if let summary {
                                Label(summary, systemImage: "checkmark.circle").font(.system(size: 12))
                            }
                            if let errorMessage {
                                Label(errorMessage, systemImage: "exclamationmark.circle")
                                    .font(.system(size: 12)).textSelection(.enabled)
                            }
                            if !logLines.isEmpty {
                                DisclosureGroup("Журнал операции") {
                                    Text(logLines.joined(separator: "\n"))
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(.secondary).textSelection(.enabled)
                                        .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
                                }.font(.system(size: 12, weight: .medium))
                            }
                        }.padding(18).frame(maxWidth: .infinity, alignment: .leading).forgeSurface()
                    }
                }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
            }.scrollDismissesKeyboard(.interactively)
                .background(Color.black.ignoresSafeArea())
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    VStack(spacing: 12) {
                        Button(action: onApply) {
                            HStack {
                                if isBusy { ProgressView().tint(.black) }
                                Text(isBusy ? "Выполняется…" : "Применить").font(.system(size: 16, weight: .semibold))
                                Spacer()
                                Image(systemName: "arrow.up.right").font(.system(size: 14, weight: .semibold))
                            }.foregroundStyle(.black).padding(18).frame(maxWidth: .infinity)
                                .background(.white, in: RoundedRectangle(cornerRadius: 20))
                                .opacity(isBusy ? 0.5 : 1)
                        }.buttonStyle(.plain).disabled(isBusy)
                        if let warning {
                            Text(warning).font(.system(size: 12, weight: .medium)).foregroundStyle(.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }.padding(20).background(.black.opacity(0.97))
                }
                .navigationBarTitleDisplayMode(.inline)
                .toolbarBackground(.black, for: .navigationBar)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(action: onClose) {
                            Image(systemName: "chevron.left").font(.system(size: 15, weight: .semibold))
                                .frame(width: 34, height: 34).background(.white.opacity(0.08), in: Circle())
                        }.disabled(isBusy).accessibilityLabel("Назад")
                    }
                }
        }.tint(.white)
            .onReceive(NotificationCenter.default.publisher(for: .toolRespringUnconfirmed)) { notification in
                respringMessage = notification.userInfo?["message"] as? String
            }
            .alert("Respring", isPresented: Binding(get: { respringMessage != nil }, set: { if !$0 { respringMessage = nil } })) {
                Button("ОК") { respringMessage = nil }
            } message: { Text(respringMessage ?? "") }
    }
}
