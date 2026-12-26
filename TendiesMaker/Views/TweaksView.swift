import SwiftUI

@MainActor
final class TweaksToolModel: ObservableObject {
    @Published var isBusy = false
    @Published var statusLine = ""
    @Published var summary: String?
    @Published var errorMessage: String?
    @Published var logLines: [String] = []

    @Published var isLoaded = false
    @Published var enabledToggleIDs: Set<String> = []
    @Published var lowPower: GestaltCatalog.LowPowerChoice = .original
    @Published var subtype: GestaltCatalog.Subtype = .original
    @Published var productType = ""
    @Published var customDeviceName = ""
    @Published var modelNumber = ""
    @Published var regionSuffix = ""

    @Published var cacheExtraCount = 0
    @Published var backupSaved = false
    @Published var ipadosCachePatchAvailable = false
    @Published var internalFeaturesCachePatchAvailable = false
    private var operationID = UUID()

    private let manager = MobileGestaltManager.shared

    init() {
        backupSaved = MobileGestaltManager.shared.hasBackup
    }

    private func makeLogHandler() -> (String) -> Void {
        { [weak self] line in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.logLines.append(line)
                    if self.logLines.count > 160 { self.logLines.removeFirst(self.logLines.count - 160) }
                    if self.isBusy { self.statusLine = line }
                }
            }
        }
    }

    func setToggle(_ id: String, enabled: Bool) {
        var updated = enabledToggleIDs
        if enabled { updated.insert(id) } else { updated.remove(id) }
        enabledToggleIDs = updated
    }

    var hasRiskySelection: Bool {
        enabledToggleIDs.contains(GestaltCatalog.ipadosToggleID)
            || enabledToggleIDs.contains(GestaltCatalog.internalFeaturesToggleID)
            || enabledToggleIDs.contains("apple_internal_install")
            || enabledToggleIDs.contains("internal_storage_view")
    }

    func load(force: Bool = false) {
        guard !isBusy, force || !isLoaded else { return }
        isBusy = true
        summary = nil
        errorMessage = nil
        statusLine = "Загрузка MobileGestalt…"
        logLines.removeAll()
        let runID = UUID()
        operationID = runID
        let log = makeLogHandler()

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            do {
                let snapshot = try MobileGestaltManager.shared.loadSnapshot(onLog: log)
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let self, self.operationID == runID else { return }
                        self.apply(snapshot: snapshot)
                        self.isLoaded = true
                        self.isBusy = false
                        self.statusLine = "Готово"
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let self, self.operationID == runID else { return }
                        self.isBusy = false
                        self.statusLine = "Ошибка"
                        self.errorMessage = error.localizedDescription
                        self.logLines.append("Ошибка: \(error.localizedDescription)")
                    }
                }
            }
        }
    }

    private func apply(snapshot: GestaltSnapshot) {
        cacheExtraCount = snapshot.cacheExtra.count
        backupSaved = snapshot.originalSaved
        ipadosCachePatchAvailable = snapshot.ipadosCachePatchAvailable
        internalFeaturesCachePatchAvailable = snapshot.internalFeaturesCachePatchAvailable

        let manifest = snapshot.manifest
        var ids = Set(manifest.enabledToggleIDs)
        if manifest.ipadosMode { ids.insert(GestaltCatalog.ipadosToggleID) }
        if manifest.internalFeatures { ids.insert(GestaltCatalog.internalFeaturesToggleID) }
        enabledToggleIDs = ids
        lowPower = GestaltCatalog.LowPowerChoice(rawValue: manifest.lowPower) ?? .original
        subtype = GestaltCatalog.Subtype(rawValue: manifest.subtype) ?? .original
        productType = manifest.productType ?? ""
        customDeviceName = manifest.customDeviceName ?? ""
        modelNumber = manifest.modelNumber ?? ""
        regionSuffix = manifest.regionSuffix ?? ""
    }

    func apply(inPlaceWrite: Bool) {
        guard !isBusy, isLoaded else { return }
        let selection = GestaltSelection(
            enabledToggleIDs: enabledToggleIDs,
            lowPower: lowPower,
            subtype: subtype,
            customDeviceName: customDeviceName,
            productType: productType,
            modelNumber: modelNumber,
            regionSuffix: regionSuffix,
            inPlaceWrite: inPlaceWrite
        )
        isBusy = true
        summary = nil
        errorMessage = nil
        statusLine = "Применение твиков…"
        logLines.removeAll()
        let runID = UUID()
        operationID = runID
        let log = makeLogHandler()

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            do {
                let result = try MobileGestaltManager.shared.apply(selection: selection, onLog: log)
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let self, self.operationID == runID else { return }
                        self.isBusy = false
                        self.statusLine = "Готово"
                        self.summary = result.summary
                        self.backupSaved = true
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let self, self.operationID == runID else { return }
                        self.isBusy = false
                        self.statusLine = "Ошибка"
                        self.errorMessage = error.localizedDescription
                        self.logLines.append("Ошибка: \(error.localizedDescription)")
                    }
                }
            }
        }
    }

    func revert() {
        // v27: откат доступен даже если загрузка снимка не удалась —
        // резервная копия лежит в контейнере приложения и не требует isLoaded.
        guard !isBusy else { return }
        isBusy = true
        summary = nil
        errorMessage = nil
        statusLine = "Откат MobileGestalt…"
        logLines.removeAll()
        let runID = UUID()
        operationID = runID
        let log = makeLogHandler()

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            do {
                let result = try MobileGestaltManager.shared.revert(onLog: log)
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let self, self.operationID == runID else { return }
                        self.isBusy = false
                        self.statusLine = "Готово"
                        self.summary = result.summary
                        self.enabledToggleIDs = []
                        self.lowPower = .original
                        self.subtype = .original
                        self.productType = ""
                        self.customDeviceName = ""
                        self.modelNumber = ""
                        self.regionSuffix = ""
                        self.backupSaved = MobileGestaltManager.shared.hasBackup
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let self, self.operationID == runID else { return }
                        self.isBusy = false
                        self.statusLine = "Ошибка"
                        self.errorMessage = error.localizedDescription
                        self.logLines.append("Ошибка: \(error.localizedDescription)")
                    }
                }
            }
        }
    }

    func cancel() {
        guard isBusy else { return }
        operationID = UUID()
        isBusy = false
        statusLine = "Закреплено в журнале"
        summary = "Идёт завершение уже начатой операции. Не закрывай приложение во время записи; повторно открой Tweaks после завершения."
    }
}

