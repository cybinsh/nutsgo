import Foundation

func assertEqual<T: Equatable>(
    _ actual: T,
    _ expected: T,
    _ message: String = "",
    file: String = #file,
    line: Int = #line
) {
    if actual != expected {
        fputs("FAIL [\(file):\(line)] \(message) — expected \(expected), got \(actual)\n", stderr)
        exit(1)
    }
}

func assertApprox(
    _ actual: Double,
    _ expected: Double,
    tolerance: Double = 0.001,
    _ message: String = "",
    file: String = #file,
    line: Int = #line
) {
    if abs(actual - expected) > tolerance {
        fputs("FAIL [\(file):\(line)] \(message) — expected \(expected)±\(tolerance), got \(actual)\n", stderr)
        exit(1)
    }
}

func testShortageProportionalSplit() {
    let a = SettlementPlayerRecord(name: "A", buyIn: 1000, cashOut: 2000, orderIndex: 0)
    let b = SettlementPlayerRecord(name: "B", buyIn: 1000, cashOut: 1200, orderIndex: 1)
    let c = SettlementPlayerRecord(name: "C", buyIn: 1000, cashOut: 0, orderIndex: 2)
    let players = [a, b, c]

    let summary = SettlementEngine.summary(for: players)
    assertEqual(summary.discrepancyState, .shortage(amount: 200), "Detect 200 shortage")
    assertEqual(summary.isSettled, false, "Unbalanced before adjustment")

    guard case .success(let proposal) = SettlementEngine.proposeProportionalBalance(for: players) else {
        fputs("FAIL: Expected successful shortage proposal\n", stderr)
        exit(1)
    }

    assertEqual(proposal.allocations.count, 2, "Only 2 winners share the shortage")
    assertApprox(proposal.totalFinalNetAfter, 0, "Zero-sum after balancing")

    let map = proposal.adjustmentByPlayerID
    assertEqual(map[a.id], -167, "A shares -167")
    assertEqual(map[b.id], -33, "B shares -33")
    assertEqual(map[c.id], nil, "Loser C untouched")

    let settledPlayers = players.map { p in
        SettlementPlayerRecord(
            id: p.id,
            name: p.name,
            buyIn: p.buyIn,
            cashOut: p.cashOut,
            adjustment: map[p.id] ?? 0,
            isMe: p.isMe,
            orderIndex: p.orderIndex
        )
    }
    let settledSummary = SettlementEngine.summary(for: settledPlayers)
    assertEqual(settledSummary.isSettled, true, "Settled after applying adjustments")
    assertApprox(settledSummary.finalNetSum, 0, "Final sum strictly zero")

    let transfers = SettlementEngine.computeTransfers(for: settledPlayers)
    assertEqual(transfers.count, 2, "2 transfers needed from C to A and B")
    assertEqual(transfers[0].fromName, "C", "C pays A")
    assertEqual(transfers[0].toName, "A", "A receives")
    assertApprox(transfers[0].amount, 833, "A gets 833")
    assertEqual(transfers[1].fromName, "C", "C pays B")
    assertEqual(transfers[1].toName, "B", "B receives")
    assertApprox(transfers[1].amount, 167, "B gets 167")
}

func testSurplusProportionalSplit() {
    let a = SettlementPlayerRecord(name: "A", buyIn: 1000, cashOut: 1800, orderIndex: 0)
    let b = SettlementPlayerRecord(name: "B", buyIn: 1000, cashOut: 600, orderIndex: 1)
    let c = SettlementPlayerRecord(name: "C", buyIn: 1000, cashOut: 400, orderIndex: 2)
    let players = [a, b, c]

    let summary = SettlementEngine.summary(for: players)
    assertEqual(summary.discrepancyState, .surplus(amount: 200), "Detect 200 surplus")

    guard case .success(let proposal) = SettlementEngine.proposeProportionalBalance(for: players) else {
        fputs("FAIL: Expected successful surplus proposal\n", stderr)
        exit(1)
    }

    assertEqual(proposal.allocations.count, 2, "Only 2 losers receive surplus")
    assertApprox(proposal.totalFinalNetAfter, 0, "Zero-sum after balancing")

    let map = proposal.adjustmentByPlayerID
    assertEqual(map[a.id], nil, "Winner A untouched")
    assertEqual(map[b.id], 80, "B gets +80")
    assertEqual(map[c.id], 120, "C gets +120")
}

