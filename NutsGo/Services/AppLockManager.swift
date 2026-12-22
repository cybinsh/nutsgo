import Foundation
import CryptoKit
import Observation
import Security
import LocalAuthentication

enum PasscodeHasher {
    static func generateSalt() -> String {
        var bytes = [UInt8](repeating: 0, count: 16)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        if status == errSecSuccess {
            return Data(bytes).base64EncodedString()
        }
        return UUID().uuidString + UUID().uuidString
    }

    static func hash(passcode: String, salt: String) -> String {
        let input = Data("\(salt):\(passcode)".utf8)
        let digest = SHA256.hash(data: input)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    static func constantTimeEquals(_ lhs: String, _ rhs: String) -> Bool {
        let a = Array(lhs.utf8)
        let b = Array(rhs.utf8)
        guard a.count == b.count else { return false }
        var diff: UInt8 = 0
        for i in 0..<a.count {
            diff |= a[i] ^ b[i]
        }
        return diff == 0
    }
}

private enum PasscodeKeychain {
    static func save(_ value: String, service: String, account: String) -> Bool {
        let data = Data(value.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)

        var attributes = query
        attributes[kSecValueData as String] = data
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess
    }

    static func load(service: String, account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func delete(service: String, account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}

@Observable
final class AppLockManager {
    static let passcodeLength = 4
    static let defaultKeychainService = "com.chenyibo.nutsgo.applock"

    private enum Keys {
        static let enabled = "nutsgo.appLock.enabled"
        static let biometricsEnabled = "nutsgo.appLock.biometricsEnabled"
        static let hashAccount = "passcodeHash"
        static let saltAccount = "passcodeSalt"
        static let fallbackHash = "nutsgo.appLock.fallbackHash"
        static let fallbackSalt = "nutsgo.appLock.fallbackSalt"
    }

    private let defaults: UserDefaults
    private let keychainService: String
    private let allowUserDefaultsFallback: Bool

    private(set) var isPasscodeEnabled: Bool
    var isBiometricsEnabled: Bool {
        didSet {
            defaults.set(isBiometricsEnabled, forKey: Keys.biometricsEnabled)
        }
    }
    private(set) var isUnlocked: Bool
    private(set) var isAuthenticatingBiometrics: Bool = false
    var isOnProtectedTab: Bool = false

    init(
        defaults: UserDefaults = .standard,
        keychainService: String = AppLockManager.defaultKeychainService,
        allowUserDefaultsFallback: Bool = false
    ) {
        self.defaults = defaults
        self.keychainService = keychainService
        self.allowUserDefaultsFallback = allowUserDefaultsFallback
        let storedEnabled = defaults.bool(forKey: Keys.enabled)
        let hasStoredSecret = Self.readSecret(
            service: keychainService,
            account: Keys.hashAccount,
            fallbackKey: Keys.fallbackHash,
            defaults: defaults,
            allowUserDefaultsFallback: allowUserDefaultsFallback
        ) != nil
        self.isPasscodeEnabled = storedEnabled && hasStoredSecret
        self.isBiometricsEnabled = defaults.bool(forKey: Keys.biometricsEnabled)
        self.isUnlocked = !(storedEnabled && hasStoredSecret)
    }

    var availableBiometryType: LABiometryType {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            return .none
        }
        return context.biometryType
    }

    var supportsBiometrics: Bool {
        availableBiometryType != .none
    }

    var biometryTitle: String {
        switch availableBiometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .opticID: return "Optic ID"
        default: return L10n.tr("lock.biometrics", fallback: "生物识别")
        }
    }

    var biometrySystemImage: String {
        switch availableBiometryType {
        case .faceID: return "faceid"
        case .touchID: return "touchid"
        case .opticID: return "opticid"
        default: return "lock.shield"
        }
    }

