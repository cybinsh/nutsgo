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
struct TipJarTests {
    static func main() {
        testNormalPurchaseAndIdempotentDeduplication()
        testRefundDecrementsOnceAndNeverIncrements()
        testRevokedTransactionCannotBeCountedLater()
        testTierIDsAreCleanAndUnique()

        if failures.isEmpty {
            print("ALL TIP JAR TESTS PASSED (4 suites)")
        } else {
            print("FAILED \(failures.count) assertions")
            exit(1)
        }
    }

    private static func testNormalPurchaseAndIdempotentDeduplication() {
        var processed: [UInt64] = []
        var revoked: [UInt64] = []

        let first = TipTransactionLedger.apply(
            transactionID: 1001,
            isRevoked: false,
            currentTipCount: 0,
            processedIDs: &processed,
            revokedIDs: &revoked
        )
        expectEqual(first.newTipCount, 1, "first purchase increments tipCount")
        expect(first.didCountNewTip, "first purchase marks didCountNewTip")

        let duplicate = TipTransactionLedger.apply(
            transactionID: 1001,
            isRevoked: false,
            currentTipCount: first.newTipCount,
            processedIDs: &processed,
            revokedIDs: &revoked
        )
        expectEqual(duplicate.newTipCount, 1, "duplicate transaction ID does not double-count")
        expect(!duplicate.didCountNewTip, "duplicate transaction ID does not trigger thank-you")
    }

    private static func testRefundDecrementsOnceAndNeverIncrements() {
        var processed: [UInt64] = [2001]
        var revoked: [UInt64] = []

        let refund = TipTransactionLedger.apply(
            transactionID: 2001,
            isRevoked: true,
            currentTipCount: 2,
            processedIDs: &processed,
            revokedIDs: &revoked
        )
        expectEqual(refund.newTipCount, 1, "refund of counted tx decrements tipCount")
        expect(!refund.didCountNewTip, "refund never marks didCountNewTip")
        expect(refund.didRevokeCountedTip, "refund marks didRevokeCountedTip")

        let duplicateRefund = TipTransactionLedger.apply(
            transactionID: 2001,
            isRevoked: true,
            currentTipCount: refund.newTipCount,
            processedIDs: &processed,
            revokedIDs: &revoked
        )
        expectEqual(duplicateRefund.newTipCount, 1, "repeated refund does not decrement twice")
        expect(!duplicateRefund.didRevokeCountedTip, "repeated refund is a no-op")

        let unknownRefund = TipTransactionLedger.apply(
            transactionID: 9999,
            isRevoked: true,
            currentTipCount: 1,
            processedIDs: &processed,
            revokedIDs: &revoked
        )
        expectEqual(unknownRefund.newTipCount, 1, "refund of unknown tx leaves count unchanged")
        expect(!unknownRefund.didCountNewTip, "unknown refund never increments")
    }

    private static func testRevokedTransactionCannotBeCountedLater() {
        var processed: [UInt64] = []
        var revoked: [UInt64] = []

        _ = TipTransactionLedger.apply(
            transactionID: 3001,
            isRevoked: true,
            currentTipCount: 0,
            processedIDs: &processed,
            revokedIDs: &revoked
        )

        let lateReplay = TipTransactionLedger.apply(
            transactionID: 3001,
            isRevoked: false,
            currentTipCount: 0,
            processedIDs: &processed,
            revokedIDs: &revoked
        )
        expectEqual(lateReplay.newTipCount, 0, "revoked tx cannot later be counted as new tip")
        expect(!lateReplay.didCountNewTip, "revoked tx does not mark didCountNewTip")
    }

    private static func testTierIDsAreCleanAndUnique() {
        let ids = TipTier.allProductIDs
        expectEqual(ids.count, 4, "4 tip tiers configured")
        expectEqual(Set(ids).count, ids.count, "all product IDs are unique")
        for id in ids {
            expect(!id.lowercased().contains("buyin"), "product ID \(id) must not contain buyin")
            expect(!id.lowercased().contains("poker"), "product ID \(id) must not contain poker")
            expect(id.hasPrefix("com.chenyibo.nutsgo.tip."), "product ID \(id) uses neutral prefix")
        }
    }
}
