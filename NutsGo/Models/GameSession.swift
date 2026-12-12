import Foundation
import SwiftData

@Model
final class GameSession {
    var id: UUID
    var date: Date
    var createdAt: Date
    var blinds: String
    var durationHours: Double
    var netProfit: Double
    var buyIn: Double?
    var cashOut: Double?
    var location: String
    var notes: String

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

    convenience init(record: SessionRecord) {
        self.init(
            id: record.id,
            date: record.date,
            createdAt: record.createdAt,
            blinds: record.blinds,
            durationHours: record.durationHours,
            netProfit: record.netProfit,
            buyIn: record.buyIn,
            cashOut: record.cashOut,
            location: record.location,
            notes: record.notes
        )
    }

    var record: SessionRecord {
        SessionRecord(
            id: id,
            date: date,
            createdAt: createdAt,
            blinds: blinds,
            durationHours: durationHours,
            netProfit: netProfit,
            buyIn: buyIn,
            cashOut: cashOut,
            location: location,
            notes: notes
        )
    }
}
