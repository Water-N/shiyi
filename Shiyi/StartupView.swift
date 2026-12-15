import SwiftUI

enum StartupBranding {
    static let fontName = "ShiyiLaunchSerif-Light"
    static var versionLabel: String {
        guard let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              !version.isEmpty else { return "食宜" }
        return "v" + version
    }
}

struct StartupContainerView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showingStartup = PreviewLaunch.screen == nil || ["startup", "startup-flow"].contains(PreviewLaunch.screen ?? "")
    var body: some View {
        ZStack {
            Color("LaunchBackground").ignoresSafeArea()
            if !showingStartup {
                RootView().transition(.opacity)
            }
            if showingStartup {
                StartupView(frozen: PreviewLaunch.screen == "startup", finish: finish)
                    .transition(.opacity).zIndex(1)
            }
        }
        .statusBarHidden(showingStartup)
    }
    private func finish() {
        guard showingStartup else { return }
        if reduceMotion { showingStartup = false }
        else { withAnimation(.easeOut(duration: 0.18)) { showingStartup = false } }
    }
}

private struct StartupView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let frozen: Bool
    let finish: () -> Void
    @State private var settled = false
    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let scale = min(size.width / 390, size.height / 720)
            let artworkWidth = min(size.width * 1.04, size.height * 0.48)
            let visible = settled || reduceMotion || frozen
            ZStack {
                Color("LaunchBackground")
                header(scale: scale)
                    .position(x: size.width / 2, y: size.height * 0.24)
                    .opacity(visible ? 1 : 0).offset(y: visible ? 0 : 7 * scale)
                    .animation(reduceMotion || frozen ? nil : .easeOut(duration: 0.9).delay(0.08), value: settled)
                Image("LaunchCeramic").resizable().scaledToFit()
                    .frame(width: artworkWidth, height: artworkWidth)
                    .scaleEffect(visible ? 1 : 0.975)
                    .position(x: size.width / 2, y: size.height * 0.39 + artworkWidth / 2)
                    .opacity(visible ? 1 : 0).offset(y: visible ? 0 : 13 * scale)
                    .animation(reduceMotion || frozen ? nil : .timingCurve(0.2, 0.65, 0.3, 1, duration: 1.15), value: settled)
                    .accessibilityHidden(true)
                Text("把日常，慢慢吃好。")
                    .font(.custom(StartupBranding.fontName, fixedSize: 15.6 * scale)).tracking(2.6 * scale)
                    .foregroundStyle(Color("LaunchSecondary"))
                    .position(x: size.width / 2, y: size.height - 86 * scale)
                Text(StartupBranding.versionLabel)
                    .font(.system(size: 15.6 * scale)).tracking(2.34 * scale)
                    .foregroundStyle(Color("LaunchSecondary"))
                    .position(x: size.width / 2, y: size.height - max(geometry.safeAreaInsets.bottom, 24) - 16 * scale)
                    .accessibilityIdentifier("startup-version")
            }
            .contentShape(Rectangle()).onTapGesture(perform: finish)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("startup-screen")
            .accessibilityAction(named: Text("进入食宜"), finish)
        }
        .ignoresSafeArea()
        .task { @MainActor in
            guard !frozen else { settled = true; return }
            do {
                if reduceMotion || UIAccessibility.isVoiceOverRunning {
                    settled = true
                    try await Task.sleep(nanoseconds: 200_000_000)
                } else {
                    try await Task.sleep(nanoseconds: 20_000_000)
                    settled = true
                    try await Task.sleep(nanoseconds: 1_150_000_000)
                }
                try Task.checkCancellation()
                finish()
            } catch { /* Leaving the startup view cancels its timer. */ }
        }
    }
    private func header(scale: CGFloat) -> some View {
        VStack(spacing: 19.5 * scale) {
            Text("SHIYI").font(.custom(StartupBranding.fontName, fixedSize: 13 * scale)).tracking(6.5 * scale)
                .foregroundStyle(Color("LaunchSecondary"))
            Text("食宜").font(.custom(StartupBranding.fontName, fixedSize: 67.6 * scale))
                .tracking(16.9 * scale).padding(.leading, 16.9 * scale).foregroundStyle(Color("LaunchInk"))
            Text("每一餐，刚好适合你")
                .font(.custom(StartupBranding.fontName, fixedSize: 15.6 * scale)).tracking(2.6 * scale)
                .foregroundStyle(Color("LaunchSecondary"))
        }.multilineTextAlignment(.center)
    }
}
