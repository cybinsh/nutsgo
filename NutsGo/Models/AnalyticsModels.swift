import Foundation

enum SessionOutcome: String, CaseIterable, Sendable, Hashable {
    case win
    case loss
    case breakeven

    var label: String {
        switch self {
        case .win: return "胜场"
        case .loss: return "负场"
        case .breakeven: return "平局"
        }
    }
}

enum ProfitColorScheme: String, CaseIterable, Identifiable, Sendable {
    case redUpGreenDown
    case greenUpRedDown

    var id: String { rawValue }

    var title: String {
        switch self {
        case .redUpGreenDown: return "红正绿负（国内习惯）"
        case .greenUpRedDown: return "绿正红负（国际习惯）"
        }
    }

    var shortTitle: String {
        switch self {
        case .redUpGreenDown: return "红正绿负"
        case .greenUpRedDown: return "绿正红负"
        }
    }
}

enum AnalyticsTimeRange: String, CaseIterable, Identifiable, Sendable {
    case all = "全部"
    case last3Months = "近3月"
    case last6Months = "近6月"
    case thisYear = "今年"

    var id: String { rawValue }
}

enum OverviewChartWindow: String, CaseIterable, Identifiable, Sendable {
    case all = "全部"
    case last3Months = "近3月"
    case last10Sessions = "近10场"

    var id: String { rawValue }
}

enum HistorySortOption: String, CaseIterable, Identifiable, Sendable {
    case dateDescending = "日期最新"
    case profitDescending = "得分最高"
    case profitAscending = "失分最多"

    var id: String { rawValue }
}

enum OutcomeFilter: String, CaseIterable, Identifiable, Sendable {
    case all = "全部"
    case win = "胜场"
    case loss = "负场"
    case breakeven = "平局"

    var id: String { rawValue }

    func matches(_ outcome: SessionOutcome) -> Bool {
        switch self {
        case .all: return true
        case .win: return outcome == .win
        case .loss: return outcome == .loss
        case .breakeven: return outcome == .breakeven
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
