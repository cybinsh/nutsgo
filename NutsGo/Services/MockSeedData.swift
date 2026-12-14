import Foundation
import SwiftData

/// Built-in demo / mock dataset used when the local store is empty in DEBUG builds
/// (and for SwiftUI previews):
/// - 3 weekly personal sessions (both wins & losses, each within ±1000)
/// - 1 balanced 6-player multiplayer game (codenames, each net within ±1000)
@MainActor
enum MockSeedData {
    static func seedIfEmpty(into context: ModelContext, isDecoyMode: Bool) {
        guard !isDecoyMode else { return }

        let sessionCount = (try? context.fetchCount(FetchDescriptor<GameSession>())) ?? 0
        let settlementCount = (try? context.fetchCount(FetchDescriptor<GameSettlement>())) ?? 0
        guard sessionCount == 0 && settlementCount == 0 else { return }

        insertMockData(into: context)
    }

    static func insertMockData(into context: ModelContext, referenceDate: Date = Date()) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: referenceDate)
        let oneWeekAgo = calendar.date(byAdding: .day, value: -7, to: today) ?? today
        let twoWeeksAgo = calendar.date(byAdding: .day, value: -14, to: today) ?? today

        let latestGameEnd = referenceDate
        let latestGameStart = referenceDate.addingTimeInterval(-4.0 * 3600)
        let isZh = L10n.isChinese
        let loc1 = isZh ? "望京老地方" : "Home Table"
        let loc2 = isZh ? "三里屯好友局" : "Friday Club"

        // 1. Personal Sessions (3 weekly sessions, wins & losses within ±1000)
        let sessionWeek1 = GameSession(
            date: twoWeeksAgo,
            createdAt: twoWeeksAgo.addingTimeInterval(20 * 3600),
            durationHours: 3.5,
            netProfit: 660,
            location: loc1,
            notes: isZh ? "翻后控制底池节奏不错，顶两对打满价值" : "Good pot control postflop, extracted full value with top two pair"
        )

        let sessionWeek2 = GameSession(
            date: oneWeekAgo,
            createdAt: oneWeekAgo.addingTimeInterval(20.5 * 3600),
            durationHours: 3.0,
            netProfit: -420,
            location: loc2,
            notes: isZh ? "两次顶对撞暗三，河牌应该更果断弃牌" : "Top pair ran into sets twice, should fold faster on river"
        )

        let sessionWeek3 = GameSession(
            date: today,
            createdAt: latestGameStart,
            durationHours: 4.0,
            netProfit: 520,
            location: loc1,
            notes: isZh ? "全员结算同步（6人局）" : "Synced from 6-player table summary"
        )

        context.insert(sessionWeek1)
        context.insert(sessionWeek2)
        context.insert(sessionWeek3)

        // 2. Multiplayer Settlement (6-player balanced table, codenames, each net within ±1000)
        // Per hand = 200; Total buy-in = 3000; Total cash-out = 3000; Zero-sum net = 0
        let settlement = GameSettlement(
            date: today,
            createdAt: latestGameStart,
            location: loc1,
            defaultBuyIn: 200,
            durationHours: 4.0,
            endedAt: latestGameEnd,
            notes: isZh ? "周末常规 6 人局" : "Weekend 6-Max session",
            syncedSessionID: sessionWeek3.id
        )
        context.insert(settlement)

        let mockPlayers: [(name: String, buyIn: Double, cashOut: Double, isMe: Bool)] = [
            (isZh ? "我" : "Me", 400, 920, true),
            (isZh ? "老K" : "Alex", 400, 1180, false),
            (isZh ? "阿飞" : "Sam", 200, 360, false),
            (isZh ? "大白" : "Max", 400, 240, false),
            (isZh ? "小七" : "Leo", 600, 120, false),
            (isZh ? "九叔" : "Chris", 1000, 180, false)
        ]

        for (index, item) in mockPlayers.enumerated() {
            let player = SettlementPlayer(
                name: item.name,
                buyIn: item.buyIn,
                cashOut: item.cashOut,
                adjustment: 0,
                isMe: item.isMe,
                orderIndex: index
            )
            player.settlement = settlement
            settlement.players.append(player)
            context.insert(player)
        }

        try? context.save()
    }
}