func testThreeWayTieRemainder() {
    let p1 = SettlementPlayerRecord(name: "P1", buyIn: 500, cashOut: 1000, orderIndex: 0)
    let p2 = SettlementPlayerRecord(name: "P2", buyIn: 500, cashOut: 1000, orderIndex: 1)
    let p3 = SettlementPlayerRecord(name: "P3", buyIn: 500, cashOut: 1000, orderIndex: 2)
    let p4 = SettlementPlayerRecord(name: "P4", buyIn: 1400, cashOut: 0, orderIndex: 3)

    guard case .success(let proposal) = SettlementEngine.proposeProportionalBalance(for: [p1, p2, p3, p4]) else {
        fputs("FAIL: Expected 3-way tie success\n", stderr)
        exit(1)
    }

    let map = proposal.adjustmentByPlayerID
    assertEqual(map[p1.id], -34, "Deterministic tie-break first winner -34")
    assertEqual(map[p2.id], -33, "Second winner -33")
    assertEqual(map[p3.id], -33, "Third winner -33")
    assertApprox(proposal.totalFinalNetAfter, 0, "Exact zero-sum")
}

func testDefaultBalancedNewPlayersAndDiskStore() {
    // New / copied players default to buyIn == cashOut (500 == 500) -> balanced immediately
    let players = [
        SettlementPlayerRecord(name: "A", buyIn: 500, cashOut: 500, isMe: true, orderIndex: 0),
        SettlementPlayerRecord(name: "B", buyIn: 500, cashOut: 500, orderIndex: 1),
        SettlementPlayerRecord(name: "C", buyIn: 500, cashOut: 500, orderIndex: 2)
    ]
    let summary = SettlementEngine.summary(for: players)
    assertEqual(summary.isSettled, true, "Newly added default players are balanced")
    assertApprox(summary.totalBuyIn, 1500, "Total buyIn = 1500")
    assertApprox(summary.totalCashOut, 1500, "Total cashOut = 1500")
    assertEqual(SettlementEngine.computeTransfers(for: players).count, 0, "No transfers needed when all breakeven")

    // Disk persistence round-trip test
    let tempDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("nutsgo-settlement-store-test-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: tempDir) }

    let tableID = UUID()
    let snapshot = SettlementDiskStore.buildSnapshot(
        id: tableID,
        date: Date(),
        location: "醒醒家",
        blinds: "2/4",
        defaultBuyIn: 500,
        durationHours: 4,
        syncedSessionID: nil,
        players: players
    )

    do {
        let savedURL = try SettlementDiskStore.save(snapshot: snapshot, in: tempDir)
        assertEqual(FileManager.default.fileExists(atPath: savedURL.path), true, "JSON file written to disk")

        let loaded = try SettlementDiskStore.load(id: tableID, in: tempDir)
        assertEqual(loaded.id, tableID, "Loaded ID matches")
        assertEqual(loaded.location, "醒醒家", "Loaded location matches")
        assertEqual(loaded.players.count, 3, "Loaded 3 players")
        assertEqual(loaded.summary.isSettled, true, "Loaded summary settled flag")

        let all = SettlementDiskStore.loadAll(in: tempDir)
        assertEqual(all.count, 1, "loadAll finds 1 saved settlement")

        SettlementDiskStore.delete(id: tableID, in: tempDir)
        assertEqual(SettlementDiskStore.loadAll(in: tempDir).count, 0, "Deleted settlement removed from disk")
    } catch {
        fputs("FAIL: SettlementDiskStore error: \(error)\n", stderr)
        exit(1)
    }
}

func testEdgeErrors() {
    let balanced = [
        SettlementPlayerRecord(name: "A", buyIn: 500, cashOut: 800),
        SettlementPlayerRecord(name: "B", buyIn: 500, cashOut: 200)
    ]
    assertEqual(SettlementEngine.proposeProportionalBalance(for: balanced), .failure(.alreadyBalanced), "Already balanced error")
    assertEqual(SettlementEngine.proposeProportionalBalance(for: []), .failure(.emptyPlayers), "Empty players error")

    let transfers = SettlementEngine.computeTransfers(for: balanced)
    let text = SettlementEngine.formatShareText(
        date: Date(),
        location: "醒醒家",
        blinds: "2/4",
        players: balanced,
        summary: SettlementEngine.summary(for: balanced),
        transfers: transfers
    )
    assertEqual(text.contains("B → A：300"), true, "Share text includes transfer line")
}

func testSessionSettlementMatching() {
    struct MockTable {
        let id: UUID
        let date: Date
        let location: String
        let syncedSessionID: UUID?
        let players: [SettlementPlayerRecord]
    }

    let day1 = Date(timeIntervalSince1970: 1_796_900_000)
    let day2 = day1.addingTimeInterval(86_400)
    let sessionID = UUID()
    let session = SessionRecord(
        id: sessionID,
        date: day1,
        createdAt: day1,
        blinds: "2/4",
        durationHours: 4,
        netProfit: 600,
        buyIn: 400,
        cashOut: 1000,
        location: "醒醒家",
        notes: ""
    )

    let tableDirect = MockTable(
        id: UUID(),
        date: day2,
        location: "",
        syncedSessionID: sessionID,
        players: [
            SettlementPlayerRecord(name: "我", buyIn: 400, cashOut: 1000, isMe: true, orderIndex: 0),
            SettlementPlayerRecord(name: "A", buyIn: 600, cashOut: 0, orderIndex: 1)
        ]
    )
    let tableUnlinkedSameDay = MockTable(
        id: UUID(),
        date: day1,
        location: "醒醒家",
        syncedSessionID: nil,
        players: [
            SettlementPlayerRecord(name: "我", buyIn: 400, cashOut: 1000, isMe: true, orderIndex: 0),
            SettlementPlayerRecord(name: "B", buyIn: 600, cashOut: 0, orderIndex: 1)
        ]
    )

    let directMatch = SettlementEngine.matchSettlementID(
        for: session,
        in: [tableUnlinkedSameDay, tableDirect],
        id: \.id,
        date: \.date,
        location: \.location,
        syncedSessionID: \.syncedSessionID,
        players: \.players
    )
    assertEqual(directMatch, tableDirect.id, "Direct syncedSessionID match takes priority")

    let fallbackMatch = SettlementEngine.matchSettlementID(
        for: session,
        in: [tableUnlinkedSameDay],
        id: \.id,
        date: \.date,
        location: \.location,
        syncedSessionID: \.syncedSessionID,
        players: \.players
    )
    assertEqual(fallbackMatch, tableUnlinkedSameDay.id, "Fallback matches unlinked same-day settlement")

    let otherSession = SessionRecord(
        id: UUID(),
        date: day2.addingTimeInterval(86_400),
        createdAt: day2,
        blinds: "2/4",
        durationHours: 3,
        netProfit: -200,
        location: "其他",
        notes: ""
    )
    let noMatch = SettlementEngine.matchSettlementID(
        for: otherSession,
        in: [tableUnlinkedSameDay, tableDirect],
        id: \.id,
        date: \.date,
        location: \.location,
        syncedSessionID: \.syncedSessionID,
        players: \.players
    )
    assertEqual(noMatch == nil, true, "Unrelated session does not falsely match")
}

@main
struct SettlementTestsMain {
    static func main() {
        testShortageProportionalSplit()
        testSurplusProportionalSplit()
        testThreeWayTieRemainder()
        testDefaultBalancedNewPlayersAndDiskStore()
        testEdgeErrors()
        testSessionSettlementMatching()
        print("All settlement engine + disk store tests passed!")
    }
}
