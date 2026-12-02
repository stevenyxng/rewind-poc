import SwiftUI

@main
struct RewindApp: App {
    @State private var model = AppModel.live()
    @Environment(\.scenePhase) private var scenePhase
    @State private var showSplash = true
    @State private var splashRevealed = false
    @State private var splashAnimationFinished = false
    @State private var coldLaunchPending = true
    @State private var isSceneActive = false
    @State private var returnedFromBackground = false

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
                #if os(iOS)
                AppOpenAdManager.shared.startForColdLaunch(
                    canPresent: { coldLaunchPending && isSceneActive },
                    completion: {
                        coldLaunchPending = false
                        finishSplashIfReady()
                    }
                )
                Task {
                    try? await Task.sleep(for: .seconds(5))
                    if !AppOpenAdManager.shared.isShowing {
                        coldLaunchPending = false
                        finishSplashIfReady()
                    }
                }
                #else
                coldLaunchPending = false
                #endif
                await model.start()
            }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            isSceneActive = phase == .active
            switch phase {
            case .active:
                #if os(iOS)
                if returnedFromBackground {
                    returnedFromBackground = false
                    AppOpenAdManager.shared.showIfAvailable()
                }
                #endif
                model.sceneBecameActive()
            case .background:
                returnedFromBackground = true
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
