import Foundation

enum SettlementEngine {
    static func summary(for players: [SettlementPlayerRecord]) -> SettlementSummary {
        let totalBuyIn = players.reduce(0) { $0 + $1.buyIn }
        let totalCashOut = players.reduce(0) { $0 + $1.cashOut }
        let rawCashBalance = totalBuyIn - totalCashOut
        let finalNetSum = players.reduce(0) { $0 + $1.finalNet }
        let hasAdjustments = players.contains(where: \.hasAdjustment)

        let state: SettlementDiscrepancyState
        if abs(rawCashBalance) < 0.005 {
            state = .balanced
        } else if rawCashBalance < 0 {
            state = .shortage(amount: abs(rawCashBalance))
        } else {
            state = .surplus(amount: rawCashBalance)
        }

        return SettlementSummary(
            playerCount: players.count,
            totalBuyIn: totalBuyIn,
            totalCashOut: totalCashOut,
            rawCashBalance: rawCashBalance,
            finalNetSum: finalNetSum,
            hasAdjustments: hasAdjustments,
            discrepancyState: state
        )
    }

    /// Computes proportional balancing using Largest Remainder Method rounded to 1-yuan integer units
    /// so every adjusted player gets a clean integer amount and the table net sum equals 0.
    static func proposeProportionalBalance(
        for players: [SettlementPlayerRecord]
    ) -> Result<BalanceProposal, BalanceProposalError> {
        guard !players.isEmpty else { return .failure(.emptyPlayers) }

        let totalBuyIn = players.reduce(0) { $0 + $1.buyIn }
        let totalCashOut = players.reduce(0) { $0 + $1.cashOut }
        let rawNetSum = totalCashOut - totalBuyIn // > 0 means shortage (钱少了), < 0 means surplus (钱多了)

        guard abs(rawNetSum) >= 0.005 else {
            return .failure(.alreadyBalanced)
        }

        let isShortage = rawNetSum > 0
        let discrepancyAmount = abs(rawNetSum)

        let eligible: [SettlementPlayerRecord]
        let weights: [Double]

        if isShortage {
            // 钱少了：水上的人按盈利比例平摊亏空（adjustment 为负）
            eligible = players.filter { $0.rawNet > 0.0001 }
            guard !eligible.isEmpty else { return .failure(.noEligibleWinners) }
            weights = eligible.map { $0.rawNet }
        } else {
            // 钱多了：水下的人按亏损比例分摊多出来的钱（adjustment 为正）
            eligible = players.filter { $0.rawNet < -0.0001 }
            guard !eligible.isEmpty else { return .failure(.noEligibleLosers) }
            weights = eligible.map { abs($0.rawNet) }
        }

        let totalWeight = weights.reduce(0, +)
        guard totalWeight > 0 else {
            return .failure(isShortage ? .noEligibleWinners : .noEligibleLosers)
        }

        // Largest Remainder Method in 1-yuan integer units
        let integerTarget = Int(floor(discrepancyAmount + 1e-9))
        let fractionalResidual = discrepancyAmount - Double(integerTarget)

        struct Quota {
            let index: Int
            let shareRatio: Double
            let exact: Double
            let floored: Int
            let remainder: Double
        }

        let quotas: [Quota] = eligible.indices.map { idx in
            let share = weights[idx] / totalWeight
            let exact = Double(integerTarget) * share
            let floored = Int(floor(exact + 1e-9))
            return Quota(
                index: idx,
                shareRatio: share,
                exact: exact,
                floored: floored,
                remainder: exact - Double(floored)
            )
        }

        var assignedUnits = quotas.map(\.floored)
        let remainingUnits = integerTarget - assignedUnits.reduce(0, +)

        if remainingUnits > 0 {
            let rankedIndices = quotas.sorted { lhs, rhs in
                if abs(lhs.remainder - rhs.remainder) > 1e-9 {
                    return lhs.remainder > rhs.remainder
                }
                if abs(weights[lhs.index] - weights[rhs.index]) > 1e-9 {
                    return weights[lhs.index] > weights[rhs.index]
                }
                return eligible[lhs.index].orderIndex < eligible[rhs.index].orderIndex
            }.map(\.index)

            for i in 0..<remainingUnits {
                assignedUnits[rankedIndices[i]] += 1
            }
        }

        // If the raw discrepancy itself had a fractional cent residual (e.g. someone entered 0.5),
        // absorb the tiny residual into the largest-weight eligible player so finalNetSum == 0 exactly.
        let largestWeightIndex = eligible.indices.max { lhs, rhs in
            if abs(weights[lhs] - weights[rhs]) > 1e-9 {
                return weights[lhs] < weights[rhs]
            }
            return eligible[lhs].orderIndex > eligible[rhs].orderIndex
        } ?? 0

        let allocations: [BalanceAllocationItem] = eligible.indices.map { idx in
            let player = eligible[idx]
            var magnitude = Double(assignedUnits[idx])
            if idx == largestWeightIndex && fractionalResidual > 1e-6 {
                magnitude += fractionalResidual
            }
            let signedAdjustment = isShortage ? -magnitude : magnitude
            return BalanceAllocationItem(
                playerID: player.id,
                name: player.name,
                rawNet: player.rawNet,
                shareRatio: quotas[idx].shareRatio,
                adjustment: signedAdjustment,
                finalNet: player.rawNet + signedAdjustment
            )
        }.sorted { abs($0.rawNet) > abs($1.rawNet) }

        let adjustmentMap = Dictionary(uniqueKeysWithValues: allocations.map { ($0.playerID, $0.adjustment) })
        let finalSum = players.reduce(0.0) { acc, player in
            acc + player.rawNet + (adjustmentMap[player.id] ?? 0)
        }

        let state: SettlementDiscrepancyState = isShortage
            ? .shortage(amount: discrepancyAmount)
            : .surplus(amount: discrepancyAmount)

        return .success(
            BalanceProposal(
                state: state,
                discrepancyAmount: discrepancyAmount,
                allocations: allocations,
                totalRawNetBefore: rawNetSum,
                totalFinalNetAfter: finalSum
            )
        )
    }

