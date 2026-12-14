import Foundation

enum SessionAnalyticsEngine {
    static func sortedChronologically(_ sessions: [SessionRecord]) -> [SessionRecord] {
        sessions.sorted(by: SessionRecord.chronologicalComparator)
    }

    static func filter(
        _ sessions: [SessionRecord],
        timeRange: AnalyticsTimeRange,
        referenceDate: Date = Date()
    ) -> [SessionRecord] {
        guard !sessions.isEmpty else { return [] }
        let calendar = Calendar.current
        let anchorDate = max(referenceDate, sessions.map(\.date).max() ?? referenceDate)

        switch timeRange {
        case .all:
            return sessions
        case .last3Months:
            guard let cutoff = calendar.date(byAdding: .month, value: -3, to: calendar.startOfDay(for: anchorDate)) else {
                return sessions
            }
            return sessions.filter { $0.date >= cutoff }
        case .last6Months:
            guard let cutoff = calendar.date(byAdding: .month, value: -6, to: calendar.startOfDay(for: anchorDate)) else {
                return sessions
            }
            return sessions.filter { $0.date >= cutoff }
        case .thisYear:
            let year = calendar.component(.year, from: anchorDate)
            return sessions.filter { calendar.component(.year, from: $0.date) == year }
        }
    }

    static func overviewMetrics(for sessions: [SessionRecord]) -> OverviewMetrics {
        guard !sessions.isEmpty else { return .empty }
        let ordered = sortedChronologically(sessions)

        let totalSessions = ordered.count
        let totalProfit = ordered.reduce(0) { $0 + $1.netProfit }
        let totalHours = ordered.reduce(0) { $0 + $1.durationHours }
        let hourlyRate = totalHours > 0 ? totalProfit / totalHours : 0
        let avgPerSession = totalProfit / Double(totalSessions)

        let wins = ordered.filter { $0.netProfit > 0.0001 }
        let losses = ordered.filter { $0.netProfit < -0.0001 }
        let breakevens = totalSessions - wins.count - losses.count

        let winRate = Double(wins.count) / Double(totalSessions)
        let maxWin = wins.map(\.netProfit).max()
        let maxLoss = losses.map(\.netProfit).min()
        let averageWin = wins.isEmpty ? nil : wins.reduce(0) { $0 + $1.netProfit } / Double(wins.count)
        let averageLoss = losses.isEmpty ? nil : losses.reduce(0) { $0 + $1.netProfit } / Double(losses.count)

        let profitLossRatio: Double? = {
            guard let avgWin = averageWin, let avgLoss = averageLoss, avgLoss < 0 else { return nil }
            return avgWin / abs(avgLoss)
        }()

        var longestWinStreak = 0
        var runningWinStreak = 0
        var peakProfit = 0.0
        var runningProfit = 0.0
        var maxDrawdown = 0.0

        for session in ordered {
            if session.netProfit > 0.0001 {
                runningWinStreak += 1
                longestWinStreak = max(longestWinStreak, runningWinStreak)
            } else {
                runningWinStreak = 0
            }

            runningProfit += session.netProfit
            if runningProfit > peakProfit {
                peakProfit = runningProfit
            }
            let drawdown = peakProfit - runningProfit
            if drawdown > maxDrawdown {
                maxDrawdown = drawdown
            }
        }

        var currentStreakCount = 0
        let currentOutcome = ordered.last?.outcome
        if let targetOutcome = currentOutcome {
            for session in ordered.reversed() {
                if session.outcome == targetOutcome {
                    currentStreakCount += 1
                } else {
                    break
                }
            }
        }

        return OverviewMetrics(
            totalSessions: totalSessions,
            totalProfit: totalProfit,
            totalHours: totalHours,
            hourlyRate: hourlyRate,
            averageProfitPerSession: avgPerSession,
            winningSessions: wins.count,
            losingSessions: losses.count,
            breakevenSessions: breakevens,
            winRate: winRate,
            maxWin: maxWin,
            maxLoss: maxLoss,
            averageWin: averageWin,
            averageLoss: averageLoss,
            profitLossRatio: profitLossRatio,
            longestWinStreak: longestWinStreak,
            currentStreakCount: currentStreakCount,
            currentStreakOutcome: currentOutcome,
            maxDrawdown: maxDrawdown
        )
    }

