import Foundation

// MARK: - Quick Math Data Models

enum QuickMathCategory: String, CaseIterable, Identifiable, Sendable {
    case matchups = "经典对决"
    case flopHits = "成牌概率"
    case draws = "听牌补牌"
    case potOdds = "底池赔率"

    var id: String { rawValue }
}

struct ProbabilityReferenceItem: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let detail: String
    let probability: Double // 0...1
    let ratioText: String
    let highlight: Bool
}

struct DrawReferenceItem: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let subtitle: String
    let outs: Int
    let flopToTurn: Double
    let flopToRiver: Double
    let turnToRiver: Double
}

struct MatchupReferenceItem: Identifiable, Equatable, Sendable {
    let id: String
    let group: String
    let heroHand: String
    let villainHand: String
    let tag: String
    let heroEquity: Double // 0...1
    let villainEquity: Double // 0...1
}

struct OutsCalculationResult: Equatable, Sendable {
    let outs: Int
    let flopToTurn: Double
    let turnToRiver: Double
    let flopToRiver: Double
    let ruleOf4Estimate: Double
    let ruleOf2Estimate: Double
    let flopToRiverOddsAgainst: Double
    let turnToRiverOddsAgainst: Double
}

struct PotOddsCalculationResult: Equatable, Sendable {
    let potBeforeBet: Double
    let betAmount: Double
    let totalPotAfterCall: Double
    let requiredEquity: Double // 0...1
    let oddsToOne: Double      // e.g. 3.0 means 3.0 : 1
    let minFlopOuts: Int
    let minTurnOuts: Int
}

// MARK: - Pure Exact Combinatorics & Quick Math Engine

enum QuickMathEngine {
    /// Exact binomial coefficient C(n, k).
    nonisolated static func combination(_ n: Int, _ k: Int) -> Double {
        guard k >= 0, n >= k else { return 0 }
        if k == 0 || k == n { return 1 }
        let m = min(k, n - k)
        var result = 1.0
        for i in 1...m {
            result = result * Double(n - m + i) / Double(i)
        }
        return result
    }

    /// Probability of hitting at least 1 card from `targetCards` when drawing `drawCount` cards from `deckSize`.
    nonisolated static func hitAtLeastOne(
        targetCards: Int,
        drawCount: Int,
        deckSize: Int
    ) -> Double {
        guard targetCards > 0, drawCount > 0, deckSize >= drawCount else { return 0 }
        if targetCards > deckSize - drawCount { return 1.0 }
        let total = combination(deckSize, drawCount)
        let miss = combination(deckSize - targetCards, drawCount)
        guard total > 0 else { return 0 }
        return max(0, min(1, 1.0 - miss / total))
    }

    /// Exact outs math for Hold'em (47 unseen cards on flop, 46 unseen cards on turn).
    nonisolated static func calculateOuts(_ rawOuts: Int) -> OutsCalculationResult {
        let outs = max(1, min(rawOuts, 22))
        let flopToTurn = Double(outs) / 47.0
        let turnToRiver = Double(outs) / 46.0
        let flopToRiver = hitAtLeastOne(targetCards: outs, drawCount: 2, deckSize: 47)

        let ruleOf4 = min(Double(outs) * 0.04, 1.0)
        let ruleOf2 = min(Double(outs) * 0.02, 1.0)

        let flopOddsAgainst = flopToRiver > 0 ? (1.0 - flopToRiver) / flopToRiver : 0
        let turnOddsAgainst = turnToRiver > 0 ? (1.0 - turnToRiver) / turnToRiver : 0

        return OutsCalculationResult(
            outs: outs,
            flopToTurn: flopToTurn,
            turnToRiver: turnToRiver,
            flopToRiver: flopToRiver,
            ruleOf4Estimate: ruleOf4,
            ruleOf2Estimate: ruleOf2,
            flopToRiverOddsAgainst: flopOddsAgainst,
            turnToRiverOddsAgainst: turnOddsAgainst
        )
    }

