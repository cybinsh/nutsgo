import SwiftUI
import SwiftData

enum AppTab: Hashable {
    case home
    case strategy
    case records
    case profile

    var isProtected: Bool {
        self == .records
    }
}

struct ContentView: View {
    @Binding var selectedTab: AppTab
    @Binding var pendingCreateGameAfterUnlock: Bool

    @Environment(\.modelContext) private var modelContext
    @Environment(AppPreferences.self) private var preferences
    @Environment(AppLockManager.self) private var appLock
    @Query(sort: \GameSession.date, order: .reverse) private var sessions: [GameSession]
    @Query(sort: \GameSettlement.createdAt, order: .reverse) private var settlements: [GameSettlement]

    @State private var homeNavigationPath: [HomeRoute] = []
    @State private var recordsSegment: RecordsSegment = .settlement
    @State private var recordsNavigationPath: [RecordsRoute] = []
    @State private var pendingSettlement: GameSettlement? = nil
    @State private var draftSettlementID: UUID? = nil

    @State private var showAddSession: Bool = false
    @State private var editingSession: GameSession? = nil

    private var isProtectedContentLocked: Bool {
        appLock.isPasscodeEnabled && !appLock.isUnlocked
    }

    private var records: [SessionRecord] {
        sessions.map(\.record)
    }

    private var suggestedSessionLocations: [String] {
        SessionAnalyticsEngine.suggestedLocations(from: records)
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            HomeView(
                navigationPath: $homeNavigationPath,
                onStartGameTap: { startNewMultiplayerGame() }
            )
            .tabItem {
                Label(L10n.tr("tab.home", fallback: "首页"), systemImage: "square.grid.2x2")
            }
            .tag(AppTab.home)

            StrategyView()
                .tabItem {
                    Label(L10n.tr("tab.strategy", fallback: "策略"), systemImage: "square.grid.3x3.topleft.filled")
                }
                .tag(AppTab.strategy)

            Group {
                if isProtectedContentLocked {
                    if selectedTab == .records {
                        PasscodeLockView(isActive: true)
                    } else {
                        AppTheme.groupedBackground
                            .ignoresSafeArea()
                    }
                } else {
                    RecordsHubView(
                        sessions: sessions,
                        settlements: settlements,
                        segment: $recordsSegment,
                        navigationPath: $recordsNavigationPath,
                        pendingSettlement: $pendingSettlement,
                        draftSettlementID: $draftSettlementID,
                        onAddSessionTap: { showAddSession = true },
                        onEditSession: { session in editingSession = session },
                        onRequestNewSettlement: { startNewMultiplayerGame() }
                    )
                }
            }
            .tabItem {
                Label(L10n.tr("tab.records", fallback: "记录"), systemImage: "list.bullet.rectangle")
            }
            .tag(AppTab.records)

            ProfileView(sessions: sessions, settlements: settlements)
                .tabItem {
                    Label(L10n.tr("tab.profile", fallback: "我的"), systemImage: "person")
                }
                .tag(AppTab.profile)
        }
        .id(isProtectedContentLocked)
        .onAppear {
            updateProtectedTabState()
            consumePendingCreateGameIfUnlocked()
        }
        .onChange(of: selectedTab) { _, newTab in
            updateProtectedTabState()
            if newTab != .records {
                pendingCreateGameAfterUnlock = false
            }
        }
        .onChange(of: appLock.isUnlocked) { _, unlocked in
            if unlocked {
                consumePendingCreateGameIfUnlocked()
            }
            updateProtectedTabState()
        }
        .sheet(isPresented: $showAddSession) {
            SessionEditorView(
                existingSession: nil,
                suggestedLocations: suggestedSessionLocations
            )
        }
        .sheet(item: $editingSession) { session in
            SessionEditorView(
                existingSession: session,
                suggestedLocations: suggestedSessionLocations
            )
        }
    }

    private func updateProtectedTabState() {
        appLock.isOnProtectedTab = selectedTab.isProtected
    }

    private func consumePendingCreateGameIfUnlocked() {
        guard pendingCreateGameAfterUnlock, !isProtectedContentLocked else { return }
        pendingCreateGameAfterUnlock = false
        startNewMultiplayerGame()
    }

    private func startNewMultiplayerGame() {
        if isProtectedContentLocked {
            pendingCreateGameAfterUnlock = true
            recordsSegment = .settlement
            selectedTab = .records
            appLock.isOnProtectedTab = true
            return
        }

        // Discard any previous untouched draft before opening a new one
        if let existingDraftID = draftSettlementID,
           let oldDraft = settlements.first(where: { $0.id == existingDraftID })
               ?? (pendingSettlement?.id == existingDraftID ? pendingSettlement : nil) {
            recordsNavigationPath.removeAll { $0 == .settlement(existingDraftID) }
            SettlementCreationHelper.deleteSettlement(
                oldDraft,
                context: modelContext,
                isDecoyMode: appLock.isDecoyMode
            )
            draftSettlementID = nil
        }

        let created = SettlementCreationHelper.createQuickSettlement(
            preferences: preferences,
            context: modelContext,
            isDecoyMode: appLock.isDecoyMode
        )
        pendingSettlement = created
        draftSettlementID = created.id
        recordsSegment = .settlement
        recordsNavigationPath = [.settlement(created.id)]
        selectedTab = .records
        updateProtectedTabState()
    }
}

#Preview {
    ContentView(
        selectedTab: .constant(.home),
        pendingCreateGameAfterUnlock: .constant(false)
    )
        .environment(AppPreferences())
        .environment(AppLockManager())
        .environment(TipJarStore())
        .modelContainer(for: [GameSession.self, GameSettlement.self, SettlementPlayer.self], inMemory: true)
}
