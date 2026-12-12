import Foundation

func assertTrue(_ condition: Bool, _ message: String, file: String = #file, line: Int = #line) {
    if !condition {
        fputs("FAIL [\(file):\(line)] \(message)\n", stderr)
        exit(1)
    }
}

func testCallFoldThresholdBoundary() {
    assertTrue(CallFoldEngine.clampedCallPercentage(0) == 5, "Lower bound clamps to 5%")
    assertTrue(CallFoldEngine.clampedCallPercentage(100) == 95, "Upper bound clamps to 95%")
    assertTrue(CallFoldEngine.clampedCallPercentage(50) == 50, "In-range value unchanged")

    // Exact boundary at 50%: 1...50 -> call, 51...100 -> fold
    assertTrue(CallFoldEngine.decide(rolledNumber: 1, callPercentage: 50) == .call, "Roll 1 at 50% -> call")
    assertTrue(CallFoldEngine.decide(rolledNumber: 50, callPercentage: 50) == .call, "Roll 50 at 50% -> call")
    assertTrue(CallFoldEngine.decide(rolledNumber: 51, callPercentage: 50) == .fold, "Roll 51 at 50% -> fold")
    assertTrue(CallFoldEngine.decide(rolledNumber: 100, callPercentage: 50) == .fold, "Roll 100 at 50% -> fold")

    // Exact boundary at 70%: 70 -> call, 71 -> fold
    assertTrue(CallFoldEngine.decide(rolledNumber: 70, callPercentage: 70) == .call, "Roll 70 at 70% -> call")
    assertTrue(CallFoldEngine.decide(rolledNumber: 71, callPercentage: 70) == .fold, "Roll 71 at 70% -> fold")
}

func testCallFoldStatisticalDistribution() {
    let trials = 10_000
    var callsAt70 = 0
    for _ in 0..<trials {
        let r = CallFoldEngine.roll(callPercentage: 70)
        assertTrue((1...100).contains(r.rolledNumber), "Roll in 1...100")
        assertTrue(r.callPercentage == 70, "Call percentage recorded")
        if r.decision == .call { callsAt70 += 1 }
    }
    let ratio = Double(callsAt70) / Double(trials)
    assertTrue(abs(ratio - 0.70) < 0.03, "Empirical Call rate ~70% (got \(ratio))")
}

@main
struct CallFoldTestsMain {
    static func main() {
        testCallFoldThresholdBoundary()
        testCallFoldStatisticalDistribution()
        print("All Call/Fold engine tests passed!")
    }
}
