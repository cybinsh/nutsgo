import Foundation
import SwiftData

@MainActor
enum SettlementCreationHelper {
    static func suggestedLocations(from settlements: [GameSettlement]) -> [String] {
        var seen: Set<String> = []
        var result: [String] = []
        for table in settlements {
            let trimmed = table.location.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !seen.contains(trimmed) else { continue }
            seen.insert(trimmed)
            result.append(trimmed)
        }
        return result
    }

    static func latestPerHandByLocation(
        from settlements: [GameSettlement],
        excluding excludedID: UUID
    ) -> [String: Double] {
        let ordered = settlements
            .filter { $0.id != excludedID }
            .sorted { lhs, rhs in
                if lhs.date != rhs.date { return lhs.date > rhs.date }
                return lhs.createdAt > rhs.createdAt
            }
        var result: [String: Double] = [:]
        for table in ordered {
            let trimmed = table.location.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, result[trimmed] == nil, table.defaultBuyIn > 0 else { continue }
            result[trimmed] = table.defaultBuyIn
        }
        return result
    }

    static func lastGamePlayerCandidates(from settlements: [GameSettlement]) -> [SelectablePlayerCandidate] {
        guard let latest = settlements.first else { return [] }
        var seen: Set<String> = []
        var result: [SelectablePlayerCandidate] = []
        for player in latest.sortedPlayers {
            let trimmed = player.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !seen.contains(trimmed) else { continue }
            seen.insert(trimmed)
            result.append(SelectablePlayerCandidate(name: trimmed, isMe: player.isMe))
        }
        return result
    }

    static func otherHistoricalPlayerCandidates(from settlements: [GameSettlement]) -> [SelectablePlayerCandidate] {
        let lastNames = Set(lastGamePlayerCandidates(from: settlements).map(\.name))
        var counts: [String: Int] = [:]
        var isMeMap: [String: Bool] = [:]

        for table in settlements.dropFirst() {
            for player in table.sortedPlayers {
                let trimmed = player.name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty, !lastNames.contains(trimmed) else { continue }
                counts[trimmed, default: 0] += 1
                if player.isMe { isMeMap[trimmed] = true }
            }
        }

        return counts.sorted {
            if $0.value != $1.value { return $0.value > $1.value }
            return $0.key < $1.key
        }.map { name, _ in
            SelectablePlayerCandidate(name: name, isMe: isMeMap[name] ?? false)
        }
    }

    static func saveAndPersist(
        _ settlement: GameSettlement,
        context: ModelContext,
        isDecoyMode: Bool
    ) {
        try? context.save()
        guard !isDecoyMode else { return }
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
        Task.detached(priority: .utility) {
            _ = try? SettlementDiskStore.save(snapshot: snapshot)
        }
    }

    @discardableResult
    static func createSettlement(
        date: Date,
        location: String,
        blinds: String = "",
        defaultBuyIn: Double,
        durationHours: Double,
        initialPlayers: [SelectablePlayerCandidate],
        context: ModelContext,
        isDecoyMode: Bool,
        persistToDisk: Bool = true
    ) -> GameSettlement {
        let newTable = GameSettlement(
            date: date,
            createdAt: Date(),
            location: location,
            blinds: blinds,
            defaultBuyIn: defaultBuyIn,
            durationHours: durationHours
        )
        context.insert(newTable)

        var hasAssignedMe = false
        for (index, candidate) in initialPlayers.enumerated() {
            let markAsMe = candidate.isMe && !hasAssignedMe
            if markAsMe { hasAssignedMe = true }

            let player = SettlementPlayer(
                name: candidate.name,
                buyIn: defaultBuyIn,
                cashOut: defaultBuyIn,
                adjustment: 0,
                isMe: markAsMe,
                orderIndex: index
            )
            player.settlement = newTable
            newTable.players.append(player)
            context.insert(player)
        }

        if persistToDisk {
            saveAndPersist(newTable, context: context, isDecoyMode: isDecoyMode)
        } else {
            try? context.save()
        }
        return newTable
    }

    @discardableResult
    static func createQuickSettlement(
        preferences: AppPreferences,
        context: ModelContext,
        isDecoyMode: Bool
    ) -> GameSettlement {
        let meName = isDecoyMode ? L10n.tr("common.me", fallback: "我") : preferences.userProfile.settlementDisplayName
        let initialPlayers = [SelectablePlayerCandidate(name: meName, isMe: true)]

        return createSettlement(
            date: Date(),
            location: "",
            blinds: "",
            defaultBuyIn: 200,
            durationHours: preferences.defaultDurationHours,
            initialPlayers: initialPlayers,
            context: context,
            isDecoyMode: isDecoyMode,
            persistToDisk: false
        )
    }

    static func deleteSettlement(
        _ settlement: GameSettlement,
        context: ModelContext,
        isDecoyMode: Bool
    ) {
        let deletedID = settlement.id
        let players = settlement.players
        settlement.players.removeAll()
        for player in players {
            player.settlement = nil
            context.delete(player)
        }
        context.delete(settlement)
        try? context.save()
        if !isDecoyMode {
            Task.detached(priority: .utility) {
                SettlementDiskStore.delete(id: deletedID)
            }
        }
    }
}