    /// Exact pot odds & breakeven equity when villain bets `betAmount` into `potBeforeBet`.
    nonisolated static func calculatePotOdds(
        potBeforeBet: Double,
        betAmount: Double
    ) -> PotOddsCalculationResult {
        let pot = max(potBeforeBet, 0)
        let bet = max(betAmount, 0.01)
        let potAfterVillainBet = pot + bet
        let totalPotAfterCall = pot + 2.0 * bet
        let requiredEquity = bet / totalPotAfterCall
        let oddsToOne = potAfterVillainBet / bet

        var minFlopOuts = 1
        while minFlopOuts < 22 && hitAtLeastOne(targetCards: minFlopOuts, drawCount: 2, deckSize: 47) < requiredEquity {
            minFlopOuts += 1
        }
        var minTurnOuts = 1
        while minTurnOuts < 22 && (Double(minTurnOuts) / 46.0) < requiredEquity {
            minTurnOuts += 1
        }

        return PotOddsCalculationResult(
            potBeforeBet: pot,
            betAmount: bet,
            totalPotAfterCall: totalPotAfterCall,
            requiredEquity: requiredEquity,
            oddsToOne: oddsToOne,
            minFlopOuts: minFlopOuts,
            minTurnOuts: minTurnOuts
        )
    }

    nonisolated static func formatOddsAgainst(_ probability: Double) -> String {
        guard probability > 0.0001, probability < 0.9999 else { return "—" }
        let ratio = (1.0 - probability) / probability
        if ratio >= 10 {
            return String(format: "%.0f : 1", ratio)
        }
        return String(format: "%.1f : 1", ratio)
    }

    // MARK: - Curated Exact Reference Tables

    nonisolated static var pocketPairFlopItems: [ProbabilityReferenceItem] {
        let setOrBetterFlop = hitAtLeastOne(targetCards: 2, drawCount: 3, deckSize: 50) // 11.76%
        let quadsFlop = combination(48, 1) / combination(50, 3)                         // 0.24%
        let setOrBetterRiver = hitAtLeastOne(targetCards: 2, drawCount: 5, deckSize: 50) // 19.18%
        let kkSeesA = hitAtLeastOne(targetCards: 4, drawCount: 3, deckSize: 50)          // 22.55%
        let qqSeesAK = hitAtLeastOne(targetCards: 8, drawCount: 3, deckSize: 50)         // 41.43%
        let jjSeesAKQ = hitAtLeastOne(targetCards: 12, drawCount: 3, deckSize: 50)       // 56.96%

        return [
            ProbabilityReferenceItem(
                id: "pair_set_flop",
                title: "翻牌中 Set（含葫芦/金刚）",
                detail: "设套基准",
                probability: setOrBetterFlop,
                ratioText: formatOddsAgainst(setOrBetterFlop),
                highlight: true
            ),
            ProbabilityReferenceItem(
                id: "pair_set_river",
                title: "河牌前中 Set（5 张公牌）",
                detail: "累计命中",
                probability: setOrBetterRiver,
                ratioText: formatOddsAgainst(setOrBetterRiver),
                highlight: false
            ),
            ProbabilityReferenceItem(
                id: "pair_quads_flop",
                title: "翻牌中金刚",
                detail: "四条",
                probability: quadsFlop,
                ratioText: formatOddsAgainst(quadsFlop),
                highlight: false
            ),
            ProbabilityReferenceItem(
                id: "kk_sees_a",
                title: "KK 翻牌见 A",
                detail: "4 张盖帽",
                probability: kkSeesA,
                ratioText: formatOddsAgainst(kkSeesA),
                highlight: false
            ),
            ProbabilityReferenceItem(
                id: "qq_sees_ak",
                title: "QQ 翻牌见 A / K",
                detail: "8 张盖帽",
                probability: qqSeesAK,
                ratioText: formatOddsAgainst(qqSeesAK),
                highlight: false
            ),
            ProbabilityReferenceItem(
                id: "jj_sees_akq",
                title: "JJ 翻牌见 A / K / Q",
                detail: "12 张盖帽",
                probability: jjSeesAKQ,
                ratioText: formatOddsAgainst(jjSeesAKQ),
                highlight: false
            )
        ]
    }

