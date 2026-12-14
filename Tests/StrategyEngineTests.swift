import Foundation

private var failures: [String] = []

private func expect(_ condition: @autoclosure () -> Bool, _ message: String, file: String = #file, line: Int = #line) {
    if !condition() {
        let entry = "FAIL [\(file):\(line)] \(message)"
        failures.append(entry)
        fputs("\(entry)\n", stderr)
    }
}

private func expectEqual<T: Equatable>(
    _ actual: T,
    _ expected: T,
    _ message: String,
    file: String = #file,
    line: Int = #line
) {
    if actual != expected {
        let entry = "FAIL [\(file):\(line)] \(message) — got \(actual), expected \(expected)"
        failures.append(entry)
        fputs("\(entry)\n", stderr)
    }
}

private func expectApprox(
    _ actual: Double,
    _ expected: Double,
    tolerance: Double = 0.001,
    _ message: String,
    file: String = #file,
    line: Int = #line
) {
    if abs(actual - expected) > tolerance {
        let entry = "FAIL [\(file):\(line)] \(message) — got \(actual), expected \(expected)±\(tolerance)"
        failures.append(entry)
        fputs("\(entry)\n", stderr)
    }
}

@main
struct StrategyEngineTests {
    static func main() {
        testMatrixGeometryAndCombos()
        testRangeExpressionParser()
        testAllSpotsValidAndNormalized()
        testRFIMonotonicityAndTargetBands()
        testSelectionFallbackLogic()
        testSensitiveWordCompliance()

        if failures.isEmpty {
            print("ALL STRATEGY ENGINE TESTS PASSED (6 suites)")
        } else {
            fputs("FAILED \(failures.count) assertions\n", stderr)
            exit(1)
        }
    }

    private static func testMatrixGeometryAndCombos() {
        expectEqual(StartingHandCell.matrix.count, 13, "13 rows in matrix")
        for row in StartingHandCell.matrix {
            expectEqual(row.count, 13, "13 cols per row")
        }
        expectEqual(StartingHandCell.allCells.count, 169, "strictly 169 hand cells")
        expectEqual(Set(StartingHandCell.allCells.map(\.code)).count, 169, "all 169 hand codes unique")

        let totalCombos = StartingHandCell.allCells.reduce(0) { $0 + $1.combos }
        expectEqual(totalCombos, 1326, "total combos strictly equals 1,326")
        expectEqual(StartingHandCell.totalCombos, 1326, "constant totalCombos is 1,326")

        // Diagonal = pairs (6 combos), upper-right = suited (4 combos), lower-left = offsuit (12 combos)
        let aa = StartingHandCell.matrix[0][0]
        expectEqual(aa.code, "AA", "[0][0] is AA")
        expectEqual(aa.type, .pair, "AA is pair")
        expectEqual(aa.combos, 6, "AA has 6 combos")

        let aks = StartingHandCell.matrix[0][1]
        expectEqual(aks.code, "AKs", "[0][1] is AKs")
        expectEqual(aks.type, .suited, "AKs is suited")
        expectEqual(aks.combos, 4, "AKs has 4 combos")

        let ako = StartingHandCell.matrix[1][0]
        expectEqual(ako.code, "AKo", "[1][0] is AKo")
        expectEqual(ako.type, .offsuit, "AKo is offsuit")
        expectEqual(ako.combos, 12, "AKo has 12 combos")

        let twos = StartingHandCell.matrix[12][12]
        expectEqual(twos.code, "22", "[12][12] is 22")
        expectEqual(twos.type, .pair, "22 is pair")
    }

