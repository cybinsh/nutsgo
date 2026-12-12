import SwiftUI
import SwiftData

struct HistoryView: View {
    let sessions: [GameSession]
    let onAddTap: () -> Void
    let onEditSession: (GameSession) -> Void
    let onSelectSession: ((GameSession) -> Void)?
    private let externalSortOption: Binding<HistorySortOption>?
    let embeddedInHub: Bool
    let isEditing: Bool
    private let selectedSessionIDs: Binding<Set<UUID>>

    init(
        sessions: [GameSession],
        onAddTap: @escaping () -> Void,
        onEditSession: @escaping (GameSession) -> Void,
        onSelectSession: ((GameSession) -> Void)? = nil,
        sortOption: Binding<HistorySortOption>? = nil,
        embeddedInHub: Bool = false,
        isEditing: Bool = false,
        selectedSessionIDs: Binding<Set<UUID>> = .constant([])
    ) {
        self.sessions = sessions
        self.onAddTap = onAddTap
        self.onEditSession = onEditSession
        self.onSelectSession = onSelectSession
        self.externalSortOption = sortOption
        self.embeddedInHub = embeddedInHub
        self.isEditing = isEditing
        self.selectedSessionIDs = selectedSessionIDs
    }

    @Environment(\.modelContext) private var modelContext
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.colorScheme) private var colorScheme

    @State private var internalSortOption: HistorySortOption = .dateDescending
    @State private var sessionToDelete: GameSession? = nil
    @State private var standaloneSelectedSession: GameSession? = nil
    @State private var suppressTapUntil: Date = .distantPast

    private var activeSortOption: HistorySortOption {
        externalSortOption?.wrappedValue ?? internalSortOption
    }

    private var sortOptionBinding: Binding<HistorySortOption> {
        externalSortOption ?? $internalSortOption
    }

    private var allRecords: [SessionRecord] {
        sessions.map(\.record)
    }

    private var sortedSessions: [GameSession] {
        switch activeSortOption {
        case .dateDescending:
            return sessions.sorted { !SessionRecord.chronologicalComparator($0.record, $1.record) }
        case .profitDescending:
            return sessions.sorted {
                if $0.netProfit != $1.netProfit { return $0.netProfit > $1.netProfit }
                return !SessionRecord.chronologicalComparator($0.record, $1.record)
            }
        case .profitAscending:
            return sessions.sorted {
                if $0.netProfit != $1.netProfit { return $0.netProfit < $1.netProfit }
                return !SessionRecord.chronologicalComparator($0.record, $1.record)
            }
        }
    }

    private var groupedByMonth: [(monthKey: String, sessions: [GameSession], totalProfit: Double)] {
        let grouped = Dictionary(grouping: sortedSessions) { $0.record.monthKey }
        return grouped.keys.sorted(by: >).map { key in
            let items = grouped[key] ?? []
            let total = items.reduce(0) { $0 + $1.netProfit }
            return (monthKey: key, sessions: items, totalProfit: total)
        }
    }

    var body: some View {
        if embeddedInHub {
            mainContent
        } else {
            NavigationStack {
                mainContent
                    .appPageNavigationBar(title: "战绩") {
                        Menu {
                            Picker("排序方式", selection: sortOptionBinding) {
                                ForEach(HistorySortOption.allCases) { option in
                                    Text(option.rawValue).tag(option)
                                }
                            }
                        } label: {
                            Image(systemName: "arrow.up.arrow.down.circle")
                        }
                        .accessibilityLabel("排序")

                        Button {
                            AppTheme.hapticImpact()
                            onAddTap()
                        } label: {
                            Image(systemName: "plus.circle.fill")
                                .font(.title3)
                        }
                        .accessibilityLabel("新增战绩")
                    }
                    .navigationDestination(item: $standaloneSelectedSession) { session in
                        SessionDetailView(
                            session: session,
                            allRecords: allRecords,
                            onEdit: { onEditSession(session) }
                        )
                    }
            }
        }
    }

    private var mainContent: some View {
        Group {
            if sessions.isEmpty {
                ScrollView {
                    EmptyStateView(
                        title: "暂无历史战绩",
                        subtitle: "点击上方按钮记下你的第一场对局记录。",
                        buttonTitle: "新增历史战绩",
                        action: onAddTap
                    )
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 20)
                }
                .background(AppTheme.groupedBackground)
            } else {
                historyList
            }
        }
        .alert(
            "确认删除这条战绩？",
            isPresented: Binding(
                get: { sessionToDelete != nil },
                set: { if !$0 { sessionToDelete = nil } }
            ),
            presenting: sessionToDelete
        ) { session in
            Button("删除", role: .destructive) {
                modelContext.delete(session)
                try? modelContext.save()
                sessionToDelete = nil
            }
            Button("取消", role: .cancel) {
                sessionToDelete = nil
            }
        } message: { session in
            Text("\(AppFormatters.fullDate(session.date)) · \(session.location)（\(AppFormatters.signedCurrency(session.netProfit))）删除后无法撤销。")
        }
    }

    private var historyList: some View {
        List {
            if activeSortOption == .dateDescending {
                ForEach(groupedByMonth, id: \.monthKey) { group in
                    Section {
                        ForEach(group.sessions) { session in
                            sessionNavigationRow(session)
                        }
                    } header: {
                        HStack {
                            Text("\(AppFormatters.monthTitle(group.monthKey)) · \(group.sessions.count) 场")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(AppFormatters.signedCurrency(group.totalProfit))
                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(AppTheme.profitColor(
                                    for: group.totalProfit,
                                    scheme: preferences.profitColorScheme,
                                    colorScheme: colorScheme
                                ))
                        }
                        .textCase(nil)
                    }
                }
            } else {
                Section {
                    ForEach(sortedSessions) { session in
                        sessionNavigationRow(session)
                    }
                } header: {
                    Text("\(activeSortOption.rawValue) · 共 \(sortedSessions.count) 场")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .textCase(nil)
                }
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        .listSectionSpacing(12)
        .contentMargins(.top, embeddedInHub ? 0 : 10, for: .scrollContent)
        #else
        .listStyle(.inset)
        #endif
    }

    private func toggleSelection(for session: GameSession) {
        AppTheme.hapticSelection()
        var current = selectedSessionIDs.wrappedValue
        if current.contains(session.id) {
            current.remove(session.id)
        } else {
            current.insert(session.id)
        }
        selectedSessionIDs.wrappedValue = current
    }

    private func sessionNavigationRow(_ session: GameSession) -> some View {
        let isSelected = selectedSessionIDs.wrappedValue.contains(session.id)

        return Button {
            if isEditing {
                toggleSelection(for: session)
                return
            }
            guard sessionToDelete == nil, Date() >= suppressTapUntil else { return }
            if let onSelectSession {
                onSelectSession(session)
            } else {
                standaloneSelectedSession = session
            }
        } label: {
            HStack(spacing: 10) {
                if isEditing {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(isSelected ? Color.accentColor : Color.secondary.opacity(0.5))
                        .contentTransition(.symbolEffect(.replace))
                }

                SessionRowView(record: session.record)

                if !isEditing {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .foregroundStyle(.primary)
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.32, maximumDistance: 8)
                .onEnded { _ in
                    guard !isEditing else { return }
                    suppressTapUntil = Date().addingTimeInterval(0.6)
                    AppTheme.hapticMediumImpact()
                    sessionToDelete = session
                }
        )
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if !isEditing {
                Button {
                    sessionToDelete = session
                } label: {
                    Label("删除", systemImage: "trash")
                }
                .tint(.red)
            }
        }
        #if os(macOS)
        .contextMenu {
            if !isEditing {
                Button {
                    onEditSession(session)
                } label: {
                    Label("编辑战绩", systemImage: "pencil")
                }

                Button(role: .destructive) {
                    sessionToDelete = session
                } label: {
                    Label("删除战绩", systemImage: "trash")
                }
            }
        }
        #endif
    }
}
