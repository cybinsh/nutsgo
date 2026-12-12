import Foundation
import Observation
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

enum AppAppearanceMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }

    var shortTitle: String {
        switch self {
        case .system: return "系统"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }

    var preferredColorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    #if canImport(UIKit)
    var userInterfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: return .unspecified
        case .light: return .light
        case .dark: return .dark
        }
    }
    #endif
}

@Observable
final class AppPreferences {
    private enum Keys {
        static let localUserProfile = "nutsgo.localUserProfile"
        static let appearanceMode = "nutsgo.appearanceMode"
        static let profitColorScheme = "nutsgo.profitColorScheme"
        static let defaultDurationHours = "nutsgo.defaultDurationHours"
    }

    private let defaults: UserDefaults

    var userProfile: LocalUserProfile {
        didSet {
            if let encoded = try? JSONEncoder().encode(userProfile) {
                defaults.set(encoded, forKey: Keys.localUserProfile)
            }
        }
    }

    var appearanceMode: AppAppearanceMode {
        didSet {
            defaults.set(appearanceMode.rawValue, forKey: Keys.appearanceMode)
            applyWindowAppearance()
        }
    }

    var profitColorScheme: ProfitColorScheme {
        didSet { defaults.set(profitColorScheme.rawValue, forKey: Keys.profitColorScheme) }
    }

    var defaultDurationHours: Double {
        didSet { defaults.set(defaultDurationHours, forKey: Keys.defaultDurationHours) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        if let data = defaults.data(forKey: Keys.localUserProfile),
           let decoded = try? JSONDecoder().decode(LocalUserProfile.self, from: data) {
            self.userProfile = decoded
        } else {
            self.userProfile = LocalUserProfile()
        }

        if let raw = defaults.string(forKey: Keys.appearanceMode),
           let mode = AppAppearanceMode(rawValue: raw) {
            self.appearanceMode = mode
        } else {
            self.appearanceMode = .system
        }

        if let raw = defaults.string(forKey: Keys.profitColorScheme),
           let scheme = ProfitColorScheme(rawValue: raw) {
            self.profitColorScheme = scheme
        } else {
            self.profitColorScheme = .redUpGreenDown
        }

        let storedDuration = defaults.double(forKey: Keys.defaultDurationHours)
        self.defaultDurationHours = storedDuration > 0 ? storedDuration : 4.0
    }

    @MainActor
    func applyWindowAppearance() {
        #if canImport(UIKit)
        let style = appearanceMode.userInterfaceStyle
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows {
                window.overrideUserInterfaceStyle = style
            }
        }
        #endif
    }
}