    private static func testRangeExpressionParser() {
        // Single hands
        let singles = PreflopRangeEngine.parseExpression("AA, AKs, KQo")
        expectEqual(singles.count, 3, "3 single hands parsed")
        expectApprox(singles["AA"] ?? 0, 1.0, "AA weight 1.0")
        expectApprox(singles["AKs"] ?? 0, 1.0, "AKs weight 1.0")
        expectApprox(singles["KQo"] ?? 0, 1.0, "KQo weight 1.0")

        // Plus ranges
        let pairsPlus = PreflopRangeEngine.parseExpression("77+")
        expectEqual(Set(pairsPlus.keys), Set(["77", "88", "99", "TT", "JJ", "QQ", "KK", "AA"]), "77+ expands to 8 pairs")

        let suitedPlus = PreflopRangeEngine.parseExpression("AJs+")
        expectEqual(Set(suitedPlus.keys), Set(["AJs", "AQs", "AKs"]), "AJs+ expands to AJs, AQs, AKs")

        let offsuitPlus = PreflopRangeEngine.parseExpression("KTo+")
        expectEqual(Set(offsuitPlus.keys), Set(["KTo", "KJo", "KQo"]), "KTo+ expands to KTo, KJo, KQo")

        // Dash intervals: pairs, same-high-card, and same-gap connectors
        let pairDash = PreflopRangeEngine.parseExpression("TT-77")
        expectEqual(Set(pairDash.keys), Set(["TT", "99", "88", "77"]), "TT-77 expands to 4 pairs")

        let aceDash = PreflopRangeEngine.parseExpression("A9s-A5s")
        expectEqual(Set(aceDash.keys), Set(["A9s", "A8s", "A7s", "A6s", "A5s"]), "A9s-A5s expands to 5 suited aces")

        let kDash = PreflopRangeEngine.parseExpression("KQo-KJo")
        expectEqual(Set(kDash.keys), Set(["KQo", "KJo"]), "KQo-KJo expands to 2 offsuit kings")

        let scDash = PreflopRangeEngine.parseExpression("87s-54s")
        expectEqual(Set(scDash.keys), Set(["87s", "76s", "65s", "54s"]), "87s-54s expands suited connectors")

        // Mixed frequency prefix
        let mixed = PreflopRangeEngine.parseExpression("50:A5s, 25:77-66, 75%:KQo")
        expectApprox(mixed["A5s"] ?? 0, 0.50, "50:A5s -> 0.50")
        expectApprox(mixed["77"] ?? 0, 0.25, "25:77-66 -> 77 is 0.25")
        expectApprox(mixed["66"] ?? 0, 0.25, "25:77-66 -> 66 is 0.25")
        expectApprox(mixed["KQo"] ?? 0, 0.75, "75%:KQo -> 0.75")

        // Invalid and duplicate tokens safely handled
        let messy = PreflopRangeEngine.parseExpression(" , ZZ, A1s, AAs, 50:, -10:AA, 50:A5s, 50:A5s, 150:KK, bad-range, ")
        expectEqual(Set(messy.keys), Set(["A5s", "KK"]), "only valid tokens retained")
        expectApprox(messy["A5s"] ?? 0, 0.50, "duplicate 50:A5s does not double-count")
        expectApprox(messy["KK"] ?? 0, 1.0, "150:KK clamps to 1.0")

        // Normalization when aggressive + call > 1.0
        let normalized = PreflopRangeEngine.buildFrequencies(aggressive: "80:A5s", call: "60:A5s", allowCall: true)
        let a5 = normalized["A5s"] ?? .pureFold
        expectApprox(a5.aggressive + a5.call + a5.fold, 1.0, tolerance: 0.0001, "over-allocated frequencies normalize to 1.0")
        expectApprox(a5.aggressive, 80.0 / 140.0, tolerance: 0.001, "normalized aggressive share")
        expectApprox(a5.call, 60.0 / 140.0, tolerance: 0.001, "normalized call share")
        expectApprox(a5.fold, 0.0, tolerance: 0.0001, "normalized fold is 0")
        expect(a5.isMixed, "A5s normalized frequency is mixed")

        // RFI disallows call
        let rfiFreqs = PreflopRangeEngine.buildFrequencies(aggressive: "AA", call: "KK", allowCall: false)
        expectApprox(rfiFreqs["KK"]?.call ?? -1, 0.0, "allowCall=false zeros call frequency")
        expectApprox(rfiFreqs["KK"]?.fold ?? -1, 1.0, "allowCall=false leaves KK as fold")
    }

