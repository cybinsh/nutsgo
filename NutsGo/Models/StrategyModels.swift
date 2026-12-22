import Foundation

// MARK: - Table Size & Positions

nonisolated enum StrategyTableSize: String, CaseIterable, Identifiable, Hashable, Sendable {
    case sixMax = "six_max"
    case nineMax = "nine_max"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sixMax: return L10n.tr("strategy.table.six_max", fallback: "6人桌")
        case .nineMax: return L10n.tr("strategy.table.nine_max", fallback: "9人桌")
        }
    }

    var positions: [TablePosition] {
        switch self {
        case .sixMax:
            return [.utg, .hj, .co, .btn, .sb, .bb]
        case .nineMax:
            return [.utg, .utg1, .utg2, .lj, .hj, .co, .btn, .sb, .bb]
        }
    }
}

nonisolated enum TablePosition: String, CaseIterable, Identifiable, Hashable, Comparable, Sendable {
    case utg = "UTG"
    case utg1 = "UTG+1"
    case utg2 = "UTG+2"
    case lj = "LJ"
    case hj = "HJ"
    case co = "CO"
    case btn = "BTN"
    case sb = "SB"
    case bb = "BB"

    var id: String { rawValue }

    var shortCode: String { rawValue }

    var chineseName: String {
        localizedName
    }

    var localizedName: String {
        switch self {
        case .utg: return L10n.tr("strategy.pos.utg", fallback: "枪口位")
        case .utg1: return L10n.tr("strategy.pos.utg1", fallback: "枪口+1")
        case .utg2: return L10n.tr("strategy.pos.utg2", fallback: "枪口+2")
        case .lj: return L10n.tr("strategy.pos.lj", fallback: "中前位")
        case .hj: return L10n.tr("strategy.pos.hj", fallback: "劫持位")
        case .co: return L10n.tr("strategy.pos.co", fallback: "关煞位")
        case .btn: return L10n.tr("strategy.pos.btn", fallback: "庄位")
        case .sb: return L10n.tr("strategy.pos.sb", fallback: "小位置")
        case .bb: return L10n.tr("strategy.pos.bb", fallback: "大位置")
        }
    }

    /// Preflop acting order index (`UTG = 0 ... BB = 8`).
    var seatOrder: Int {
        switch self {
        case .utg: return 0
        case .utg1: return 1
        case .utg2: return 2
        case .lj: return 3
        case .hj: return 4
        case .co: return 5
        case .btn: return 6
        case .sb: return 7
        case .bb: return 8
        }
    }

    /// Postflop acting order (`SB` acts first = 0, `BTN` acts last = 8).
    var postflopOrder: Int {
        switch self {
        case .sb: return 0
        case .bb: return 1
        case .utg: return 2
        case .utg1: return 3
        case .utg2: return 4
        case .lj: return 5
        case .hj: return 6
        case .co: return 7
        case .btn: return 8
        }
    }

    func isInPosition(against opponent: TablePosition) -> Bool {
        postflopOrder > opponent.postflopOrder
    }

    static func < (lhs: TablePosition, rhs: TablePosition) -> Bool {
        lhs.seatOrder < rhs.seatOrder
    }
}

// MARK: - Strategy Scenarios

