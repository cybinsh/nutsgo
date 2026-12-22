import SwiftUI
import SwiftData

struct SettlementListContentView: View {
    let settlements: [GameSettlement]
    let onSelectSettlement: (GameSettlement) -> Void
    let onRequestNewSettlement: () -> Void
    let onDuplicateSettlement: (GameSettlement) -> Void
    let onDeleteSettlement: (GameSettlement) -> Void
    var isEditing: Bool = false
    var selectedSettlementIDs: Binding<Set<UUID>> = .constant([])

    @Environment(AppPreferences.self) private var preferences
    @Environment(\.colorScheme) private var colorScheme

    @State private var settlementToDelete: GameSettlement? = nil
    @State private var suppressTapUntil: Date = .distantPast

    private var groupedByMonth: [(monthKey: String, settlements: [GameSettlement])] {
        let sorted = settlements.sorted { lhs, rhs in
            if lhs.date != rhs.date { return lhs.date > rhs.date }
            return lhs.createdAt > rhs.createdAt
        }
        let grouped = Dictionary(grouping: sorted) { Self.monthKey(for: $0.date) }
        return grouped.keys.sorted(by: >).map { key in
            (monthKey: key, settlements: grouped[key] ?? [])
        }
    }

    var body: some View {
        Group {
            if settlements.isEmpty {
                emptyHistoryView
            } else {
                historyListView
            }
        }
        .alert(
            L10n.tr("settlement_list.delete.title", fallback: "确认删除这场多人对局？"),
            isPresented: Binding(
                get: { settlementToDelete != nil },
                set: { if !$0 { settlementToDelete = nil } }
            ),
            presenting: settlementToDelete
        ) { target in
            Button(L10n.tr("common.delete", fallback: "删除"), role: .destructive) {
                onDeleteSettlement(target)
                settlementToDelete = nil
            }
            Button(L10n.tr("common.cancel", fallback: "取消"), role: .cancel) {
                settlementToDelete = nil
            }
        } message: { target in
            Text(L10n.fmt("settlement_list.delete.msg", fallback: "%@ 的对局记录和本地存档文件将被删除，无法撤销。", target.displayTitle))
        }
    }

    // MARK: - Root Views

