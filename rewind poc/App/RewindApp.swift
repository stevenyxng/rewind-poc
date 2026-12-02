import SwiftUI

@main
struct RewindApp: App {
    @State private var model = AppModel.live()
    @Environment(\.scenePhase) private var scenePhase
    @State private var showSplash = true
    @State private var splashRevealed = false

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
                        withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.45)) {
                            showSplash = false
                            splashRevealed = true
                        }
                    }
                        .transition(.splashLift)
                        .zIndex(1)
                }
            }
            .environment(\.theme, Theme.of(model.settings.theme))
            .preferredColorScheme(Theme.of(model.settings.theme).colorScheme ?? model.settings.appearance.colorScheme)
            .task { await model.start() }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active: model.sceneBecameActive()
            case .background: model.sceneEnteredBackground()
            default: break
            }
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