    static func cumulativeSeries(for sessions: [SessionRecord]) -> [CumulativePoint] {
        let ordered = sortedChronologically(sessions)
        var runningProfit = 0.0
        var runningHours = 0.0

        return ordered.enumerated().map { index, session in
            runningProfit += session.netProfit
            runningHours += session.durationHours
            let rate = runningHours > 0 ? runningProfit / runningHours : 0
            return CumulativePoint(
                id: session.id,
                index: index + 1,
                session: session,
                cumulativeProfit: runningProfit,
                cumulativeHours: runningHours,
                cumulativeHourlyRate: rate
            )
        }
    }

    static func cumulativeSeries(
        for sessions: [SessionRecord],
        window: OverviewChartWindow,
        referenceDate: Date = Date()
    ) -> [CumulativePoint] {
        let ordered = sortedChronologically(sessions)
        let subset: [SessionRecord]
        switch window {
        case .all:
            subset = ordered
        case .last3Months:
            subset = filter(ordered, timeRange: .last3Months, referenceDate: referenceDate)
        case .last10Sessions:
            subset = Array(ordered.suffix(10))
        }
        return cumulativeSeries(for: subset)
    }

    static func monthlySummaries(
        for sessions: [SessionRecord],
        ascending: Bool = false
    ) -> [MonthlySummary] {
        let grouped = Dictionary(grouping: sessions, by: \.monthKey)
        let summaries = grouped.map { monthKey, items -> MonthlySummary in
            let count = items.count
            let wins = items.filter { $0.netProfit > 0.0001 }.count
            let hours = items.reduce(0) { $0 + $1.durationHours }
            let profit = items.reduce(0) { $0 + $1.netProfit }
            return MonthlySummary(
                monthKey: monthKey,
                sessionCount: count,
                winningSessions: wins,
                winRate: count > 0 ? Double(wins) / Double(count) : 0,
                totalHours: hours,
                totalProfit: profit,
                hourlyRate: hours > 0 ? profit / hours : 0
            )
        }
        return summaries.sorted { ascending ? $0.monthKey < $1.monthKey : $0.monthKey > $1.monthKey }
    }

    static func locationSummaries(for sessions: [SessionRecord]) -> [LocationSummary] {
        let grouped = Dictionary(grouping: sessions) { session -> String in
            let trimmed = session.location.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? L10n.tr("common.other", fallback: "其他") : trimmed
        }
        return grouped.map { location, items in
            let count = items.count
            let wins = items.filter { $0.netProfit > 0.0001 }.count
            let hours = items.reduce(0) { $0 + $1.durationHours }
            let profit = items.reduce(0) { $0 + $1.netProfit }
            return LocationSummary(
                location: location,
                sessionCount: count,
                winningSessions: wins,
                winRate: count > 0 ? Double(wins) / Double(count) : 0,
                totalHours: hours,
                totalProfit: profit,
                hourlyRate: hours > 0 ? profit / hours : 0
            )
        }.sorted {
            if $0.totalProfit != $1.totalProfit { return $0.totalProfit > $1.totalProfit }
            return $0.sessionCount > $1.sessionCount
        }
    }

    static func suggestedLocations(from sessions: [SessionRecord]) -> [String] {
        var counts: [String: Int] = [:]
        for session in sessions {
            let trimmed = session.location.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                counts[trimmed, default: 0] += 1
            }
        }
        let defaults = [
            L10n.tr("location.default.lounge", fallback: "活动室"),
            L10n.tr("location.default.home", fallback: "朋友家"),
            L10n.tr("location.default.club", fallback: "俱乐部"),
            L10n.tr("common.other", fallback: "其他")
        ]
        for loc in defaults where counts[loc] == nil {
            counts[loc] = 0
        }
        return counts.sorted {
            if $0.value != $1.value { return $0.value > $1.value }
            return $0.key < $1.key
        }.map(\.key)
    }
}