nonisolated enum StrategyScenario: String, CaseIterable, Identifiable, Hashable, Sendable {
    case rfi = "rfi"
    case facingOpen = "facing_open"
    case facingThreeBet = "facing_three_bet"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .rfi: return L10n.tr("strategy.scenario.rfi", fallback: "率先开池")
        case .facingOpen: return L10n.tr("strategy.scenario.facing_open", fallback: "面对开池")
        case .facingThreeBet: return L10n.tr("strategy.scenario.facing_three_bet", fallback: "面对 3-Bet")
        }
    }

    var aggressiveLabel: String {
        switch self {
        case .rfi: return L10n.tr("strategy.action.open", fallback: "加分")
        case .facingOpen: return L10n.tr("strategy.action.three_bet", fallback: "3-Bet")
        case .facingThreeBet: return L10n.tr("strategy.action.four_bet", fallback: "4-Bet")
        }
    }

    var callLabel: String { L10n.tr("strategy.action.call", fallback: "跟分") }
    var foldLabel: String { L10n.tr("strategy.action.fold", fallback: "弃牌") }

    var supportsCall: Bool {
        self != .rfi
    }

    var requiresVillain: Bool {
        self != .rfi
    }

    var villainSelectorLabel: String {
        switch self {
        case .rfi: return L10n.tr("strategy.villain.default", fallback: "对手位置")
        case .facingOpen: return L10n.tr("strategy.villain.open", fallback: "对手开池")
        case .facingThreeBet: return L10n.tr("strategy.villain.three_bet", fallback: "对手 3-Bet")
        }
    }
}

// MARK: - 13x13 Starting Hand Matrix

nonisolated enum StartingHandType: String, CaseIterable, Hashable, Sendable {
    case pair
    case suited
    case offsuit

    var combos: Int {
        switch self {
        case .pair: return 6
        case .suited: return 4
        case .offsuit: return 12
        }
    }

    var chineseName: String {
        localizedName
    }

    var localizedName: String {
        switch self {
        case .pair: return L10n.tr("strategy.hand_type.pair", fallback: "口袋对")
        case .suited: return L10n.tr("strategy.hand_type.suited", fallback: "同花")
        case .offsuit: return L10n.tr("strategy.hand_type.offsuit", fallback: "杂色")
        }
    }
}

nonisolated struct StartingHandCell: Identifiable, Hashable, Sendable {
    let row: Int
    let col: Int
    let code: String
    let type: StartingHandType
    let combos: Int

    var id: String { code }

    /// Index into `rankSymbols` for the higher card (`0 = A ... 12 = 2`).
    var highRankIndex: Int { min(row, col) }

    /// Index into `rankSymbols` for the lower card (`0 = A ... 12 = 2`).
    var lowRankIndex: Int { max(row, col) }

    /// Rank distance (`0` for pairs, `1` for connected hands like `98s`, etc.).
    var gap: Int { lowRankIndex - highRankIndex }

    static let rankSymbols: [String] = [
        "A", "K", "Q", "J", "T", "9", "8", "7", "6", "5", "4", "3", "2"
    ]

    static let totalCombos: Int = 1326

    static let matrix: [[StartingHandCell]] = {
        (0..<13).map { row in
            (0..<13).map { col in
                let high = rankSymbols[min(row, col)]
                let low = rankSymbols[max(row, col)]
                let type: StartingHandType
                let code: String
                if row == col {
                    type = .pair
                    code = "\(high)\(low)"
                } else if row < col {
                    type = .suited
                    code = "\(high)\(low)s"
                } else {
                    type = .offsuit
                    code = "\(high)\(low)o"
                }
                return StartingHandCell(
                    row: row,
                    col: col,
                    code: code,
                    type: type,
                    combos: type.combos
                )
            }
        }
    }()

    static let allCells: [StartingHandCell] = matrix.flatMap { $0 }

    static let cellByCode: [String: StartingHandCell] = Dictionary(
        uniqueKeysWithValues: allCells.map { ($0.code, $0) }
    )
}

// MARK: - Hand Action Frequencies & Spot Stats

nonisolated enum HandActionKind: String, CaseIterable, Hashable, Sendable {
    case aggressive
    case call
    case fold
}

