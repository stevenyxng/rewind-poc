import SwiftUI

@main
struct RewindApp: App {
    @Environment(\.scenePhase) private var scenePhase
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
                }
            }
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
            switch phase {
            case .active:
                #if os(iOS)
                if returnedFromBackground {
                    returnedFromBackground = false
                    AppOpenAdManager.shared.showIfAvailable()
                }
                #endif
                model.sceneBecameActive()
                model.becameActive()
            case .background:
                returnedFromBackground = true
                model.sceneEnteredBackground()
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
