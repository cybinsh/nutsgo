import Foundation
import Observation
import SwiftUI
import UIKit

enum AppAppearanceMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var shortTitle: String {
        switch self {
        case .system: return L10n.tr("appearance.system", fallback: "系统")
        case .light: return L10n.tr("appearance.light", fallback: "浅色")
        case .dark: return L10n.tr("appearance.dark", fallback: "深色")
        }
    }

    var preferredColorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    var userInterfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: return .unspecified
        case .light: return .light
        case .dark: return .dark
        }
    }
}

@Observable
final class AppPreferences {
    private enum Keys {
        static let localUserProfile = "nutsgo.localUserProfile"
        static let appLanguage = "nutsgo.appLanguage"
        static let appearanceMode = "nutsgo.appearanceMode"
        static let profitColorScheme = "nutsgo.profitColorScheme"
        static let defaultDurationHours = "nutsgo.defaultDurationHours"
    }

    private let defaults: UserDefaults

    var language: AppLanguage {
        didSet {
            defaults.set(language.rawValue, forKey: Keys.appLanguage)
            L10n.activeLanguage = language
            L10n.applySystemLanguageOverride(language, defaults: defaults)
        }
    }

    var resolvedLocale: Locale {
        language.locale
    }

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

        if let rawLang = defaults.string(forKey: Keys.appLanguage),
           let lang = AppLanguage(rawValue: rawLang) {
            self.language = lang
        } else {
            self.language = .system
        }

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
            self.appearanceMode = .dark
        }

        if let raw = defaults.string(forKey: Keys.profitColorScheme),
           let scheme = ProfitColorScheme(rawValue: raw) {
            self.profitColorScheme = scheme
        } else {
            self.profitColorScheme = AppLanguage.defaultUsesRedUp() ? .redUpGreenDown : .greenUpRedDown
        }

        let storedDuration = defaults.double(forKey: Keys.defaultDurationHours)
        self.defaultDurationHours = storedDuration > 0 ? storedDuration : 4.0
        L10n.activeLanguage = self.language
    }

    @MainActor
    func applyWindowAppearance() {
        let style = appearanceMode.userInterfaceStyle
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows {
                window.overrideUserInterfaceStyle = style
            }
        }
    }
}
