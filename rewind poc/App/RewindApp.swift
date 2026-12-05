import SwiftUI

@main
struct RewindApp: App {
    @Environment(\.scenePhase) private var scenePhase
<<<<<<< HEAD
    @State private var model = AppModel.live()
    @State private var returnedFromBackground = false
    @State private var coldLaunchPending = true
    @State private var isSceneActive = false

    var body: some Scene {
        WindowGroup {
            Group {
                if model.variantReady && !coldLaunchPending {
                    ContentView(model: model)
                } else {
                    Theme.background.ignoresSafeArea()
=======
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
>>>>>>> main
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
<<<<<<< HEAD
            .preferredColorScheme(model.settings.appearance.colorScheme)
            .task {
                #if os(iOS)
                AppOpenAdManager.shared.startForColdLaunch(
                    canPresent: { coldLaunchPending && isSceneActive },
                    completion: { coldLaunchPending = false }
                )
                Task {
                    try? await Task.sleep(for: .seconds(5))
                    coldLaunchPending = false
                }
                #else
                coldLaunchPending = false
                #endif
                await model.start()
            }
            .onOpenURL { model.spotifyManager.handleCallback($0) }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            isSceneActive = phase == .active
            model.spotifyManager.setAppActive(isSceneActive)
=======
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            isSceneActive = phase == .active
>>>>>>> main
            switch phase {
            case .active:
                #if os(iOS)
                if returnedFromBackground {
                    returnedFromBackground = false
                    AppOpenAdManager.shared.showIfAvailable()
                }
                #endif
                model.sceneBecameActive()
<<<<<<< HEAD
                model.becameActive()
=======
>>>>>>> main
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
