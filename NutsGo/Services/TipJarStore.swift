import Foundation
import Observation
import StoreKit

enum TipTier: String, CaseIterable, Identifiable, Sendable {
    case coffee = "com.chenyibo.nutsgo.tip.coffee"
    case milkTea = "com.chenyibo.nutsgo.tip.milktea"
    case meal = "com.chenyibo.nutsgo.tip.meal"
    case feast = "com.chenyibo.nutsgo.tip.feast"

    var id: String { rawValue }
    var productID: String { rawValue }

    static var allProductIDs: [String] {
        allCases.map(\.productID)
    }

    var emoji: String {
        switch self {
        case .coffee: return "☕️"
        case .milkTea: return "🧋"
        case .meal: return "🍔"
        case .feast: return "🥂"
        }
    }

    var title: String {
        switch self {
        case .coffee: return L10n.tr("tip.tier.coffee.title", fallback: "请喝一杯咖啡")
        case .milkTea: return L10n.tr("tip.tier.milktea.title", fallback: "请喝一杯奶茶")
        case .meal: return L10n.tr("tip.tier.meal.title", fallback: "请吃一顿简餐")
        case .feast: return L10n.tr("tip.tier.feast.title", fallback: "超级支持者赞助")
        }
    }

    var subtitle: String {
        switch self {
        case .coffee: return L10n.tr("tip.tier.coffee.sub", fallback: "给深夜写代码的作者续一口清醒 buff")
        case .milkTea: return L10n.tr("tip.tier.milktea.sub", fallback: "支持持续打磨更好用的记录与统计体验")
        case .meal: return L10n.tr("tip.tier.meal.sub", fallback: "感谢认可，让独立开发更有动力长期更新")
        case .feast: return L10n.tr("tip.tier.feast.sub", fallback: "致敬慷慨支持，陪你一起把工具越做越好")
        }
    }

    var isRecommended: Bool {
        self == .coffee
    }

    var thankYouMessage: String {
        let appName = AppBranding.displayName
        switch self {
        case .coffee:
            return L10n.fmt("tip.tier.coffee.thanks", fallback: "咖啡已收到！精神百倍继续迭代「%@」，祝你和朋友们玩得开心 ☕️", appName)
        case .milkTea:
            return L10n.tr("tip.tier.milktea.thanks", fallback: "奶茶已续上！感谢你的慷慨支持，祝你每次聚会都状态在线 🧋")
        case .meal:
            return L10n.tr("tip.tier.meal.thanks", fallback: "简餐安排上了！非常感谢你的认可，我们会继续认真打磨每一个细节 🍔")
        case .feast:
            return L10n.tr("tip.tier.feast.thanks", fallback: "超级支持已收到！由衷感谢你的慷慨鼓励，祝你生活愉快、好运连连 🥂")
        }
    }
}

/// Pure, testable transaction accounting helper that guarantees idempotent tip counting
/// and ensures refunded/revoked StoreKit transactions never increment `tipCount`.
enum TipTransactionLedger {
    struct Outcome: Equatable, Sendable {
        let newTipCount: Int
        let didCountNewTip: Bool
        let didRevokeCountedTip: Bool
    }

    static let maxStoredTransactionIDs = 200

    static func apply(
        transactionID: UInt64,
        isRevoked: Bool,
        currentTipCount: Int,
        processedIDs: inout [UInt64],
        revokedIDs: inout [UInt64]
    ) -> Outcome {
        if isRevoked {
            guard !revokedIDs.contains(transactionID) else {
                return Outcome(newTipCount: currentTipCount, didCountNewTip: false, didRevokeCountedTip: false)
            }
            revokedIDs.append(transactionID)
            trim(&revokedIDs)

            if processedIDs.contains(transactionID) {
                let updated = max(0, currentTipCount - 1)
                return Outcome(newTipCount: updated, didCountNewTip: false, didRevokeCountedTip: true)
            }
            return Outcome(newTipCount: currentTipCount, didCountNewTip: false, didRevokeCountedTip: false)
        }

        if processedIDs.contains(transactionID) || revokedIDs.contains(transactionID) {
            return Outcome(newTipCount: currentTipCount, didCountNewTip: false, didRevokeCountedTip: false)
        }

        processedIDs.append(transactionID)
        trim(&processedIDs)
        return Outcome(newTipCount: currentTipCount + 1, didCountNewTip: true, didRevokeCountedTip: false)
    }

    private static func trim(_ ids: inout [UInt64]) {
        if ids.count > maxStoredTransactionIDs {
            ids.removeFirst(ids.count - maxStoredTransactionIDs)
        }
    }
}

@MainActor
@Observable
final class TipJarStore {
    enum LoadState: Equatable {
        case idle
        case loading
        case loaded
        case unavailable(String)
    }

    private enum Keys {
        static let tipCount = "nutsgo.tipJar.count"
        static let processedTransactionIDs = "nutsgo.tipJar.processedTransactionIDs"
        static let revokedTransactionIDs = "nutsgo.tipJar.revokedTransactionIDs"
    }