    private var emptyHistoryView: some View {
        ScrollView {
            EmptyStateView(
                title: L10n.tr("settlement_list.empty.title", fallback: "还没有多人对局记录"),
                subtitle: L10n.tr("settlement_list.empty.sub", fallback: "新建一场多人对局，记录每位玩家的初始手数与结束分，总分不平时一键按比例配平并生成积分冲抵方案。"),
                buttonTitle: L10n.tr("settlement_list.empty.btn", fallback: "记录新 Session"),
                action: {
                    AppTheme.hapticImpact()
                    onRequestNewSettlement()
                }
            )
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
        .background(AppTheme.groupedBackground)
    }

    private var historyListView: some View {
        List {
            ForEach(groupedByMonth, id: \.monthKey) { group in
                Section {
                    ForEach(group.settlements) { settlement in
                        settlementHistoryRow(settlement)
                    }
                } header: {
                    HStack {
                        Text(L10n.fmt("settlement_list.month_header", fallback: "%@ · %lld 局", AppFormatters.monthTitle(group.monthKey), group.settlements.count))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .textCase(nil)
                }
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(12)
        .contentMargins(.top, 0, for: .scrollContent)
    }

    private func toggleSelection(for settlement: GameSettlement) {
        AppTheme.hapticSelection()
        var current = selectedSettlementIDs.wrappedValue
        if current.contains(settlement.id) {
            current.remove(settlement.id)
        } else {
            current.insert(settlement.id)
        }
        selectedSettlementIDs.wrappedValue = current
    }

    private func settlementHistoryRow(_ settlement: GameSettlement) -> some View {
        let isSelected = selectedSettlementIDs.wrappedValue.contains(settlement.id)
        let records = settlement.playerRecords
        let summary = SettlementEngine.summary(for: records)
        let meRecord = records.first(where: \.isMe)
        let trimmedLocation = settlement.location.trimmingCharacters(in: .whitespacesAndNewlines)
        let slashDate = Self.formatSlashDate(settlement.date)
        let playerNamesPreview = settlement.sortedPlayers
            .map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: (L10n.isChinese || L10n.resolvedCode == "ja") ? "、" : ", ")

        let barColor: Color = settlement.endedAt == nil
            ? .green
            : Color.secondary.opacity(0.45)

        let meNetColor: Color = {
            guard let meRecord else { return .secondary }
            return AppTheme.profitColor(
                for: meRecord.finalNet,
                scheme: preferences.profitColorScheme,
                colorScheme: colorScheme
            )
        }()

        let durationText: String = {
            if settlement.endedAt != nil {
                return String(format: "%.1fh", max(settlement.durationHours, 0))
            }
            return L10n.tr("settlement_list.in_progress", fallback: "进行中")
        }()

        return Group {
            if isEditing {
                Button {
                    toggleSelection(for: settlement)
                } label: {
                    HStack(alignment: .center, spacing: 10) {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(isSelected ? Color.accentColor : Color.secondary.opacity(0.5))
                            .contentTransition(.symbolEffect(.replace))

                        VStack(alignment: .leading, spacing: 8) {
                            settlementRowHeader(
                                trimmedLocation: trimmedLocation,
                                slashDate: slashDate,
                                durationText: durationText,
                                summary: summary,
                                meRecord: meRecord,
                                meNetColor: meNetColor,
                                barColor: barColor,
                                showChevron: false
                            )

                            if !settlement.players.isEmpty {
                                Divider()
                                    .opacity(0.45)

                                Text(playerNamesPreview.isEmpty
                                     ? L10n.fmt("settlement_list.players_count", fallback: "%lld 位玩家", settlement.players.count)
                                     : playerNamesPreview)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.primary)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Button {
                        guard settlementToDelete == nil, Date() >= suppressTapUntil else { return }
                        onSelectSettlement(settlement)
                    } label: {
                        settlementRowHeader(
                            trimmedLocation: trimmedLocation,
                            slashDate: slashDate,
                            durationText: durationText,
                            summary: summary,
                            meRecord: meRecord,
                            meNetColor: meNetColor,
                            barColor: barColor,
                            showChevron: true
                        )
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.primary)

                    if !settlement.players.isEmpty {
                        Divider()
                            .opacity(0.45)

                        HStack(alignment: .center, spacing: 8) {
                            Text(playerNamesPreview.isEmpty
                                 ? L10n.fmt("settlement_list.players_count", fallback: "%lld 位玩家", settlement.players.count)
                                 : playerNamesPreview)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)

                            Spacer(minLength: 6)

                            Button {
                                guard settlementToDelete == nil, Date() >= suppressTapUntil else { return }
                                AppTheme.hapticImpact()
                                onDuplicateSettlement(settlement)
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "doc.on.doc")
                                    Text(L10n.tr("settlement_list.duplicate", fallback: "复制开新局"))
                                }
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Color.accentColor)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(Color.accentColor.opacity(0.12))
                                )
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }
                .contentShape(Rectangle())
                .simultaneousGesture(
                    LongPressGesture(minimumDuration: 0.32, maximumDistance: 8)
                        .onEnded { _ in
                            suppressTapUntil = Date().addingTimeInterval(0.6)
                            AppTheme.hapticMediumImpact()
                            settlementToDelete = settlement
                        }
                )
            }
        }
        .padding(.vertical, 4)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if !isEditing {
                Button {
                    settlementToDelete = settlement
                } label: {
                    Label(L10n.tr("common.delete", fallback: "删除"), systemImage: "trash")
                }
                .tint(.red)
            }
        }
    }

    private func settlementRowHeader(
        trimmedLocation: String,
        slashDate: String,
        durationText: String,
        summary: SettlementSummary,
        meRecord: SettlementPlayerRecord?,
        meNetColor: Color,
        barColor: Color,
        showChevron: Bool
    ) -> some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(barColor)
                .frame(width: 3.5, height: 38)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(trimmedLocation.isEmpty ? slashDate : trimmedLocation)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Text(L10n.fmt("settlement_list.player_pill", fallback: "%lld 人", summary.playerCount))
                        .font(.caption2.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            Capsule(style: .continuous)
                                .fill(AppTheme.tertiaryBackground)
                        )
                }

                HStack(spacing: 5) {
                    if !trimmedLocation.isEmpty {
                        Text(slashDate)
                        Text("·")
                    }
                    Text(durationText)
                }
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 4) {
                if let meRecord {
                    Text(AppFormatters.signedCurrency(meRecord.finalNet))
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(meNetColor)
                }

                statusPill(summary: summary)
            }

            if showChevron {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func statusColor(for summary: SettlementSummary) -> Color {
        if summary.playerCount == 0 { return .secondary }
        if summary.isSettled { return .green }
        switch summary.discrepancyState {
        case .shortage: return .orange
        case .surplus: return .blue
        case .balanced: return .green
        }
    }

    private func statusPill(summary: SettlementSummary) -> some View {
        let text: String
        let color = statusColor(for: summary)

        if summary.playerCount == 0 {
            text = L10n.tr("settlement_list.status.pending", fallback: "待录入")
        } else if summary.isSettled {
            text = summary.hasAdjustments
                ? L10n.tr("settlement_list.status.adjusted", fallback: "已配平")
                : L10n.tr("settlement_list.status.balanced", fallback: "已对齐")
        } else {
            switch summary.discrepancyState {
            case .shortage(let amount):
                text = L10n.fmt("settlement_list.status.short", fallback: "少 %@", AppFormatters.plainCurrency(amount))
            case .surplus(let amount):
                text = L10n.fmt("settlement_list.status.surplus", fallback: "多 %@", AppFormatters.plainCurrency(amount))
            case .balanced:
                text = L10n.tr("settlement_list.status.balanced", fallback: "已对齐")
            }
        }

        return Text(text)
            .font(.caption2.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(
                Capsule(style: .continuous)
                    .fill(color.opacity(0.14))
            )
    }

    private static func monthKey(for date: Date) -> String {
        let components = Calendar.current.dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", components.year ?? 2026, components.month ?? 1)
    }

    private static func formatSlashDate(_ date: Date) -> String {
        let components = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d/%02d/%02d", components.year ?? 2026, components.month ?? 1, components.day ?? 1)
    }
}
