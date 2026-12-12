import SwiftUI

struct SelectablePlayerCandidate: Identifiable, Hashable {
    var id: String { name }
    let name: String
    let isMe: Bool
}

struct NewSettlementSheet: View {
    let existingSettlement: GameSettlement?
    let suggestedLocations: [String]
    let lastGamePlayers: [SelectablePlayerCandidate]
    let otherHistoricalPlayers: [SelectablePlayerCandidate]
    let onSave: (
        _ date: Date,
        _ location: String,
        _ defaultBuyIn: Double,
        _ durationHours: Double,
        _ initialPlayers: [SelectablePlayerCandidate]
    ) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(AppPreferences.self) private var preferences
    @Environment(AppLockManager.self) private var appLock

    private var defaultMeDisplayName: String {
        appLock.isDecoyMode ? "我" : preferences.userProfile.settlementDisplayName
    }

    @State private var date: Date = Date()
    @State private var location: String = ""
    @State private var defaultBuyInText: String = "200"
    @State private var durationText: String = "4"
    @State private var selectedPlayerNames: Set<String> = []
    @State private var includeDefaultMeWhenNoHistory: Bool = true
    @State private var didInitialize: Bool = false

    private let buyInPresets: [Double] = [200, 400, 800, 2000, 4000]

    private var allCandidates: [SelectablePlayerCandidate] {
        lastGamePlayers + otherHistoricalPlayers
    }

