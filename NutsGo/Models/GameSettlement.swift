import Foundation
import SwiftData

@Model
final class GameSettlement {
    var id: UUID
    var date: Date
    var createdAt: Date
    var location: String
    var blinds: String
    var defaultBuyIn: Double
    var durationHours: Double
    var endedAt: Date? = nil
    var notes: String
    var syncedSessionID: UUID?

    @Relationship(deleteRule: .cascade, inverse: \SettlementPlayer.settlement)
    var players: [SettlementPlayer] = []

    init(
        id: UUID = UUID(),
        date: Date = Date(),
        createdAt: Date = Date(),
        location: String = "",
        blinds: String = "",
        defaultBuyIn: Double = 200,
        durationHours: Double = 4,
        endedAt: Date? = nil,
        notes: String = "",
        syncedSessionID: UUID? = nil
    ) {
        self.id = id
        self.date = date
        self.createdAt = createdAt
        self.location = location
        self.blinds = blinds
        self.defaultBuyIn = defaultBuyIn
        self.durationHours = durationHours
        self.endedAt = endedAt
        self.notes = notes
        self.syncedSessionID = syncedSessionID
    }

    var displayTitle: String {
        let trimmed = location.trimmingCharacters(in: .whitespacesAndNewlines)
        let dateText = AppFormatters.fullDate(date)
        return trimmed.isEmpty ? dateText : "\(dateText) · \(trimmed)"
    }

    var sortedPlayers: [SettlementPlayer] {
        players.sorted {
            if $0.orderIndex != $1.orderIndex { return $0.orderIndex < $1.orderIndex }
            return $0.name < $1.name
        }
    }

    var playerRecords: [SettlementPlayerRecord] {
        sortedPlayers.map(\.record)
    }

    func clearAdjustments() {
        for player in players {
            player.adjustment = 0
        }
    }
}

@Model
final class SettlementPlayer {
    var id: UUID
    var name: String
    var buyIn: Double
    var cashOut: Double
    var adjustment: Double
    var isMe: Bool
    var orderIndex: Int
    var settlement: GameSettlement?

    init(
        id: UUID = UUID(),
        name: String,
        buyIn: Double = 0,
        cashOut: Double = 0,
        adjustment: Double = 0,
        isMe: Bool = false,
        orderIndex: Int = 0
    ) {
        self.id = id
        self.name = name
        self.buyIn = buyIn
        self.cashOut = cashOut
        self.adjustment = adjustment
        self.isMe = isMe
        self.orderIndex = orderIndex
    }

    var record: SettlementPlayerRecord {
        SettlementPlayerRecord(
            id: id,
            name: name,
            buyIn: buyIn,
            cashOut: cashOut,
            adjustment: adjustment,
            isMe: isMe,
            orderIndex: orderIndex
        )
    }
}
