import SwiftUI
import SwiftData
import Observation
import UIKit

nonisolated enum NutsGoSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)

    static var models: [any PersistentModel.Type] {
        [
            GameSession.self,
            GameSettlement.self,
            SettlementPlayer.self
        ]
    }
}

nonisolated enum NutsGoMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [NutsGoSchemaV1.self]
    }

    static var stages: [MigrationStage] {
        []
    }
}

/// Manages the local versioned SwiftData container and surfaces an explicit warning
/// if persistent disk storage fails to open and falls back to temporary memory storage.
@MainActor
@Observable
final class AppModelContainerStore {
    private static let schema = Schema(versionedSchema: NutsGoSchemaV1.self)

    let container: ModelContainer
    let isUsingTemporaryMemoryStore: Bool
    var showStorageFallbackAlert: Bool

    init() {
        do {
            let config = ModelConfiguration(schema: Self.schema)
            let persistent = try ModelContainer(
                for: Self.schema,
                migrationPlan: NutsGoMigrationPlan.self,
                configurations: [config]
            )
            #if DEBUG
            MockSeedData.seedIfEmpty(into: persistent.mainContext)
            #endif
            self.container = persistent
            self.isUsingTemporaryMemoryStore = false
            self.showStorageFallbackAlert = false
        } catch {
            self.container = Self.makeInMemoryContainer()
            self.isUsingTemporaryMemoryStore = true
            self.showStorageFallbackAlert = true
        }
    }

    private static func makeInMemoryContainer() -> ModelContainer {
        let memoryConfig = ModelConfiguration(schema: Self.schema, isStoredInMemoryOnly: true)
        do {
            return try ModelContainer(for: Self.schema, configurations: [memoryConfig])
        } catch {
            fatalError("Failed to create in-memory ModelContainer: \(error)")
        }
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
                .id(preferences.language.rawValue)
                .environment(preferences)
                .environment(appLock)
                .environment(tipJar)
                .environment(\.locale, preferences.resolvedLocale)
                .modelContainer(containerStore.container)

                if shouldShowPrivacyShield {
                    PrivacyShieldView()
                        .environment(\.locale, preferences.resolvedLocale)
                }
            }
            .preferredColorScheme(preferences.appearanceMode.preferredColorScheme)
            .alert(
                L10n.tr("storage.fallback.title", fallback: "本地存储加载异常"),
                isPresented: $containerStore.showStorageFallbackAlert
            ) {
                Button(L10n.tr("common.ok", fallback: "知道了"), role: .cancel) {}
            } message: {
                Text(L10n.tr("storage.fallback.msg", fallback: "本机数据库未能正常打开，当前已临时切换至内存模式，关闭应用后新录入的记录不会被保存。建议重启应用、检查手机可用存储空间，或在恢复正常后通过 JSON 备份还原数据。"))
            }
            .onAppear {
                preferences.applyWindowAppearance()
            }
            .onChange(of: preferences.appearanceMode) { _, _ in
                preferences.applyWindowAppearance()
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
