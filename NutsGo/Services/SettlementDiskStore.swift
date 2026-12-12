import Foundation

struct SettlementTransferDTO: Codable, Sendable, Equatable {
    let from: String
    let to: String
    let amount: Double
}

struct SettlementPlayerDiskDTO: Codable, Sendable, Equatable {
    let id: UUID
    let name: String
    let buyIn: Double
    let cashOut: Double
    let rawNet: Double
    let adjustment: Double
    let finalNet: Double
    let isMe: Bool
    let orderIndex: Int

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case buyIn = "buy_in"
        case cashOut = "cash_out"
        case rawNet = "raw_net"
        case adjustment
        case finalNet = "final_net"
        case isMe = "is_me"
        case orderIndex = "order_index"
    }
}

struct SettlementSummaryDiskDTO: Codable, Sendable, Equatable {
    let playerCount: Int
    let totalBuyIn: Double
    let totalCashOut: Double
    let rawCashBalance: Double
    let finalNetSum: Double
    let isSettled: Bool
    let hasAdjustments: Bool

    enum CodingKeys: String, CodingKey {
        case playerCount = "player_count"
        case totalBuyIn = "total_buy_in"
        case totalCashOut = "total_cash_out"
        case rawCashBalance = "raw_cash_balance"
        case finalNetSum = "final_net_sum"
        case isSettled = "is_settled"
        case hasAdjustments = "has_adjustments"
    }
}

struct SettlementSnapshotDTO: Codable, Sendable, Equatable {
    let schemaVersion: Int
    let id: UUID
    let date: String
    let updatedAt: String
    let location: String
    let blinds: String
    let defaultBuyIn: Double
    let durationHours: Double
    let syncedSessionID: UUID?
    let summary: SettlementSummaryDiskDTO
    let players: [SettlementPlayerDiskDTO]
    let transfers: [SettlementTransferDTO]

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case id
        case date
        case updatedAt = "updated_at"
        case location
        case blinds
        case defaultBuyIn = "default_buy_in"
        case durationHours = "duration_hours"
        case syncedSessionID = "synced_session_id"
        case summary
        case players
        case transfers
    }
}

enum SettlementDiskStore {
    static var defaultDirectoryURL: URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return documents.appendingPathComponent("Settlements", isDirectory: true)
    }

    static func buildSnapshot(
        id: UUID,
        date: Date,
        location: String,
        blinds: String,
        defaultBuyIn: Double,
        durationHours: Double,
        syncedSessionID: UUID?,
        players: [SettlementPlayerRecord]
    ) -> SettlementSnapshotDTO {
        let summary = SettlementEngine.summary(for: players)
        let transfers = summary.isSettled ? SettlementEngine.computeTransfers(for: players) : []

        let isoFormatter = ISO8601DateFormatter()
        let summaryDTO = SettlementSummaryDiskDTO(
            playerCount: summary.playerCount,
            totalBuyIn: summary.totalBuyIn,
            totalCashOut: summary.totalCashOut,
            rawCashBalance: summary.rawCashBalance,
            finalNetSum: summary.finalNetSum,
            isSettled: summary.isSettled,
            hasAdjustments: summary.hasAdjustments
        )

        let playerDTOs = players.map { p in
            SettlementPlayerDiskDTO(
                id: p.id,
                name: p.name,
                buyIn: p.buyIn,
                cashOut: p.cashOut,
                rawNet: p.rawNet,
                adjustment: p.adjustment,
                finalNet: p.finalNet,
                isMe: p.isMe,
                orderIndex: p.orderIndex
            )
        }

        let transferDTOs = transfers.map { t in
            SettlementTransferDTO(from: t.fromName, to: t.toName, amount: t.amount)
        }

        return SettlementSnapshotDTO(
            schemaVersion: 1,
            id: id,
            date: AppFormatters.fullDate(date),
            updatedAt: isoFormatter.string(from: Date()),
            location: location,
            blinds: blinds,
            defaultBuyIn: defaultBuyIn,
            durationHours: durationHours,
            syncedSessionID: syncedSessionID,
            summary: summaryDTO,
            players: playerDTOs,
            transfers: transferDTOs
        )
    }

    static func fileURL(for id: UUID, in directory: URL = defaultDirectoryURL) -> URL {
        directory.appendingPathComponent("settlement-\(id.uuidString).json")
    }

    @discardableResult
    static func save(
        snapshot: SettlementSnapshotDTO,
        in directory: URL = defaultDirectoryURL
    ) throws -> URL {
        let fm = FileManager.default
        if !fm.fileExists(atPath: directory.path) {
            try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(snapshot)
        let url = fileURL(for: snapshot.id, in: directory)
        try data.write(to: url, options: .atomic)
        return url
    }

    static func load(
        id: UUID,
        in directory: URL = defaultDirectoryURL
    ) throws -> SettlementSnapshotDTO {
        let url = fileURL(for: id, in: directory)
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(SettlementSnapshotDTO.self, from: data)
    }

    static func loadAll(in directory: URL = defaultDirectoryURL) -> [SettlementSnapshotDTO] {
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        let decoder = JSONDecoder()
        return urls
            .filter { $0.pathExtension == "json" }
            .compactMap { url in
                guard let data = try? Data(contentsOf: url) else { return nil }
                return try? decoder.decode(SettlementSnapshotDTO.self, from: data)
            }
            .sorted { $0.date > $1.date }
    }

    static func delete(id: UUID, in directory: URL = defaultDirectoryURL) {
        let url = fileURL(for: id, in: directory)
        try? FileManager.default.removeItem(at: url)
    }

    static func deleteAll(in directory: URL = defaultDirectoryURL) {
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return
        }
        for url in urls where url.pathExtension == "json" {
            try? fm.removeItem(at: url)
        }
    }
}