    private static func testAllSpotsValidAndNormalized() {
        let spots = PreflopRangeEngine.allSpots()
        expect(spots.count >= 60, "comprehensive built-in library present (got \(spots.count))")

        for tableSize in StrategyTableSize.allCases {
            for scenario in StrategyScenario.allCases {
                let heroes = PreflopRangeEngine.availableHeroPositions(tableSize: tableSize, scenario: scenario)
                expect(!heroes.isEmpty, "\(tableSize.rawValue) \(scenario.rawValue) has hero positions")

                for hero in heroes {
                    expect(tableSize.positions.contains(hero), "hero \(hero.shortCode) belongs to \(tableSize.rawValue)")
                    if scenario.requiresVillain {
                        let villains = PreflopRangeEngine.availableVillainPositions(
                            tableSize: tableSize,
                            scenario: scenario,
                            heroPosition: hero
                        )
                        expect(!villains.isEmpty, "\(tableSize.rawValue) \(scenario.rawValue) \(hero.shortCode) has villain positions")

                        for villain in villains {
                            expect(tableSize.positions.contains(villain), "villain \(villain.shortCode) belongs to \(tableSize.rawValue)")
                            expect(hero != villain, "hero and villain differ")
                            if scenario == .facingOpen {
                                expect(hero.seatOrder > villain.seatOrder, "facingOpen requires hero after villain (\(hero) vs \(villain))")
                            } else if scenario == .facingThreeBet {
                                expect(villain.seatOrder > hero.seatOrder, "facingThreeBet requires villain after hero (\(hero) vs \(villain))")
                            }

                            let spot = PreflopRangeEngine.spot(
                                tableSize: tableSize,
                                scenario: scenario,
                                heroPosition: hero,
                                villainPosition: villain
                            )
                            expect(spot != nil, "spot loads for \(tableSize.rawValue) \(scenario.rawValue) \(hero.shortCode) vs \(villain.shortCode)")
                            if let spot {
                                validateSpot(spot)
                            }
                        }
                    } else {
                        let spot = PreflopRangeEngine.spot(
                            tableSize: tableSize,
                            scenario: scenario,
                            heroPosition: hero,
                            villainPosition: nil
                        )
                        expect(spot != nil, "RFI spot loads for \(tableSize.rawValue) \(hero.shortCode)")
                        if let spot {
                            validateSpot(spot)
                        }
                    }
                }
            }
        }
    }

    private static func validateSpot(_ spot: PreflopRangeSpot) {
        expectEqual(spot.frequencies.count, 169, "\(spot.id) has 169 hand entries")
        expect(!spot.summaryNote.isEmpty, "\(spot.id) has summaryNote")

        for cell in StartingHandCell.allCells {
            let f = spot.frequency(for: cell.code)
            expect(f.aggressive >= 0 && f.aggressive <= 1, "\(spot.id) \(cell.code) aggressive in [0,1]")
            expect(f.call >= 0 && f.call <= 1, "\(spot.id) \(cell.code) call in [0,1]")
            expect(f.fold >= 0 && f.fold <= 1, "\(spot.id) \(cell.code) fold in [0,1]")
            expectApprox(f.aggressive + f.call + f.fold, 1.0, tolerance: 0.0001, "\(spot.id) \(cell.code) probabilities sum to 1")
            if spot.scenario == .rfi {
                expectApprox(f.call, 0.0, tolerance: 0.0001, "\(spot.id) \(cell.code) RFI has zero call")
            }
        }

        let stats = spot.stats
        expectApprox(
            stats.aggressiveCombos + stats.callCombos + stats.foldCombos,
            1326.0,
            tolerance: 0.01,
            "\(spot.id) combo counts sum to 1326"
        )
        expect(stats.vpipCombos > 0, "\(spot.id) has non-empty continuing range")
        // AA should always be played aggressively at 100%
        expectApprox(spot.frequency(for: "AA").aggressive, 1.0, tolerance: 0.001, "\(spot.id) plays AA aggressively")
    }