private enum TweaksAlert: Identifiable {
    case riskyApply(String)
    case revertConfirm

    var id: String {
        switch self {
        case .riskyApply: return "riskyApply"
        case .revertConfirm: return "revertConfirm"
        }
    }
}

struct TweaksView: View {
    var onClose: () -> Void
    @StateObject private var model = TweaksToolModel()
    @AppStorage("tweaks.inPlaceWrite") private var inPlaceWrite = true
    @State private var activeAlert: TweaksAlert?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isSupportedOS: Bool { WorseQueryEngine.isSupported }
    private var supportState: WorseQueryEngine.SupportState { WorseQueryEngine.supportState }
    private var appGroupAvailable: Bool { WorseQueryEngine.isAppGroupAvailable }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    notices
                    preparationCard
                    displaySection
                    softwareSection
                    hardwareSection
                    spoofSection
                    experimentalSection
                    writeOptionsCard
                    laraBetaEntryCard
                    if model.isBusy || model.summary != nil || model.errorMessage != nil || !model.logLines.isEmpty {
                        logCard
                    }
                    creditsCard
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color.black.ignoresSafeArea())
            .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.black, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: onClose) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 15, weight: .semibold))
                            .frame(width: 34, height: 34)
                            .background(.white.opacity(0.08), in: Circle())
                    }
                    .disabled(model.isBusy)
                    .accessibilityLabel("Назад")
                }
            }
        }
        .tint(.white)
        .onAppear { model.load() }
        .alert(item: $activeAlert) { item in
            switch item {
            case .riskyApply(let message):
                return Alert(
                    title: Text("Подтверди применение"),
                    message: Text(message),
                    primaryButton: .default(Text("Применить")) { model.apply(inPlaceWrite: inPlaceWrite) },
                    secondaryButton: .cancel(Text("Отмена"))
                )
            case .revertConfirm:
                return Alert(
                    title: Text("Откатить все твики?"),
                    message: Text("Будет восстановлен оригинальный MobileGestalt.plist из резервной копии. После отката нужен полный рестарт iPhone."),
                    primaryButton: .destructive(Text("Откатить")) { model.revert() },
                    secondaryButton: .cancel(Text("Отмена"))
                )
            }
        }
    }

    // MARK: - Header and notices

    /// Дополнительный вход в отдельный модуль Lara (бета, iOS 18).
    private var laraBetaEntryCard: some View {
        NavigationLink {
            LaraBetaView(onClose: {}).forgeFeatureLifecycle()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "sparkles").font(.system(size: 20)).foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Lara · бета (только iOS 18)").font(.system(size: 15, weight: .semibold))
                    Text("SpringBoard Customizer, Dock, Card Overwrite, Font Overwrite и др. через DarkSword")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(.secondary)
            }
            .padding(16)
            .forgeSurface()
        }
        .buttonStyle(.plain)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 16) {
            Image(systemName: "slider.horizontal.3")
                .font(.system(size: 31, weight: .light))
                .frame(width: 64, height: 64)
                .forgeSurface(radius: 21)
                .accessibilityHidden(true)
            Text("Tweaks").font(.system(size: 34, weight: .bold)).tracking(-1)
            Text("MobileGestalt-твики как в WorkTweaks: Dynamic Island, Always-On Display, Camera Control, Internal Features и спуфинг модели. \(WorseQueryEngine.osVersionLabel).")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var notices: some View {
        let notice = WorseQueryEngine.supportNotice
        if !notice.title.isEmpty {
            noticeCard(
                icon: "exclamationmark.triangle.fill",
                tint: notice.isWarning ? .orange : .red,
                title: notice.title,
                text: notice.text
            )
        }
        if !appGroupAvailable {
            noticeCard(
                icon: "key.horizontal.fill",
                tint: .orange,
                title: "App Group недоступна — включён резервный доступ",
                text: "worse_query не сможет использовать group.com.tendiesmaker.app (например, если IPA не сохранил право App Groups). Приложение автоматически попробует доступ к SystemGroup через hotd0g (PhotosFileProvider). Для основного маршрута лучше переподписать IPA с App Groups."
            )
        }
        noticeCard(
            icon: "exclamationmark.octagon.fill",
            tint: .red,
            title: "Высокий риск",
            text: "Твики изменяют системный /private/var/containers/Shared/SystemGroup/systemgroup.com.apple.mobilegestaltcache/Library/Caches/com.apple.MobileGestalt.plist. Возможны сломанные функции и бутлуп. Если после применения что-то пошло не так — не перезагружай iPhone, сначала нажми «Откатить» и восстанови оригинал. Полный эффект появляется только после полного рестарта устройства."
        )
    }

    private func noticeCard(icon: String, tint: Color, title: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.system(size: 16, weight: .semibold)).foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 14, weight: .semibold))
                Text(text).font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(tint.opacity(0.35), lineWidth: 1)
        }
    }

    // MARK: - Preparation status

    @ViewBuilder
    private var preparationCard: some View {
        if !model.isLoaded, model.isBusy || model.errorMessage != nil {
            VStack(alignment: .leading, spacing: 10) {
                if model.isBusy {
                    HStack(spacing: 10) {
                        ProgressView().tint(.white)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Подготовка твиков…").font(.system(size: 14, weight: .semibold))
                            Text(model.statusLine).font(.system(size: 11)).foregroundStyle(.secondary)
                        }
                    }
                } else if let error = model.errorMessage {
                    Label(error, systemImage: "exclamationmark.circle")
                        .font(.system(size: 12)).foregroundStyle(.red)
                        .textSelection(.enabled)
                    Button {
                        model.load(force: true)
                    } label: {
                        HStack {
                            Text("Повторить").font(.system(size: 13, weight: .semibold))
                            Spacer()
                            Image(systemName: "arrow.clockwise").font(.system(size: 14, weight: .semibold))
                        }
                        .padding(.horizontal, 14).padding(.vertical, 12)
                        .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(model.isBusy || !isSupportedOS)
                }
                if !isSupportedOS && MobileGestaltManager.shared.hasBackup {
                    Button {
                        activeAlert = .revertConfirm
                    } label: {
                        HStack {
                            Text("Вернуть оригинал из резервной копии").font(.system(size: 13, weight: .semibold))
                            Spacer()
                            Image(systemName: "arrow.uturn.backward").font(.system(size: 14, weight: .semibold))
                        }
                        .padding(.horizontal, 14).padding(.vertical, 12)
                        .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(model.isBusy)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .forgeSurface(radius: 20)
        }
    }

    // MARK: - Sections

    private var displaySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(.display)
            ForEach(GestaltCatalog.toggles(in: .display)) { toggleCard($0) }
            artworkPickerCard
        }
    }

    private var softwareSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(.software)
            if let chargeToggle = GestaltCatalog.chargeLimitToggle {
                chargeLimit80Card(chargeToggle)
            }
            ForEach(GestaltCatalog.toggles(in: .software).filter { $0.id != GestaltCatalog.chargeLimitToggleID }) { toggleCard($0) }
            lowPowerCard
            Text("Apple Intelligence: включи твик Apple Intelligence, выбери в «Спуфинге модели» iPhone 17 Pro (iPhone18,1), включи «Ограничение заряда до 80%» (Charge Limit Menu), нажми «Применить» и сделай полный рестарт. После этого в Настройках → Apple Intelligence & Siri должна появиться кнопка Join Waitlist. Автоматического переключателя для Siri AI Cache Patch нет: WorkTweaks делает его вручную правкой одного символа в CacheData на строке ~104 (через Filza).")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
        }
    }

    private func chargeLimit80Card(_ toggle: GestaltToggle) -> some View {
        let isOn = model.enabledToggleIDs.contains(toggle.id)
        return VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: Binding(
                get: { model.enabledToggleIDs.contains(toggle.id) },
                set: { model.setToggle(toggle.id, enabled: $0) }
            )) {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: toggle.icon)
                        .font(.system(size: 15, weight: .medium))
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(toggle.title)
                                .font(.system(size: 14, weight: .semibold))
                                .fixedSize(horizontal: false, vertical: true)
                            Text("80%")
                                .font(.system(size: 9, weight: .bold))
                                .padding(.horizontal, 6).padding(.vertical, 3)
                                .background(.green.opacity(0.25), in: Capsule())
                                .foregroundStyle(.green)
                        }
                        Text(toggle.subtitle)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .tint(Color(white: 0.55))
            .disabled(model.isBusy || !model.isLoaded)

            VStack(alignment: .leading, spacing: 6) {
                chargeLimitStep(1, "Включи переключатель и нажми «Применить» внизу экрана.")
                chargeLimitStep(2, "Полностью перезагрузи iPhone (Respring недостаточно).")
                chargeLimitStep(3, "Настройки → Аккумулятор → Зарядка → Ограничение зарядки → 80%.")
                Text("iOS не даёт приложению записать процент лимита напрямую: это настройка подсистемы питания, а не MobileGestalt. Твик открывает меню; если пункта нет или зарядка не останавливается на 80% — модель или версия iOS не поддерживает ограничение.")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(isOn ? 1 : 0.72)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeSurface(radius: 20)
    }

    private func chargeLimitStep(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text("\(number)")
                .font(.system(size: 10, weight: .bold))
                .frame(width: 18, height: 18)
                .background(.white.opacity(0.12), in: Circle())
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var hardwareSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(.hardware)
            ForEach(GestaltCatalog.toggles(in: .hardware)) { toggleCard($0) }
        }
    }

    private var spoofSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "checklist").font(.system(size: 15, weight: .semibold))
                Text("Спуфинг модели и региона").font(.system(size: 17, weight: .bold))
            }
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "iphone").foregroundStyle(.secondary).frame(width: 24)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Модель устройства (ProductType)").font(.system(size: 14, weight: .semibold))
                        Text("Подмена h9jDsbgj7xIVeIQ8S3/X3Q. Нужна для Apple Intelligence; может сломать Face ID. Не спуфь обратно, если хочешь сохранить Apple Intelligence.")
                            .font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }
                Picker("Модель устройства", selection: $model.productType) {
                    Text("Не менять (оригинал)").tag("")
                    ForEach(GestaltCatalog.spoofModels) { item in
                        Text(item.title).tag(item.productType)
                    }
                }
                .pickerStyle(.menu)
                .tint(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .forgeSurface(radius: 20)

            VStack(alignment: .leading, spacing: 12) {
                labeledField(
                    title: "Номер модели (Model Number)",
                    placeholder: "например, MPUA3PA/A",
                    text: $model.modelNumber
                )
                labeledField(
                    title: "Суффикс региона",
                    placeholder: "например, PA/A",
                    text: $model.regionSuffix
                )
                Text("Пустые поля означают «как в оригинале». Номер модели пишется в zHeENZu+wbg7PUprwNwBWg, суффикс региона — в 97JDvERpVwO+GHtthIh7hA.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .forgeSurface(radius: 20)
        }
    }

    private var experimentalSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(.experimental)
            ForEach(GestaltCatalog.toggles(in: .experimental)) { toggleCard($0) }
        }
    }

    private func sectionHeader(_ section: GestaltSection) -> some View {
        HStack(spacing: 8) {
            Image(systemName: section.icon).font(.system(size: 15, weight: .semibold))
            Text(section.title).font(.system(size: 17, weight: .bold))
        }
    }

    private func toggleCard(_ toggle: GestaltToggle) -> some View {
        let unavailable = isToggleUnavailable(toggle)
        return Toggle(isOn: Binding(
            get: { model.enabledToggleIDs.contains(toggle.id) },
            set: { newValue in
                if !unavailable || !newValue {
                    model.setToggle(toggle.id, enabled: newValue)
                }
            }
        )) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: toggle.icon)
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 24)
                    .foregroundStyle(unavailable ? Color.secondary : Color.white)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(toggle.title).font(.system(size: 14, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                        if toggle.isHighRisk {
                            Text("РИСК")
                                .font(.system(size: 8, weight: .bold))
                                .padding(.horizontal, 6).padding(.vertical, 3)
                                .background(.red.opacity(0.25), in: Capsule())
                                .foregroundStyle(.red)
                        }
                    }
                    Text(toggle.subtitle).font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    if let note = toggle.note, !note.isEmpty {
                        Text(note)
                            .font(.system(size: 10))
                            .foregroundStyle(toggle.isHighRisk ? Color.orange : Color.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if toggle.id == GestaltCatalog.ipadosToggleID && !model.ipadosCachePatchAvailable {
                        Text("CacheData-патч iPadOS Mode недоступен на этом устройстве или версии iOS.")
                            .font(.system(size: 10)).foregroundStyle(.red)
                    }
                    if toggle.id == GestaltCatalog.internalFeaturesToggleID && !model.internalFeaturesCachePatchAvailable {
                        Text("CacheData-патч Internal Features недоступен на этом устройстве или версии iOS.")
                            .font(.system(size: 10)).foregroundStyle(.red)
                    }
                }
            }
        }
        .tint(Color(white: 0.55))
        .disabled(model.isBusy || !model.isLoaded || unavailable)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeSurface(radius: 20)
        .opacity(unavailable ? 0.55 : 1)
    }

    private func isToggleUnavailable(_ toggle: GestaltToggle) -> Bool {
        if toggle.id == GestaltCatalog.ipadosToggleID && !model.ipadosCachePatchAvailable { return true }
        if toggle.id == GestaltCatalog.internalFeaturesToggleID && !model.internalFeaturesCachePatchAvailable { return true }
        return false
    }

    // MARK: - Pickers and write options

    private var artworkPickerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "paintbrush.pointed").foregroundStyle(.secondary).frame(width: 24)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Dynamic Island: субтип устройства").font(.system(size: 14, weight: .semibold))
                    Text("Меняет ArtworkDeviceSubType внутри oPeik/9e8lQWMszEjbPzng. «Dynamic Island от iPhone Air» ставит 2736; iPhone 16 Pro Max — 2868; «Отключить» — 0.")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
            Picker("Субтип устройства", selection: $model.subtype) {
                ForEach(GestaltCatalog.Subtype.allCases) { item in
                    Text(item.title).tag(item)
                }
            }
            .pickerStyle(.menu)
            .tint(.white)
            .frame(maxWidth: .infinity, alignment: .leading)

            Text("Своё имя устройства (ArtworkDeviceProductDescription)")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
            TextField("Оставь пустым, чтобы не менять", text: $model.customDeviceName)
                .font(.system(size: 13))
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .padding(.horizontal, 12).padding(.vertical, 10)
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeSurface(radius: 20)
    }

    private var lowPowerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "gearshape").foregroundStyle(.secondary).frame(width: 24)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Liquid Glass Low-Performance Mode").font(.system(size: 14, weight: .semibold))
                    Text("Ключ SAGvsp6O6kAQ4fEfDJpC4Q: «Включить» = 1, «Отключить» = 0, «Как в системе» = вернуть оригинал. Не используй одновременно включение и отключение.")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
            Picker("Liquid Glass Low-Performance Mode", selection: $model.lowPower) {
                ForEach(GestaltCatalog.LowPowerChoice.allCases) { choice in
                    Text(choice.title).tag(choice)
                }
            }
            .pickerStyle(.segmented)
            .disabled(model.isBusy || !model.isLoaded)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeSurface(radius: 20)
    }

    private var writeOptionsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: $inPlaceWrite) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Persist after reboot (in-place запись)").font(.system(size: 14, weight: .semibold))
                    Text("Когда включено, MobileGestalt.plist перезаписывается в том же inode — iOS реже перегенерирует кэш после перезагрузки. Выключи, чтобы использовать атомарную замену файла.")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
            .tint(Color(white: 0.55))
            .disabled(model.isBusy)
            Text("После «Применить» обязательно перезагрузи iPhone полностью: respring применяет не все ключи, а часть изменений вступает в силу только при загрузке.")
                .font(.system(size: 11)).foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeSurface(radius: 20)
    }

    private func labeledField(title: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
            TextField(placeholder, text: text)
                .font(.system(size: 13, design: .monospaced))
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .padding(.horizontal, 12).padding(.vertical, 10)
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    // MARK: - Log and credits

    private var logCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if model.isBusy {
                HStack(spacing: 10) {
                    ProgressView().tint(.white)
                    Text(model.statusLine.isEmpty ? "Выполняю…" : model.statusLine)
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                }
            }
            if let summary = model.summary {
                Label(summary, systemImage: "checkmark.circle").font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
            }
            if let error = model.errorMessage {
                Label(error, systemImage: "exclamationmark.circle")
                    .font(.system(size: 12)).foregroundStyle(.red).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !model.logLines.isEmpty {
                DisclosureGroup("Журнал операции") {
                    Text(model.logLines.joined(separator: "\n"))
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 8)
                }.font(.system(size: 12, weight: .medium))
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeSurface(radius: 20)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: model.isBusy)
    }

    private var creditsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Как это работает").font(.system(size: 13, weight: .semibold))
            Text("Доступ к SystemGroup даёт worse_query (ForceQuit OS, GPL-3.0) через App Group. Ключи CacheExtra и логика твиков основаны на WorkTweaks (adnan120hz), mond (rooootdev, AGPL-3.0) и Nugget (leminlimez, GPL-3.0). MobileGestalt-кэш читается и перезаписывается только после явного нажатия «Применить»; оригинал сохраняется в Application Support/TendiesTools/MobileGestalt.")
                .font(.system(size: 10)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeSurface(radius: 18)
    }

    // MARK: - Bottom bar

    private var bottomBar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    if model.hasRiskySelection {
                        activeAlert = .riskyApply("Включены опасные твики: iPadOS Mode, Internal Features или Internal-функции. Возможны бутлуп, Recovery Mode и потеря данных. Продолжай только если понимаешь риск и сделал бэкап.")
                    } else {
                        model.apply(inPlaceWrite: inPlaceWrite)
                    }
                } label: {
                    HStack {
                        if model.isBusy { ProgressView().tint(.black) }
                        Text(model.isBusy ? "Выполняется…" : "Применить").font(.system(size: 15, weight: .semibold))
                        Spacer()
                        Image(systemName: "arrow.up.right").font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundStyle(.black)
                    .padding(.horizontal, 16).padding(.vertical, 15)
                    .frame(maxWidth: .infinity)
                    .background(.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .opacity((model.isBusy || !model.isLoaded || !isSupportedOS) ? 0.45 : 1)
                }
                .buttonStyle(.plain)
                .disabled(model.isBusy || !model.isLoaded || !isSupportedOS)

                Button {
                    activeAlert = .revertConfirm
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "arrow.uturn.backward").font(.system(size: 15, weight: .semibold))
                        Text("Откатить").font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .frame(width: 82)
                    .padding(.vertical, 10)
                    .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .opacity((model.isBusy || !model.backupSaved) ? 0.45 : 1)
                }
                .buttonStyle(.plain)
                .disabled(model.isBusy || !model.backupSaved)
                .accessibilityLabel("Откатить твики")
            }
            Text("После Apply или Revert нужен полный рестарт iPhone. Не перезагружай устройство, если считаешь, что MobileGestalt.plist повреждён — сначала нажми «Откатить».")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 10)
        .background(.black.opacity(0.97))
        .overlay(alignment: .topTrailing) {
            if model.isBusy {
                Button("Журнал →") { model.cancel() }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.gray)
                    .padding(.top, 0)
                    .padding(.trailing, 20)
            }
        }
    }
}