    nonisolated static var nonPairAndPreflopItems: [ProbabilityReferenceItem] {
        let hitPairOrBetter = hitAtLeastOne(targetCards: 6, drawCount: 3, deckSize: 50) // 32.43%
        let suitedFlopFlush = combination(11, 3) / combination(50, 3)                   // 0.84%
        let suitedFlopFlushDraw = (combination(11, 2) * combination(39, 1)) / combination(50, 3) // 10.94%
        let backdoorFlush = (10.0 / 47.0) * (9.0 / 46.0)                                // 4.16%
        let dealtAA = 6.0 / combination(52, 2)                                          // 0.45%
        let dealtAnyPair = (13.0 * 6.0) / combination(52, 2)                            // 5.88%

        return [
            ProbabilityReferenceItem(
                id: "nonpair_hit_flop",
                title: "非对子翻牌中对",
                detail: "约 1/3",
                probability: hitPairOrBetter,
                ratioText: formatOddsAgainst(hitPairOrBetter),
                highlight: true
            ),
            ProbabilityReferenceItem(
                id: "suited_flush_draw",
                title: "同花翻牌听花",
                detail: "4 张同花",
                probability: suitedFlopFlushDraw,
                ratioText: formatOddsAgainst(suitedFlopFlushDraw),
                highlight: false
            ),
            ProbabilityReferenceItem(
                id: "suited_flop_flush",
                title: "同花翻牌成花",
                detail: "直接成花",
                probability: suitedFlopFlush,
                ratioText: formatOddsAgainst(suitedFlopFlush),
                highlight: false
            ),
            ProbabilityReferenceItem(
                id: "backdoor_flush",
                title: "后门买花",
                detail: "≈ 1.5 Outs",
                probability: backdoorFlush,
                ratioText: formatOddsAgainst(backdoorFlush),
                highlight: false
            ),
            ProbabilityReferenceItem(
                id: "preflop_any_pair",
                title: "起手任意对子",
                detail: "每 17 手",
                probability: dealtAnyPair,
                ratioText: formatOddsAgainst(dealtAnyPair),
                highlight: false
            ),
            ProbabilityReferenceItem(
                id: "preflop_aa",
                title: "起手 AA",
                detail: "6 / 1326",
                probability: dealtAA,
                ratioText: formatOddsAgainst(dealtAA),
                highlight: false
            )
        ]
    }

    nonisolated static var commonDraws: [DrawReferenceItem] {
        let specs: [(id: String, name: String, subtitle: String, outs: Int)] = [
            ("flush_draw", "翻牌买花", "同花听牌", 9),
            ("oesd", "两头顺", "OESD", 8),
            ("gutshot", "卡顺", "Gutshot", 4),
            ("flush_oesd", "花 + 两头顺", "超级听牌", 15),
            ("flush_gutshot", "花 + 卡顺", "复合听牌", 12),
            ("two_overcards", "两张高牌", "Overcards", 6),
            ("pair_to_trips_2p", "一对买三条/两对", "5 补牌", 5),
            ("set_to_boat_flop", "暗三买葫芦", "翻7 / 转10", 7)
        ]

        return specs.map { spec in
            let calc = calculateOuts(spec.outs)
            // Note: Set-to-full-house has 7 outs on turn, then 10 outs on river if turn misses (board pairs on turn or river).
            let exactFlopToRiver: Double
            if spec.id == "set_to_boat_flop" {
                // Exact: 1 - (miss turn: 40/47) * (miss river: 36/46) = 33.40%
                exactFlopToRiver = 1.0 - (40.0 / 47.0) * (36.0 / 46.0)
            } else {
                exactFlopToRiver = calc.flopToRiver
            }
            return DrawReferenceItem(
                id: spec.id,
                name: spec.name,
                subtitle: spec.subtitle,
                outs: spec.outs,
                flopToTurn: calc.flopToTurn,
                flopToRiver: exactFlopToRiver,
                turnToRiver: spec.id == "set_to_boat_flop" ? (10.0 / 46.0) : calc.turnToRiver
            )
        }
    }