    /// Generates a minimal-count transfer list (who pays whom how much).
    static func computeTransfers(for players: [SettlementPlayerRecord]) -> [TransferInstruction] {
        var debtors: [(name: String, remaining: Double)] = players
            .filter { $0.finalNet < -0.005 }
            .map { ($0.name, abs($0.finalNet)) }
            .sorted { $0.remaining > $1.remaining }

        var creditors: [(name: String, remaining: Double)] = players
            .filter { $0.finalNet > 0.005 }
            .map { ($0.name, $0.finalNet) }
            .sorted { $0.remaining > $1.remaining }

        var transfers: [TransferInstruction] = []
        var dIndex = 0
        var cIndex = 0

        while dIndex < debtors.count && cIndex < creditors.count {
            let payAmount = min(debtors[dIndex].remaining, creditors[cIndex].remaining)
            if payAmount >= 0.005 {
                transfers.append(
                    TransferInstruction(
                        fromName: debtors[dIndex].name,
                        toName: creditors[cIndex].name,
                        amount: payAmount
                    )
                )
            }
            debtors[dIndex].remaining -= payAmount
            creditors[cIndex].remaining -= payAmount

            if debtors[dIndex].remaining < 0.005 { dIndex += 1 }
            if creditors[cIndex].remaining < 0.005 { cIndex += 1 }
        }

        return transfers
    }