    private static func testRFIMonotonicityAndTargetBands() {
        // 6-Max RFI: UTG < HJ < CO < BTN strictly increasing
        let sixOrder: [TablePosition] = [.utg, .hj, .co, .btn]
        let sixCombos = sixOrder.map { pos -> Double in
            let spot = PreflopRangeEngine.spot(tableSize: .sixMax, scenario: .rfi, heroPosition: pos)!
            return spot.stats.vpipCombos
        }
        for i in 0..<(sixCombos.count - 1) {
            expect(
                sixCombos[i] < sixCombos[i + 1],
                "6-max RFI combos strictly increasing: \(sixOrder[i].shortCode)(\(sixCombos[i])) < \(sixOrder[i + 1].shortCode)(\(sixCombos[i + 1]))"
            )
        }
        let sixUTGPct = sixCombos[0] / 1326.0
        let sixBTNPct = sixCombos[3] / 1326.0
        expect(sixUTGPct >= 0.145 && sixUTGPct <= 0.185, "6-max UTG RFI in ~15-18% band (got \(sixUTGPct * 100)%)")
        expect(sixBTNPct >= 0.42 && sixBTNPct <= 0.465, "6-max BTN RFI in ~42-46% band (got \(sixBTNPct * 100)%)")

        // 9-Max RFI: UTG < UTG+1 < UTG+2 < LJ < HJ < CO < BTN strictly increasing
        let nineOrder: [TablePosition] = [.utg, .utg1, .utg2, .lj, .hj, .co, .btn]
        let nineCombos = nineOrder.map { pos -> Double in
            let spot = PreflopRangeEngine.spot(tableSize: .nineMax, scenario: .rfi, heroPosition: pos)!
            return spot.stats.vpipCombos
        }
        for i in 0..<(nineCombos.count - 1) {
            expect(
                nineCombos[i] < nineCombos[i + 1],
                "9-max RFI combos strictly increasing: \(nineOrder[i].shortCode)(\(nineCombos[i])) < \(nineOrder[i + 1].shortCode)(\(nineCombos[i + 1]))"
            )
        }
        let nineUTGPct = nineCombos[0] / 1326.0
        let nineBTNPct = nineCombos[6] / 1326.0
        expect(nineUTGPct >= 0.095 && nineUTGPct <= 0.125, "9-max UTG RFI in ~10-12% band (got \(nineUTGPct * 100)%)")
        expect(nineBTNPct >= 0.42 && nineBTNPct <= 0.465, "9-max BTN RFI in ~42-46% band (got \(nineBTNPct * 100)%)")
    }

    private static func testSelectionFallbackLogic() {
        // Switching from 9-max UTG+1 RFI to 6-max RFI must fall back to a valid 6-max hero
        let resolved1 = PreflopRangeEngine.resolvedSelection(
            tableSize: .sixMax,
            scenario: .rfi,
            preferredHero: .utg1,
            preferredVillain: nil
        )
        expect(
            PreflopRangeEngine.spot(tableSize: .sixMax, scenario: .rfi, heroPosition: resolved1.hero) != nil,
            "fallback from 9-max UTG+1 to 6-max yields valid spot"
        )

        // Switching from RFI UTG to Facing Open must fall back since UTG cannot face an earlier open
        let resolved2 = PreflopRangeEngine.resolvedSelection(
            tableSize: .sixMax,
            scenario: .facingOpen,
            preferredHero: .utg,
            preferredVillain: nil
        )
        expect(
            PreflopRangeEngine.spot(
                tableSize: .sixMax,
                scenario: .facingOpen,
                heroPosition: resolved2.hero,
                villainPosition: resolved2.villain
            ) != nil,
            "fallback from RFI UTG to Facing Open yields valid spot"
        )

        // Switching from Facing Open BB vs BTN to Facing 3-Bet must fall back since BB cannot RFI/face 3-bet
        let resolved3 = PreflopRangeEngine.resolvedSelection(
            tableSize: .sixMax,
            scenario: .facingThreeBet,
            preferredHero: .bb,
            preferredVillain: .btn
        )
        expect(
            PreflopRangeEngine.spot(
                tableSize: .sixMax,
                scenario: .facingThreeBet,
                heroPosition: resolved3.hero,
                villainPosition: resolved3.villain
            ) != nil,
            "fallback from BB Facing Open to Facing 3-Bet yields valid spot"
        )
    }

    private static func testSensitiveWordCompliance() {
        let forbidden = ["现金", "筹码", "盲注", "赌", "下注", "永久免费"]
        var corpus: [String] = []

        for size in StrategyTableSize.allCases {
            corpus.append(size.title)
        }
        for pos in TablePosition.allCases {
            corpus.append(pos.shortCode)
            corpus.append(pos.localizedName)
        }
        for scenario in StrategyScenario.allCases {
            corpus.append(scenario.title)
            corpus.append(scenario.aggressiveLabel)
            corpus.append(scenario.callLabel)
            corpus.append(scenario.foldLabel)
            corpus.append(scenario.villainSelectorLabel)
        }
        for handType in StartingHandType.allCases {
            corpus.append(handType.localizedName)
        }

        for spot in PreflopRangeEngine.allSpots() {
            corpus.append(spot.spotTitle)
            corpus.append(spot.summaryNote)
            for cell in StartingHandCell.allCells {
                corpus.append(PreflopRangeEngine.strategyNote(for: cell.code, in: spot))
            }
        }

        for text in corpus {
            for word in forbidden {
                if text.contains(word) {
                    expect(false, "forbidden word '\(word)' found in: \(text)")
                }
            }
        }
    }
}
