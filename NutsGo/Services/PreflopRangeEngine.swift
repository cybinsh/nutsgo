import Foundation

nonisolated enum PreflopRangeEngine {
    // MARK: - Internal Spec Representation

    private struct SpotKey: Hashable {
        let tableSize: StrategyTableSize
        let scenario: StrategyScenario
        let hero: TablePosition
        let villain: TablePosition?
    }

    private struct SpotBlueprint {
        let tableSize: StrategyTableSize
        let scenario: StrategyScenario
        let hero: TablePosition
        let villain: TablePosition?
        let aggressive: String
        let call: String
        let summaryStyle: PreflopSpotSummaryStyle
    }

    // MARK: - Range Expression Parser

    private static let rankIndexByChar: [Character: Int] = {
        var map: [Character: Int] = [:]
        for (idx, symbol) in StartingHandCell.rankSymbols.enumerated() {
            if let ch = symbol.first {
                map[ch] = idx
            }
        }
        return map
    }()

    /// Parses standard preflop range notation into `[handCode: weight]` (`0...1`).
    ///
    /// Supported syntax:
    /// - Single hands: `AA`, `AKs`, `KQo` (bare `AK` expands to `AKs` and `AKo`)
    /// - Plus ranges: `77+`, `AJs+`, `KTo+`
    /// - Dash intervals: `TT-77`, `A9s-A5s`, `KQo-KJo`, `98s-54s`
    /// - Frequency prefixes: `50:A5s`, `50:77-66`, `25:A4s-A2s`
    static func parseExpression(_ expression: String) -> [String: Double] {
        guard !expression.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return [:]
        }

        var weights: [String: Double] = [:]
        let separators = CharacterSet(charactersIn: ",;\n\r\t ")
        let rawTokens = expression
            .components(separatedBy: separators)
            .filter { !$0.isEmpty }

        for rawToken in rawTokens {
            let (weight, body) = splitFrequencyPrefix(rawToken)
            guard weight > 0, !body.isEmpty else { continue }

            let expandedCodes = expandTokenBody(body)
            for code in expandedCodes {
                guard StartingHandCell.cellByCode[code] != nil else { continue }
                let existing = weights[code] ?? 0
                weights[code] = min(1.0, max(existing, weight))
            }
        }

        return weights
    }

    /// Builds a complete 169-cell frequency dictionary from aggressive and call expressions.
    static func buildFrequencies(
        aggressive: String,
        call: String = "",
        allowCall: Bool = true
    ) -> [String: HandActionFrequency] {
        let aggWeights = parseExpression(aggressive)
        let callWeights = allowCall ? parseExpression(call) : [:]

        var result: [String: HandActionFrequency] = [:]
        result.reserveCapacity(StartingHandCell.allCells.count)

        for cell in StartingHandCell.allCells {
            let a = aggWeights[cell.code] ?? 0
            let c = allowCall ? (callWeights[cell.code] ?? 0) : 0
            result[cell.code] = HandActionFrequency(aggressive: a, call: c)
        }
        return result
    }

    private static func splitFrequencyPrefix(_ token: String) -> (Double, String) {
        guard let colonIdx = token.firstIndex(of: ":") else {
            return (1.0, token)
        }
        let prefix = String(token[..<colonIdx]).trimmingCharacters(in: .whitespaces)
        let body = String(token[token.index(after: colonIdx)...]).trimmingCharacters(in: .whitespaces)
        guard !prefix.isEmpty, !body.isEmpty else {
            return (0, "")
        }

        let cleanedPrefix = prefix.hasSuffix("%") ? String(prefix.dropLast()) : prefix
        guard let rawValue = Double(cleanedPrefix), rawValue.isFinite, rawValue >= 0 else {
            return (0, "")
        }

        let ratio: Double
        if cleanedPrefix.contains(".") && !prefix.hasSuffix("%") && rawValue <= 1.0 {
            ratio = rawValue
        } else {
            ratio = rawValue / 100.0
        }
        return (min(max(ratio, 0), 1.0), body)
    }

    private struct ParsedHandToken {
        let highIndex: Int
        let lowIndex: Int
        let suitTag: Character? // "s", "o", or nil (pairs or bare unpaired)

        var isPair: Bool { highIndex == lowIndex }
    }

    private static func parseSingleHand(_ token: String) -> ParsedHandToken? {
        let chars = Array(token)
        guard chars.count == 2 || chars.count == 3 else { return nil }

        let firstChar = Character(String(chars[0]).uppercased())
        let secondChar = Character(String(chars[1]).uppercased())
        guard let r1 = rankIndexByChar[firstChar], let r2 = rankIndexByChar[secondChar] else {
            return nil
        }

        let high = min(r1, r2)
        let low = max(r1, r2)

        if chars.count == 2 {
            return ParsedHandToken(highIndex: high, lowIndex: low, suitTag: nil)
        }

        let thirdLower = Character(String(chars[2]).lowercased())
        guard thirdLower == "s" || thirdLower == "o" else { return nil }
        if high == low {
            // Pairs cannot be suited or offsuit.
            return nil
        }
        return ParsedHandToken(highIndex: high, lowIndex: low, suitTag: thirdLower)
    }

    private static func codes(highIndex: Int, lowIndex: Int, suitTag: Character?) -> [String] {
        let symbols = StartingHandCell.rankSymbols
        guard highIndex >= 0, highIndex < 13, lowIndex >= 0, lowIndex < 13 else { return [] }
        let hi = min(highIndex, lowIndex)
        let lo = max(highIndex, lowIndex)
        if hi == lo {
            return ["\(symbols[hi])\(symbols[lo])"]
        }
        if let suitTag {
            return ["\(symbols[hi])\(symbols[lo])\(suitTag)"]
        }
        return ["\(symbols[hi])\(symbols[lo])s", "\(symbols[hi])\(symbols[lo])o"]
    }

    private static func expandTokenBody(_ body: String) -> [String] {
        if body.hasSuffix("+") {
            let base = String(body.dropLast())
            guard !base.contains("-"), !base.contains("+"),
                  let hand = parseSingleHand(base) else {
                return []
            }

            var expanded: [String] = []
            if hand.isPair {
                // e.g. 77+ -> 77, 88, ..., AA (index down to 0)
                for idx in stride(from: hand.highIndex, through: 0, by: -1) {
                    expanded.append(contentsOf: codes(highIndex: idx, lowIndex: idx, suitTag: nil))
                }
            } else {
                // e.g. AJs+ -> AJs, AQs, AKs (fixed high card, kicker up to highIndex + 1)
                for lowIdx in stride(from: hand.lowIndex, through: hand.highIndex + 1, by: -1) {
                    expanded.append(contentsOf: codes(highIndex: hand.highIndex, lowIndex: lowIdx, suitTag: hand.suitTag))
                }
            }
            return expanded
        }

        if body.contains("-") {
            let parts = body.split(separator: "-", omittingEmptySubsequences: false)
            guard parts.count == 2,
                  let start = parseSingleHand(String(parts[0])),
                  let end = parseSingleHand(String(parts[1])) else {
                return []
            }
            guard start.suitTag == end.suitTag else { return [] }

            var expanded: [String] = []
            if start.isPair && end.isPair {
                let minIdx = min(start.highIndex, end.highIndex)
                let maxIdx = max(start.highIndex, end.highIndex)
                for idx in minIdx...maxIdx {
                    expanded.append(contentsOf: codes(highIndex: idx, lowIndex: idx, suitTag: nil))
                }
                return expanded
            }

            guard !start.isPair && !end.isPair else { return [] }

            // Same high card interval: e.g. A9s-A5s or KQo-KJo
            if start.highIndex == end.highIndex {
                let minLow = min(start.lowIndex, end.lowIndex)
                let maxLow = max(start.lowIndex, end.lowIndex)
                for lowIdx in minLow...maxLow {
                    expanded.append(contentsOf: codes(highIndex: start.highIndex, lowIndex: lowIdx, suitTag: start.suitTag))
                }
                return expanded
            }

            // Same-gap connector/gapper interval: e.g. 98s-54s or T8s-75s
            let startGap = start.lowIndex - start.highIndex
            let endGap = end.lowIndex - end.highIndex
            if startGap == endGap {
                let minHigh = min(start.highIndex, end.highIndex)
                let maxHigh = max(start.highIndex, end.highIndex)
                for hi in minHigh...maxHigh {
                    let lo = hi + startGap
                    if lo < 13 {
                        expanded.append(contentsOf: codes(highIndex: hi, lowIndex: lo, suitTag: start.suitTag))
                    }
                }
                return expanded
            }

            return []
        }

        guard let single = parseSingleHand(body) else { return [] }
        return codes(highIndex: single.highIndex, lowIndex: single.lowIndex, suitTag: single.suitTag)
    }

    // MARK: - Spot Lookup & Navigation Helpers

    private static let compiledSpots: [SpotKey: PreflopRangeSpot] = {
        var map: [SpotKey: PreflopRangeSpot] = [:]
        map.reserveCapacity(allBlueprints.count)
        for bp in allBlueprints {
            let key = SpotKey(
                tableSize: bp.tableSize,
                scenario: bp.scenario,
                hero: bp.hero,
                villain: bp.villain
            )
            let frequencies = buildFrequencies(
                aggressive: bp.aggressive,
                call: bp.call,
                allowCall: bp.scenario.supportsCall
            )
            map[key] = PreflopRangeSpot(
                tableSize: bp.tableSize,
                scenario: bp.scenario,
                heroPosition: bp.hero,
                villainPosition: bp.villain,
                summaryStyle: bp.summaryStyle,
                frequencies: frequencies
            )
        }
        return map
    }()

    static func allSpots() -> [PreflopRangeSpot] {
        allBlueprints.compactMap { bp in
            compiledSpots[SpotKey(
                tableSize: bp.tableSize,
                scenario: bp.scenario,
                hero: bp.hero,
                villain: bp.villain
            )]
        }
    }

    static func availableHeroPositions(
        tableSize: StrategyTableSize,
        scenario: StrategyScenario
    ) -> [TablePosition] {
        let present = Set(
            allBlueprints
                .filter { $0.tableSize == tableSize && $0.scenario == scenario }
                .map(\.hero)
        )
        return tableSize.positions.filter { present.contains($0) }
    }

    static func availableVillainPositions(
        tableSize: StrategyTableSize,
        scenario: StrategyScenario,
        heroPosition: TablePosition
    ) -> [TablePosition] {
        guard scenario.requiresVillain else { return [] }
        let present = Set(
            allBlueprints
                .filter { $0.tableSize == tableSize && $0.scenario == scenario && $0.hero == heroPosition }
                .compactMap(\.villain)
        )
        return tableSize.positions.filter { present.contains($0) }
    }

    static func defaultPositions(
        tableSize: StrategyTableSize,
        scenario: StrategyScenario
    ) -> (hero: TablePosition, villain: TablePosition?) {
        let heroes = availableHeroPositions(tableSize: tableSize, scenario: scenario)
        let defaultHero: TablePosition
        switch scenario {
        case .rfi:
            defaultHero = heroes.contains(.btn) ? .btn : (heroes.first ?? .utg)
        case .facingOpen:
            defaultHero = heroes.contains(.bb) ? .bb : (heroes.first ?? .btn)
        case .facingThreeBet:
            defaultHero = heroes.contains(.co) ? .co : (heroes.first ?? .utg)
        }

        if !scenario.requiresVillain {
            return (defaultHero, nil)
        }
        let villains = availableVillainPositions(
            tableSize: tableSize,
            scenario: scenario,
            heroPosition: defaultHero
        )
        let defaultVillain: TablePosition?
        if scenario == .facingOpen && defaultHero == .bb && villains.contains(.btn) {
            defaultVillain = .btn
        } else if scenario == .facingThreeBet && defaultHero == .co && villains.contains(.btn) {
            defaultVillain = .btn
        } else {
            defaultVillain = villains.first
        }
        return (defaultHero, defaultVillain)
    }

    static func resolvedSelection(
        tableSize: StrategyTableSize,
        scenario: StrategyScenario,
        preferredHero: TablePosition,
        preferredVillain: TablePosition?
    ) -> (hero: TablePosition, villain: TablePosition?) {
        let validHeroes = availableHeroPositions(tableSize: tableSize, scenario: scenario)
        let hero = validHeroes.contains(preferredHero) ? preferredHero : (validHeroes.first ?? .utg)

        guard scenario.requiresVillain else {
            return (hero, nil)
        }
        let validVillains = availableVillainPositions(
            tableSize: tableSize,
            scenario: scenario,
            heroPosition: hero
        )
        if let preferredVillain, validVillains.contains(preferredVillain) {
            return (hero, preferredVillain)
        }
        return (hero, validVillains.first)
    }

    static func spot(
        tableSize: StrategyTableSize,
        scenario: StrategyScenario,
        heroPosition: TablePosition,
        villainPosition: TablePosition? = nil
    ) -> PreflopRangeSpot? {
        let normalizedVillain = scenario.requiresVillain ? villainPosition : nil
        let key = SpotKey(
            tableSize: tableSize,
            scenario: scenario,
            hero: heroPosition,
            villain: normalizedVillain
        )
        return compiledSpots[key]
    }

    // MARK: - Hand Strategy Notes

    static func strategyNote(for code: String, in spot: PreflopRangeSpot) -> String {
        guard let cell = StartingHandCell.cellByCode[code] else {
            return spot.summaryNote
        }
        let freq = spot.frequency(for: code)
        let category = classifyHand(cell)
        let actionLabel = spot.scenario.aggressiveLabel
        let heroCode = spot.heroPosition.shortCode
        let villainCode = spot.villainPosition?.shortCode ?? ""
        let isIP = spot.villainPosition.map { spot.heroPosition.isInPosition(against: $0) } ?? false

        // Pure fold guidance
        if freq.continueFrequency < 0.01 {
            switch spot.scenario {
            case .rfi:
                if category == .offsuitWeak || category == .offsuitMedium {
                    return L10n.fmt(
                        "strategy.note.rfi.fold_weak",
                        fallback: "%@ 牌力与可玩性不足，在 %@ 位率先开池容易遭遇后方压制，直接弃牌更稳健。",
                        code, heroCode
                    )
                }
                return L10n.fmt(
                    "strategy.note.rfi.fold_tight",
                    fallback: "%@ 处于 %@ 位开池门槛之外，后方仍有多个位置未行动，建议耐心弃牌等待更优起手牌。",
                    code, heroCode
                )
            case .facingOpen:
                return L10n.fmt(
                    "strategy.note.facing_open.fold",
                    fallback: "面对 %@ 位开池，%@ 在 %@ 位对抗对手范围处于明显劣势且翻后难以实现胜率，建议直接弃牌。",
                    villainCode, code, heroCode
                )
            case .facingThreeBet:
                return L10n.fmt(
                    "strategy.note.facing_3bet.fold",
                    fallback: "面对 %@ 位 3-Bet 时对抗范围大幅收紧，%@ 容易被更强高张或大对子压制，直接弃牌止损。",
                    villainCode, code
                )
            }
        }

        // RFI guidance
        if spot.scenario == .rfi {
            if freq.isMixed {
                return L10n.fmt(
                    "strategy.note.rfi.mixed",
                    fallback: "%@ 位于 %@ 位开池边缘，采用混合频率加分（%@）以保持范围平衡，后方紧弱时可适当提高入池频率。",
                    code, heroCode, percentText(freq.aggressive)
                )
            }
            switch category {
            case .premiumPair:
                return L10n.fmt("strategy.note.rfi.premium_pair", fallback: "%@ 属于顶级口袋对，在 %@ 位标准率先加分开池，主动建立大池并获取价值。", code, heroCode)
            case .strongPair:
                return L10n.fmt("strategy.note.rfi.strong_pair", fallback: "%@ 是强力中高对子，兼具摊牌价值与翻后成暗三潜力，%@ 位稳定开池。", code, heroCode)
            case .smallMediumPair:
                return L10n.fmt("strategy.note.rfi.small_pair", fallback: "%@ 在常规深度 100x 下具备良好成暗三隐含收益，可在 %@ 位稳定加分开池。", code, heroCode)
            case .premiumBroadwaySuited:
                return L10n.fmt("strategy.note.rfi.broadway_suited", fallback: "%@ 兼具高张牌力、同花与顺子潜力，是 %@ 位核心开池手牌，翻后覆盖面广。", code, heroCode)
            case .suitedAceBlocker:
                return L10n.fmt("strategy.note.rfi.suited_ace", fallback: "%@ 持有 A 阻断牌并具备坚果同花与小顺潜力，是 %@ 位兼顾可玩性与范围覆盖的优质开池牌。", code, heroCode)
            case .suitedConnector:
                return L10n.fmt("strategy.note.rfi.suited_connector", fallback: "%@ 属于同花连张，翻后听牌与强牌组合丰富，在 %@ 位开池有助于覆盖中低牌面。", code, heroCode)
            case .suitedOther:
                return L10n.fmt("strategy.note.rfi.suited_other", fallback: "%@ 具备同花可玩性，在 %@ 位凭借位置与主动权标准加分开池。", code, heroCode)
            case .premiumOffsuit:
                return L10n.fmt("strategy.note.rfi.premium_offsuit", fallback: "%@ 拥有优质高张与阻断牌，在 %@ 位属于核心价值开池范围。", code, heroCode)
            case .offsuitMedium, .offsuitWeak:
                return L10n.fmt("strategy.note.rfi.offsuit_steal", fallback: "%@ 在 %@ 位利用较宽松的位置优势开池施压，但遭遇后方 3-Bet 时需果断弃牌。", code, heroCode)
            }
        }

        // Facing Open guidance
        if spot.scenario == .facingOpen {
            if freq.aggressive >= 0.85 {
                switch category {
                case .premiumPair, .strongPair, .premiumBroadwaySuited, .premiumOffsuit:
                    return L10n.fmt("strategy.note.facing_open.3bet_value", fallback: "%@ 在 %@ 面对 %@ 开池时具备明显牌力优势，高频 3-Bet 直接获取价值并争取主动权。", code, heroCode, villainCode)
                case .suitedAceBlocker:
                    return L10n.fmt("strategy.note.facing_open.3bet_blocker", fallback: "%@ 带有关键 A 阻断牌且具备坚果同花潜力，是面对 %@ 开池时理想的极化 3-Bet 平衡牌。", code, villainCode)
                default:
                    return L10n.fmt("strategy.note.facing_open.3bet_pressure", fallback: "%@ 在 %@ 位面对 %@ 开池以 3-Bet 施压，既能平衡价值范围又保留翻后同花/顺子可玩性。", code, heroCode, villainCode)
                }
            }

            if freq.call >= 0.85 {
                if spot.heroPosition == .bb {
                    return L10n.fmt("strategy.note.facing_open.call_bb", fallback: "%@ 在大位置拥有较优入池比例且能保留翻后可玩性，面对 %@ 开池以跟分防守为主。", code, villainCode)
                }
                if isIP {
                    return L10n.fmt("strategy.note.facing_open.call_ip", fallback: "%@ 面对 %@ 开池选择跟分，借助有位置优势在翻后稳健实现胜率并控制池子规模。", code, villainCode)
                }
                return L10n.fmt("strategy.note.facing_open.call_oop", fallback: "%@ 面对 %@ 开池选择跟分，保留隐蔽牌力在翻后稳健实现胜率并控制池子规模。", code, villainCode)
            }

            if freq.aggressive > 0.05 && freq.call > 0.05 {
                return L10n.fmt(
                    "strategy.note.facing_open.mix_agg_call",
                    fallback: "%@ 采取 %@（%@）与跟分（%@）混合策略，兼顾主动施压与中强牌面防守。",
                    code, actionLabel, percentText(freq.aggressive), percentText(freq.call)
                )
            }

            if freq.aggressive > 0.05 {
                return L10n.fmt(
                    "strategy.note.facing_open.mix_agg_fold",
                    fallback: "%@ 作为边缘进攻牌以 %@ 频率执行 %@，其余时间弃牌，避免在不利位置过度扩张范围。",
                    code, percentText(freq.aggressive), actionLabel
                )
            }

            return L10n.fmt(
                "strategy.note.facing_open.mix_call_fold",
                fallback: "%@ 处于防守边缘，面对 %@ 开池以 %@ 频率跟分，遇到紧手对手时可直接弃牌。",
                code, villainCode, percentText(freq.call)
            )
        }

        // Facing 3-Bet guidance
        if freq.aggressive >= 0.85 {
            switch category {
            case .premiumPair, .premiumBroadwaySuited, .premiumOffsuit:
                return L10n.fmt("strategy.note.facing_3bet.4bet_value", fallback: "%@ 是对抗 %@ 位 3-Bet 的核心 4-Bet 价值牌，常规深度 100x 下直接反击争取大池。", code, villainCode)
            default:
                return L10n.fmt("strategy.note.facing_3bet.4bet_blocker", fallback: "%@ 持有高张阻断牌，降低对手拿到顶级对子的组合数，适合用作平衡价值范围的 4-Bet 牌。", code)
            }
        }

        if freq.call >= 0.85 {
            if isIP {
                return L10n.fmt("strategy.note.facing_3bet.call_ip", fallback: "%@ 面对 %@ 位 3-Bet 稳定跟分防守，你在翻后拥有位置优势，跟分可以充分实现同花与成牌胜率。", code, villainCode)
            }
            return L10n.fmt("strategy.note.facing_3bet.call_oop", fallback: "%@ 面对 %@ 位 3-Bet 稳定跟分防守，在无位置环境下以跟分控制池子，避免面对 5-Bet 陷入被动。", code, villainCode)
        }

        if freq.aggressive > 0.05 && freq.call > 0.05 {
            return L10n.fmt(
                "strategy.note.facing_3bet.mix_agg_call",
                fallback: "%@ 在面对 %@ 位 3-Bet 时采用 4-Bet（%@）与跟分（%@）混合，既保护跟分范围又保持反击威慑。",
                code, villainCode, percentText(freq.aggressive), percentText(freq.call)
            )
        }

        if freq.aggressive > 0.05 {
            return L10n.fmt(
                "strategy.note.facing_3bet.mix_agg_fold",
                fallback: "%@ 凭借关键阻断牌以 %@ 频率作为轻量 4-Bet 平衡组合，其余时间直接弃牌。",
                code, percentText(freq.aggressive)
            )
        }

        return L10n.fmt(
            "strategy.note.facing_3bet.mix_call_fold",
            fallback: "%@ 处于面对 %@ 位 3-Bet 的防守边缘，按 %@ 频率跟分，对手 3-Bet 偏紧时可果断弃牌。",
            code, villainCode, percentText(freq.call)
        )
    }

    private enum HandCategory {
        case premiumPair
        case strongPair
        case smallMediumPair
        case premiumBroadwaySuited
        case suitedAceBlocker
        case suitedConnector
        case suitedOther
        case premiumOffsuit
        case offsuitMedium
        case offsuitWeak
    }

    private static func classifyHand(_ cell: StartingHandCell) -> HandCategory {
        switch cell.type {
        case .pair:
            if cell.highRankIndex <= 2 { return .premiumPair }        // AA, KK, QQ
            if cell.highRankIndex <= 5 { return .strongPair }         // JJ, TT, 99
            return .smallMediumPair                                   // 88-22
        case .suited:
            if cell.highRankIndex == 0 && cell.lowRankIndex <= 4 { return .premiumBroadwaySuited } // ATs+
            if cell.highRankIndex == 1 && cell.lowRankIndex <= 3 { return .premiumBroadwaySuited } // KQs, KJs
            if cell.highRankIndex == 0 && cell.lowRankIndex >= 9 { return .suitedAceBlocker }      // A5s-A2s
            if cell.gap == 1 && cell.highRankIndex >= 3 && cell.highRankIndex <= 9 { return .suitedConnector } // JTs-54s
            return .suitedOther
        case .offsuit:
            if cell.highRankIndex == 0 && cell.lowRankIndex <= 3 { return .premiumOffsuit } // AKo, AQo, AJo
            if cell.highRankIndex == 1 && cell.lowRankIndex == 2 { return .premiumOffsuit } // KQo
            if cell.lowRankIndex <= 5 { return .offsuitMedium }
            return .offsuitWeak
        }
    }

    private static func percentText(_ value: Double) -> String {
        "\(Int((value * 100.0).rounded()))%"
    }

    // MARK: - Built-in 100x Preflop Range Library (86 Spots)

    private static let allBlueprints: [SpotBlueprint] =
        sixMaxRFIBlueprints
        + nineMaxRFIBlueprints
        + sixMaxFacingOpenBlueprints
        + nineMaxFacingOpenBlueprints
        + sixMaxFacingThreeBetBlueprints
        + nineMaxFacingThreeBetBlueprints

    // MARK: 1. 6-Max RFI (5 Spots: UTG < HJ < CO < BTN, plus SB)

    private static let sixMaxRFIBlueprints: [SpotBlueprint] = [
        SpotBlueprint(
            tableSize: .sixMax,
            scenario: .rfi,
            hero: .utg,
            villain: nil,
            aggressive: "55+, 50:44, A9s+, A5s-A3s, 50:A8s-A7s, 50:A2s, K9s+, Q9s+, JTs, T9s, 98s, 50:J9s, 50:87s-76s, ATo+, KJo+",
            call: "",
            summaryStyle: .rfiEarlyTight
        ),
        SpotBlueprint(
            tableSize: .sixMax,
            scenario: .rfi,
            hero: .hj,
            villain: nil,
            aggressive: "44+, 50:33-22, A2s+, K9s+, 50:K8s-K7s, Q9s+, J9s+, T9s-65s, 50:T8s-86s, 50:54s, ATo+, KJo+, QJo, 50:A9o, 50:KTo, 50:QTo",
            call: "",
            summaryStyle: .rfiMiddleBalanced
        ),
        SpotBlueprint(
            tableSize: .sixMax,
            scenario: .rfi,
            hero: .co,
            villain: nil,
            aggressive: "22+, A2s+, K6s+, 50:K5s-K4s, Q8s+, 50:Q7s, J8s+, T8s+, 97s+, 87s-54s, 50:86s-75s, A9o+, KTo+, QTo+, JTo, 50:A8o, 50:A5o, 50:K9o, 50:Q9o, 50:J9o",
            call: "",
            summaryStyle: .rfiCutoffSteal
        ),
        SpotBlueprint(
            tableSize: .sixMax,
            scenario: .rfi,
            hero: .btn,
            villain: nil,
            aggressive: "22+, A2s+, K2s+, Q2s+, J5s+, 50:J4s, T6s+, 96s+, 85s+, 75s+, 64s+, 53s+, 43s, 50:T5s, 50:95s, A4o+, 50:A3o, K8o+, 50:K7o, Q9o+, 50:Q8o, J9o+, 50:J8o, T9o, 50:T8o, 50:98o",
            call: "",
            summaryStyle: .rfiButtonWide
        ),
        SpotBlueprint(
            tableSize: .sixMax,
            scenario: .rfi,
            hero: .sb,
            villain: nil,
            aggressive: "22+, A2s+, K2s+, Q3s+, J5s+, T6s+, 96s+, 86s+, 50:85s, 75s+, 64s+, 54s, 50:53s, 50:43s, A5o+, 50:A4o, K9o+, 50:K8o, Q9o+, J9o+, T9o, 50:98o",
            call: "",
            summaryStyle: .rfiSmallPosition
        )
    ]

    // MARK: 2. 9-Max RFI (8 Spots: UTG < UTG+1 < UTG+2 < LJ < HJ < CO < BTN, plus SB)

    private static let nineMaxRFIBlueprints: [SpotBlueprint] = [
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .rfi,
            hero: .utg,
            villain: nil,
            aggressive: "66+, ATs+, A5s, 50:A4s, KTs+, QJs, 50:QTs, JTs, 50:T9s, AJo+, KQo",
            call: "",
            summaryStyle: .rfiEarlyTight
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .rfi,
            hero: .utg1,
            villain: nil,
            aggressive: "66+, 50:55, ATs+, A5s-A4s, 50:A9s, KTs+, QTs+, JTs, T9s, 50:98s, AJo+, KQo, 50:ATo, 50:KJo",
            call: "",
            summaryStyle: .rfiEarlyTight
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .rfi,
            hero: .utg2,
            villain: nil,
            aggressive: "66+, 55, A9s+, A5s-A4s, 50:A8s, 50:A3s, KTs+, 50:K9s, QTs+, JTs, T9s, 98s, 50:87s, AJo+, KQo, ATo, 50:KJo",
            call: "",
            summaryStyle: .rfiEarlyTransition
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .rfi,
            hero: .lj,
            villain: nil,
            aggressive: "55+, 50:44, A9s+, A5s-A3s, 50:A8s-A7s, 50:A2s, K9s+, Q9s+, JTs, T9s, 98s, 50:J9s, 50:87s-76s, ATo+, KJo+, 50:QJo",
            call: "",
            summaryStyle: .rfiEarlyTransition
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .rfi,
            hero: .hj,
            villain: nil,
            aggressive: "44+, 50:33-22, A2s+, K9s+, 50:K8s-K7s, Q9s+, J9s+, T9s-65s, 50:T8s-86s, 50:54s, ATo+, KJo+, QJo, 50:A9o, 50:KTo, 50:QTo",
            call: "",
            summaryStyle: .rfiMiddleBalanced
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .rfi,
            hero: .co,
            villain: nil,
            aggressive: "22+, A2s+, K6s+, 50:K5s-K4s, Q8s+, 50:Q7s, J8s+, T8s+, 97s+, 87s-54s, 50:86s-75s, A9o+, KTo+, QTo+, JTo, 50:A8o, 50:A5o, 50:K9o, 50:Q9o, 50:J9o",
            call: "",
            summaryStyle: .rfiCutoffSteal
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .rfi,
            hero: .btn,
            villain: nil,
            aggressive: "22+, A2s+, K2s+, Q2s+, J5s+, 50:J4s, T6s+, 96s+, 85s+, 75s+, 64s+, 53s+, 43s, 50:T5s, 50:95s, A4o+, 50:A3o, K8o+, 50:K7o, Q9o+, 50:Q8o, J9o+, 50:J8o, T9o, 50:T8o, 50:98o",
            call: "",
            summaryStyle: .rfiButtonWide
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .rfi,
            hero: .sb,
            villain: nil,
            aggressive: "22+, A2s+, K2s+, Q3s+, J5s+, T6s+, 96s+, 86s+, 50:85s, 75s+, 64s+, 54s, 50:53s, 50:43s, A5o+, 50:A4o, K9o+, 50:K8o, Q9o+, J9o+, T9o, 50:98o",
            call: "",
            summaryStyle: .rfiSmallPosition
        )
    ]

    // MARK: 3. 6-Max Facing Open (15 Legal Pairs)

    private static let sixMaxFacingOpenBlueprints: [SpotBlueprint] = [
        // HJ vs UTG
        SpotBlueprint(
            tableSize: .sixMax,
            scenario: .facingOpen,
            hero: .hj,
            villain: .utg,
            aggressive: "QQ+, 50:JJ, AKs, AQs, 50:AJs, A5s, 50:A4s, KQs, 50:KJs, AKo, 50:AQo",
            call: "TT-77, 50:JJ, 50:66, 50:AJs, ATs, 50:KJs, KTs, QJs, JTs, 50:T9s, 50:AQo",
            summaryStyle: .facingOpenTightEp
        ),
        // CO vs UTG / HJ
        SpotBlueprint(
            tableSize: .sixMax,
            scenario: .facingOpen,
            hero: .co,
            villain: .utg,
            aggressive: "QQ+, 50:JJ, AKs, AQs, 50:AJs, A5s, 50:A4s, KQs, 50:KJs, AKo, 50:AQo",
            call: "TT-66, 50:JJ, 50:55, 50:AJs, ATs, 50:KJs, KTs, QJs, QTs, JTs, T9s, 50:98s, 50:AQo",
            summaryStyle: .facingOpenTightEp
        ),
        SpotBlueprint(
            tableSize: .sixMax,
            scenario: .facingOpen,
            hero: .co,
            villain: .hj,
            aggressive: "JJ+, 50:TT, AJs+, A5s-A4s, KQs, 50:KJs, 50:QJs, AKo, AQo, 50:AJo, 50:KQo",
            call: "99-66, 50:TT, 50:55, ATs, 50:KJs, KTs, 50:QJs, QTs, JTs, T9s, 98s, 50:87s, 50:AJo, 50:KQo",
            summaryStyle: .facingOpenMiddleIp
        ),
        // BTN vs UTG / HJ / CO
        SpotBlueprint(
            tableSize: .sixMax,
            scenario: .facingOpen,
            hero: .btn,
            villain: .utg,
            aggressive: "QQ+, 50:JJ, AKs, AQs, A5s, 50:A4s, KQs, 50:KJs, 50:T9s, AKo, 50:AQo",
            call: "TT-55, 50:JJ, 50:44, AJs, ATs, 50:A9s, 50:KJs, KTs, QJs, QTs, JTs, 50:T9s, 98s, 87s, 50:76s, 50:AQo, 50:KQo",
            summaryStyle: .facingOpenButtonIp
        ),
        SpotBlueprint(
            tableSize: .sixMax,
            scenario: .facingOpen,
            hero: .btn,
            villain: .hj,
            aggressive: "JJ+, 50:TT, AJs+, A5s-A4s, KQs, 50:KJs, 50:QJs, 50:98s, AKo, AQo, 50:AJo, 50:KQo",
            call: "99-44, 50:TT, ATs, A9s, 50:KJs, KTs, 50:QJs, QTs, JTs, T9s, 50:98s, 87s, 76s, 50:65s, 50:AJo, 50:KQo",
            summaryStyle: .facingOpenButtonIp
        ),
        SpotBlueprint(
            tableSize: .sixMax,
            scenario: .facingOpen,
            hero: .btn,
            villain: .co,
            aggressive: "TT+, 50:99, ATs+, A5s-A3s, KJs+, QJs, 50:KTs, 50:QTs, 50:JTs, 50:87s-76s, AJo+, KQo, 50:ATo",
            call: "88-33, 50:99, 50:22, A9s-A6s, 50:KTs, K9s, 50:QTs, Q9s, 50:JTs, J9s, T9s, 98s, 50:87s-76s, 65s, 50:54s, 50:ATo, 50:KJo",
            summaryStyle: .facingOpenButtonIp
        ),
        // SB vs UTG / HJ / CO / BTN (3-Bet or Fold heavy OOP)
        SpotBlueprint(
            tableSize: .sixMax,
            scenario: .facingOpen,
            hero: .sb,
            villain: .utg,
            aggressive: "JJ+, 50:TT, AJs+, A5s, 50:A4s, KQs, 50:KJs, 50:QJs, AKo, AQo",
            call: "50:TT, 99-88, 50:77, ATs, 50:KJs, 50:QJs, 50:JTs",
            summaryStyle: .facingOpenSmallPosOop
        ),
        SpotBlueprint(
            tableSize: .sixMax,
            scenario: .facingOpen,
            hero: .sb,
            villain: .hj,
            aggressive: "TT+, 50:99, ATs+, A5s-A4s, KJs+, QJs, 50:JTs, AKo, AQo, 50:AJo, 50:KQo",
            call: "50:99, 88-77, 50:KTs, 50:QTs, 50:JTs",
            summaryStyle: .facingOpenSmallPosOop
        ),
        SpotBlueprint(
            tableSize: .sixMax,
            scenario: .facingOpen,
            hero: .sb,
            villain: .co,
            aggressive: "99+, 50:88, ATs+, A5s-A3s, KTs+, QTs+, JTs, 50:T9s, 50:98s, AJo+, KQo, 50:ATo, 50:KJo",
            call: "50:88, 77-66, A9s, 50:A8s, 50:T9s",
            summaryStyle: .facingOpenSmallPosOop
        ),
        SpotBlueprint(
            tableSize: .sixMax,
            scenario: .facingOpen,
            hero: .sb,
            villain: .btn,
            aggressive: "88+, 50:77, A9s+, A5s-A2s, K9s+, QTs+, JTs, T9s, 50:Q9s, 50:J9s, 50:98s-76s, ATo+, KJo+, QJo, 50:A9o, 50:KTo",
            call: "50:77, 66-55, A8s-A6s, 50:Q9s, 50:J9s, 50:98s",
            summaryStyle: .facingOpenSmallPosOop
        ),
        // BB vs UTG / HJ / CO / BTN / SB (Wide defend + Polarized 3-Bet)
        SpotBlueprint(
            tableSize: .sixMax,
            scenario: .facingOpen,
            hero: .bb,
            villain: .utg,
            aggressive: "QQ+, 50:JJ, AKs, AQs, A5s, 50:A4s, 50:KQs, 50:K5s, 50:76s, AKo, 50:AQo",
            call: "TT-22, 50:JJ, AJs-A6s, 50:A4s, A3s-A2s, 50:KQs, KJs-K8s, 50:K7s-K6s, Q9s+, J9s+, T8s+, 97s+, 87s, 50:76s, 65s-54s, 50:AQo, AJo, ATo, KQo, KJo, 50:QJo",
            summaryStyle: .facingOpenBigPosVsEp
        ),
        SpotBlueprint(
            tableSize: .sixMax,
            scenario: .facingOpen,
            hero: .bb,
            villain: .hj,
            aggressive: "JJ+, 50:TT, AQs+, A5s-A4s, KQs, 50:KJs, 50:K5s, 50:87s-76s, AKo, AQo, 50:AJo",
            call: "99-22, 50:TT, AJs-A6s, A3s-A2s, 50:KJs, KTs-K6s, 50:K4s, Q8s+, J8s+, T8s+, 97s+, 86s, 50:87s-76s, 75s, 64s+, 54s, 50:AJo, ATo, 50:A9o, KQo, KJo, KTo, QJo, 50:QTo, 50:JTo",
            summaryStyle: .facingOpenBigPosVsMp
        ),
        SpotBlueprint(
            tableSize: .sixMax,
            scenario: .facingOpen,
            hero: .bb,
            villain: .co,
            aggressive: "TT+, 50:99, AJs+, A5s-A3s, KQs, 50:KJs, 50:K6s-K5s, 50:Q9s, 50:J8s, 50:86s-75s, AKo, AQo, 50:AJo, 50:KQo",
            call: "88-22, 50:99, ATs-A6s, A2s, 50:KJs, KTs-K7s, K4s-K2s, QTs+, 50:Q9s, Q8s-Q5s, J9s+, 50:J8s, J7s, T7s+, 96s+, 87s, 76s, 64s+, 53s+, 43s, 50:AJo, ATo-A8o, 50:KQo, KJo-K9o, QJo-Q9o, JTo-J9o, T9o",
            summaryStyle: .facingOpenBigPosVsMp
        ),
        SpotBlueprint(
            tableSize: .sixMax,
            scenario: .facingOpen,
            hero: .bb,
            villain: .btn,
            aggressive: "99+, 50:88, ATs+, A5s-A2s, KJs+, 50:KTs, 50:K7s-K5s, QJs, 50:Q9s, 50:J8s, 50:T7s, 50:96s, 50:75s, AJo+, KQo, 50:ATo, 50:KJo",
            call: "77-22, 50:88, A9s-A6s, 50:KTs, K9s-K8s, K4s-K2s, QTs, 50:Q9s, Q8s-Q2s, J9s+, 50:J8s, J7s-J2s, T8s+, 50:T7s, T6s-T4s, 97s+, 50:96s, 95s, 85s+, 76s, 74s, 63s+, 52s+, 42s+, 32s, 50:ATo, A9o-A2o, 50:KJo, KTo-K6o, QJo-Q7o, JTo-J7o, T9o-T7o, 98o-97o, 87o, 76o",
            summaryStyle: .facingOpenBigPosVsLate
        ),
        SpotBlueprint(
            tableSize: .sixMax,
            scenario: .facingOpen,
            hero: .bb,
            villain: .sb,
            aggressive: "88+, 50:77, A9s+, A5s-A2s, KTs+, QTs+, 50:K8s-K6s, 50:Q8s, 50:J8s, 50:T7s, 50:85s-75s, ATo+, KJo+, 50:QJo, 50:A9o",
            call: "66-22, 50:77, A8s-A6s, K9s, K5s-K2s, Q9s, Q7s-Q2s, J9s+, 50:J8s, J7s-J2s, T8s+, 50:T7s, T6s-T2s, 96s+, 95s-94s, 86s+, 84s, 76s, 74s-73s, 63s+, 52s+, 42s+, 32s, 50:A9o, A8o-A2o, KTo-K5o, 50:QJo, QTo-Q6o, JTo-J7o, T9o-T7o, 98o-97o, 87o-86o, 76o, 65o",
            summaryStyle: .facingOpenBigPosVsSb
        )
    ]

    // MARK: 4. 9-Max Facing Open (24 High-Frequency Pairs)

    private static let nineMaxFacingOpenBlueprints: [SpotBlueprint] = [
        // LJ vs UTG / UTG+1 / UTG+2
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingOpen,
            hero: .lj,
            villain: .utg,
            aggressive: "KK+, 50:QQ, AKs, 50:AQs, 50:A5s, 50:AKo",
            call: "50:QQ, JJ-88, 50:77, 50:AQs, AJs, KQs, 50:QJs, 50:JTs, 50:AKo",
            summaryStyle: .facingOpenTightEp
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingOpen,
            hero: .lj,
            villain: .utg1,
            aggressive: "QQ+, AKs, 50:AQs, A5s, 50:KQs, AKo",
            call: "JJ-77, 50:AQs, AJs, ATs, 50:KQs, KJs, QJs, JTs, 50:AQo",
            summaryStyle: .facingOpenTightEp
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingOpen,
            hero: .lj,
            villain: .utg2,
            aggressive: "QQ+, 50:JJ, AKs, AQs, A5s, 50:A4s, KQs, AKo, 50:AQo",
            call: "50:JJ, TT-77, 50:66, AJs, ATs, KJs, QJs, JTs, 50:T9s, 50:AQo",
            summaryStyle: .facingOpenTightEp
        ),
        // HJ vs UTG / UTG+2 / LJ
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingOpen,
            hero: .hj,
            villain: .utg,
            aggressive: "KK+, 50:QQ, AKs, 50:AQs, 50:A5s, AKo",
            call: "50:QQ, JJ-77, 50:AQs, AJs, KQs, KJs, QJs, JTs, 50:T9s",
            summaryStyle: .facingOpenTightEp
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingOpen,
            hero: .hj,
            villain: .utg2,
            aggressive: "QQ+, 50:JJ, AKs, AQs, A5s, 50:A4s, KQs, AKo, 50:AQo",
            call: "50:JJ, TT-66, AJs, ATs, KJs, QJs, JTs, T9s, 50:AQo",
            summaryStyle: .facingOpenMiddleIp
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingOpen,
            hero: .hj,
            villain: .lj,
            aggressive: "QQ+, 50:JJ, AKs, AQs, 50:AJs, A5s, 50:A4s, KQs, 50:KJs, AKo, 50:AQo",
            call: "50:JJ, TT-66, 50:AJs, ATs, 50:KJs, KTs, QJs, JTs, T9s, 50:98s, 50:AQo",
            summaryStyle: .facingOpenMiddleIp
        ),
        // CO vs UTG / LJ / HJ
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingOpen,
            hero: .co,
            villain: .utg,
            aggressive: "KK+, 50:QQ, AKs, 50:AQs, A5s, AKo",
            call: "50:QQ, JJ-66, 50:AQs, AJs, ATs, KQs, KJs, QJs, JTs, T9s, 50:98s",
            summaryStyle: .facingOpenTightEp
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingOpen,
            hero: .co,
            villain: .lj,
            aggressive: "QQ+, 50:JJ, AKs, AQs, 50:AJs, A5s, 50:A4s, KQs, 50:KJs, AKo, 50:AQo",
            call: "50:JJ, TT-66, 50:55, 50:AJs, ATs, 50:KJs, KTs, QJs, QTs, JTs, T9s, 50:98s, 50:AQo",
            summaryStyle: .facingOpenMiddleIp
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingOpen,
            hero: .co,
            villain: .hj,
            aggressive: "JJ+, 50:TT, AJs+, A5s-A4s, KQs, 50:KJs, 50:QJs, AKo, AQo, 50:AJo, 50:KQo",
            call: "50:TT, 99-66, 50:55, ATs, 50:KJs, KTs, 50:QJs, QTs, JTs, T9s, 98s, 50:87s, 50:AJo, 50:KQo",
            summaryStyle: .facingOpenMiddleIp
        ),
        // BTN vs UTG / LJ / HJ / CO
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingOpen,
            hero: .btn,
            villain: .utg,
            aggressive: "KK+, 50:QQ, AKs, 50:AQs, A5s, 50:A4s, 50:KQs, AKo",
            call: "50:QQ, JJ-55, 50:AQs, AJs, ATs, 50:KQs, KJs, KTs, QJs, QTs, JTs, T9s, 98s, 50:87s, 50:AQo",
            summaryStyle: .facingOpenButtonIp
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingOpen,
            hero: .btn,
            villain: .lj,
            aggressive: "QQ+, 50:JJ, AKs, AQs, A5s, 50:A4s, KQs, 50:KJs, 50:T9s, AKo, 50:AQo",
            call: "50:JJ, TT-55, 50:44, AJs, ATs, 50:A9s, 50:KJs, KTs, QJs, QTs, JTs, 50:T9s, 98s, 87s, 50:76s, 50:AQo, 50:KQo",
            summaryStyle: .facingOpenButtonIp
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingOpen,
            hero: .btn,
            villain: .hj,
            aggressive: "JJ+, 50:TT, AJs+, A5s-A4s, KQs, 50:KJs, 50:QJs, 50:98s, AKo, AQo, 50:AJo, 50:KQo",
            call: "50:TT, 99-44, ATs, A9s, 50:KJs, KTs, 50:QJs, QTs, JTs, T9s, 50:98s, 87s, 76s, 50:65s, 50:AJo, 50:KQo",
            summaryStyle: .facingOpenButtonIp
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingOpen,
            hero: .btn,
            villain: .co,
            aggressive: "TT+, 50:99, ATs+, A5s-A3s, KJs+, QJs, 50:KTs, 50:QTs, 50:JTs, 50:87s-76s, AJo+, KQo, 50:ATo",
            call: "50:99, 88-33, 50:22, A9s-A6s, 50:KTs, K9s, 50:QTs, Q9s, 50:JTs, J9s, T9s, 98s, 50:87s-76s, 65s, 50:54s, 50:ATo, 50:KJo",
            summaryStyle: .facingOpenButtonIp
        ),
        // SB vs UTG / LJ / HJ / CO / BTN
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingOpen,
            hero: .sb,
            villain: .utg,
            aggressive: "QQ+, 50:JJ, AKs, AQs, 50:A5s, 50:KQs, AKo",
            call: "50:JJ, TT-99, 50:AJs, 50:KQs",
            summaryStyle: .facingOpenSmallPosOop
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingOpen,
            hero: .sb,
            villain: .lj,
            aggressive: "JJ+, 50:TT, AJs+, A5s, 50:A4s, KQs, 50:KJs, 50:QJs, AKo, AQo",
            call: "50:TT, 99-88, 50:77, ATs, 50:KJs, 50:QJs, 50:JTs",
            summaryStyle: .facingOpenSmallPosOop
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingOpen,
            hero: .sb,
            villain: .hj,
            aggressive: "TT+, 50:99, ATs+, A5s-A4s, KJs+, QJs, 50:JTs, AKo, AQo, 50:AJo, 50:KQo",
            call: "50:99, 88-77, 50:KTs, 50:QTs, 50:JTs",
            summaryStyle: .facingOpenSmallPosOop
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingOpen,
            hero: .sb,
            villain: .co,
            aggressive: "99+, 50:88, ATs+, A5s-A3s, KTs+, QTs+, JTs, 50:T9s, 50:98s, AJo+, KQo, 50:ATo, 50:KJo",
            call: "50:88, 77-66, A9s, 50:A8s, 50:T9s",
            summaryStyle: .facingOpenSmallPosOop
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingOpen,
            hero: .sb,
            villain: .btn,
            aggressive: "88+, 50:77, A9s+, A5s-A2s, K9s+, QTs+, JTs, T9s, 50:Q9s, 50:J9s, 50:98s-76s, ATo+, KJo+, QJo, 50:A9o, 50:KTo",
            call: "50:77, 66-55, A8s-A6s, 50:Q9s, 50:J9s, 50:98s",
            summaryStyle: .facingOpenSmallPosOop
        ),
        // BB vs UTG / LJ / HJ / CO / BTN / SB
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingOpen,
            hero: .bb,
            villain: .utg,
            aggressive: "KK+, 50:QQ, AKs, 50:AQs, 50:A5s, 50:AKo",
            call: "50:QQ, JJ-22, 50:AQs, AJs-A8s, 50:A5s, A4s-A2s, KQs-K9s, QTs+, JTs, T9s, 98s, 87s, 76s, 65s, 50:54s, 50:AKo, AQo, AJo, KQo",
            summaryStyle: .facingOpenBigPosVsEp
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingOpen,
            hero: .bb,
            villain: .lj,
            aggressive: "QQ+, 50:JJ, AKs, AQs, A5s, 50:A4s, 50:KQs, 50:K5s, 50:76s, AKo, 50:AQo",
            call: "50:JJ, TT-22, AJs-A6s, 50:A4s, A3s-A2s, 50:KQs, KJs-K8s, 50:K7s-K6s, Q9s+, J9s+, T8s+, 97s+, 87s, 50:76s, 65s-54s, 50:AQo, AJo, ATo, KQo, KJo, 50:QJo",
            summaryStyle: .facingOpenBigPosVsEp
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingOpen,
            hero: .bb,
            villain: .hj,
            aggressive: "JJ+, 50:TT, AQs+, A5s-A4s, KQs, 50:KJs, 50:K5s, 50:87s-76s, AKo, AQo, 50:AJo",
            call: "50:TT, 99-22, AJs-A6s, A3s-A2s, 50:KJs, KTs-K6s, 50:K4s, Q8s+, J8s+, T8s+, 97s+, 86s, 50:87s-76s, 75s, 64s+, 54s, 50:AJo, ATo, 50:A9o, KQo, KJo, KTo, QJo, 50:QTo, 50:JTo",
            summaryStyle: .facingOpenBigPosVsMp
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingOpen,
            hero: .bb,
            villain: .co,
            aggressive: "TT+, 50:99, AJs+, A5s-A3s, KQs, 50:KJs, 50:K6s-K5s, 50:Q9s, 50:J8s, 50:86s-75s, AKo, AQo, 50:AJo, 50:KQo",
            call: "50:99, 88-22, ATs-A6s, A2s, 50:KJs, KTs-K7s, K4s-K2s, QTs+, 50:Q9s, Q8s-Q5s, J9s+, 50:J8s, J7s, T7s+, 96s+, 87s, 76s, 64s+, 53s+, 43s, 50:AJo, ATo-A8o, 50:KQo, KJo-K9o, QJo-Q9o, JTo-J9o, T9o",
            summaryStyle: .facingOpenBigPosVsMp
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingOpen,
            hero: .bb,
            villain: .btn,
            aggressive: "99+, 50:88, ATs+, A5s-A2s, KJs+, 50:KTs, 50:K7s-K5s, QJs, 50:Q9s, 50:J8s, 50:T7s, 50:96s, 50:75s, AJo+, KQo, 50:ATo, 50:KJo",
            call: "50:88, 77-22, A9s-A6s, 50:KTs, K9s-K8s, K4s-K2s, QTs, 50:Q9s, Q8s-Q2s, J9s+, 50:J8s, J7s-J2s, T8s+, 50:T7s, T6s-T4s, 97s+, 50:96s, 95s, 85s+, 76s, 74s, 63s+, 52s+, 42s+, 32s, 50:ATo, A9o-A2o, 50:KJo, KTo-K6o, QJo-Q7o, JTo-J7o, T9o-T7o, 98o-97o, 87o, 76o",
            summaryStyle: .facingOpenBigPosVsLate
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingOpen,
            hero: .bb,
            villain: .sb,
            aggressive: "88+, 50:77, A9s+, A5s-A2s, KTs+, QTs+, 50:K8s-K6s, 50:Q8s, 50:J8s, 50:T7s, 50:85s-75s, ATo+, KJo+, 50:QJo, 50:A9o",
            call: "50:77, 66-22, A8s-A6s, K9s, K5s-K2s, Q9s, Q7s-Q2s, J9s+, 50:J8s, J7s-J2s, T8s+, 50:T7s, T6s-T2s, 96s+, 95s-94s, 86s+, 84s, 76s, 74s-73s, 63s+, 52s+, 42s+, 32s, 50:A9o, A8o-A2o, KTo-K5o, 50:QJo, QTo-Q6o, JTo-J7o, T9o-T7o, 98o-97o, 87o-86o, 76o, 65o",
            summaryStyle: .facingOpenBigPosVsSb
        )
    ]

    // MARK: 5. 6-Max Facing 3-Bet (15 Legal Pairs)

    private static let sixMaxFacingThreeBetBlueprints: [SpotBlueprint] = [
        // UTG vs HJ / CO / BTN (OOP) & vs SB / BB (IP)
        SpotBlueprint(
            tableSize: .sixMax,
            scenario: .facingThreeBet,
            hero: .utg,
            villain: .hj,
            aggressive: "KK+, 50:QQ, AKs, 50:A5s, 50:AKo",
            call: "50:QQ, JJ-88, 50:77, AQs, AJs, KQs, 50:KJs, 50:QJs, 50:JTs, 50:AKo, 50:AQo",
            summaryStyle: .facingThreeBetOopTight
        ),
        SpotBlueprint(
            tableSize: .sixMax,
            scenario: .facingThreeBet,
            hero: .utg,
            villain: .co,
            aggressive: "KK+, 50:QQ, AKs, 50:A5s, 50:A4s, 50:AKo",
            call: "50:QQ, JJ-88, 50:77, AQs, AJs, ATs, KQs, KJs, QJs, 50:JTs, 50:AKo, 50:AQo",
            summaryStyle: .facingThreeBetOopTight
        ),
        SpotBlueprint(
            tableSize: .sixMax,
            scenario: .facingThreeBet,
            hero: .utg,
            villain: .btn,
            aggressive: "QQ+, AKs, 50:A5s, 50:A4s, 50:KQs, AKo, 50:AQo",
            call: "JJ-77, AQs, AJs, ATs, 50:KQs, KJs, QJs, JTs, 50:T9s, 50:AQo",
            summaryStyle: .facingThreeBetOopLate
        ),
        SpotBlueprint(
            tableSize: .sixMax,
            scenario: .facingThreeBet,
            hero: .utg,
            villain: .sb,
            aggressive: "KK+, 50:QQ, AKs, 50:A5s, 50:KQs, 50:AKo",
            call: "50:QQ, JJ-66, AQs, AJs, ATs, 50:A4s, 50:KQs, KJs, KTs, QJs, QTs, JTs, T9s, 50:98s, 50:AKo, AQo",
            summaryStyle: .facingThreeBetIpEarlyMid
        ),
        SpotBlueprint(
            tableSize: .sixMax,
            scenario: .facingThreeBet,
            hero: .utg,
            villain: .bb,
            aggressive: "KK+, 50:QQ, AKs, 50:A5s, 50:A4s, 50:AKo",
            call: "50:QQ, JJ-66, AQs, AJs, ATs, 50:A9s, KQs, KJs, KTs, QJs, QTs, JTs, T9s, 98s, 50:AKo, AQo, 50:KQo",
            summaryStyle: .facingThreeBetIpEarlyMid
        ),
        // HJ vs CO / BTN (OOP) & vs SB / BB (IP)
        SpotBlueprint(
            tableSize: .sixMax,
            scenario: .facingThreeBet,
            hero: .hj,
            villain: .co,
            aggressive: "QQ+, AKs, A5s, 50:A4s, 50:KQs, AKo, 50:AQo",
            call: "JJ-77, AQs, AJs, ATs, 50:KQs, KJs, QJs, JTs, 50:T9s, 50:AQo",
            summaryStyle: .facingThreeBetOopTight
        ),
        SpotBlueprint(
            tableSize: .sixMax,
            scenario: .facingThreeBet,
            hero: .hj,
            villain: .btn,
            aggressive: "QQ+, 50:JJ, AKs, A5s, 50:A4s, 50:KQs, 50:KJs, AKo, 50:AQo",
            call: "50:JJ, TT-77, 50:66, AQs, AJs, ATs, 50:KQs, 50:KJs, KTs, QJs, JTs, T9s, 50:98s, 50:AQo, 50:KQo",
            summaryStyle: .facingThreeBetOopLate
        ),
        SpotBlueprint(
            tableSize: .sixMax,
            scenario: .facingThreeBet,
            hero: .hj,
            villain: .sb,
            aggressive: "KK+, 50:QQ, AKs, 50:A5s, 50:A4s, 50:AQo, 50:AKo",
            call: "50:QQ, JJ-55, AQs-ATs, 50:A9s, 50:A3s, KQs-KTs, QJs, QTs, JTs, T9s, 98s, 50:87s, 50:AKo, 50:AQo, 50:AJo, KQo",
            summaryStyle: .facingThreeBetIpEarlyMid
        ),
        SpotBlueprint(
            tableSize: .sixMax,
            scenario: .facingThreeBet,
            hero: .hj,
            villain: .bb,
            aggressive: "QQ+, AKs, 50:A5s, 50:A4s, 50:KJs, 50:AKo",
            call: "JJ-55, AQs-A9s, 50:A3s-A2s, KQs, 50:KJs, KTs, QJs-Q9s, JTs, T9s, 98s, 87s, 50:76s, 50:AKo, AQo, 50:AJo, KQo",
            summaryStyle: .facingThreeBetIpEarlyMid
        ),
        // CO vs BTN (OOP) & vs SB / BB (IP)
        SpotBlueprint(
            tableSize: .sixMax,
            scenario: .facingThreeBet,
            hero: .co,
            villain: .btn,
            aggressive: "QQ+, 50:JJ, AKs, 50:AQs, A5s, 50:A4s, 50:KQs, 50:KQo, AKo, 50:AQo",
            call: "50:JJ, TT-66, 50:AQs, AJs, ATs, 50:A9s, 50:KQs, KJs, KTs, QJs, QTs, JTs, T9s, 98s, 50:87s, 50:AQo, 50:KQo",
            summaryStyle: .facingThreeBetOopLate
        ),
        SpotBlueprint(
            tableSize: .sixMax,
            scenario: .facingThreeBet,
            hero: .co,
            villain: .sb,
            aggressive: "QQ+, AKs, 50:A5s, 50:A4s, 50:KJo, 50:AKo, 50:AQo",
            call: "JJ-55, 50:44, AQs-A9s, 50:A8s, 50:A3s, KQs-K9s, QJs-Q9s, JTs, J9s, T9s, 98s, 87s, 50:76s, 50:AKo, 50:AQo, AJo, KQo",
            summaryStyle: .facingThreeBetIpLate
        ),
        SpotBlueprint(
            tableSize: .sixMax,
            scenario: .facingThreeBet,
            hero: .co,
            villain: .bb,
            aggressive: "QQ+, AKs, 50:A5s, 50:A4s, 50:KTo, 50:AKo, 50:AQo",
            call: "JJ-44, AQs-A8s, 50:A7s, 50:A3s-A2s, KQs-K9s, QJs-Q9s, JTs, J9s, T9s-76s, 50:65s, 50:AKo, 50:AQo, AJo, KQo, 50:KJo",
            summaryStyle: .facingThreeBetIpLate
        ),
        // BTN vs SB / BB (IP)
        SpotBlueprint(
            tableSize: .sixMax,
            scenario: .facingThreeBet,
            hero: .btn,
            villain: .sb,
            aggressive: "JJ+, 50:TT, AKs, AQs, 50:A5s, 50:A4s, 50:KTs, 50:AJo, 50:KQo, AKo, 50:AQo",
            call: "50:TT, 99-33, 50:22, AJs-A6s, 50:A5s, 50:A4s, A3s-A2s, KQs, KJs, 50:KTs, K9s-K7s, QJs-Q9s, JTs-J9s, T9s-65s, 50:54s, 50:AQo, 50:AJo, ATo, 50:KQo, KJo, 50:QJo",
            summaryStyle: .facingThreeBetIpLate
        ),
        SpotBlueprint(
            tableSize: .sixMax,
            scenario: .facingThreeBet,
            hero: .btn,
            villain: .bb,
            aggressive: "JJ+, 50:TT, AKs, AQs, 50:A5s, 50:A4s, 50:K9s, 50:AJo, 50:KQo, AKo, 50:AQo",
            call: "50:TT, 99-22, AJs-A6s, 50:A5s, 50:A4s, A3s-A2s, KQs-KTs, 50:K9s, K8s-K6s, QJs-Q8s, JTs-J8s, T9s-54s, 50:AQo, 50:AJo, ATo, 50:KQo, KJo, QJo",
            summaryStyle: .facingThreeBetIpLate
        ),
        // SB vs BB (OOP BvB)
        SpotBlueprint(
            tableSize: .sixMax,
            scenario: .facingThreeBet,
            hero: .sb,
            villain: .bb,
            aggressive: "JJ+, 50:TT, AJs+, A5s-A4s, KQs, 50:K9s, 50:Q9s, AKo, AQo, 50:AJo, 50:KQo",
            call: "50:TT, 99-44, ATs-A6s, A3s-A2s, KJs-KTs, 50:K9s, K8s, QJs-QTs, 50:Q9s, JTs, J9s, T9s-65s, 50:AJo, ATo, 50:KQo, KJo",
            summaryStyle: .facingThreeBetBvB
        )
    ]

    // MARK: 6. 9-Max Facing 3-Bet (19 High-Frequency Pairs)

    private static let nineMaxFacingThreeBetBlueprints: [SpotBlueprint] = [
        // UTG vs LJ / CO / BTN / BB
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingThreeBet,
            hero: .utg,
            villain: .lj,
            aggressive: "KK+, 50:QQ, AKs, 50:A5s",
            call: "50:QQ, JJ-99, 50:88, AQs, AJs, KQs, AKo",
            summaryStyle: .facingThreeBetOopTight
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingThreeBet,
            hero: .utg,
            villain: .co,
            aggressive: "KK+, 50:QQ, AKs, 50:A5s, 50:AKo",
            call: "50:QQ, JJ-88, AQs, AJs, KQs, 50:QJs, 50:AKo, 50:AQo",
            summaryStyle: .facingThreeBetOopTight
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingThreeBet,
            hero: .utg,
            villain: .btn,
            aggressive: "KK+, 50:QQ, AKs, 50:A5s, 50:A4s, 50:AKo",
            call: "50:QQ, JJ-88, 50:77, AQs, AJs, ATs, KQs, KJs, QJs, JTs, 50:AKo, 50:AQo",
            summaryStyle: .facingThreeBetOopLate
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingThreeBet,
            hero: .utg,
            villain: .bb,
            aggressive: "KK+, 50:QQ, AKs, 50:A5s, 50:AKo",
            call: "50:QQ, JJ-77, AQs, AJs, ATs, KQs, KJs, QJs, JTs, 50:T9s, 50:AKo, AQo",
            summaryStyle: .facingThreeBetIpEarlyMid
        ),
        // LJ vs HJ / CO / BTN / SB / BB
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingThreeBet,
            hero: .lj,
            villain: .hj,
            aggressive: "KK+, 50:QQ, AKs, 50:A5s, 50:AKo",
            call: "50:QQ, JJ-88, 50:77, AQs, AJs, KQs, 50:KJs, 50:QJs, 50:JTs, 50:AKo, 50:AQo",
            summaryStyle: .facingThreeBetOopTight
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingThreeBet,
            hero: .lj,
            villain: .co,
            aggressive: "KK+, 50:QQ, AKs, 50:A5s, 50:A4s, 50:AKo",
            call: "50:QQ, JJ-88, 50:77, AQs, AJs, ATs, KQs, KJs, QJs, 50:JTs, 50:AKo, 50:AQo",
            summaryStyle: .facingThreeBetOopTight
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingThreeBet,
            hero: .lj,
            villain: .btn,
            aggressive: "QQ+, AKs, 50:A5s, 50:A4s, 50:KQs, AKo, 50:AQo",
            call: "JJ-77, AQs, AJs, ATs, 50:KQs, KJs, QJs, JTs, 50:T9s, 50:AQo",
            summaryStyle: .facingThreeBetOopLate
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingThreeBet,
            hero: .lj,
            villain: .sb,
            aggressive: "KK+, 50:QQ, AKs, 50:A5s, 50:KQs, 50:AKo",
            call: "50:QQ, JJ-66, AQs, AJs, ATs, 50:A4s, 50:KQs, KJs, KTs, QJs, QTs, JTs, T9s, 50:98s, 50:AKo, AQo",
            summaryStyle: .facingThreeBetIpEarlyMid
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingThreeBet,
            hero: .lj,
            villain: .bb,
            aggressive: "KK+, 50:QQ, AKs, 50:A5s, 50:A4s, 50:AKo",
            call: "50:QQ, JJ-66, AQs, AJs, ATs, 50:A9s, KQs, KJs, KTs, QJs, QTs, JTs, T9s, 98s, 50:AKo, AQo, 50:KQo",
            summaryStyle: .facingThreeBetIpEarlyMid
        ),
        // HJ vs CO / BTN / SB / BB
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingThreeBet,
            hero: .hj,
            villain: .co,
            aggressive: "QQ+, AKs, A5s, 50:A4s, 50:KQs, AKo, 50:AQo",
            call: "JJ-77, AQs, AJs, ATs, 50:KQs, KJs, QJs, JTs, 50:T9s, 50:AQo",
            summaryStyle: .facingThreeBetOopTight
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingThreeBet,
            hero: .hj,
            villain: .btn,
            aggressive: "QQ+, 50:JJ, AKs, A5s, 50:A4s, 50:KQs, 50:KJs, AKo, 50:AQo",
            call: "50:JJ, TT-77, 50:66, AQs, AJs, ATs, 50:KQs, 50:KJs, KTs, QJs, JTs, T9s, 50:98s, 50:AQo, 50:KQo",
            summaryStyle: .facingThreeBetOopLate
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingThreeBet,
            hero: .hj,
            villain: .sb,
            aggressive: "KK+, 50:QQ, AKs, 50:A5s, 50:A4s, 50:AQo, 50:AKo",
            call: "50:QQ, JJ-55, AQs-ATs, 50:A9s, 50:A3s, KQs-KTs, QJs, QTs, JTs, T9s, 98s, 50:87s, 50:AKo, 50:AQo, 50:AJo, KQo",
            summaryStyle: .facingThreeBetIpEarlyMid
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingThreeBet,
            hero: .hj,
            villain: .bb,
            aggressive: "QQ+, AKs, 50:A5s, 50:A4s, 50:KJs, 50:AKo",
            call: "JJ-55, AQs-A9s, 50:A3s-A2s, KQs, 50:KJs, KTs, QJs-Q9s, JTs, T9s, 98s, 87s, 50:76s, 50:AKo, AQo, 50:AJo, KQo",
            summaryStyle: .facingThreeBetIpEarlyMid
        ),
        // CO vs BTN / SB / BB
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingThreeBet,
            hero: .co,
            villain: .btn,
            aggressive: "QQ+, 50:JJ, AKs, 50:AQs, A5s, 50:A4s, 50:KQs, 50:KQo, AKo, 50:AQo",
            call: "50:JJ, TT-66, 50:AQs, AJs, ATs, 50:A9s, 50:KQs, KJs, KTs, QJs, QTs, JTs, T9s, 98s, 50:87s, 50:AQo, 50:KQo",
            summaryStyle: .facingThreeBetOopLate
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingThreeBet,
            hero: .co,
            villain: .sb,
            aggressive: "QQ+, AKs, 50:A5s, 50:A4s, 50:KJo, 50:AKo, 50:AQo",
            call: "JJ-55, 50:44, AQs-A9s, 50:A8s, 50:A3s, KQs-K9s, QJs-Q9s, JTs, J9s, T9s, 98s, 87s, 50:76s, 50:AKo, 50:AQo, AJo, KQo",
            summaryStyle: .facingThreeBetIpLate
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingThreeBet,
            hero: .co,
            villain: .bb,
            aggressive: "QQ+, AKs, 50:A5s, 50:A4s, 50:KTo, 50:AKo, 50:AQo",
            call: "JJ-44, AQs-A8s, 50:A7s, 50:A3s-A2s, KQs-K9s, QJs-Q9s, JTs, J9s, T9s-76s, 50:65s, 50:AKo, 50:AQo, AJo, KQo, 50:KJo",
            summaryStyle: .facingThreeBetIpLate
        ),
        // BTN vs SB / BB
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingThreeBet,
            hero: .btn,
            villain: .sb,
            aggressive: "JJ+, 50:TT, AKs, AQs, 50:A5s, 50:A4s, 50:KTs, 50:AJo, 50:KQo, AKo, 50:AQo",
            call: "50:TT, 99-33, 50:22, AJs-A6s, 50:A5s, 50:A4s, A3s-A2s, KQs, KJs, 50:KTs, K9s-K7s, QJs-Q9s, JTs-J9s, T9s-65s, 50:54s, 50:AQo, 50:AJo, ATo, 50:KQo, KJo, 50:QJo",
            summaryStyle: .facingThreeBetIpLate
        ),
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingThreeBet,
            hero: .btn,
            villain: .bb,
            aggressive: "JJ+, 50:TT, AKs, AQs, 50:A5s, 50:A4s, 50:K9s, 50:AJo, 50:KQo, AKo, 50:AQo",
            call: "50:TT, 99-22, AJs-A6s, 50:A5s, 50:A4s, A3s-A2s, KQs-KTs, 50:K9s, K8s-K6s, QJs-Q8s, JTs-J8s, T9s-54s, 50:AQo, 50:AJo, ATo, 50:KQo, KJo, QJo",
            summaryStyle: .facingThreeBetIpLate
        ),
        // SB vs BB
        SpotBlueprint(
            tableSize: .nineMax,
            scenario: .facingThreeBet,
            hero: .sb,
            villain: .bb,
            aggressive: "JJ+, 50:TT, AJs+, A5s-A4s, KQs, 50:K9s, 50:Q9s, AKo, AQo, 50:AJo, 50:KQo",
            call: "50:TT, 99-44, ATs-A6s, A3s-A2s, KJs-KTs, 50:K9s, K8s, QJs-QTs, 50:Q9s, JTs, J9s, T9s-65s, 50:AJo, ATo, 50:KQo, KJo",
            summaryStyle: .facingThreeBetBvB
        )
    ]
}
