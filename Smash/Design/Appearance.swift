import SwiftUI

/// User-controlled appearance override. Smash opens in dark mode and the
/// player can switch to light or system appearance any time.
nonisolated enum AppearancePreference: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    static let storageKey = "AppearancePreference"

    static var current: AppearancePreference {
        UserDefaults.standard.string(forKey: storageKey)
            .flatMap(AppearancePreference.init(rawValue:)) ?? .dark
    }
}
