import Foundation

func assertTrue(_ condition: Bool, _ message: String, file: String = #file, line: Int = #line) {
    if !condition {
        fputs("FAIL [\(file):\(line)] \(message)\n", stderr)
        exit(1)
    }
}

func testPasscodeHasher() {
    let salt1 = PasscodeHasher.generateSalt()
    let salt2 = PasscodeHasher.generateSalt()
    assertTrue(!salt1.isEmpty && salt1 != salt2, "Distinct random salts generated")

    let hash1 = PasscodeHasher.hash(passcode: "2468", salt: salt1)
    let hash1Again = PasscodeHasher.hash(passcode: "2468", salt: salt1)
    let hashDifferentPin = PasscodeHasher.hash(passcode: "1357", salt: salt1)
    let hashDifferentSalt = PasscodeHasher.hash(passcode: "2468", salt: salt2)

    assertTrue(PasscodeHasher.constantTimeEquals(hash1, hash1Again), "Same PIN + salt hashes identically")
    assertTrue(!PasscodeHasher.constantTimeEquals(hash1, hashDifferentPin), "Different PIN produces different hash")
    assertTrue(!PasscodeHasher.constantTimeEquals(hash1, hashDifferentSalt), "Different salt produces different hash")
}

func testAppLockLifecycle() {
    let suiteName = "com.chenyibo.nutsgo.appLockTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let manager = AppLockManager(
        defaults: defaults,
        keychainService: "com.chenyibo.nutsgo.appLockTests.\(UUID().uuidString)"
    )
    assertTrue(!manager.isPasscodeEnabled, "Passcode disabled by default on fresh install")
    assertTrue(manager.isUnlocked, "Unlocked by default when passcode disabled")

    manager.setPasscode("1986")
    assertTrue(manager.isPasscodeEnabled, "Passcode enabled after setting")
    assertTrue(manager.verifyPasscode("1986"), "Correct PIN verifies")
    assertTrue(!manager.verifyPasscode("0000"), "Wrong PIN rejected")

    manager.lockIfNeeded()
    assertTrue(!manager.isUnlocked, "App locks when lockIfNeeded called")
    assertTrue(!manager.isDecoyMode, "Lock resets decoy mode")
    assertTrue(!manager.unlock(with: "9999"), "Wrong PIN does not unlock")
    assertTrue(!manager.isUnlocked, "Still locked after wrong PIN")

    // Decoy passcode "1234" enters empty-data mode without matching real passcode verification
    assertTrue(!manager.verifyPasscode("1234"), "Decoy PIN does not verify as real passcode")
    assertTrue(manager.unlock(with: "1234"), "Decoy PIN 1234 unlocks into empty-data mode")
    assertTrue(manager.isUnlocked, "Unlocked after decoy PIN")
    assertTrue(manager.isDecoyMode, "Decoy mode active after 1234")

    // Locking again exits decoy mode; real PIN unlocks normal mode
    manager.lockIfNeeded()
    assertTrue(!manager.isUnlocked, "Locks again after decoy session")
    assertTrue(!manager.isDecoyMode, "Decoy mode cleared on lock")
    assertTrue(manager.unlock(with: "1986"), "Correct PIN unlocks normal mode")
    assertTrue(manager.isUnlocked, "Unlocked after correct PIN")
    assertTrue(!manager.isDecoyMode, "Normal mode active after real PIN")

    manager.setPasscode("4321")
    assertTrue(!manager.verifyPasscode("1986"), "Old PIN invalid after change")
    assertTrue(manager.verifyPasscode("4321"), "New PIN valid after change")

    manager.disablePasscode()
    assertTrue(!manager.isPasscodeEnabled, "Passcode disabled after disablePasscode")
    assertTrue(manager.isUnlocked, "Unlocked after disabling passcode")
    assertTrue(!manager.verifyPasscode("4321"), "Disabled passcode clears stored secret")
}

@main
struct AppLockTestsMain {
    static func main() {
        testPasscodeHasher()
        testAppLockLifecycle()
        print("All AppLock tests passed!")
    }
}
