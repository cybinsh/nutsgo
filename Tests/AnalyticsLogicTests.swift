import Foundation

func assertEqual<T: Equatable>(
    _ actual: T,
    _ expected: T,
    _ message: String = "",
    file: String = #file,
    line: Int = #line
) {
    if actual != expected {
        fputs("FAIL [\(file):\(line)] \(message) — expected \(expected), got \(actual)\n", stderr)
        exit(1)
    }
}

func assertApprox(
    _ actual: Double,
    _ expected: Double,
    tolerance: Double = 0.06,
    _ message: String = "",
    file: String = #file,
    line: Int = #line
) {
    if abs(actual - expected) > tolerance {
        fputs("FAIL [\(file):\(line)] \(message) — expected \(expected)±\(tolerance), got \(actual)\n", stderr)
        exit(1)
    }
}

func makeDate(_ year: Int, _ month: Int, _ day: Int) -> Date {
    var comps = DateComponents()
    comps.year = year
    comps.month = month
    comps.day = day
    comps.hour = 12
    return Calendar(identifier: .gregorian).date(from: comps)!
}

func makeFixtureSessions() -> [SessionRecord] {
    let base = makeDate(2026, 6, 1)
    return [
        SessionRecord(
            date: makeDate(2026, 6, 10),
            createdAt: base.addingTimeInterval(100),
            blinds: "2/4",
            durationHours: 4,
            netProfit: 520,
            location: "地点A"
        ),
        SessionRecord(
            date: makeDate(2026, 7, 15),
            createdAt: base.addingTimeInterval(200),
            blinds: "2/4",
            durationHours: 5,
            netProfit: -1200,
            location: "地点B"
        ),
        SessionRecord(
            date: makeDate(2026, 8, 22),
            createdAt: base.addingTimeInterval(300),
            blinds: "2/4",
            durationHours: 3,
            netProfit: 800,
            location: "地点A"
        ),
        SessionRecord(
            date: makeDate(2026, 8, 22),
            createdAt: base.addingTimeInterval(400),
            blinds: "2/5",
            durationHours: 4,
            netProfit: 1500,
            location: "地点C"
        ),
        SessionRecord(
            date: makeDate(2026, 9, 1),
            createdAt: base.addingTimeInterval(500),
            blinds: "2/4",
            durationHours: 4,
            netProfit: 0,
            location: "地点B"
        )
    ]
}

func runAnalyticsTests() {
    let records = makeFixtureSessions()

    let sorted = records.reversed().sorted(by: SessionRecord.chronologicalComparator)
    assertEqual(sorted[2].location, "地点A", "Stable same-day chronological sort #1")
    assertEqual(sorted[3].location, "地点C", "Stable same-day chronological sort #2")

    let m = SessionAnalyticsEngine.overviewMetrics(for: records)
    assertEqual(m.totalSessions, 5, "Total sessions")
    assertApprox(m.totalProfit, 1620, "Total profit")
    assertApprox(m.totalHours, 20, "Total hours")
    assertApprox(m.hourlyRate, 81.0, "Hourly rate")
    assertApprox(m.averageProfitPerSession, 324.0, "Avg profit per session")
    assertEqual(m.winningSessions, 3, "Winning sessions")
    assertEqual(m.losingSessions, 1, "Losing sessions")
    assertEqual(m.breakevenSessions, 1, "Breakeven sessions")
    assertApprox(m.winRate, 0.6, tolerance: 0.001, "Win rate")
    assertEqual(m.maxWin, 1500, "Max win")
    assertEqual(m.maxLoss, -1200, "Max loss")
    assertApprox(m.maxDrawdown, 1200, "Max drawdown (+520 -> -680)")
    assertEqual(m.longestWinStreak, 2, "Longest win streak")
    assertEqual(m.currentStreakOutcome, .breakeven, "Current streak outcome")
    assertEqual(m.currentStreakCount, 1, "Current streak count")

    let series = SessionAnalyticsEngine.cumulativeSeries(for: records)
    assertEqual(series.count, 5, "Cumulative series length")
    assertApprox(series[1].cumulativeProfit, -680, "Trough after loss")
    assertApprox(series.last?.cumulativeProfit ?? 0, 1620, "Final cumulative profit")

    let monthly = SessionAnalyticsEngine.monthlySummaries(for: records, ascending: true)
    assertEqual(monthly.count, 4, "4 months")
    assertEqual(monthly[0].monthKey, "2026-06", "First month")
    assertApprox(monthly[2].totalProfit, 2300, "2026-08 profit")

    let locations = SessionAnalyticsEngine.locationSummaries(for: records)
    assertEqual(locations.first?.location, "地点C", "Most profitable location")

    let emptyMetrics = SessionAnalyticsEngine.overviewMetrics(for: [])
    assertEqual(emptyMetrics, .empty, "Empty metrics safe")

    let winOnly = [
        SessionRecord(date: Date(), blinds: "5/10", durationHours: 3.5, netProfit: 1400, buyIn: 2000, cashOut: 3400, location: "Club", notes: "test")
    ]
    let winMetrics = SessionAnalyticsEngine.overviewMetrics(for: winOnly)
    assertEqual(winMetrics.maxLoss, nil, "No losses -> maxLoss nil")
    assertEqual(winMetrics.averageLoss, nil, "No losses -> averageLoss nil")
    assertEqual(winMetrics.profitLossRatio, nil, "No losses -> ratio nil")
    assertApprox(winOnly[0].roi ?? 0, 0.70, tolerance: 0.001, "ROI calculation")

    assertEqual(AppFormatters.signedCurrency(12174), "+12,174", "Signed positive currency")
    assertEqual(AppFormatters.signedCurrency(-1000), "-1,000", "Signed negative currency")
    assertEqual(AppFormatters.signedCurrency(0), "0", "Zero currency")
    assertEqual(AppFormatters.signedHourly(108.696), "+108.7/h", "Signed hourly")
    assertEqual(AppFormatters.winRate(19.0 / 28.0), "67.9%", "Win rate format")
    assertEqual(AppFormatters.hours(4), "4h", "Integer hours")
    assertEqual(AppFormatters.hours(3.5), "3.5h", "Decimal hours")
}

@main
struct AnalyticsLogicTestsMain {
    static func main() {
        runAnalyticsTests()
        print("All analytics logic tests passed!")
    }
}
