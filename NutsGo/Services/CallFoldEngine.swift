import Foundation

nonisolated enum CallFoldDecision: String, Equatable, Sendable {
    case call
    case fold

    var title: String {
        switch self {
        case .call: return "CALL"
        case .fold: return "FOLD"
        }
    }

    var chineseLabel: String {
        switch self {
        case .call: return L10n.tr("callfold.call_label", fallback: "跟分")
        case .fold: return L10n.tr("callfold.fold_label", fallback: "弃牌")
        }
    }

    var tagline: String {
        switch self {
        case .call: return L10n.tr("callfold.call_tagline", fallback: "果断跟进，相信概率")
        case .fold: return L10n.tr("callfold.fold_tagline", fallback: "冷静退出，稳住节奏")
        }
    }
}

nonisolated struct CallFoldRoll: Identifiable, Equatable, Sendable {
    let id: UUID
    let decision: CallFoldDecision
    let rolledNumber: Int // 1...100
    let callPercentage: Int // 1...99
    let timestamp: Date

    init(
        id: UUID = UUID(),
        decision: CallFoldDecision,
        rolledNumber: Int,
        callPercentage: Int,
        timestamp: Date = Date()
    ) {
        self.id = id
        self.decision = decision
        self.rolledNumber = rolledNumber
        self.callPercentage = callPercentage
        self.timestamp = timestamp
    }
}

nonisolated enum CallFoldEngine {
    static func clampedCallPercentage(_ raw: Int) -> Int {
        min(max(raw, 5), 95)
    }

    /// Evaluates a rolled integer in `1...100` against `callPercentage` (`5...95`).
    /// Rolls `<= callPercentage` return `.call`; rolls `> callPercentage` return `.fold`.
    static func decide(rolledNumber: Int, callPercentage: Int) -> CallFoldDecision {
        let clampedPct = clampedCallPercentage(callPercentage)
        let clampedRoll = min(max(rolledNumber, 1), 100)
        return clampedRoll <= clampedPct ? .call : .fold
    }

    static func roll(callPercentage: Int) -> CallFoldRoll {
        let pct = clampedCallPercentage(callPercentage)
        let number = Int.random(in: 1...100)
        let decision = decide(rolledNumber: number, callPercentage: pct)
        return CallFoldRoll(
            decision: decision,
            rolledNumber: number,
            callPercentage: pct
        )
    }
}
