import Foundation

enum AppBranding {
    nonisolated static let fallbackDisplayName = "NutsGo"
    nonisolated static var slogan: String {
        L10n.tr("app.slogan", fallback: "策略分析 · 牌桌工具 · 记分统计")
    }
    static let contactEmail = "cybinsh@126.com"
    static let websiteURL = URL(string: "https://cybinsh.github.io/nutsgo/")!
    static let privacyPolicyURL = URL(string: "https://cybinsh.github.io/nutsgo/privacy.html")!
    static let supportURL = URL(string: "https://cybinsh.github.io/nutsgo/support.html")!
    nonisolated static let appStoreID = "6852786307"
    nonisolated static let appStoreReviewURL = URL(string: "https://apps.apple.com/app/id\(appStoreID)?action=write-review")!

    nonisolated static var displayName: String {
        if let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String,
           !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return name
        }
        if let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String,
           !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return name
        }
        return fallbackDisplayName
    }

    nonisolated static var shortVersion: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.0"
    }

    nonisolated static var buildNumber: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? "1"
    }

    nonisolated static var versionText: String {
        "\(shortVersion) (\(buildNumber))"
    }
}
