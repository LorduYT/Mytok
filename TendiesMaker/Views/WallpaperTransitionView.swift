import SwiftUI

/// Shared by the editor and full-screen preview. Both states stay mounted through the animation.
struct WallpaperTransitionView: View, Animatable {
    let layers: [WallpaperLayer]
    let imagesProvider: (String) -> UIImage?
    var mediaDirectory: URL? = nil
    var progress: CGFloat = 0
    var sleeping = false
    var showClock = true
    var timeText = "9:41"
    var isPlaying = true
    var showsHomeIcons = false
    var showsLockControls = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }
    var body: some View {
        GeometryReader { geo in
            let p = min(1, max(0, progress))
            ZStack {
                LayerStackView(layers: layers, state: .unlocked, imagesProvider: imagesProvider,
                    showClock: false, isPlaying: isPlaying, mediaDirectory: mediaDirectory)
                    .scaleEffect(reduceMotion ? 1 : 1.055 - 0.055 * p)
                if showsHomeIcons {
                    WallpaperHomeIcons().padding(.horizontal, geo.size.width * 0.075)
                        .padding(.top, geo.size.height * 0.09).padding(.bottom, geo.size.height * 0.045)
                        .scaleEffect(reduceMotion ? 1 : 0.88 + p * 0.12)
                        .offset(y: reduceMotion ? 0 : (1-p) * geo.size.height * 0.06)
                        .opacity(Double(p)).allowsHitTesting(false)
                }
                ZStack {
                    LayerStackView(layers: layers, state: sleeping ? .aod : .locked, imagesProvider: imagesProvider,
                        showClock: showClock, timeText: timeText, isPlaying: isPlaying, mediaDirectory: mediaDirectory)
                    if showsLockControls && !sleeping {
                        VStack {
                            Spacer()
                            HStack {
                                Image(systemName: "flashlight.on.fill")
                                Spacer()
                                Image(systemName: "camera.fill")
                            }.font(.title3).padding(.horizontal, 30).padding(.bottom, 40)
                        }
                    }
                }
                .offset(y: reduceMotion ? 0 : -p * geo.size.height)
                .opacity(Double(1-p))
                .allowsHitTesting(false)
            }.frame(width: geo.size.width, height: geo.size.height).clipped()
        }
    }
}

/// Deterministic gesture math: cancellation and reverse swipes use the same endpoints.
enum WallpaperSwipe {
    static func progress(start: CGFloat, translation: CGFloat, height: CGFloat) -> CGFloat {
        guard height.isFinite, height > 0, translation.isFinite, start.isFinite else { return min(1, max(0, start.isFinite ? start : 0)) }
        return min(1, max(0, start - translation / height))
    }
    static func destination(start: CGFloat, progress: CGFloat, predicted: CGFloat) -> CGFloat {
        if start < 0.5 { return progress > 0.22 || predicted > 0.4 ? 1 : 0 }
        return progress < 0.78 || predicted < 0.6 ? 0 : 1
    }
}

private struct WallpaperHomeIcons: View {
    private let colors: [Color] = [.red, .orange, .yellow, .green, .mint, .cyan, .blue, .indigo, .purple, .pink]
    var body: some View {
        VStack(spacing: 0) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 15), count: 4), spacing: 18) {
                ForEach(0..<20) { index in
                    VStack(spacing: 5) {
                        RoundedRectangle(cornerRadius: 15).fill(colors[index % colors.count].gradient).aspectRatio(1, contentMode: .fit)
                        Capsule().fill(.white.opacity(0.75)).frame(width: 25, height: 3)
                    }
                }
            }
            Spacer(minLength: 14)
            HStack(spacing: 16) {
                ForEach(0..<4) { index in
                    RoundedRectangle(cornerRadius: 15).fill(colors[(index*2+1) % colors.count].gradient).aspectRatio(1, contentMode: .fit)
                }
            }.padding(12).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26))
        }
    }
}
