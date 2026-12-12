import Foundation
import SwiftData

@MainActor
enum AppBackupService {
    static func buildArchive(
        profile: LocalUserProfile,
        sessions: [GameSession],
        settlements: [GameSettlement]
    ) -> AppBackupArchive {
        let sessionDTOs = sessions.map { s in
            BackupSessionDTO(
                id: s.id,
                date: s.date,
                createdAt: s.createdAt,
                blinds: s.blinds,
                durationHours: s.durationHours,
                netProfit: s.netProfit,
                buyIn: s.buyIn,
                cashOut: s.cashOut,
                location: s.location,
                notes: s.notes
            )
        }

        let settlementDTOs = settlements.map { table in
            BackupSettlementDTO(
                id: table.id,
                date: table.date,
                createdAt: table.createdAt,
                location: table.location,
                blinds: table.blinds,
                defaultBuyIn: table.defaultBuyIn,
                durationHours: table.durationHours,
                endedAt: table.endedAt,
                notes: table.notes,
                syncedSessionID: table.syncedSessionID,
                players: table.sortedPlayers.map { p in
                    BackupSettlementPlayerDTO(
                        id: p.id,
                        name: p.name,
                        buyIn: p.buyIn,
                        cashOut: p.cashOut,
                        adjustment: p.adjustment,
                        isMe: p.isMe,
                        orderIndex: p.orderIndex
                    )
                }
            )
        }

        return AppBackupArchive(
            exportedAt: Date(),
            profile: profile,
            sessions: sessionDTOs,
            settlements: settlementDTOs
        )
    }

    static func writeTemporaryBackup(
        profile: LocalUserProfile,
        sessions: [GameSession],
        settlements: [GameSettlement]
    ) throws -> URL {
        let archive = buildArchive(profile: profile, sessions: sessions, settlements: settlements)
        let stamp = AppFormatters.fileDateStamp(Date())
        return try AppBackupCodec.writeTemporaryBackup(archive, dateStamp: stamp)
    }

    static func restore(
        archive: AppBackupArchive,
        mode: BackupRestoreMode,
        context: ModelContext,
        preferences: AppPreferences,
        isDecoyMode: Bool
    ) throws -> BackupRestoreSummary {
        switch mode {
        case .merge:
            let existingSessions = try context.fetch(FetchDescriptor<GameSession>())
            let existingSettlements = try context.fetch(FetchDescriptor<GameSettlement>())
            let plan = AppBackupCodec.planMerge(
                existingSessionIDs: Set(existingSessions.map(\.id)),
                existingSettlementIDs: Set(existingSettlements.map(\.id)),
                archive: archive
            )

            for dto in plan.sessionsToInsert {
                context.insert(makeSession(from: dto))
            }

            var insertedSettlements: [GameSettlement] = []
            for dto in plan.settlementsToInsert {
                let table = insertSettlement(from: dto, into: context)
                insertedSettlements.append(table)
            }

            try context.save()

            if !isDecoyMode {
                for table in insertedSettlements {
                    persistDiskSnapshot(table)
                }
            }

            var restoredProfile = false
            if !isDecoyMode && !preferences.userProfile.isConfigured && archive.profile.isConfigured {
                preferences.userProfile = archive.profile
                restoredProfile = true
            }

            return BackupRestoreSummary(
                mode: .merge,
                importedSessions: plan.sessionsToInsert.count,
                importedSettlements: plan.settlementsToInsert.count,
                skippedSessions: plan.skippedSessionCount,
                skippedSettlements: plan.skippedSettlementCount,
                restoredProfile: restoredProfile
            )

        case .replace:
            let existingSettlements = try context.fetch(FetchDescriptor<GameSettlement>())
            let oldSettlementIDs = existingSettlements.map(\.id)

            try deleteAllStoredRecords(in: context)

            for dto in archive.sessions {
                context.insert(makeSession(from: dto))
            }

            var insertedSettlements: [GameSettlement] = []
            for dto in archive.settlements {
                let table = insertSettlement(from: dto, into: context)
                insertedSettlements.append(table)
            }

            try context.save()

            if !isDecoyMode {
                let newIDs = Set(insertedSettlements.map(\.id))
                for oldID in oldSettlementIDs where !newIDs.contains(oldID) {
                    SettlementDiskStore.delete(id: oldID)
                }
                for table in insertedSettlements {
                    persistDiskSnapshot(table)
                }
                preferences.userProfile = archive.profile
            }

            return BackupRestoreSummary(
                mode: .replace,
                importedSessions: archive.sessions.count,
                importedSettlements: archive.settlements.count,
                skippedSessions: 0,
                skippedSettlements: 0,
                restoredProfile: !isDecoyMode
            )
        }
    }