    @discardableResult
    func setPasscode(_ pin: String) -> Bool {
        let previousHash = Self.readSecret(
            service: keychainService,
            account: Keys.hashAccount,
            fallbackKey: Keys.fallbackHash,
            defaults: defaults,
            allowUserDefaultsFallback: allowUserDefaultsFallback
        )
        let previousSalt = Self.readSecret(
            service: keychainService,
            account: Keys.saltAccount,
            fallbackKey: Keys.fallbackSalt,
            defaults: defaults,
            allowUserDefaultsFallback: allowUserDefaultsFallback
        )
        let salt = PasscodeHasher.generateSalt()
        let hashed = PasscodeHasher.hash(passcode: pin, salt: salt)
        let savedHash = writeSecret(hashed, account: Keys.hashAccount, fallbackKey: Keys.fallbackHash)
        let savedSalt = writeSecret(salt, account: Keys.saltAccount, fallbackKey: Keys.fallbackSalt)
        guard savedHash && savedSalt else {
            if let previousHash, let previousSalt {
                _ = writeSecret(previousHash, account: Keys.hashAccount, fallbackKey: Keys.fallbackHash)
                _ = writeSecret(previousSalt, account: Keys.saltAccount, fallbackKey: Keys.fallbackSalt)
            } else {
                PasscodeKeychain.delete(service: keychainService, account: Keys.hashAccount)
                PasscodeKeychain.delete(service: keychainService, account: Keys.saltAccount)
            }
            return false
        }
        defaults.set(true, forKey: Keys.enabled)
        isPasscodeEnabled = true
        isUnlocked = true
        return true
    }

    func verifyPasscode(_ pin: String) -> Bool {
        guard let storedHash = Self.readSecret(
            service: keychainService,
            account: Keys.hashAccount,
            fallbackKey: Keys.fallbackHash,
            defaults: defaults,
            allowUserDefaultsFallback: allowUserDefaultsFallback
        ),
              let storedSalt = Self.readSecret(
            service: keychainService,
            account: Keys.saltAccount,
            fallbackKey: Keys.fallbackSalt,
            defaults: defaults,
            allowUserDefaultsFallback: allowUserDefaultsFallback
        ) else {
            return false
        }
        let candidate = PasscodeHasher.hash(passcode: pin, salt: storedSalt)
        return PasscodeHasher.constantTimeEquals(candidate, storedHash)
    }

    @discardableResult
    func unlock(with pin: String) -> Bool {
        guard verifyPasscode(pin) else { return false }
        isUnlocked = true
        return true
    }

    func disablePasscode() {
        PasscodeKeychain.delete(service: keychainService, account: Keys.hashAccount)
        PasscodeKeychain.delete(service: keychainService, account: Keys.saltAccount)
        defaults.removeObject(forKey: Keys.fallbackHash)
        defaults.removeObject(forKey: Keys.fallbackSalt)
        defaults.set(false, forKey: Keys.enabled)
        isPasscodeEnabled = false
        isBiometricsEnabled = false
        isUnlocked = true
    }

    func lockIfNeeded() {
        guard isPasscodeEnabled else { return }
        isUnlocked = false
    }

    func authenticateWithBiometrics() async -> Bool {
        guard isPasscodeEnabled, isBiometricsEnabled, !isAuthenticatingBiometrics else { return false }
        let context = LAContext()
        var authError: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &authError) else {
            return false
        }

        isAuthenticatingBiometrics = true
        defer { isAuthenticatingBiometrics = false }

        let appName = (Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String) ?? "NutsGo"
        do {
            let success = try await context.evaluatePolicy(
                .deviceOwnerAuthenticationWithBiometrics,
                localizedReason: L10n.fmt("lock.biometrics_reason", fallback: "解锁%@，查看你的记录与统计", appName)
            )
            if success {
                isUnlocked = true
            }
            return success
        } catch {
            return false
        }
    }

    // MARK: - Secret Storage Helpers

    private func writeSecret(_ value: String, account: String, fallbackKey: String) -> Bool {
        if PasscodeKeychain.save(value, service: keychainService, account: account) {
            defaults.removeObject(forKey: fallbackKey)
            return true
        }
        guard allowUserDefaultsFallback else { return false }
        defaults.set(value, forKey: fallbackKey)
        return true
    }

    private static func readSecret(
        service: String,
        account: String,
        fallbackKey: String,
        defaults: UserDefaults,
        allowUserDefaultsFallback: Bool
    ) -> String? {
        if let fromKeychain = PasscodeKeychain.load(service: service, account: account) {
            return fromKeychain
        }
        guard allowUserDefaultsFallback else { return nil }
        return defaults.string(forKey: fallbackKey)
    }
}
