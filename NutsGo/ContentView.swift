import SwiftUI
import SwiftData

enum AppTab: Hashable {
    case home
    case records
    case createSettlement
    case analytics
    case profile

    var isProtected: Bool {
        self == .records || self == .analytics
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

    @State private var lastNonActionTab: AppTab = .home
    @State private var recordsSegment: RecordsSegment = .personal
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
        ZStack(alignment: .bottom) {
            TabView(selection: $selectedTab) {
                HomeView(onStartGameTap: { startNewMultiplayerGame() })
                    .tabItem {
                        Label("首页", systemImage: "square.grid.2x2")
                    }
                    .tag(AppTab.home)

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
                    Label("战绩", systemImage: "list.bullet.rectangle")
                }
                .tag(AppTab.records)

                Color.clear
                    .tabItem {
                        #if os(iOS)
                        Text("")
                        #else
                        Label("新建对局", systemImage: "plus.circle.fill")
                        #endif
                    }
                    .tag(AppTab.createSettlement)

                Group {
                    if isProtectedContentLocked {
                        if selectedTab == .analytics {
                            PasscodeLockView(isActive: true)
                        } else {
                            AppTheme.groupedBackground
                                .ignoresSafeArea()
                        }
                    } else {
                        AnalyticsView(
                            sessions: sessions,
                            onAddTap: { showAddSession = true }
                        )
                    }
                }
                .tabItem {
                    Label("统计", systemImage: "chart.bar.xaxis")
                }
                .tag(AppTab.analytics)

                ProfileView(sessions: sessions, settlements: settlements)
                    .tabItem {
                        Label("我的", systemImage: "person")
                    }
                    .tag(AppTab.profile)
            }
            .id(isProtectedContentLocked)

            #if os(iOS)
            VStack {
                Spacer()
                centerCreateButton
            }
            .ignoresSafeArea(.keyboard, edges: .bottom)
            #endif
        }
        .onAppear {
            if selectedTab != .createSettlement {
                lastNonActionTab = selectedTab
            }
            appLock.isOnProtectedTab = selectedTab.isProtected
            consumePendingCreateGameIfUnlocked()
        }
        .onChange(of: selectedTab) { _, newTab in
            if newTab == .createSettlement {
                selectedTab = lastNonActionTab
                AppTheme.hapticImpact()
                startNewMultiplayerGame()
            } else {
                lastNonActionTab = newTab
                appLock.isOnProtectedTab = newTab.isProtected
                if newTab != .records {
                    pendingCreateGameAfterUnlock = false
                }
            }
        }
        .onChange(of: appLock.isUnlocked) { _, unlocked in
            if unlocked {
                consumePendingCreateGameIfUnlocked()
            }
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
            lastNonActionTab = .records
            appLock.isOnProtectedTab = true
            return
        }

        // Discard any previous untouched draft before opening a new one
        if let existingDraftID = draftSettlementID,
           let oldDraft = settlements.first(where: { $0.id == existingDraftID })
               ?? (pendingSettlement?.id == existingDraftID ? pendingSettlement : nil) {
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
        lastNonActionTab = .records
    }

    #if os(iOS)
    private var centerCreateButton: some View {
        Button {
            AppTheme.hapticImpact()
            startNewMultiplayerGame()
        } label: {
            ZStack {
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: 54, height: 54)
                    .shadow(color: Color.accentColor.opacity(0.32), radius: 8, x: 0, y: 4)

                Image(systemName: "plus")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(.white)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("新建多人对局")
        .padding(.bottom, 6)
    }
    #endif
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