    static func clearAllData(
        context: ModelContext,
        preferences: AppPreferences,
        isDecoyMode: Bool
    ) throws {
        try deleteAllStoredRecords(in: context)

        if !isDecoyMode {
            SettlementDiskStore.deleteAll()
            preferences.userProfile = LocalUserProfile()
        }
    }

    /// Deletes all SwiftData objects individually instead of using batch `context.delete(model:)`,
    /// avoiding Core Data's `OTO nullify` batch-delete failure on models with inverse relationships.
    private static func deleteAllStoredRecords(in context: ModelContext) throws {
        let existingSessions = try context.fetch(FetchDescriptor<GameSession>())
        for session in existingSessions {
            context.delete(session)
        }

        let existingSettlements = try context.fetch(FetchDescriptor<GameSettlement>())
        for settlement in existingSettlements {
            let players = settlement.players
            settlement.players.removeAll()
            for player in players {
                player.settlement = nil
                context.delete(player)
            }
            context.delete(settlement)
        }

        let orphanedPlayers = try context.fetch(FetchDescriptor<SettlementPlayer>())
        for player in orphanedPlayers {
            player.settlement = nil
            context.delete(player)
        }

        try context.save()
    }

    private static func makeSession(from dto: BackupSessionDTO) -> GameSession {
        GameSession(
            id: dto.id,
            date: dto.date,
            createdAt: dto.createdAt,
            blinds: dto.blinds,
            durationHours: dto.durationHours,
            netProfit: dto.netProfit,
            buyIn: dto.buyIn,
            cashOut: dto.cashOut,
            location: dto.location,
            notes: dto.notes
        )
    }

    private static func insertSettlement(
        from dto: BackupSettlementDTO,
        into context: ModelContext
    ) -> GameSettlement {
        let table = GameSettlement(
            id: dto.id,
            date: dto.date,
            createdAt: dto.createdAt,
            location: dto.location,
            blinds: dto.blinds,
            defaultBuyIn: dto.defaultBuyIn,
            durationHours: dto.durationHours,
            endedAt: dto.endedAt,
            notes: dto.notes,
            syncedSessionID: dto.syncedSessionID
        )
        context.insert(table)

        for playerDTO in dto.players {
            let player = SettlementPlayer(
                id: playerDTO.id,
                name: playerDTO.name,
                buyIn: playerDTO.buyIn,
                cashOut: playerDTO.cashOut,
                adjustment: playerDTO.adjustment,
                isMe: playerDTO.isMe,
                orderIndex: playerDTO.orderIndex
            )
            player.settlement = table
            table.players.append(player)
            context.insert(player)
        }

        return table
    }

    private static func persistDiskSnapshot(_ settlement: GameSettlement) {
        let snapshot = SettlementDiskStore.buildSnapshot(
            id: settlement.id,
            date: settlement.date,
            location: settlement.location,
            blinds: settlement.blinds,
            defaultBuyIn: settlement.defaultBuyIn,
            durationHours: settlement.durationHours,
            syncedSessionID: settlement.syncedSessionID,
            players: settlement.playerRecords
        )
        _ = try? SettlementDiskStore.save(snapshot: snapshot)
    }
}
