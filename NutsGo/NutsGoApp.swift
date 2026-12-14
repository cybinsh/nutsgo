import SwiftUI
import SwiftData
import UIKit

/// Lazily creates the real persistent SwiftData container only when entering normal mode,
/// and provides a fresh in-memory container when unlocked with the empty-data passcode (`1234`),
/// ensuring local disk storage is never read or modified in empty-data mode.
@MainActor
final class AppModelContainerStore {
    private static let schema = Schema([
        GameSession.self,
        GameSettlement.self,
        SettlementPlayer.self
    ])

    private var persistentContainer: ModelContainer?
    private var decoyContainer: ModelContainer?

    func container(isDecoyMode: Bool) -> ModelContainer {
        if isDecoyMode {
            if let existing = decoyContainer {
                return existing
            }
            let container = makeInMemoryContainer()
            decoyContainer = container
            return container
        } else {
            decoyContainer = nil
            if let existing = persistentContainer {
                return existing
            }
            let container: ModelContainer
            do {
                container = try ModelContainer(for: Self.schema)
            } catch {
                container = makeInMemoryContainer()
            }
            #if DEBUG
            MockSeedData.seedIfEmpty(into: container.mainContext, isDecoyMode: false)
            #endif
            persistentContainer = container
            return container
        }
    }

    private func makeInMemoryContainer() -> ModelContainer {
        let memoryConfig = ModelConfiguration(schema: Self.schema, isStoredInMemoryOnly: true)
        do {
            return try ModelContainer(for: Self.schema, configurations: [memoryConfig])
        } catch {
            fatalError("Failed to create in-memory ModelContainer: \(error)")
        }
    }

    func clearDecoyContainer() {
        decoyContainer = nil
    }
}

@main
struct NutsGoApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var preferences: AppPreferences
    @State private var appLock: AppLockManager
    @State private var tipJar = TipJarStore()
    @State private var containerStore = AppModelContainerStore()
    @State private var selectedTab: AppTab = .home
    @State private var pendingCreateGameAfterUnlock: Bool = false
    @State private var isAppInactive: Bool = false
    @State private var privacyShield: PrivacyShieldController

    init() {
        let prefs = AppPreferences()
        let lock = AppLockManager()
        _preferences = State(initialValue: prefs)
        _appLock = State(initialValue: lock)
        _privacyShield = State(initialValue: PrivacyShieldController(appLock: lock, preferences: prefs))
    }

    private var shouldShowPrivacyShield: Bool {
        appLock.isPasscodeEnabled
            && appLock.isUnlocked
            && appLock.isOnProtectedTab
            && (isAppInactive || scenePhase != .active)
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                ContentView(
                    selectedTab: $selectedTab,
                    pendingCreateGameAfterUnlock: $pendingCreateGameAfterUnlock
                )
                .id("\(appLock.isDecoyMode)-\(preferences.language.rawValue)")
                .environment(preferences)
                .environment(appLock)
                .environment(tipJar)
                .environment(\.locale, preferences.resolvedLocale)
                .modelContainer(containerStore.container(isDecoyMode: appLock.isDecoyMode))

                if shouldShowPrivacyShield {
                    PrivacyShieldView()
                        .environment(\.locale, preferences.resolvedLocale)
                }
            }
            .preferredColorScheme(preferences.appearanceMode.preferredColorScheme)
            .onAppear {
                preferences.applyWindowAppearance()
            }
            .onChange(of: preferences.appearanceMode) { _, _ in
                preferences.applyWindowAppearance()
            }
            .onChange(of: appLock.isUnlocked) { _, unlocked in
                if !unlocked {
                    containerStore.clearDecoyContainer()
                }
            }
            .onChange(of: scenePhase) { _, newPhase in
                switch newPhase {
                case .active:
                    isAppInactive = false
                case .inactive:
                    isAppInactive = true
                case .background:
                    isAppInactive = true
                    appLock.lockIfNeeded()
                @unknown default:
                    break
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
                isAppInactive = true
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                isAppInactive = false
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
                isAppInactive = true
                appLock.lockIfNeeded()
            }
        }
    }
}