nonisolated struct HandActionFrequency: Equatable, Hashable, Sendable {
    let aggressive: Double
    let call: Double

    static let pureFold = HandActionFrequency(aggressive: 0, call: 0)
    static let pureAggressive = HandActionFrequency(aggressive: 1, call: 0)
    static let pureCall = HandActionFrequency(aggressive: 0, call: 1)

    init(aggressive: Double, call: Double = 0) {
        let a = Self.clampUnit(aggressive)
        let c = Self.clampUnit(call)
        let sum = a + c
        if sum > 1.0 {
            self.aggressive = a / sum
            self.call = c / sum
        } else {
            self.aggressive = a
            self.call = c
        }
    }

    var fold: Double {
        let raw = 1.0 - aggressive - call
        return raw < 0.000_001 ? 0.0 : raw
    }

    var continueFrequency: Double {
        min(1.0, aggressive + call)
    }

    var dominantAction: HandActionKind {
        let f = fold
        if aggressive >= call && aggressive >= f {
            return .aggressive
        }
        if call >= f {
            return .call
        }
        return .fold
    }

    var isMixed: Bool {
        (aggressive > 0.01 && aggressive < 0.99)
            || (call > 0.01 && call < 0.99)
            || (fold > 0.01 && fold < 0.99)
    }

    private static func clampUnit(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        if value <= 0.000_001 { return 0 }
        if value >= 0.999_999 { return 1 }
        return value
    }
}

nonisolated struct PreflopRangeStats: Equatable, Sendable {
    let aggressiveCombos: Double
    let callCombos: Double
    let foldCombos: Double
    let totalCombos: Double

    var aggressivePercentage: Double {
        totalCombos > 0 ? aggressiveCombos / totalCombos : 0
    }

    var callPercentage: Double {
        totalCombos > 0 ? callCombos / totalCombos : 0
    }

    var foldPercentage: Double {
        totalCombos > 0 ? foldCombos / totalCombos : 0
    }

    var vpipCombos: Double {
        aggressiveCombos + callCombos
    }

    var vpipPercentage: Double {
        totalCombos > 0 ? vpipCombos / totalCombos : 0
    }
}

nonisolated enum PreflopSpotSummaryStyle: String, Equatable, Hashable, Sendable {
    case rfiEarlyTight
    case rfiEarlyTransition
    case rfiMiddleBalanced
    case rfiCutoffSteal
    case rfiButtonWide
    case rfiSmallPosition
    case facingOpenTightEp
    case facingOpenMiddleIp
    case facingOpenButtonIp
    case facingOpenSmallPosOop
    case facingOpenBigPosVsEp
    case facingOpenBigPosVsMp
    case facingOpenBigPosVsLate
    case facingOpenBigPosVsSb
    case facingThreeBetOopTight
    case facingThreeBetOopLate
    case facingThreeBetIpEarlyMid
    case facingThreeBetIpLate
    case facingThreeBetBvB
}

