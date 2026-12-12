import Foundation

private var failures: [String] = []

private func expectApprox(_ actual: Double, _ expected: Double, tolerance: Double = 0.001, _ message: String) {
    if abs(actual - expected) > tolerance {
        failures.append("\(message) — got \(actual), expected \(expected)±\(tolerance)")
        print("FAIL: \(message) — got \(actual), expected \(expected)")
    }
}

private func expectEqual<T: Equatable>(_ actual: T, _ expected: T, _ message: String) {
    if actual != expected {
        failures.append("\(message) — got \(actual), expected \(expected)")
        print("FAIL: \(message) — got \(actual), expected \(expected)")
    }
}

@main
struct QuickMathTests {
    static func main() {
        testPocketPairFlopMath()
        testDrawOutsMath()
        testPotOddsMath()
        testReferenceTablesPopulated()

        if failures.isEmpty {
            print("ALL QUICK MATH TESTS PASSED (4 suites)")
        } else {
            print("FAILED \(failures.count) assertions")
            exit(1)
        }
    }

    private static func testPocketPairFlopMath() {
        // C(50,3) = 19600, miss = C(48,3) = 17296 -> hit = 2304/19600 = 0.117551
        let setFlop = QuickMathEngine.hitAtLeastOne(targetCards: 2, drawCount: 3, deckSize: 50)
        expectApprox(setFlop, 2304.0 / 19600.0, tolerance: 0.0001, "pocket pair set on flop")

        // By river: 1 - C(48,5)/C(50,5) = 0.191837
        let setRiver = QuickMathEngine.hitAtLeastOne(targetCards: 2, drawCount: 5, deckSize: 50)
        expectApprox(setRiver, 0.191837, tolerance: 0.0001, "pocket pair set by river")

        // KK sees A: 1 - C(46,3)/C(50,3) = 0.22551
        let kkA = QuickMathEngine.hitAtLeastOne(targetCards: 4, drawCount: 3, deckSize: 50)
        expectApprox(kkA, 0.22551, tolerance: 0.0001, "KK sees A on flop")
    }

    private static func testDrawOutsMath() {
        // Flush draw (9 outs): turn = 9/47 = 0.19149, river = 9/46 = 0.19565, flop->river = 1 - (38/47)*(37/46) = 0.34968
        let flush = QuickMathEngine.calculateOuts(9)
        expectApprox(flush.flopToTurn, 9.0 / 47.0, tolerance: 0.0001, "9 outs flop->turn")
        expectApprox(flush.turnToRiver, 9.0 / 46.0, tolerance: 0.0001, "9 outs turn->river")
        expectApprox(flush.flopToRiver, 0.349676, tolerance: 0.0001, "9 outs flop->river")

        // OESD (8 outs): flop->river = 1 - (39/47)*(38/46) = 0.31452
        let oesd = QuickMathEngine.calculateOuts(8)
        expectApprox(oesd.flopToRiver, 0.314524, tolerance: 0.0001, "8 outs flop->river")

        // Combo draw (15 outs): flop->river = 1 - (32/47)*(31/46) = 0.54117
        let combo = QuickMathEngine.calculateOuts(15)
        expectApprox(combo.flopToRiver, 0.541166, tolerance: 0.0001, "15 outs flop->river")
    }

    private static func testPotOddsMath() {
        // Half-pot bet: pot=200, bet=100 -> odds = 300:100 = 3.0:1, required equity = 100/400 = 25%
        let halfPot = QuickMathEngine.calculatePotOdds(potBeforeBet: 200, betAmount: 100)
        expectApprox(halfPot.requiredEquity, 0.25, tolerance: 0.0001, "half pot required equity")
        expectApprox(halfPot.oddsToOne, 3.0, tolerance: 0.0001, "half pot odds")
        expectEqual(halfPot.minFlopOuts, 7, "half pot min flop outs (6 outs = 24.1% < 25%, 7 outs = 27.8%)")
        expectEqual(halfPot.minTurnOuts, 12, "half pot min turn outs (11/46=23.9%, 12/46=26.1%)")

        // Full-pot bet: pot=100, bet=100 -> odds = 2.0:1, required equity = 33.33%
        let fullPot = QuickMathEngine.calculatePotOdds(potBeforeBet: 100, betAmount: 100)
        expectApprox(fullPot.requiredEquity, 1.0 / 3.0, tolerance: 0.0001, "full pot required equity")
        expectApprox(fullPot.oddsToOne, 2.0, tolerance: 0.0001, "full pot odds")
    }

    private static func testReferenceTablesPopulated() {
        expectEqual(QuickMathEngine.pocketPairFlopItems.count, 6, "6 pocket pair flop items")
        expectEqual(QuickMathEngine.nonPairAndPreflopItems.count, 6, "6 non-pair & preflop items")
        expectEqual(QuickMathEngine.commonDraws.count, 8, "8 common draws")
        expectEqual(QuickMathEngine.aaMatchups.count, 8, "8 AA matchups")
        expectEqual(QuickMathEngine.classicMatchups.count, 6, "6 classic matchups")

        for m in QuickMathEngine.aaMatchups + QuickMathEngine.classicMatchups {
            expectApprox(m.heroEquity + m.villainEquity, 1.0, tolerance: 0.0005, "\(m.id) equities sum to 1")
        }
    }
}