    /// Exact preflop heads-up all-in equity benchmarks (splitting ties 50/50).
    nonisolated static var aaMatchups: [MatchupReferenceItem] {
        [
            MatchupReferenceItem(
                id: "aa_vs_kk",
                group: "AA 对阵不同牌型",
                heroHand: "AA",
                villainHand: "KK",
                tag: "大对压小对",
                heroEquity: 0.8195,
                villainEquity: 0.1805
            ),
            MatchupReferenceItem(
                id: "aa_vs_77",
                group: "AA 对阵不同牌型",
                heroHand: "AA",
                villainHand: "77",
                tag: "压中小对",
                heroEquity: 0.8040,
                villainEquity: 0.1960
            ),
            MatchupReferenceItem(
                id: "aa_vs_aks",
                group: "AA 对阵不同牌型",
                heroHand: "AA",
                villainHand: "AKs",
                tag: "同花压制",
                heroEquity: 0.8786,
                villainEquity: 0.1214
            ),
            MatchupReferenceItem(
                id: "aa_vs_ako",
                group: "AA 对阵不同牌型",
                heroHand: "AA",
                villainHand: "AKo",
                tag: "重度压制",
                heroEquity: 0.9320,
                villainEquity: 0.0680
            ),
            MatchupReferenceItem(
                id: "aa_vs_76s",
                group: "AA 对阵不同牌型",
                heroHand: "AA",
                villainHand: "76s",
                tag: "最抗 AA",
                heroEquity: 0.7720,
                villainEquity: 0.2280
            ),
            MatchupReferenceItem(
                id: "aa_vs_jts",
                group: "AA 对阵不同牌型",
                heroHand: "AA",
                villainHand: "JTs",
                tag: "同花连张",
                heroEquity: 0.7950,
                villainEquity: 0.2050
            ),
            MatchupReferenceItem(
                id: "aa_vs_kqo",
                group: "AA 对阵不同牌型",
                heroHand: "AA",
                villainHand: "KQo",
                tag: "杂色双高",
                heroEquity: 0.8750,
                villainEquity: 0.1250
            ),
            MatchupReferenceItem(
                id: "aa_vs_72o",
                group: "AA 对阵不同牌型",
                heroHand: "AA",
                villainHand: "72o",
                tag: "最弱杂色",
                heroEquity: 0.8820,
                villainEquity: 0.1180
            )
        ]
    }

    nonisolated static var classicMatchups: [MatchupReferenceItem] {
        [
            MatchupReferenceItem(
                id: "kk_vs_ako",
                group: "高频翻前对抗",
                heroHand: "KK",
                villainHand: "AKo",
                tag: "大对 vs 高牌",
                heroEquity: 0.6990,
                villainEquity: 0.3010
            ),
            MatchupReferenceItem(
                id: "kk_vs_aks",
                group: "高频翻前对抗",
                heroHand: "KK",
                villainHand: "AKs",
                tag: "大对 vs 同花高牌",
                heroEquity: 0.6590,
                villainEquity: 0.3410
            ),
            MatchupReferenceItem(
                id: "qq_vs_ako",
                group: "高频翻前对抗",
                heroHand: "QQ",
                villainHand: "AKo",
                tag: "跑马",
                heroEquity: 0.5680,
                villainEquity: 0.4320
            ),
            MatchupReferenceItem(
                id: "qq_vs_aks",
                group: "高频翻前对抗",
                heroHand: "QQ",
                villainHand: "AKs",
                tag: "五五开",
                heroEquity: 0.5390,
                villainEquity: 0.4610
            ),
            MatchupReferenceItem(
                id: "ak_vs_aq",
                group: "高频翻前对抗",
                heroHand: "AKo",
                villainHand: "AQo",
                tag: "踢脚压制",
                heroEquity: 0.7450,
                villainEquity: 0.2550
            ),
            MatchupReferenceItem(
                id: "aks_vs_jts",
                group: "高频翻前对抗",
                heroHand: "AKs",
                villainHand: "JTs",
                tag: "双高 vs 连张",
                heroEquity: 0.6220,
                villainEquity: 0.3780
            )
        ]
    }

    nonisolated static var potSizingBenchmarks: [(label: String, multiplier: Double)] {
        [
            ("1/4 池", 0.25),
            ("1/3 池", 1.0 / 3.0),
            ("1/2 池", 0.5),
            ("2/3 池", 2.0 / 3.0),
            ("3/4 池", 0.75),
            ("满池", 1.0),
            ("1.5x 超池", 1.5),
            ("2x 超池", 2.0)
        ]
    }
}
