import SwiftUI

struct LivePreviewView: View {
    let layers: [WallpaperLayer]
    let imagesProvider: (String) -> UIImage?
    let supportsAOD: Bool
    var mediaDirectory: URL? = nil
    let onClose: () -> Void
    @EnvironmentObject private var settings: AppSettings
    @State private var state: PreviewState = .locked
    @State private var unlockProgress: CGFloat
    @State private var dragStart: CGFloat?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var playing = true

    init(layers: [WallpaperLayer], imagesProvider: @escaping (String) -> UIImage?,
         supportsAOD: Bool, mediaDirectory: URL? = nil, initialState: PreviewState = .locked,
         onClose: @escaping () -> Void) {
        self.layers = layers
        self.imagesProvider = imagesProvider
        self.supportsAOD = supportsAOD
        self.mediaDirectory = mediaDirectory
        self.onClose = onClose
        let initial = initialState == .aod && !supportsAOD ? PreviewState.locked : initialState
        _state = State(initialValue: initial)
        _unlockProgress = State(initialValue: initial == .unlocked ? 1 : 0)
    }

    var body: some View {
        GeometryReader { geo in
            let height = max(220, min(geo.size.height - 155, 790))
            let width = min(geo.size.width - 64, height * 393 / 852)
            let size = CGSize(width: width, height: width * 852 / 393)
            ZStack {
                Color.black.ignoresSafeArea()
                VStack(spacing: 18) {
                    HStack {
                        GlassIconButton(systemName: "xmark", action: onClose)
                        Spacer()
                        GlassIconButton(systemName: playing ? "pause.fill" : "play.fill") { playing.toggle() }
                    }.padding(.horizontal, 22)
                    Spacer(minLength: 0)
                    phone(size)
                    Text(caption).font(.footnote).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center).padding(.horizontal, 24)
                    Spacer(minLength: 0)
                }.padding(.top, 8)
                if settings.petEnabled { PetOverlay().ignoresSafeArea() }
            }
        }
    }

    private func phone(_ size: CGSize) -> some View {
        ZStack {
            WallpaperTransitionView(layers: layers, imagesProvider: imagesProvider,
                mediaDirectory: mediaDirectory, progress: unlockProgress, sleeping: state == .aod,
                isPlaying: playing, showsHomeIcons: true, showsLockControls: true)
            VStack {
                HStack {
                    if state == .unlocked { Text("9:41").font(.caption.bold()) }
                    Spacer()
                    if state != .aod {
                        HStack(spacing: 4) {
                            Image(systemName: "cellularbars"); Image(systemName: "wifi"); Image(systemName: "battery.100")
                        }.font(.caption2)
                    }
                }.padding(.horizontal, 22).padding(.top, 15)
                Spacer()
                if state != .aod { Capsule().fill(.white).frame(width: size.width * 0.32, height: 4).padding(.bottom, 9) }
            }.allowsHitTesting(false)
            if state != .aod {
                Capsule().fill(.black).frame(width: size.width * 0.3, height: 25)
                    .position(x: size.width / 2, y: 23).allowsHitTesting(false)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: 42, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 42).stroke(.white.opacity(0.23), lineWidth: 4))
        .contentShape(RoundedRectangle(cornerRadius: 42))
        .gesture(DragGesture(minimumDistance: 8)
            .onChanged { value in
                guard state != .aod else { return }
                guard state != .unlocked || value.startLocation.y < size.height * 0.18 else { return }
                if dragStart == nil { dragStart = unlockProgress }
                unlockProgress = WallpaperSwipe.progress(start: dragStart ?? unlockProgress,
                    translation: value.translation.height, height: size.height)
            }
            .onEnded { value in
                guard let start = dragStart else { return }
                let predicted = WallpaperSwipe.progress(start: start, translation: value.predictedEndTranslation.height, height: size.height)
                let target = WallpaperSwipe.destination(start: start, progress: unlockProgress, predicted: predicted)
                dragStart = nil
                withAnimation(reduceMotion ? .easeOut(duration: 0.18) : .spring(response: 0.42, dampingFraction: 0.88)) {
                    unlockProgress = target
                    state = target == 1 ? .unlocked : .locked
                }
            })
        .onTapGesture { if state == .aod { changeState(.locked) } }
        .accessibilityAction(named: "Разблокировать") { changeState(.unlocked) }
        .accessibilityAction(named: "Заблокировать") { changeState(.locked) }
        .overlay(alignment: .trailing) {
            Button {
                changeState(supportsAOD && state != .aod ? .aod : .locked)
            } label: {
                Capsule().fill(.gray.opacity(0.65)).frame(width: 5, height: 60)
                    .frame(width: 28, height: 86).contentShape(Rectangle())
            }.accessibilityLabel("Блокировка и AOD").offset(x: 18, y: -size.height * 0.22)
        }
    }

    private func changeState(_ next: PreviewState) {
        dragStart = nil
        withAnimation(reduceMotion ? .easeOut(duration: 0.18) : .easeInOut(duration: 0.35)) {
            state = next
            unlockProgress = next == .unlocked ? 1 : 0
        }
    }

    private var caption: String {
        switch state {
        case .locked: return "Свайп вверх — разблокировать\nКнопка сбоку — \(supportsAOD ? "AOD" : "блокировка")"
        case .unlocked: return "Потяни вниз от верхнего края, чтобы вернуться к экрану блокировки"
        case .aod: return "Нажми на экран или боковую кнопку, чтобы выйти из AOD"
        }
    }
}