    @ObservationIgnored private let defaults: UserDefaults
    private var productsByID: [String: Product] = [:]
    @ObservationIgnored private var processedTransactionIDs: [UInt64]
    @ObservationIgnored private var revokedTransactionIDs: [UInt64]
    @ObservationIgnored nonisolated(unsafe) private var updatesTask: Task<Void, Never>?
    @ObservationIgnored nonisolated(unsafe) private var unfinishedTask: Task<Void, Never>?

    private(set) var loadState: LoadState = .idle
    private(set) var purchasingTier: TipTier? = nil
    private(set) var tipCount: Int

    var thankYouTier: TipTier? = nil
    var alertMessage: String? = nil

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.tipCount = max(0, defaults.integer(forKey: Keys.tipCount))
        self.processedTransactionIDs = Self.loadIDs(from: defaults, key: Keys.processedTransactionIDs)
        self.revokedTransactionIDs = Self.loadIDs(from: defaults, key: Keys.revokedTransactionIDs)
        startTransactionListener()
        processUnfinishedTransactions()
    }

    deinit {
        updatesTask?.cancel()
        unfinishedTask?.cancel()
    }

    func product(for tier: TipTier) -> Product? {
        productsByID[tier.productID]
    }

    func loadProductsIfNeeded() async {
        if case .loaded = loadState, !productsByID.isEmpty {
            return
        }
        await loadProducts()
    }

    func loadProducts() async {
        guard loadState != .loading else { return }
        loadState = .loading
        do {
            let fetched = try await Product.products(for: TipTier.allProductIDs)
            var map: [String: Product] = [:]
            for product in fetched {
                map[product.id] = product
            }
            productsByID = map
            if map.isEmpty {
                loadState = .unavailable(L10n.tr("tip.error.no_products", fallback: "暂未获取到 App Store 打赏商品，请稍后再试。"))
            } else {
                loadState = .loaded
            }
        } catch {
            loadState = .unavailable(L10n.tr("tip.error.network", fallback: "无法连接 App Store，请检查网络后重试。"))
        }
    }

    func purchase(_ tier: TipTier) async {
        guard purchasingTier == nil else { return }
        guard let product = productsByID[tier.productID] else {
            alertMessage = L10n.tr("tip.error.not_loaded", fallback: "商品信息尚未加载完成，请稍后重试。")
            return
        }

        purchasingTier = tier
        defer { purchasingTier = nil }

        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                let transaction = try checkVerified(verification)
                await finalizeTransaction(transaction, showThankYou: true)
            case .userCancelled:
                break
            case .pending:
                alertMessage = L10n.tr("tip.error.pending", fallback: "订单已提交，等待家长或系统确认完成后生效。")
            @unknown default:
                break
            }
        } catch StoreError.failedVerification {
            alertMessage = L10n.tr("tip.error.verification", fallback: "未能通过 Apple 交易校验，请稍后重试。")
        } catch {
            alertMessage = L10n.fmt("tip.error.purchase_failed", fallback: "支付未能完成：%@", error.localizedDescription)
        }
    }

    private func startTransactionListener() {
        updatesTask?.cancel()
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                guard !Task.isCancelled else { break }
                guard let self else { break }
                await self.handleTransactionUpdate(result, showThankYou: true)
            }
        }
    }

    private func processUnfinishedTransactions() {
        unfinishedTask?.cancel()
        unfinishedTask = Task { [weak self] in
            for await result in Transaction.unfinished {
                guard !Task.isCancelled else { break }
                guard let self else { break }
                await self.handleTransactionUpdate(result, showThankYou: false)
            }
        }
    }

    private func handleTransactionUpdate(
        _ verification: VerificationResult<Transaction>,
        showThankYou: Bool
    ) async {
        do {
            let transaction = try checkVerified(verification)
            await finalizeTransaction(transaction, showThankYou: showThankYou)
        } catch {
            // Ignore unverified background updates without blocking the user.
        }
    }

    private func finalizeTransaction(_ transaction: Transaction, showThankYou: Bool) async {
        guard let tier = TipTier(rawValue: transaction.productID) else {
            await transaction.finish()
            return
        }

        let outcome = TipTransactionLedger.apply(
            transactionID: transaction.id,
            isRevoked: transaction.revocationDate != nil,
            currentTipCount: tipCount,
            processedIDs: &processedTransactionIDs,
            revokedIDs: &revokedTransactionIDs
        )

        tipCount = outcome.newTipCount
        defaults.set(tipCount, forKey: Keys.tipCount)
        Self.saveIDs(processedTransactionIDs, to: defaults, key: Keys.processedTransactionIDs)
        Self.saveIDs(revokedTransactionIDs, to: defaults, key: Keys.revokedTransactionIDs)

        await transaction.finish()

        if outcome.didCountNewTip && showThankYou {
            AppTheme.hapticSuccess()
            thankYouTier = tier
        }
    }

    private static func loadIDs(from defaults: UserDefaults, key: String) -> [UInt64] {
        let strings = defaults.stringArray(forKey: key) ?? []
        return strings.compactMap(UInt64.init)
    }

    private static func saveIDs(_ ids: [UInt64], to defaults: UserDefaults, key: String) {
        defaults.set(ids.map(String.init), forKey: key)
    }

    private enum StoreError: Error {
        case failedVerification
    }

    private func checkVerified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .unverified:
            throw StoreError.failedVerification
        case .verified(let safe):
            return safe
        }
    }
}
