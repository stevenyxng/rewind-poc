import Foundation

/// Light/dark: follow the phone, or force one.
nonisolated enum Appearance: String, CaseIterable, Codable, Sendable {
    case system, light, dark

    var label: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    var next: Appearance {
        switch self {
        case .system: .dark
        case .dark: .light
        case .light: .system
        }
    }
}

/// Visual theme: the flat default plus device-style looks.
nonisolated enum ThemeID: String, CaseIterable, Codable, Sendable {
    case minimal, pearl, graphite, lcd, arcade

    var label: String {
        switch self {
        case .minimal: "Minimal"
        case .pearl: "Pearl"
        case .graphite: "Graphite"
        case .lcd: "Backlight"
        case .arcade: "Arcade"
        }
    }

    var next: ThemeID {
        let all = Self.allCases
        return all[(all.firstIndex(of: self)! + 1) % all.count]
    }
}

/// User settings, persisted in UserDefaults.
@Observable
final class AppSettings {
    var clickSound: Bool { didSet { defaults.set(clickSound, forKey: "clickSound") } }
    var haptics: Bool { didSet { defaults.set(haptics, forKey: "haptics") } }
    var shuffle: Bool { didSet { defaults.set(shuffle, forKey: "shuffle") } }
    var repeatMode: RepeatMode { didSet { defaults.set(repeatMode.rawValue, forKey: "repeatMode") } }
    var appearance: Appearance { didSet { defaults.set(appearance.rawValue, forKey: "appearance") } }
    var theme: ThemeID { didSet { defaults.set(theme.rawValue, forKey: "theme") } }
    /// First-launch tutorial has been finished or skipped.
    var tutorialSeen: Bool { didSet { defaults.set(tutorialSeen, forKey: "tutorialSeen") } }

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        clickSound = defaults.object(forKey: "clickSound") as? Bool ?? true
        haptics = defaults.object(forKey: "haptics") as? Bool ?? true
        shuffle = defaults.object(forKey: "shuffle") as? Bool ?? false
        repeatMode = RepeatMode(rawValue: defaults.string(forKey: "repeatMode") ?? "") ?? .off
        appearance = Appearance(rawValue: defaults.string(forKey: "appearance") ?? "") ?? .system
        theme = ThemeID(rawValue: defaults.string(forKey: "theme") ?? "") ?? .minimal
        tutorialSeen = defaults.bool(forKey: "tutorialSeen")
    }
}