    static func formatShareText(
        date: Date,
        location: String,
        blinds: String = "",
        players: [SettlementPlayerRecord],
        summary: SettlementSummary,
        transfers: [TransferInstruction],
        appName: String = (Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String) ?? "NutsGo"
    ) -> String {
        var lines: [String] = []
        let loc = location.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? L10n.tr("settlement.share.default_location", fallback: "对局记录")
            : location
        lines.append(L10n.fmt("settlement.share.header", fallback: "📋 %@ %@ 对局积分汇总", AppFormatters.fullDate(date), loc))
        lines.append(L10n.fmt(
            "settlement.share.totals",
            fallback: "总初始分：%@ ｜ 总结束分：%@",
            AppFormatters.plainCurrency(summary.totalBuyIn),
            AppFormatters.plainCurrency(summary.totalCashOut)
        ))

        if summary.hasAdjustments {
            switch summary.discrepancyState {
            case .shortage(let amount):
                lines.append(L10n.fmt(
                    "settlement.share.note_shortage",
                    fallback: "配平说明：分差缺口 %@，已由正收益玩家按比例分摊",
                    AppFormatters.plainCurrency(amount)
                ))
            case .surplus(let amount):
                lines.append(L10n.fmt(
                    "settlement.share.note_surplus",
                    fallback: "配平说明：分差盈余 %@，已按比例分给负收益玩家",
                    AppFormatters.plainCurrency(amount)
                ))
            case .balanced:
                break
            }
        }

        lines.append("")
        lines.append(L10n.tr("settlement.share.players_section", fallback: "【全员战绩】"))
        let sorted = players.sorted { $0.finalNet > $1.finalNet }
        for player in sorted {
            let netText = AppFormatters.signedCurrency(player.finalNet)
            let buyText = AppFormatters.plainCurrency(player.buyIn)
            let outText = AppFormatters.plainCurrency(player.cashOut)
            if player.hasAdjustment {
                let adjText = AppFormatters.signedCurrency(player.adjustment)
                lines.append(L10n.fmt(
                    "settlement.share.player_line_adj",
                    fallback: "• %@：%@（起%@ / 终%@，配平%@）",
                    player.name, netText, buyText, outText, adjText
                ))
            } else {
                lines.append(L10n.fmt(
                    "settlement.share.player_line",
                    fallback: "• %@：%@（起%@ / 终%@）",
                    player.name, netText, buyText, outText
                ))
            }
        }

        if !transfers.isEmpty {
            lines.append("")
            lines.append(L10n.tr("settlement.share.transfers_section", fallback: "【积分冲抵方案】"))
            for t in transfers {
                lines.append(L10n.fmt(
                    "settlement.share.transfer_line",
                    fallback: "• %@ → %@：%@",
                    t.fromName, t.toName, AppFormatters.plainCurrency(t.amount)
                ))
            }
        }

        lines.append("")
        lines.append("——")
        lines.append(L10n.fmt(
            "settlement.share.footer",
            fallback: "由「%@」生成 · App Store 搜索「%@」即可下载",
            appName, appName
        ))

        return lines.joined(separator: "\n")
    }

    /// Matches a personal session to its corresponding full-table settlement (if recorded).
    /// Priority 1: Exact `syncedSessionID == session.id`.
    /// Priority 2: Unlinked same-day settlement with players, preferring matching `isMe` final net
    /// or matching location / sole unlinked settlement on that day.
    static func matchSettlementID<T>(
        for session: SessionRecord,
        in candidates: [T],
        id: (T) -> UUID,
        date: (T) -> Date,
        location: (T) -> String,
        syncedSessionID: (T) -> UUID?,
        players: (T) -> [SettlementPlayerRecord],
        calendar: Calendar = .current
    ) -> UUID? {
        if let direct = candidates.first(where: { syncedSessionID($0) == session.id && !players($0).isEmpty }) {
            return id(direct)
        }

        let sameDayUnlinked = candidates.filter { item in
            syncedSessionID(item) == nil
                && !players(item).isEmpty
                && calendar.isDate(date(item), inSameDayAs: session.date)
        }
        guard !sameDayUnlinked.isEmpty else { return nil }

        if let byMeNet = sameDayUnlinked.first(where: { item in
            guard let me = players(item).first(where: \.isMe) else { return false }
            return abs(me.finalNet - session.netProfit) < 1.0
        }) {
            return id(byMeNet)
        }

        let sessionLoc = session.location.trimmingCharacters(in: .whitespacesAndNewlines)
        if !sessionLoc.isEmpty,
           let byLocation = sameDayUnlinked.first(where: {
               location($0).trimmingCharacters(in: .whitespacesAndNewlines) == sessionLoc
           }) {
            return id(byLocation)
        }

        if sameDayUnlinked.count == 1,
           let sole = sameDayUnlinked.first,
           location(sole).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return id(sole)
        }

        return nil
    }
}
