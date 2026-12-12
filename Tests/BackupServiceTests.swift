import Foundation

private var failures: [String] = []

private func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        failures.append(message)
        print("FAIL: \(message)")
    }
}

private func expectEqual<T: Equatable>(_ lhs: T, _ rhs: T, _ message: String) {
    if lhs != rhs {
        failures.append("\(message) (got \(lhs), expected \(rhs))")
        print("FAIL: \(message) — got \(lhs), expected \(rhs)")
    }
}

@main
struct BackupServiceTests {
    static func main() {
        testLocalUserProfileDefaultsAndFormatting()
        testArchiveRoundTripEncodeDecode()
        testUnsupportedSchemaVersionRejected()
        testInvalidJSONRejected()
        testMergePlanDeduplicatesExistingAndArchiveDuplicates()

        if failures.isEmpty {
            print("ALL BACKUP SERVICE TESTS PASSED (5 suites)")
        } else {
            print("FAILED \(failures.count) assertions")
            exit(1)
        }
    }

    private static func testLocalUserProfileDefaultsAndFormatting() {
        let empty = LocalUserProfile()
        expectEqual(empty.displayName, "本机玩家", "empty displayName")
        expectEqual(empty.settlementDisplayName, "我", "empty settlementDisplayName")
        expect(!empty.isConfigured, "empty profile should not be configured")

        let configured = LocalUserProfile(
            nickname: "  老陈  ",
            avatar: "🦈",
            bio: "稳扎稳打",
            favoriteBlinds: "2/5"
        )
        expectEqual(configured.displayName, "老陈", "trimmed displayName")
        expectEqual(configured.settlementDisplayName, "老陈", "trimmed settlementDisplayName")
        expect(configured.isConfigured, "configured profile should be configured")
    }

    private static func testArchiveRoundTripEncodeDecode() {
        let fixedDate = Date(timeIntervalSince1970: 1_765_000_000)
        let sessionID = UUID()
        let settlementID = UUID()
        let player1ID = UUID()
        let player2ID = UUID()

        let archive = AppBackupArchive(
            exportedAt: fixedDate,
            profile: LocalUserProfile(nickname: "老陈", avatar: "🦁", bio: "少上头", favoriteBlinds: "2/4"),
            sessions: [
                BackupSessionDTO(
                    id: sessionID,
                    date: fixedDate,
                    createdAt: fixedDate,
                    blinds: "2/4",
                    durationHours: 4.5,
                    netProfit: 1200,
                    buyIn: 800,
                    cashOut: 2000,
                    location: "家里",
                    notes: "好局"
                )
            ],
            settlements: [
                BackupSettlementDTO(
                    id: settlementID,
                    date: fixedDate,
                    createdAt: fixedDate,
                    location: "朋友家",
                    blinds: "2/4",
                    defaultBuyIn: 400,
                    durationHours: 4,
                    notes: "",
                    syncedSessionID: sessionID,
                    players: [
                        BackupSettlementPlayerDTO(
                            id: player1ID,
                            name: "老陈",
                            buyIn: 400,
                            cashOut: 700,
                            adjustment: -10,
                            isMe: true,
                            orderIndex: 0
                        ),
                        BackupSettlementPlayerDTO(
                            id: player2ID,
                            name: "小王",
                            buyIn: 400,
                            cashOut: 110,
                            adjustment: 0,
                            isMe: false,
                            orderIndex: 1
                        )
                    ]
                )
            ]
        )

        do {
            let encoded = try AppBackupCodec.encode(archive)
            let decoded = try AppBackupCodec.decode(encoded)
            expectEqual(decoded, archive, "round-trip backup archive must match exactly")
        } catch {
            expect(false, "round-trip should not throw: \(error)")
        }
    }

    private static func testUnsupportedSchemaVersionRejected() {
        let futureArchive = AppBackupArchive(
            schemaVersion: AppBackupArchive.currentSchemaVersion + 1,
            profile: LocalUserProfile(),
            sessions: [],
            settlements: []
        )
        do {
            let data = try AppBackupCodec.encode(futureArchive)
            _ = try AppBackupCodec.decode(data)
            expect(false, "future schema version should fail decoding")
        } catch let error as AppBackupError {
            expectEqual(
                error,
                .unsupportedVersion(AppBackupArchive.currentSchemaVersion + 1),
                "should throw unsupportedVersion"
            )
        } catch {
            expect(false, "unexpected error type: \(error)")
        }
    }

    private static func testInvalidJSONRejected() {
        let garbage = Data("{\"hello\":\"world\"}".utf8)
        do {
            _ = try AppBackupCodec.decode(garbage)
            expect(false, "invalid JSON should fail decoding")
        } catch let error as AppBackupError {
            expectEqual(error, .invalidFormat, "should throw invalidFormat")
        } catch {
            expect(false, "unexpected error type: \(error)")
        }
    }

    private static func testMergePlanDeduplicatesExistingAndArchiveDuplicates() {
        let existingSessionID = UUID()
        let newSessionID = UUID()
        let existingSettlementID = UUID()
        let newSettlementID = UUID()
        let now = Date(timeIntervalSince1970: 1_765_000_000)

        let makeSession: (UUID) -> BackupSessionDTO = { id in
            BackupSessionDTO(
                id: id,
                date: now,
                createdAt: now,
                blinds: "2/4",
                durationHours: 4,
                netProfit: 200,
                buyIn: nil,
                cashOut: nil,
                location: "测试",
                notes: ""
            )
        }
        let makeSettlement: (UUID) -> BackupSettlementDTO = { id in
            BackupSettlementDTO(
                id: id,
                date: now,
                createdAt: now,
                location: "测试",
                blinds: "2/4",
                defaultBuyIn: 400,
                durationHours: 4,
                notes: "",
                syncedSessionID: nil,
                players: []
            )
        }

        let archive = AppBackupArchive(
            exportedAt: now,
            profile: LocalUserProfile(),
            sessions: [
                makeSession(existingSessionID),
                makeSession(newSessionID),
                makeSession(newSessionID) // duplicate inside archive
            ],
            settlements: [
                makeSettlement(existingSettlementID),
                makeSettlement(newSettlementID)
            ]
        )

        let plan = AppBackupCodec.planMerge(
            existingSessionIDs: [existingSessionID],
            existingSettlementIDs: [existingSettlementID],
            archive: archive
        )

        expectEqual(plan.sessionsToInsert.map(\.id), [newSessionID], "only unique new session inserted")
        expectEqual(plan.skippedSessionCount, 2, "existing + archive duplicate sessions skipped")
        expectEqual(plan.settlementsToInsert.map(\.id), [newSettlementID], "only new settlement inserted")
        expectEqual(plan.skippedSettlementCount, 1, "existing settlement skipped")
    }
}
