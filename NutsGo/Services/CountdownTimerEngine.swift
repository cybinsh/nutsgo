import Foundation

nonisolated enum CountdownMode: String, CaseIterable, Identifiable, Sendable {
    case shotClock = "shot_clock"
    case roundTimer = "round_timer"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .shotClock: return L10n.tr("timer.mode.shot_clock", fallback: "行动计时")
        case .roundTimer: return L10n.tr("timer.mode.round_timer", fallback: "回合倒计时")
        }
    }

    var presetsSeconds: [Int] {
        switch self {
        case .shotClock: return [15, 30, 60, 90]
        case .roundTimer: return [15 * 60, 20 * 60, 30 * 60, 45 * 60]
        }
    }

    var defaultSeconds: Int {
        switch self {
        case .shotClock: return 30
        case .roundTimer: return 20 * 60
        }
    }

    var extendSeconds: Int {
        switch self {
        case .shotClock: return 30
        case .roundTimer: return 5 * 60
        }
    }

    var extendLabel: String {
        switch self {
        case .shotClock: return L10n.tr("timer.extend.30s", fallback: "+30s 延时")
        case .roundTimer: return L10n.tr("timer.extend.5m", fallback: "+5m 延时")
        }
    }

    var adjustStepSeconds: Int {
        switch self {
        case .shotClock: return 5
        case .roundTimer: return 5 * 60
        }
    }

    var minSeconds: Int {
        switch self {
        case .shotClock: return 5
        case .roundTimer: return 5 * 60
        }
    }

    var maxSeconds: Int {
        switch self {
        case .shotClock: return 5 * 60
        case .roundTimer: return 180 * 60
        }
    }
}

nonisolated enum CountdownUrgency: Equatable, Sendable {
    case normal
    case warning
    case critical
    case expired
}

nonisolated enum CountdownTimerEngine {
    static func clampedDuration(_ seconds: Int, for mode: CountdownMode) -> Int {
        min(max(seconds, mode.minSeconds), mode.maxSeconds)
    }

    static func remainingSeconds(until endDate: Date, now: Date) -> TimeInterval {
        max(0, endDate.timeIntervalSince(now))
    }

    static func progress(remaining: TimeInterval, total: TimeInterval) -> Double {
        guard total > 0 else { return 0 }
        return min(max(remaining / total, 0), 1)
    }

    static func urgency(remaining: TimeInterval, total: TimeInterval) -> CountdownUrgency {
        if remaining <= 0.001 {
            return .expired
        }
        if remaining <= 5.0 {
            return .critical
        }
        if remaining <= 10.0 || (total > 0 && remaining / total <= 0.25) {
            return .warning
        }
        return .normal
    }

    /// Formats remaining seconds into `MM:SS` (or `HH:MM:SS` when >= 1 hour).
    /// Rounds upward to the next whole second while `> 0` so `00:00` only displays when expired.
    static func formattedClock(remaining: TimeInterval) -> String {
        let whole = Int(ceil(max(0, remaining)))
        let hours = whole / 3600
        let minutes = (whole % 3600) / 60
        let seconds = whole % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }

    static func presetLabel(seconds: Int) -> String {
        if seconds >= 60 && seconds % 60 == 0 {
            return "\(seconds / 60)m"
        }
        return "\(seconds)s"
    }
}
