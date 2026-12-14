import Foundation

nonisolated enum AppLanguage: String, CaseIterable, Identifiable, Codable, Sendable {
    case system = "system"
    case zhHans = "zh-Hans"
    case zhHant = "zh-Hant"
    case en = "en"
    case ja = "ja"
    case ko = "ko"
    case th = "th"
    case vi = "vi"
    case es = "es"
    case ptBR = "pt-BR"
    case de = "de"
    case fr = "fr"

    var id: String { rawValue }

    /// Resolves `.system` against OS preferred languages across all supported B/C/D-tier locales,
    /// falling back to English (`en`) for unsupported OS languages.
    var resolvedCode: String {
        switch self {
        case .system:
            return Self.systemPreferredCode()
        default:
            return rawValue
        }
    }

    var resolvedLanguage: AppLanguage {
        AppLanguage(rawValue: resolvedCode) ?? .en
    }

    var locale: Locale {
        Locale(identifier: resolvedCode)
    }

    var isChinese: Bool {
        resolvedCode.hasPrefix("zh")
    }

    var shortTitle: String {
        switch self {
        case .system:
            return L10n.tr("lang.system", fallback: "跟随系统")
        case .zhHans:
            return "中文"
        case .zhHant:
            return "繁體"
        case .en:
            return "EN"
        case .ja:
            return "日本語"
        case .ko:
            return "한국어"
        case .th:
            return "ไทย"
        case .vi:
            return "VI"
        case .es:
            return "ES"
        case .ptBR:
            return "PT"
        case .de:
            return "DE"
        case .fr:
            return "FR"
        }
    }

    var displayName: String {
        switch self {
        case .system:
            return L10n.tr("lang.system", fallback: "跟随系统")
        case .zhHans:
            return "简体中文"
        case .zhHant:
            return "繁體中文"
        case .en:
            return "English"
        case .ja:
            return "日本語"
        case .ko:
            return "한국어"
        case .th:
            return "ไทย"
        case .vi:
            return "Tiếng Việt"
        case .es:
            return "Español"
        case .ptBR:
            return "Português (Brasil)"
        case .de:
            return "Deutsch"
        case .fr:
            return "Français"
        }
    }

    var subtitle: String {
        switch self {
        case .system:
            let resolved = AppLanguage(rawValue: Self.systemPreferredCode()) ?? .en
            let resolvedName = resolved.displayName
            return L10n.fmt("lang.system_subtitle", fallback: "自动匹配系统语言（当前：%@）", resolvedName)
        case .zhHans:
            return L10n.tr("lang.zh_hans.sub", fallback: "中文（简体）")
        case .zhHant:
            return L10n.tr("lang.zh_hant.sub", fallback: "中文（繁体）")
        case .en:
            return L10n.tr("lang.en.sub", fallback: "英文")
        case .ja:
            return L10n.tr("lang.ja.sub", fallback: "日语")
        case .ko:
            return L10n.tr("lang.ko.sub", fallback: "韩语")
        case .th:
            return L10n.tr("lang.th.sub", fallback: "泰语")
        case .vi:
            return L10n.tr("lang.vi.sub", fallback: "越南语")
        case .es:
            return L10n.tr("lang.es.sub", fallback: "西班牙语")
        case .ptBR:
            return L10n.tr("lang.pt_br.sub", fallback: "葡萄牙语（巴西）")
        case .de:
            return L10n.tr("lang.de.sub", fallback: "德语")
        case .fr:
            return L10n.tr("lang.fr.sub", fallback: "法语")
        }
    }

    static var explicitLanguages: [AppLanguage] {
        allCases.filter { $0 != .system }
    }

    static func systemPreferredCode(preferredLanguages: [String] = Locale.preferredLanguages) -> String {
        for lang in preferredLanguages {
            let lower = lang.lowercased()
            if lower.hasPrefix("zh") {
                if lower.contains("hant") || lower.contains("-tw") || lower.contains("_tw")
                    || lower.contains("-hk") || lower.contains("_hk")
                    || lower.contains("-mo") || lower.contains("_mo") {
                    return "zh-Hant"
                }
                return "zh-Hans"
            }
            if lower.hasPrefix("ja") { return "ja" }
            if lower.hasPrefix("ko") { return "ko" }
            if lower.hasPrefix("th") { return "th" }
            if lower.hasPrefix("vi") { return "vi" }
            if lower.hasPrefix("es") { return "es" }
            if lower.hasPrefix("pt") { return "pt-BR" }
            if lower.hasPrefix("de") { return "de" }
            if lower.hasPrefix("fr") { return "fr" }
            if lower.hasPrefix("en") { return "en" }
        }
        return "en"
    }

    /// Regional default profit color convention: Greater China defaults to red-up/green-down;
    /// global users default to green-up/red-down.
    static func defaultUsesRedUp(
        locale: Locale = .autoupdatingCurrent,
        preferredLanguages: [String] = Locale.preferredLanguages
    ) -> Bool {
        let regionCode = locale.region?.identifier.uppercased() ?? ""
        if ["CN", "HK", "MO", "TW"].contains(regionCode) {
            return true
        }
        if regionCode.isEmpty, let first = preferredLanguages.first?.lowercased(), first.hasPrefix("zh") {
            return true
        }
        return false
    }
}

