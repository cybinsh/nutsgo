import Foundation

enum SessionOutcome: String, CaseIterable, Sendable, Hashable {
    case win
    case loss
    case breakeven

    var label: String {
        switch self {
        case .win: return L10n.tr("outcome.win", fallback: "胜场")
        case .loss: return L10n.tr("outcome.loss", fallback: "负场")
        case .breakeven: return L10n.tr("outcome.breakeven", fallback: "平局")
        }
    }
}

enum ProfitColorScheme: String, CaseIterable, Identifiable, Sendable {
    case redUpGreenDown
    case greenUpRedDown

    var id: String { rawValue }

    var shortTitle: String {
        switch self {
        case .redUpGreenDown: return L10n.tr("color_scheme.red_up", fallback: "红正绿负")
        case .greenUpRedDown: return L10n.tr("color_scheme.green_up", fallback: "绿正红负")
        }
    }
}

enum AnalyticsTimeRange: String, CaseIterable, Identifiable, Sendable {
    case all = "all"
    case last3Months = "last_3_months"
    case last6Months = "last_6_months"
    case thisYear = "this_year"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return L10n.tr("time_range.all", fallback: "全部")
        case .last3Months: return L10n.tr("time_range.3m", fallback: "近3月")
        case .last6Months: return L10n.tr("time_range.6m", fallback: "近6月")
        case .thisYear: return L10n.tr("time_range.ytd", fallback: "今年")
        }
    }
}

enum OverviewChartWindow: String, CaseIterable, Identifiable, Sendable {
    case all = "all"
    case last3Months = "last_3_months"
    case last10Sessions = "last_10_sessions"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return L10n.tr("chart_window.all", fallback: "全部")
        case .last3Months: return L10n.tr("chart_window.3m", fallback: "近3月")
        case .last10Sessions: return L10n.tr("chart_window.10s", fallback: "近10场")
        }
    }
}

struct SessionRecord: Identifiable, Hashable, Sendable {
    let id: UUID
    let date: Date
    let createdAt: Date
    let blinds: String
    let durationHours: Double
    let netProfit: Double
    let buyIn: Double?
    let cashOut: Double?
    let location: String
    let notes: String

    init(
        id: UUID = UUID(),
        date: Date,
        createdAt: Date = Date(),
        blinds: String = "",
        durationHours: Double,
        netProfit: Double,
        buyIn: Double? = nil,
        cashOut: Double? = nil,
        location: String,
        notes: String = ""
    ) {
        self.id = id
        self.date = date
        self.createdAt = createdAt
        self.blinds = blinds
        self.durationHours = durationHours
        self.netProfit = netProfit
        self.buyIn = buyIn
        self.cashOut = cashOut
        self.location = location
        self.notes = notes
    }

    var outcome: SessionOutcome {
        if netProfit > 0.0001 { return .win }
        if netProfit < -0.0001 { return .loss }
        return .breakeven
    }

    var hourlyRate: Double {
        guard durationHours > 0 else { return 0 }
        return netProfit / durationHours
    }

    var monthKey: String {
        let components = Calendar.current.dateComponents([.year, .month], from: date)
        let year = components.year ?? 2026
        let month = components.month ?? 1
        return String(format: "%04d-%02d", year, month)
    }

    var roi: Double? {
        guard let buyIn, buyIn > 0 else { return nil }
        return netProfit / buyIn
    }

    nonisolated static func chronologicalComparator(_ lhs: SessionRecord, _ rhs: SessionRecord) -> Bool {
        let calendar = Calendar.current
        let lhsDay = calendar.startOfDay(for: lhs.date)
        let rhsDay = calendar.startOfDay(for: rhs.date)
        if lhsDay != rhsDay {
            return lhsDay < rhsDay
        }
        if lhs.createdAt != rhs.createdAt {
            return lhs.createdAt < rhs.createdAt
        }
        return lhs.id.uuidString < rhs.id.uuidString
    }
}

struct OverviewMetrics: Equatable, Sendable {
    let totalSessions: Int
    let totalProfit: Double
    let totalHours: Double
    let hourlyRate: Double
    let averageProfitPerSession: Double
    let winningSessions: Int
    let losingSessions: Int
    let breakevenSessions: Int
    let winRate: Double
    let maxWin: Double?
    let maxLoss: Double?
    let averageWin: Double?
    let averageLoss: Double?
    let profitLossRatio: Double?
    let longestWinStreak: Int
    let currentStreakCount: Int
    let currentStreakOutcome: SessionOutcome?
    let maxDrawdown: Double

    static let empty = OverviewMetrics(
        totalSessions: 0,
        totalProfit: 0,
        totalHours: 0,
        hourlyRate: 0,
        averageProfitPerSession: 0,
        winningSessions: 0,
        losingSessions: 0,
        breakevenSessions: 0,
        winRate: 0,
        maxWin: nil,
        maxLoss: nil,
        averageWin: nil,
        averageLoss: nil,
        profitLossRatio: nil,
        longestWinStreak: 0,
        currentStreakCount: 0,
        currentStreakOutcome: nil,
        maxDrawdown: 0
    )
}

struct CumulativePoint: Identifiable, Equatable, Sendable {
    let id: UUID
    let index: Int
    let session: SessionRecord
    let cumulativeProfit: Double
    let cumulativeHours: Double
    let cumulativeHourlyRate: Double
}

struct MonthlySummary: Identifiable, Equatable, Sendable {
    var id: String { monthKey }
    let monthKey: String
    let sessionCount: Int
    let winningSessions: Int
    let winRate: Double
    let totalHours: Double
    let totalProfit: Double
    let hourlyRate: Double
}

struct LocationSummary: Identifiable, Equatable, Sendable {
    var id: String { location }
    let location: String
    let sessionCount: Int
    let winningSessions: Int
    let winRate: Double
    let totalHours: Double
    let totalProfit: Double
    let hourlyRate: Double
}
