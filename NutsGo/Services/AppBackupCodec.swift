import Foundation

// MARK: - Versioned Backup Archive Schema

struct BackupSessionDTO: Codable, Equatable, Identifiable, Sendable {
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
}

struct BackupSettlementPlayerDTO: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    let name: String
    let buyIn: Double
    let cashOut: Double
    let adjustment: Double
    let isMe: Bool
    let orderIndex: Int
}

struct BackupSettlementDTO: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    let date: Date
    let createdAt: Date
    let location: String
    let blinds: String
    let defaultBuyIn: Double
    let durationHours: Double
    let endedAt: Date?
    let notes: String
    let syncedSessionID: UUID?
    let players: [BackupSettlementPlayerDTO]

    init(
        id: UUID,
        date: Date,
        createdAt: Date,
        location: String,
        blinds: String,
        defaultBuyIn: Double,
        durationHours: Double,
        endedAt: Date? = nil,
        notes: String,
        syncedSessionID: UUID?,
        players: [BackupSettlementPlayerDTO]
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
        self.players = players
    }
}

struct AppBackupArchive: Codable, Equatable, Sendable {
    static let currentSchemaVersion = 1

    let schemaVersion: Int
    let appName: String
    let exportedAt: Date
    let profile: LocalUserProfile
    let sessions: [BackupSessionDTO]
    let settlements: [BackupSettlementDTO]

    nonisolated static var defaultAppDisplayName: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String) ?? "NutsGo"
    }

    init(
        schemaVersion: Int = AppBackupArchive.currentSchemaVersion,
        appName: String = AppBackupArchive.defaultAppDisplayName,
        exportedAt: Date = Date(),
        profile: LocalUserProfile,
        sessions: [BackupSessionDTO],
        settlements: [BackupSettlementDTO]
    ) {
        self.schemaVersion = schemaVersion
        self.appName = appName
        self.exportedAt = exportedAt
        self.profile = profile
        self.sessions = sessions
        self.settlements = settlements
    }
}

enum BackupRestoreMode: Sendable {
    case merge
    case replace
}

struct BackupMergePlan: Equatable, Sendable {
    let sessionsToInsert: [BackupSessionDTO]
    let settlementsToInsert: [BackupSettlementDTO]
    let skippedSessionCount: Int
    let skippedSettlementCount: Int
}

struct BackupRestoreSummary: Equatable, Sendable {
    let mode: BackupRestoreMode
    let importedSessions: Int
    let importedSettlements: Int
    let skippedSessions: Int
    let skippedSettlements: Int
    let restoredProfile: Bool

    var message: String {
        switch mode {
        case .merge:
            let skippedTotal = skippedSessions + skippedSettlements
            if importedSessions == 0 && importedSettlements == 0 && !restoredProfile {
                return L10n.tr("backup.restore.merge_none", fallback: "备份中的数据本机均已存在，未新增重复记录。")
            }
            if skippedTotal > 0 {
                return L10n.fmt(
                    "backup.restore.merge_skipped",
                    fallback: "合并完成：新增 %lld 场个人战绩、%lld 局多人对局（跳过 %lld 条已存在记录）。",
                    importedSessions, importedSettlements, skippedTotal
                )
            }
            return L10n.fmt(
                "backup.restore.merge_done",
                fallback: "合并完成：新增 %lld 场个人战绩、%lld 局多人对局。",
                importedSessions, importedSettlements
            )
        case .replace:
            return L10n.fmt(
                "backup.restore.replace_done",
                fallback: "已完整恢复 %lld 场个人战绩与 %lld 局多人对局。",
                importedSessions, importedSettlements
            )
        }
    }
}

enum AppBackupError: Error, LocalizedError, Equatable, Sendable {
    case unsupportedVersion(Int)
    case invalidFormat

    var errorDescription: String? {
        switch self {
        case .unsupportedVersion(let version):
            return L10n.fmt(
                "backup.error.unsupported_version",
                fallback: "备份文件版本（v%lld）高于当前 App 支持的版本，请更新 App 后再导入。",
                version
            )
        case .invalidFormat:
            return L10n.fmt(
                "backup.error.invalid_format",
                fallback: "文件不是有效的 %@ JSON 备份文件，请检查后重试。",
                AppBackupArchive.defaultAppDisplayName
            )
        }
    }
}

// MARK: - Pure Encoding / Decoding / Merge Planning

enum AppBackupCodec {
    nonisolated static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    nonisolated static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    nonisolated static func encode(_ archive: AppBackupArchive) throws -> Data {
        try makeEncoder().encode(archive)
    }

    nonisolated static func decode(_ data: Data) throws -> AppBackupArchive {
        guard let archive = try? makeDecoder().decode(AppBackupArchive.self, from: data) else {
            throw AppBackupError.invalidFormat
        }
        guard archive.schemaVersion >= 1,
              archive.schemaVersion <= AppBackupArchive.currentSchemaVersion else {
            throw AppBackupError.unsupportedVersion(archive.schemaVersion)
        }
        return archive
    }

    nonisolated static func planMerge(
        existingSessionIDs: Set<UUID>,
        existingSettlementIDs: Set<UUID>,
        archive: AppBackupArchive
    ) -> BackupMergePlan {
        var seenSessions = existingSessionIDs
        var sessionsToInsert: [BackupSessionDTO] = []
        var skippedSessions = 0

        for item in archive.sessions {
            if seenSessions.insert(item.id).inserted {
                sessionsToInsert.append(item)
            } else {
                skippedSessions += 1
            }
        }

        var seenSettlements = existingSettlementIDs
        var settlementsToInsert: [BackupSettlementDTO] = []
        var skippedSettlements = 0

        for item in archive.settlements {
            if seenSettlements.insert(item.id).inserted {
                settlementsToInsert.append(item)
            } else {
                skippedSettlements += 1
            }
        }

        return BackupMergePlan(
            sessionsToInsert: sessionsToInsert,
            settlementsToInsert: settlementsToInsert,
            skippedSessionCount: skippedSessions,
            skippedSettlementCount: skippedSettlements
        )
    }

    nonisolated static func writeTemporaryBackup(
        _ archive: AppBackupArchive,
        dateStamp: String
    ) throws -> URL {
        let data = try encode(archive)
        let fileName = L10n.fmt(
            "backup.file_name",
            fallback: "%@全量备份-%@.json",
            AppBackupArchive.defaultAppDisplayName,
            dateStamp
        )
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(fileName)
        try data.write(to: url, options: .atomic)
        return url
    }
}