    private var parsedDefaultBuyIn: Double {
        let cleaned = defaultBuyInText.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: "")
        return max(Double(cleaned) ?? 200, 1)
    }

    private var parsedDuration: Double {
        let cleaned = durationText.trimmingCharacters(in: .whitespacesAndNewlines)
        return max(Double(cleaned) ?? 4, 0.5)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("对局信息") {
                    SlashDatePicker(selection: $date)

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("地点")
                            Spacer()
                            TextField("选填，可自行输入", text: $location)
                                .multilineTextAlignment(.trailing)
                        }

                        if !suggestedLocations.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(suggestedLocations, id: \.self) { loc in
                                        chip(title: loc, selected: location == loc) {
                                            location = (location == loc) ? "" : loc
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(.vertical, 2)

                    HStack {
                        Text("预计时长（小时）")
                        Spacer()
                        TextField("4", text: $durationText)
                            .monospacedDigit()
                            .multilineTextAlignment(.trailing)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                            .frame(width: 80)
                    }
                }

                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("默认单份初始分")
                            Spacer()
                            TextField("400", text: $defaultBuyInText)
                                .font(.system(.body, design: .rounded, weight: .semibold))
                                .monospacedDigit()
                                .multilineTextAlignment(.trailing)
                                #if os(iOS)
                                .keyboardType(.decimalPad)
                                #endif
                                .frame(width: 100)
                        }

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(buyInPresets, id: \.self) { preset in
                                    chip(
                                        title: AppFormatters.plainCurrency(preset),
                                        selected: abs(parsedDefaultBuyIn - preset) < 0.01
                                    ) {
                                        defaultBuyInText = "\(Int(preset))"
                                    }
                                }
                            }
                        }
                    }
                    .padding(.vertical, 2)
                } header: {
                    Text("默认初始分设置")
                } footer: {
                    Text("对局中点击玩家行的「+1份」会自动追加此分值；新加入玩家默认结算分 = 初始分（初始零和对齐）。")
                }

                if existingSettlement == nil {
                    quickPickPlayersSection
                }
            }
            .navigationTitle(existingSettlement == nil ? "新建多人对局" : "编辑多人对局")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(existingSettlement == nil ? "开局" : "保存") {
                        let finalLoc = location.trimmingCharacters(in: .whitespacesAndNewlines)

                        let initialPlayers: [SelectablePlayerCandidate]
                        if existingSettlement != nil {
                            initialPlayers = []
                        } else if !allCandidates.isEmpty {
                            initialPlayers = allCandidates.filter { selectedPlayerNames.contains($0.name) }
                        } else if includeDefaultMeWhenNoHistory {
                            initialPlayers = [SelectablePlayerCandidate(name: defaultMeDisplayName, isMe: true)]
                        } else {
                            initialPlayers = []
                        }

                        onSave(date, finalLoc, parsedDefaultBuyIn, parsedDuration, initialPlayers)
                        AppTheme.hapticImpact()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                guard !didInitialize else { return }
                didInitialize = true
                if let existing = existingSettlement {
                    date = existing.date
                    location = existing.location
                    defaultBuyInText = "\(Int(existing.defaultBuyIn.rounded()))"
                    durationText = abs(existing.durationHours.rounded() - existing.durationHours) < 0.01
                        ? "\(Int(existing.durationHours.rounded()))"
                        : String(format: "%.1f", existing.durationHours)
                } else {
                    date = Date()
                    location = ""
                    durationText = abs(preferences.defaultDurationHours.rounded() - preferences.defaultDurationHours) < 0.01
                        ? "\(Int(preferences.defaultDurationHours.rounded()))"
                        : String(format: "%.1f", preferences.defaultDurationHours)
                    defaultBuyInText = "200"
                    // Pre-select players from the most recent table for 1-tap start
                    selectedPlayerNames = Set(lastGamePlayers.map(\.name))
                }
            }
        }
    }

    @ViewBuilder
    private var quickPickPlayersSection: some View {
        if allCandidates.isEmpty {
            Section("初始参局玩家") {
                Toggle("自动把「\(defaultMeDisplayName)」加入本局（默认配平）", isOn: $includeDefaultMeWhenNoHistory)
            }
        } else {
            Section {
                if !lastGamePlayers.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("最近一局玩家（已选 \(selectedPlayerNames.count) 人）")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button("全选上一局") {
                                AppTheme.hapticSelection()
                                selectedPlayerNames = Set(lastGamePlayers.map(\.name))
                            }
                            .font(.caption.weight(.semibold))
                            .buttonStyle(.plain)
                            .foregroundStyle(Color.accentColor)

                            Text("·")
                                .foregroundStyle(.secondary)

                            Button("清空") {
                                AppTheme.hapticSelection()
                                selectedPlayerNames.removeAll()
                            }
                            .font(.caption)
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                        }

                        playerWrapChips(lastGamePlayers)
                    }
                    .padding(.vertical, 4)
                }

                if !otherHistoricalPlayers.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("更多历史好友")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)

                        playerWrapChips(otherHistoricalPlayers)
                    }
                    .padding(.vertical, 4)
                }
            } header: {
                Text("快速带入历史玩家")
            } footer: {
                Text("选中的玩家开局后将自动加入，且默认结算分 = 初始分（\(AppFormatters.plainCurrency(parsedDefaultBuyIn))），无需重复输入。")
            }
        }
    }

    private func playerWrapChips(_ candidates: [SelectablePlayerCandidate]) -> some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 82), spacing: 8)],
            alignment: .leading,
            spacing: 8
        ) {
            ForEach(candidates) { candidate in
                let isSelected = selectedPlayerNames.contains(candidate.name)
                Button {
                    AppTheme.hapticSelection()
                    if isSelected {
                        selectedPlayerNames.remove(candidate.name)
                    } else {
                        selectedPlayerNames.insert(candidate.name)
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "plus.circle")
                            .font(.caption2)
                        Text(candidate.name)
                            .font(.caption.weight(isSelected ? .semibold : .regular))
                            .lineLimit(1)
                    }
                    .foregroundStyle(isSelected ? .white : .primary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity)
                    .background(
                        Capsule(style: .continuous)
                            .fill(isSelected ? Color.accentColor : AppTheme.tertiaryBackground)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func chip(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            AppTheme.hapticSelection()
            action()
        } label: {
            Text(title)
                .font(.caption.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? .white : .primary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    Capsule(style: .continuous)
                        .fill(selected ? Color.accentColor : AppTheme.tertiaryBackground)
                )
        }
        .buttonStyle(.plain)
    }
}
