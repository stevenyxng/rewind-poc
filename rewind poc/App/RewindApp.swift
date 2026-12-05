import SwiftUI

@main
struct RewindApp: App {
    @State private var model = AppModel.live()
    @Environment(\.scenePhase) private var scenePhase
    @State private var showSplash = true
    @State private var splashRevealed = false
    @State private var splashAnimationFinished = false
    @State private var coldLaunchPending = true

    var body: some Scene {
        WindowGroup {
            ZStack {
                Group {
                    if model.variantReady {
                        ContentView(model: model)
                            .environment(\.splashRevealed, splashRevealed)
                    } else {
                        Theme.of(model.settings.theme).splashBackground.ignoresSafeArea()
                    }
                }
                if showSplash {
                    SplashView {
                        splashAnimationFinished = true
                        finishSplashIfReady()
                    }
                        .transition(.splashLift)
                        .zIndex(1)
                }
            }
            .environment(\.theme, Theme.of(model.settings.theme))
            .preferredColorScheme(Theme.of(model.settings.theme).colorScheme ?? model.settings.appearance.colorScheme)
            .task {
                // App-open ads are temporarily disabled.
                coldLaunchPending = false
                finishSplashIfReady()
                await model.start()
            }
            .onOpenURL { url in
                model.spotifyManager.handleCallback(url)
            }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            switch phase {
            case .active:
                model.spotifyManager.setAppActive(true)
                model.sceneBecameActive()
                model.becameActive()
            case .inactive:
                model.spotifyManager.setAppActive(false)
            case .background:
                model.spotifyManager.setAppActive(false)
                model.sceneEnteredBackground()
            default: break
            }
        }
    }

    private func finishSplashIfReady() {
        guard splashAnimationFinished, !coldLaunchPending else { return }
        withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.45)) {
            showSplash = false
            splashRevealed = true
        }
    }
}

extension Appearance {
    /// nil = follow the phone's setting.
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}