nonisolated struct PreflopRangeSpot: Identifiable, Equatable, Sendable {
    let tableSize: StrategyTableSize
    let scenario: StrategyScenario
    let heroPosition: TablePosition
    let villainPosition: TablePosition?
    let summaryStyle: PreflopSpotSummaryStyle
    let frequencies: [String: HandActionFrequency]

    var id: String {
        let villainTag = villainPosition?.shortCode ?? "none"
        return "\(tableSize.rawValue)-\(scenario.rawValue)-\(heroPosition.shortCode)-\(villainTag)"
    }

    var spotTitle: String {
        switch scenario {
        case .rfi:
            return L10n.fmt(
                "strategy.spot_title.rfi",
                fallback: "%@ · %@ 率先开池",
                tableSize.title,
                heroPosition.shortCode
            )
        case .facingOpen:
            let villain = villainPosition?.shortCode ?? ""
            return L10n.fmt(
                "strategy.spot_title.facing_open",
                fallback: "%@ · %@ 面对 %@ 开池",
                tableSize.title,
                heroPosition.shortCode,
                villain
            )
        case .facingThreeBet:
            let villain = villainPosition?.shortCode ?? ""
            return L10n.fmt(
                "strategy.spot_title.facing_three_bet",
                fallback: "%@ · %@ 面对 %@ 3-Bet",
                tableSize.title,
                heroPosition.shortCode,
                villain
            )
        }
    }

    var summaryNote: String {
        let hero = heroPosition.shortCode
        let villain = villainPosition?.shortCode ?? ""
        let statsVal = stats
        let aggPct = String(format: "%.1f%%", statsVal.aggressivePercentage * 100.0)
        let vpipPct = String(format: "%.1f%%", statsVal.vpipPercentage * 100.0)
        let table = tableSize.title

        switch summaryStyle {
        case .rfiEarlyTight:
            return L10n.fmt(
                "strategy.summary.rfi_early_tight",
                fallback: "%@ %@（%@）后方仍有较多未行动位置，保持扎实紧凑的开池范围（约 %@），以强对子、优质高张与具备坚果潜力的同花牌为主。",
                table, hero, heroPosition.localizedName, aggPct
            )
        case .rfiEarlyTransition:
            return L10n.fmt(
                "strategy.summary.rfi_early_transition",
                fallback: "%@ %@（%@）进入早中过渡区（约 %@），逐步纳入中高对子、优质同花 A 与少量同花连张，兼顾牌力与牌面覆盖。",
                table, hero, heroPosition.localizedName, aggPct
            )
        case .rfiMiddleBalanced:
            return L10n.fmt(
                "strategy.summary.rfi_middle_balanced",
                fallback: "%@ %@（%@）位置进入后半桌，开池频率提升至约 %@，可全面纳入同花 A 与中段同花连张，兼顾高牌压制与中低牌面覆盖。",
                table, hero, heroPosition.localizedName, aggPct
            )
        case .rfiCutoffSteal:
            return L10n.fmt(
                "strategy.summary.rfi_cutoff_steal",
                fallback: "%@ %@（%@）仅剩后方少量位置，开池频率扩展至约 %@，所有口袋对与宽幅同花高张均可主动入池施压。",
                table, hero, heroPosition.localizedName, aggPct
            )
        case .rfiButtonWide:
            return L10n.fmt(
                "strategy.summary.rfi_button_wide",
                fallback: "%@ %@（%@）拥有全桌最佳翻后位置优势，常规深度 100x 下可宽幅开池约 %@，持续向后方守池位置施压。",
                table, hero, heroPosition.localizedName, aggPct
            )
        case .rfiSmallPosition:
            return L10n.fmt(
                "strategy.summary.rfi_small_position",
                fallback: "%@ %@（%@）单挑大位置（BB）虽仅剩一名对手但翻后全程无位置，开池频率约 %@，注重高张阻断与同花可玩性。",
                table, hero, heroPosition.localizedName, aggPct
            )
        case .facingOpenTightEp:
            return L10n.fmt(
                "strategy.summary.facing_open_tight_ep",
                fallback: "%@ 面对紧实的 %@ 开池且后方仍有未行动对手，以精简线性 3-Bet（%@）为主，冷跟聚焦高隐含收益的中对与强同花高张。",
                hero, villain, aggPct
            )
        case .facingOpenMiddleIp:
            return L10n.fmt(
                "strategy.summary.facing_open_middle_ip",
                fallback: "%@ 面对 %@ 开池拥有位置优势，采取均衡 3-Bet（%@）与有位置跟分（总入池 %@），兼顾强牌价值与中低牌面防守。",
                hero, villain, aggPct, vpipPct
            )
        case .facingOpenButtonIp:
            return L10n.fmt(
                "strategy.summary.facing_open_button_ip",
                fallback: "%@ 拥有全桌绝对位置优势，面对 %@ 开池可积极 3-Bet（%@）并配合宽幅跟分（总入池 %@），最大化翻后操控空间。",
                hero, villain, aggPct, vpipPct
            )
        case .facingOpenSmallPosOop:
            return L10n.fmt(
                "strategy.summary.facing_open_sb_oop",
                fallback: "%@ 翻后全程无位置且背后有 BB，面对 %@ 开池采取偏 3-Bet（%@）或弃牌的紧凑线性策略，减少被动平跟。",
                hero, villain, aggPct
            )
        case .facingOpenBigPosVsEp:
            return L10n.fmt(
                "strategy.summary.facing_open_bb_ep",
                fallback: "%@ 面对强紧的 %@ 开池虽有入池折扣，但仍需控制杂色边缘牌，主要依靠口袋对与同花牌防守（总入池 %@）并搭配精简极化 3-Bet。",
                hero, villain, vpipPct
            )
        case .facingOpenBigPosVsMp:
            return L10n.fmt(
                "strategy.summary.facing_open_bb_mp",
                fallback: "%@ 面对 %@ 开池可扩大同花牌与连张的跟分防守（总入池 %@），并以极化 3-Bet（%@）保护防守范围上限。",
                hero, villain, vpipPct, aggPct
            )
        case .facingOpenBigPosVsLate:
            return L10n.fmt(
                "strategy.summary.facing_open_bb_late",
                fallback: "%@ 面对宽幅的 %@ 开池享有极佳防守比例，总防守频率达 %@，以宽幅跟分为主并穿插 %@ 极化 3-Bet 反制。",
                hero, villain, vpipPct, aggPct
            )
        case .facingOpenBigPosVsSb:
            return L10n.fmt(
                "strategy.summary.facing_open_bb_sb",
                fallback: "%@ 面对 %@ 开池拥有翻后全程位置优势（IP），可极宽幅防守（%@），并用高频率 3-Bet（%@）持续施压。",
                hero, villain, vpipPct, aggPct
            )
        case .facingThreeBetOopTight:
            return L10n.fmt(
                "strategy.summary.facing_3bet_oop_tight",
                fallback: "%@ 开池遭遇 %@ 3-Bet 时双方范围偏紧且我方无位置，4-Bet（%@）聚焦顶级价值与同花 A 阻断，避免弱杂色高张被动跟分。",
                hero, villain, aggPct
            )
        case .facingThreeBetOopLate:
            return L10n.fmt(
                "strategy.summary.facing_3bet_oop_late",
                fallback: "%@ 面对 %@ 较高频 3-Bet 且翻后无位置，需保持足够 4-Bet（%@）反击威慑，同时保留中对与强同花高张防守（总入池 %@）。",
                hero, villain, aggPct, vpipPct
            )
        case .facingThreeBetIpEarlyMid:
            return L10n.fmt(
                "strategy.summary.facing_3bet_ip_early_mid",
                fallback: "%@ 面对 %@ 3-Bet 时翻后拥有位置优势（IP），可顺畅用口袋对与优质同花牌跟分实现胜率（总入池 %@），核心价值牌执行 4-Bet（%@）。",
                hero, villain, vpipPct, aggPct
            )
        case .facingThreeBetIpLate:
            return L10n.fmt(
                "strategy.summary.facing_3bet_ip_late",
                fallback: "%@ 面对 %@ 后位 3-Bet 拥有显著位置优势，防守范围宽裕（总入池 %@），兼顾价值与阻断 4-Bet（%@）及宽幅有位置跟分。",
                hero, villain, vpipPct, aggPct
            )
        case .facingThreeBetBvB:
            return L10n.fmt(
                "strategy.summary.facing_3bet_bvb",
                fallback: "%@ 面对 %@ 3-Bet 属于宽范围单挑对抗，翻后无位置需保持较高 4-Bet 比例（%@）保护开池范围，并保留强可玩性跟分牌（总入池 %@）。",
                hero, villain, aggPct, vpipPct
            )
        }
    }

    func frequency(for code: String) -> HandActionFrequency {
        frequencies[code] ?? .pureFold
    }

    var stats: PreflopRangeStats {
        var agg = 0.0
        var call = 0.0
        var fold = 0.0

        for cell in StartingHandCell.allCells {
            let freq = frequency(for: cell.code)
            let weight = Double(cell.combos)
            agg += freq.aggressive * weight
            call += freq.call * weight
            fold += freq.fold * weight
        }

        return PreflopRangeStats(
            aggressiveCombos: agg,
            callCombos: call,
            foldCombos: fold,
            totalCombos: Double(StartingHandCell.totalCombos)
        )
    }
}
