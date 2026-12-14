import Foundation

enum AppBranding {
    nonisolated static let fallbackDisplayName = "NutsGo"
    nonisolated static var slogan: String {
        L10n.tr("app.slogan", fallback: "策略分析 · 牌桌工具 · 记分统计")
    }
    static let contactEmail = "cybinsh@126.com"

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