nonisolated enum L10n {
    private static let lock = NSLock()
    private static let storageKey = "nutsgo.appLanguage"

    nonisolated(unsafe) private static var _activeLanguage: AppLanguage = {
        if let raw = UserDefaults.standard.string(forKey: storageKey),
           let stored = AppLanguage(rawValue: raw) {
            return stored
        }
        return .system
    }()

    nonisolated(unsafe) private static var _cachedBundles: [String: Bundle] = [:]
    nonisolated(unsafe) private static var _testingCatalog: [String: [String: String]]? = nil

    static var activeLanguage: AppLanguage {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _activeLanguage
        }
        set {
            lock.lock()
            _activeLanguage = newValue
            lock.unlock()
        }
    }

    static var resolvedCode: String {
        activeLanguage.resolvedCode
    }

    static var activeLocale: Locale {
        activeLanguage.locale
    }

    static var isChinese: Bool {
        activeLanguage.isChinese
    }

    /// Syncs `AppleLanguages` so UIKit system sheets & next-launch permission dialogs align with chosen language.
    static func applySystemLanguageOverride(_ language: AppLanguage, defaults: UserDefaults = .standard) {
        switch language {
        case .system:
            defaults.removeObject(forKey: "AppleLanguages")
        default:
            defaults.set([language.rawValue], forKey: "AppleLanguages")
        }
    }

    /// Looks up a localized string for `key` in the active language's `.lproj` bundle
    /// (or the loaded `.xcstrings` catalog when running standalone CLI unit tests).
    static func tr(_ key: String, fallback: String? = nil) -> String {
        let code = resolvedCode

        lock.lock()
        let testingMap = _testingCatalog
        lock.unlock()

        if let testingMap,
           let entry = testingMap[key],
           let value = entry[code] ?? entry["zh-Hans"] ?? entry["en"] {
            return value
        }

        if let bundle = lprojBundle(for: code) {
            let sentinel = "__NUTSGO_MISSING__"
            let resolved = bundle.localizedString(forKey: key, value: sentinel, table: "AppStrings")
            if resolved != sentinel {
                return resolved
            }
        }

        return fallback ?? key
    }

    /// Formats a localized template string using `activeLocale`.
    static func fmt(_ key: String, fallback: String? = nil, _ arguments: CVarArg...) -> String {
        let template = tr(key, fallback: fallback)
        return String(format: template, locale: activeLocale, arguments: arguments)
    }

    private static func lprojBundle(for code: String) -> Bundle? {
        lock.lock()
        if let cached = _cachedBundles[code] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let candidates: [String] = code == "zh-Hans"
            ? ["zh-Hans", "zh_CN", "zh"]
            : (code == "zh-Hant"
               ? ["zh-Hant", "zh_TW", "zh-HK", "zh-Hans"]
               : (code == "pt-BR" ? ["pt-BR", "pt", "en"] : [code, "en"]))

        for candidate in candidates {
            if let path = Bundle.main.path(forResource: candidate, ofType: "lproj"),
               let bundle = Bundle(path: path) {
                lock.lock()
                _cachedBundles[code] = bundle
                lock.unlock()
                return bundle
            }
        }
        return nil
    }

    // MARK: - Standalone CLI Unit Test Catalog Support

    /// Loads a `.xcstrings` JSON catalog directly so standalone `swiftc` tests can validate
    /// both `zh-Hans` and `en` output without an `.app` bundle.
    @discardableResult
    static func loadCatalogForTesting(at path: String) -> Bool {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let strings = json["strings"] as? [String: Any] else {
            return false
        }

        var parsed: [String: [String: String]] = [:]
        for (key, rawEntry) in strings {
            guard let entry = rawEntry as? [String: Any],
                  let localizations = entry["localizations"] as? [String: Any] else {
                continue
            }
            var langMap: [String: String] = [:]
            for (lang, rawLoc) in localizations {
                if let locDict = rawLoc as? [String: Any],
                   let unit = locDict["stringUnit"] as? [String: Any],
                   let value = unit["value"] as? String {
                    langMap[lang] = value
                }
            }
            if !langMap.isEmpty {
                parsed[key] = langMap
            }
        }

        lock.lock()
        _testingCatalog = parsed
        lock.unlock()
        return true
    }

    static func clearTestingCatalog() {
        lock.lock()
        _testingCatalog = nil
        lock.unlock()
    }
}
