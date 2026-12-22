import SwiftUI
import SwiftData
import UIKit
import Photos

private enum InlinePlayerField: Hashable {
    case name(UUID)
    case customPerHand
    case location
}

private struct ShareImagePayload: Identifiable {
    let id = UUID()
    let title: String
    let image: UIImage
}

struct SettlementDetailView: View {
    let settlement: GameSettlement
    let sessions: [GameSession]
    let suggestedLocations: [String]
    var locationLastPerHand: [String: Double] = [:]
    let lastGamePlayerCandidates: [SelectablePlayerCandidate]
    let otherHistoricalPlayerCandidates: [SelectablePlayerCandidate]
    let onSaveAndPersist: (GameSettlement) -> Void
    let onMarkEdited: (GameSettlement) -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale

    @FocusState private var focusedField: InlinePlayerField?
    @State private var swipedRowID: UUID? = nil
    @State private var showCustomPerHandEditor: Bool = false
    @State private var customPerHandText: String = ""
    @State private var locationText: String = ""
    @State private var didInitializeGameInfo: Bool = false
    @State private var showBalancePreview: Bool = false
    @State private var shareImagePayload: ShareImagePayload? = nil
    @State private var isExportingShareImage: Bool = false
    @State private var copiedFeedback: Bool = false
    @State private var actionToastMessage: String? = nil
    @State private var savePhotoErrorMessage: String? = nil
    @State private var pendingSaveTask: Task<Void, Never>? = nil
    @State private var hasPendingChanges: Bool = false

    private var effectivePerHand: Double {
        settlement.defaultBuyIn > 0 ? settlement.defaultBuyIn : 200
    }

    private var navigationTitleText: String {
        L10n.fmt("settlement.nav_title_dated", fallback: "%@ Session", AppFormatters.fullDate(settlement.date))
    }

    var body: some View {
        let records = settlement.playerRecords
        let summary = SettlementEngine.summary(for: records)
        let transfers = summary.isSettled ? SettlementEngine.computeTransfers(for: records) : []

        ScrollView {
            VStack(spacing: 18) {
                playersCard()
                gameInfoCard()
                reconciliationHeroCard(summary: summary)

                if summary.isSettled && !transfers.isEmpty {
                    transfersCard(records: records, summary: summary, transfers: transfers)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .onAppear {
            guard !didInitializeGameInfo else { return }
            locationText = settlement.location
            didInitializeGameInfo = true
        }
        .onChange(of: focusedField) { _, newValue in
            if newValue != nil && swipedRowID != nil {
                closeSwipedRow()
            }
        }
        .onDisappear {
            flushSaveIfNeeded()
        }
        .background(AppTheme.groupedBackground)
        .navigationTitle(navigationTitleText)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(navigationTitleText)
                    .font(.headline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }

            ToolbarItemGroup(placement: .topBarTrailing) {
                Menu {
                    Button {
                        let text = makeShareText(records: records, summary: summary, transfers: transfers)
                        copyToClipboard(text)
                        AppTheme.hapticImpact()
                        triggerCopiedFeedback()
                        showActionToast(L10n.tr("settlement.toast.copied_text", fallback: "已复制战绩文字"))
                    } label: {
                        Label(
                            copiedFeedback
                                ? L10n.tr("settlement.toast.copied_text", fallback: "已复制战绩文字")
                                : L10n.tr("settlement.menu.copy_text", fallback: "保存战绩为文字"),
                            systemImage: copiedFeedback ? "checkmark" : "doc.on.doc"
                        )
                    }

                    Button {
                        dismissAllKeyboards()
                        generateShareImageAndPresent(records: records, summary: summary, transfers: transfers)
                    } label: {
                        Label(L10n.tr("settlement.menu.preview_image", fallback: "保存战绩为图片"), systemImage: "photo")
                    }

                    Button {
                        dismissAllKeyboards()
                        saveShareImageToDevice(records: records, summary: summary, transfers: transfers)
                    } label: {
                        Label(L10n.tr("settlement.menu.save_image", fallback: "下载战绩图片到手机"), systemImage: "square.and.arrow.down")
                    }
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel(L10n.tr("settlement.menu.export_a11y", fallback: "导出与保存积分汇总"))
            }

            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button(L10n.tr("common.done", fallback: "完成")) {
                    if focusedField == .customPerHand {
                        commitCustomPerHand()
                    } else {
                        focusedField = nil
                    }
                }
                .fontWeight(.semibold)
            }
        }
        .sheet(isPresented: $showBalancePreview) {
            let result = SettlementEngine.proposeProportionalBalance(for: settlement.playerRecords)
            BalancePreviewSheet(proposalResult: result) { proposal in
                applyProposal(proposal)
            }
        }
        .sheet(item: $shareImagePayload) { payload in
            SettlementShareImagePreviewSheet(
                title: payload.title,
                image: payload.image
            )
        }
        .overlay(alignment: .top) {
            if let message = actionToastMessage {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.green)
                    Text(message)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(
                    Capsule(style: .continuous)
                        .fill(.ultraThinMaterial)
                        .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
                )
                .padding(.top, 10)
                .allowsHitTesting(false)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .alert(
            L10n.tr("settlement.photo.error_title", fallback: "无法保存图片"),
            isPresented: Binding(
                get: { savePhotoErrorMessage != nil },
                set: { if !$0 { savePhotoErrorMessage = nil } }
            )
        ) {
            Button(L10n.tr("common.ok", fallback: "知道了"), role: .cancel) {
                savePhotoErrorMessage = nil
            }
        } message: {
            Text(savePhotoErrorMessage ?? "")
        }
    }

    // MARK: - Section Header Helper

    private func moduleSection<Trailing: View, Content: View>(
        title: String,
        @ViewBuilder trailing: () -> Trailing = { EmptyView() },
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .center, spacing: 8) {
                Text(title)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.primary)

                Spacer(minLength: 8)

                trailing()
            }
            .padding(.horizontal, 4)

            content()
        }
    }

    // MARK: - 0. 对局信息

    private func gameInfoCard() -> some View {
        moduleSection(title: L10n.tr("editor.section.info", fallback: "对局信息")) {
            if let endedAt = settlement.endedAt {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.caption2)
                        .foregroundStyle(.green)
                    Text(L10n.fmt(
                        "settlement.info.ended_badge",
                        fallback: "开局 %@ · 已结束 %@h",
                        Self.formatTime(settlement.createdAt),
                        Self.formatOneDecimalHours(settlement.durationHours)
                    ))
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .accessibilityLabel(L10n.fmt(
                    "settlement.info.ended_a11y",
                    fallback: "对局已结束，时长 %@ 小时，结束于 %@",
                    Self.formatOneDecimalHours(settlement.durationHours),
                    Self.formatTime(endedAt)
                ))
            } else {
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    HStack(spacing: 5) {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 6, height: 6)
                        Text(L10n.fmt(
                            "settlement.info.live_badge",
                            fallback: "开局 %@ · %@",
                            Self.formatTime(settlement.createdAt),
                            Self.formatLiveElapsed(from: settlement.createdAt, to: context.date)
                        ))
                            .font(.caption.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
        } content: {
            VStack(alignment: .leading, spacing: 11) {
                // 日期（YYYY/MM/DD，点击弹出系统气泡日历）
                SlashDatePicker(
                    title: L10n.tr("common.date", fallback: "日期"),
                    titleFont: .subheadline.weight(.medium),
                    titleColor: .secondary,
                    date: settlement.date
                ) { newDate in
                    guard !Calendar.current.isDate(settlement.date, inSameDayAs: newDate) else { return }
                    settlement.date = newDate
                    onMarkEdited(settlement)
                    hasPendingChanges = true
                    flushSaveIfNeeded()
                }

                Divider()
                    .opacity(0.5)

                // 地点（可选 + 历史地点快捷选择，选中后同步最近一次每手积分）
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .center, spacing: 8) {
                        Text(L10n.tr("common.location", fallback: "地点"))
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)

                        Spacer()

                        TextField(L10n.tr("settlement.info.location_placeholder", fallback: "选填，可自行输入"), text: $locationText)
                            .font(.subheadline.weight(.medium))
                            .multilineTextAlignment(.trailing)
                            .focused($focusedField, equals: .location)
                            .submitLabel(.done)
                            .onChange(of: locationText) { _, newValue in
                                guard didInitializeGameInfo else { return }
                                updateLocation(to: newValue)
                            }
                    }

                    if !suggestedLocations.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(suggestedLocations, id: \.self) { loc in
                                    let trimmedCurrent = locationText.trimmingCharacters(in: .whitespacesAndNewlines)
                                    let isSelected = trimmedCurrent == loc
                                    infoChip(title: loc, selected: isSelected) {
                                        selectHistoricalLocation(loc)
                                    }
                                }
                            }
                        }
                    }
                }

                Divider()
                    .opacity(0.5)

                endGameControlArea()
            }
            .appCard(padding: 14)
        }
    }

    private func infoChip(
        title: String,
        selected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            AppTheme.hapticSelection()
            action()
        } label: {
            Text(title)
                .font(.caption.weight(selected ? .semibold : .medium))
                .monospacedDigit()
                .foregroundStyle(selected ? .white : .primary)
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    Capsule(style: .continuous)
                        .fill(selected ? Color.accentColor : AppTheme.tertiaryBackground)
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - 1. 全员积分

    private func playersCard() -> some View {
        let sorted = settlement.sortedPlayers
        let perHand = effectivePerHand

        return moduleSection(title: L10n.tr("settlement.section.players", fallback: "全员积分")) {
            Text(L10n.fmt("settlement.players.subtitle", fallback: "%lld 人 · 左滑删除", sorted.count))
                .font(.caption.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        } content: {
            VStack(alignment: .leading, spacing: 10) {
                perHandSelectorBar(perHand: perHand)

                if sorted.isEmpty {
                    Text(L10n.tr("settlement.players.empty", fallback: "点击下方「新增玩家」添加第一行，直接输入名称、初始手数与结束分。"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 18)
                } else {
                    HStack(spacing: 6) {
                        Text(L10n.tr("settlement.col.name", fallback: "名称"))
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(L10n.tr("settlement.col.buyin_hands", fallback: "初始(手)"))
                            .frame(width: 70, alignment: .center)
                        Text(L10n.tr("settlement.col.cashout", fallback: "结束分"))
                            .frame(width: 72, alignment: .trailing)
                        Text(L10n.tr("settlement.col.net", fallback: "净分"))
                            .frame(width: 58, alignment: .trailing)
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)

                    VStack(spacing: 0) {
                        ForEach(Array(sorted.enumerated()), id: \.element.id) { index, player in
                            VStack(spacing: 0) {
                                SwipeToDeleteRow(
                                    rowID: player.id,
                                    openRowID: $swipedRowID,
                                    onDelete: {
                                        deletePlayer(player)
                                    }
                                ) {
                                    InlineSettlementPlayerRow(
                                        player: player,
                                        perHandBuyIn: perHand,
                                        profitColorScheme: preferences.profitColorScheme,
                                        focusedField: $focusedField,
                                        onAnyFieldFocused: {
                                            closeSwipedRow()
                                        },
                                        onChangeName: { newName in
                                            updatePlayerName(player, to: newName)
                                        },
                                        onChangeBuyIn: { newBuyIn in
                                            updatePlayerBuyIn(player, to: newBuyIn)
                                        },
                                        onQuickAddHand: {
                                            addOneHand(for: player)
                                        },
                                        onChangeCashOut: { newCashOut in
                                            updatePlayerCashOut(player, to: newCashOut)
                                        }
                                    )
                                    .padding(.vertical, 6)
                                }

                                if index < sorted.count - 1 {
                                    Divider()
                                        .opacity(0.5)
                                }
                            }
                            .transition(.asymmetric(
                                insertion: .opacity.combined(with: .move(edge: .top)),
                                removal: .opacity
                            ))
                        }
                    }
                }

                Button {
                    appendNewPlayerRow()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "plus.circle.fill")
                            .font(.subheadline.weight(.semibold))
                        Text(L10n.tr("settlement.add_player", fallback: "新增玩家"))
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(Color.accentColor)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.accentColor.opacity(0.11))
                    )
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
            .appCard(padding: 14)
        }
    }

    // MARK: - Top Selector: 每手

    private static let perHandPresets: [Double] = [200, 400, 800, 2000, 4000]

    private func perHandSelectorBar(perHand: Double) -> some View {
        let isPresetSelected = Self.perHandPresets.contains { abs($0 - perHand) < 0.001 }
        let isCustomPerHand = !isPresetSelected

        return VStack(spacing: 8) {
            HStack(spacing: 8) {
                Text(L10n.tr("settlement.per_hand", fallback: "每手"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Self.perHandPresets, id: \.self) { preset in
                            let selected = abs(perHand - preset) < 0.001 && !showCustomPerHandEditor
                            selectorChip(title: "\(Int(preset))", selected: selected) {
                                showCustomPerHandEditor = false
                                if focusedField == .customPerHand { focusedField = nil }
                                updatePerHandBuyIn(to: preset)
                            }
                        }

                        selectorChip(
                            title: isCustomPerHand
                                ? L10n.fmt("common.custom_value", fallback: "自定义 %@", AppFormatters.plainCurrency(perHand))
                                : L10n.tr("common.custom", fallback: "自定义"),
                            selected: isCustomPerHand || showCustomPerHandEditor
                        ) {
                            withAnimation(.snappy(duration: 0.2)) {
                                showCustomPerHandEditor.toggle()
                            }
                            if showCustomPerHandEditor {
                                customPerHandText = Self.formatEditableNumber(perHand)
                                focusedField = .customPerHand
                            } else if focusedField == .customPerHand {
                                focusedField = nil
                            }
                        }
                    }
                }
            }

            if showCustomPerHandEditor {
                HStack(spacing: 8) {
                    Text(L10n.tr("settlement.per_hand_points", fallback: "每手积分"))
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    TextField(L10n.tr("settlement.per_hand_placeholder", fallback: "例如 500"), text: $customPerHandText)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold))
                        .monospacedDigit()
                        .keyboardType(.decimalPad)
                        .focused($focusedField, equals: .customPerHand)
                        .submitLabel(.done)
                        .onSubmit { commitCustomPerHand() }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(AppTheme.cardBackground)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .strokeBorder(Color.accentColor.opacity(0.65), lineWidth: 1)
                                )
                        )

                    Button(L10n.tr("common.confirm", fallback: "确定")) {
                        commitCustomPerHand()
                    }
                    .font(.caption.weight(.semibold))
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(AppTheme.tertiaryBackground.opacity(0.75))
        )
    }

    private func selectorChip(
        title: String,
        selected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            AppTheme.hapticSelection()
            action()
        } label: {
            Text(title)
                .font(.caption.weight(selected ? .semibold : .medium))
                .monospacedDigit()
                .foregroundStyle(selected ? .white : .primary)
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    Capsule(style: .continuous)
                        .fill(selected ? Color.accentColor : AppTheme.cardBackground)
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - 2. 配平助手

    private func reconciliationHeroCard(summary: SettlementSummary) -> some View {
        moduleSection(title: L10n.tr("settlement.section.reconcile", fallback: "配平助手")) {
            EmptyView()
        } content: {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 0) {
                    summaryColumn(
                        title: L10n.tr("settlement.total_buyin", fallback: "总初始分"),
                        value: AppFormatters.plainCurrency(summary.totalBuyIn),
                        color: .primary
                    )

                    Divider().frame(height: 32)

                    summaryColumn(
                        title: L10n.tr("settlement.total_cashout", fallback: "总结束分"),
                        value: AppFormatters.plainCurrency(summary.totalCashOut),
                        color: .primary
                    )

                    Divider().frame(height: 32)

                    summaryColumn(
                        title: discrepancyColumnTitle(summary),
                        value: discrepancyColumnValue(summary),
                        color: discrepancyColumnColor(summary)
                    )
                }

                Divider()

                statusActionArea(summary: summary)
            }
            .appCard(padding: 16)
        }
    }

    @ViewBuilder
    private func endGameControlArea() -> some View {
        if let endedAt = settlement.endedAt {
            HStack(spacing: 10) {
                Image(systemName: "flag.checkered.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.green)

                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.fmt("settlement.timer.ended_title", fallback: "对局已结束 · 共 %@ 小时", Self.formatOneDecimalHours(settlement.durationHours)))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.primary)

                    Text(L10n.fmt("settlement.timer.ended_range", fallback: "开局 %@ – 结束 %@", Self.formatTime(settlement.createdAt), Self.formatTime(endedAt)))
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button(L10n.tr("settlement.timer.resume", fallback: "继续计时")) {
                    resumeGameTimer()
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.accentColor)
                .buttonStyle(.plain)
            }
        } else {
            HStack(spacing: 10) {
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    let liveHours = Self.roundedElapsedHours(from: settlement.createdAt, to: context.date)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.tr("settlement.timer.live_title", fallback: "本局进行中"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text(L10n.fmt("settlement.timer.live_sub", fallback: "当前已进行约 %@ 小时（开局 %@）", Self.formatOneDecimalHours(liveHours), Self.formatTime(settlement.createdAt)))
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer(minLength: 8)

                Button {
                    finishGameNow()
                } label: {
                    Label(L10n.tr("settlement.timer.end_btn", fallback: "结束对局"), systemImage: "flag.checkered")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
            }
        }
    }

    private func summaryColumn(title: String, value: String, color: Color) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(.title3, design: .rounded, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
    }

    private func discrepancyColumnTitle(_ summary: SettlementSummary) -> String {
        if summary.isSettled && summary.hasAdjustments {
            return L10n.tr("settlement.diff.after_adj", fallback: "配平后差额")
        }
        switch summary.discrepancyState {
        case .balanced: return L10n.tr("settlement.diff.balanced", fallback: "差额")
        case .shortage: return L10n.tr("settlement.diff.shortage", fallback: "分差缺口")
        case .surplus: return L10n.tr("settlement.diff.surplus", fallback: "分差盈余")
        }
    }

    private func discrepancyColumnValue(_ summary: SettlementSummary) -> String {
        if summary.isSettled {
            return "0"
        }
        switch summary.discrepancyState {
        case .balanced:
            return "0"
        case .shortage(let amount):
            return "-\(AppFormatters.plainCurrency(amount))"
        case .surplus(let amount):
            return "+\(AppFormatters.plainCurrency(amount))"
        }
    }

    private func discrepancyColumnColor(_ summary: SettlementSummary) -> Color {
        if summary.playerCount == 0 { return .secondary }
        if summary.isSettled { return .green }
        switch summary.discrepancyState {
        case .balanced: return .green
        case .shortage: return .orange
        case .surplus: return .blue
        }
    }

    @ViewBuilder
    private func statusActionArea(summary: SettlementSummary) -> some View {
        if summary.playerCount == 0 {
            HStack(spacing: 8) {
                Image(systemName: "person.badge.plus")
                    .foregroundStyle(.secondary)
                Text(L10n.tr("settlement.status.add_players_hint", fallback: "在上方添加玩家并填写初始手数与结束分"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        } else if summary.isSettled {
            HStack(spacing: 10) {
                Image(systemName: "checkmark.seal.fill")
                    .foregroundStyle(.green)

                VStack(alignment: .leading, spacing: 2) {
                    Text(summary.hasAdjustments
                         ? L10n.tr("settlement.status.settled_adj", fallback: "已按比例配平，全员总分已平")
                         : L10n.tr("settlement.status.settled_clean", fallback: "总分已平，无需配平"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)

                    if summary.hasAdjustments {
                        switch summary.discrepancyState {
                        case .shortage(let amount):
                            Text(L10n.fmt("settlement.status.settled_short_note", fallback: "原分差缺口 %@，已由正收益玩家按比例平摊", AppFormatters.plainCurrency(amount)))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        case .surplus(let amount):
                            Text(L10n.fmt("settlement.status.settled_surplus_note", fallback: "原分差盈余 %@，已按比例分给负收益玩家", AppFormatters.plainCurrency(amount)))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        case .balanced:
                            EmptyView()
                        }
                    }
                }

                Spacer()

                if summary.hasAdjustments {
                    Button(L10n.tr("settlement.undo_balance", fallback: "撤销配平")) {
                        AppTheme.hapticSelection()
                        onMarkEdited(settlement)
                        settlement.clearAdjustments()
                        hasPendingChanges = true
                        flushSaveIfNeeded()
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.orange)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                switch summary.discrepancyState {
                case .shortage(let amount):
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Text(L10n.fmt("settlement.status.shortage_desc", fallback: "总结束分比总初始分多出 %@（分差缺口），可由正收益玩家按比例平摊。", AppFormatters.plainCurrency(amount)))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Button {
                        AppTheme.hapticImpact()
                        showBalancePreview = true
                    } label: {
                        Label(L10n.tr("settlement.btn.balance_shortage", fallback: "一键按比例配平（正收益分摊）"), systemImage: "scale.3d")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)

                case .surplus(let amount):
                    HStack(spacing: 8) {
                        Image(systemName: "info.circle.fill")
                            .foregroundStyle(.blue)
                        Text(L10n.fmt("settlement.status.surplus_desc", fallback: "总初始分比总结束分多出 %@（分差盈余），可按比例分给负收益玩家。", AppFormatters.plainCurrency(amount)))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Button {
                        AppTheme.hapticImpact()
                        showBalancePreview = true
                    } label: {
                        Label(L10n.tr("settlement.btn.balance_surplus", fallback: "一键按比例配平（分给负收益）"), systemImage: "scale.3d")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    .buttonStyle(.borderedProminent)

                case .balanced:
                    EmptyView()
                }
            }
        }
    }

    // MARK: - 3. 最简结算方案

    private func transfersCard(
        records: [SettlementPlayerRecord],
        summary: SettlementSummary,
        transfers: [TransferInstruction]
    ) -> some View {
        moduleSection(title: L10n.tr("settlement.section.transfers", fallback: "积分冲抵方案")) {
            Button {
                let text = makeShareText(records: records, summary: summary, transfers: transfers)
                copyToClipboard(text)
                AppTheme.hapticImpact()
                triggerCopiedFeedback()
            } label: {
                Label(
                    copiedFeedback
                        ? L10n.tr("common.copied", fallback: "已复制")
                        : L10n.tr("settlement.copy_share", fallback: "复制发群"),
                    systemImage: copiedFeedback ? "checkmark" : "doc.on.doc"
                )
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Color.accentColor.opacity(0.14))
                    )
            }
            .buttonStyle(.plain)
        } content: {
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.fmt("settlement.transfers.summary", fallback: "共 %lld 笔积分冲抵即可完成本局对账", transfers.count))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                VStack(spacing: 0) {
                    ForEach(Array(transfers.enumerated()), id: \.element.id) { index, transfer in
                        HStack(spacing: 8) {
                            Text(transfer.fromName.isEmpty ? L10n.tr("settlement.unnamed_player", fallback: "未命名玩家") : transfer.fromName)
                                .font(.subheadline.weight(.semibold))
                            Image(systemName: "arrow.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Text(transfer.toName.isEmpty ? L10n.tr("settlement.unnamed_player", fallback: "未命名玩家") : transfer.toName)
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Text(AppFormatters.plainCurrency(transfer.amount))
                                .font(.system(.headline, design: .rounded, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(.primary)
                        }
                        .padding(.vertical, 9)

                        if index < transfers.count - 1 {
                            Divider().opacity(0.5)
                        }
                    }
                }
            }
            .appCard(padding: 16)
        }
    }

    // MARK: - Share Helpers

    private func makeShareText(
        records: [SettlementPlayerRecord],
        summary: SettlementSummary,
        transfers: [TransferInstruction]
    ) -> String {
        SettlementEngine.formatShareText(
            date: settlement.date,
            location: settlement.location,
            players: records,
            summary: summary,
            transfers: transfers
        )
    }

    private func renderShareImage(
        records: [SettlementPlayerRecord],
        summary: SettlementSummary,
        transfers: [TransferInstruction]
    ) -> UIImage? {
        let cardView = SettlementShareCardView(
            title: settlement.displayTitle,
            perHandBuyIn: effectivePerHand,
            endedDurationHours: settlement.endedAt != nil ? settlement.durationHours : nil,
            players: records,
            summary: summary,
            transfers: transfers,
            profitColorScheme: preferences.profitColorScheme
        )
        .environment(\.colorScheme, colorScheme)

        let renderer = ImageRenderer(content: cardView)
        renderer.scale = min(max(displayScale, 2.0), 3.0)
        renderer.proposedSize = ProposedViewSize(width: 390, height: nil)
        return renderer.uiImage
    }

    private func generateShareImageAndPresent(
        records: [SettlementPlayerRecord],
        summary: SettlementSummary,
        transfers: [TransferInstruction]
    ) {
        guard !isExportingShareImage else { return }
        isExportingShareImage = true
        let title = settlement.displayTitle
        // Let the toolbar Menu finish its UIKit dismissal animation before rendering & presenting
        // the preview sheet, preventing UIContextMenu + Sheet transition collisions on iOS.
        Task { @MainActor in
            defer { isExportingShareImage = false }
            try? await Task.sleep(for: .milliseconds(140))
            if let image = renderShareImage(records: records, summary: summary, transfers: transfers) {
                shareImagePayload = ShareImagePayload(title: title, image: image)
            }
        }
    }

    private func saveShareImageToDevice(
        records: [SettlementPlayerRecord],
        summary: SettlementSummary,
        transfers: [TransferInstruction]
    ) {
        guard !isExportingShareImage else { return }
        isExportingShareImage = true
        Task { @MainActor in
            defer { isExportingShareImage = false }
            try? await Task.sleep(for: .milliseconds(140))
            guard let image = renderShareImage(records: records, summary: summary, transfers: transfers) else {
                savePhotoErrorMessage = L10n.tr("settlement.photo.render_failed", fallback: "无法生成汇总图片，请稍后重试。")
                return
            }
            do {
                try await SettlementPhotoSaver.save(image: image)
                AppTheme.hapticImpact()
                showActionToast(L10n.tr("settlement.toast.saved_photo", fallback: "已保存图片到手机相册"))
            } catch {
                savePhotoErrorMessage = error.localizedDescription
            }
        }
    }

    private func showActionToast(_ message: String) {
        withAnimation(.snappy(duration: 0.22)) {
            actionToastMessage = message
        }
        Task {
            try? await Task.sleep(for: .seconds(2.2))
            if actionToastMessage == message {
                withAnimation(.snappy(duration: 0.22)) {
                    actionToastMessage = nil
                }
            }
        }
    }

    private func triggerCopiedFeedback() {
        copiedFeedback = true
        Task {
            try? await Task.sleep(for: .seconds(2))
            copiedFeedback = false
        }
    }

    private func dismissAllKeyboards() {
        focusedField = nil
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func closeSwipedRow() {
        guard swipedRowID != nil else { return }
        withAnimation(.snappy(duration: 0.2)) {
            swipedRowID = nil
        }
    }

    // MARK: - Mutations

    private func scheduleSave() {
        onMarkEdited(settlement)
        hasPendingChanges = true
        pendingSaveTask?.cancel()
        pendingSaveTask = Task {
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            flushSaveIfNeeded()
        }
    }

    private func flushSaveIfNeeded() {
        pendingSaveTask?.cancel()
        pendingSaveTask = nil
        guard hasPendingChanges else { return }
        hasPendingChanges = false
        autoSyncMeToPersonalLedger()
        onSaveAndPersist(settlement)
    }

    private func updateLocation(to newValue: String) {
        let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard settlement.location != trimmed else { return }
        settlement.location = trimmed
        scheduleSave()
    }

    private func selectHistoricalLocation(_ location: String) {
        let current = locationText.trimmingCharacters(in: .whitespacesAndNewlines)
        if current == location {
            locationText = ""
            updateLocation(to: "")
            return
        }
        locationText = location
        settlement.location = location
        if let lastPerHand = locationLastPerHand[location],
           lastPerHand > 0,
           abs(effectivePerHand - lastPerHand) > 0.0001 {
            showCustomPerHandEditor = false
            updatePerHandBuyIn(to: lastPerHand)
        } else {
            scheduleSave()
        }
    }

    private func finishGameNow() {
        let now = Date()
        let hours = Self.roundedElapsedHours(from: settlement.createdAt, to: now)
        withAnimation(.snappy(duration: 0.22)) {
            settlement.endedAt = now
            settlement.durationHours = hours
        }
        onMarkEdited(settlement)
        hasPendingChanges = true
        flushSaveIfNeeded()
        AppTheme.hapticImpact()
        if settlement.sortedPlayers.contains(where: \.isMe) {
            showActionToast(L10n.tr("settlement.toast.ended_auto_saved", fallback: "已结束对局，个人战绩已自动保存"))
        } else {
            showActionToast(L10n.tr("settlement.toast.ended", fallback: "已结束对局"))
        }
    }

    private func resumeGameTimer() {
        withAnimation(.snappy(duration: 0.22)) {
            settlement.endedAt = nil
        }
        onMarkEdited(settlement)
        hasPendingChanges = true
        flushSaveIfNeeded()
        AppTheme.hapticSelection()
    }

    private static func roundedElapsedHours(from start: Date, to end: Date) -> Double {
        let elapsedSeconds = max(end.timeIntervalSince(start), 0)
        let rounded = ((elapsedSeconds / 3600.0) * 10.0).rounded() / 10.0
        return max(rounded, 0.1)
    }

    private static func formatOneDecimalHours(_ hours: Double) -> String {
        String(format: "%.1f", max(hours, 0))
    }

    private static func formatTime(_ date: Date) -> String {
        let components = Calendar.current.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", components.hour ?? 0, components.minute ?? 0)
    }

    private static func formatLiveElapsed(from start: Date, to now: Date) -> String {
        let totalMinutes = max(Int(now.timeIntervalSince(start) / 60), 0)
        if totalMinutes < 1 {
            return L10n.tr("settlement.elapsed.just_started", fallback: "刚刚开局")
        }
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours == 0 {
            return L10n.fmt("settlement.elapsed.mins", fallback: "%lld分钟", minutes)
        }
        if minutes == 0 {
            return L10n.fmt("settlement.elapsed.hours", fallback: "%lld小时", hours)
        }
        return L10n.fmt("settlement.elapsed.hours_mins", fallback: "%lld小时%lld分", hours, minutes)
    }

    private func updatePerHandBuyIn(to newPerHand: Double, flushImmediately: Bool = false) {
        let sanitized = max(newPerHand, 1)
        let oldPerHand = effectivePerHand
        guard abs(oldPerHand - sanitized) > 0.0001 else { return }

        let isUntouchedSingleDefault = settlement.players.count == 1
            && abs(settlement.players[0].buyIn - oldPerHand) < 0.001
            && abs(settlement.players[0].cashOut - oldPerHand) < 0.001

        for player in settlement.players {
            let hands = oldPerHand > 0 ? (player.buyIn / oldPerHand) : 1
            player.buyIn = hands * sanitized
            if isUntouchedSingleDefault {
                player.cashOut = sanitized
            }
        }

        settlement.defaultBuyIn = sanitized
        settlement.clearAdjustments()
        if flushImmediately {
            onMarkEdited(settlement)
            hasPendingChanges = true
            flushSaveIfNeeded()
        } else {
            scheduleSave()
        }
    }

    private func commitCustomPerHand() {
        let cleaned = customPerHandText
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: "")
        if let value = Double(cleaned), value.isFinite, value > 0 {
            updatePerHandBuyIn(to: value)
            AppTheme.hapticImpact()
        }
        withAnimation(.snappy(duration: 0.2)) {
            showCustomPerHandEditor = false
        }
        if focusedField == .customPerHand { focusedField = nil }
    }

    private func appendNewPlayerRow() {
        closeSwipedRow()
        let wasKeyboardOpen = focusedField != nil
        let nextOrder = (settlement.players.map(\.orderIndex).max() ?? -1) + 1
        let perHand = effectivePerHand
        let newPlayer = SettlementPlayer(
            name: "",
            buyIn: perHand,
            cashOut: perHand,
            adjustment: 0,
            isMe: false,
            orderIndex: nextOrder
        )
        newPlayer.settlement = settlement

        withAnimation(.snappy(duration: 0.24, extraBounce: 0.0)) {
            settlement.players.append(newPlayer)
            settlement.clearAdjustments()
        }
        modelContext.insert(newPlayer)
        AppTheme.hapticImpact()
        scheduleSave()

        let newID = newPlayer.id
        if wasKeyboardOpen {
            focusedField = .name(newID)
        } else {
            Task {
                try? await Task.sleep(for: .milliseconds(220))
                focusedField = .name(newID)
            }
        }
    }

    private func updatePlayerName(_ player: SettlementPlayer, to newName: String) {
        guard player.name != newName else { return }
        player.name = newName
        scheduleSave()
    }

    private func updatePlayerBuyIn(_ player: SettlementPlayer, to newBuyIn: Double) {
        let sanitized = max(newBuyIn, 0)
        guard abs(player.buyIn - sanitized) > 0.0001 else { return }
        player.buyIn = sanitized
        settlement.clearAdjustments()
        scheduleSave()
    }

    private func addOneHand(for player: SettlementPlayer) {
        player.buyIn += effectivePerHand
        settlement.clearAdjustments()
        AppTheme.hapticImpact()
        scheduleSave()
    }

    private func updatePlayerCashOut(_ player: SettlementPlayer, to newCashOut: Double) {
        let sanitized = max(newCashOut, 0)
        guard abs(player.cashOut - sanitized) > 0.0001 else { return }
        player.cashOut = sanitized
        settlement.clearAdjustments()
        scheduleSave()
    }

    private func deletePlayer(_ player: SettlementPlayer) {
        if swipedRowID == player.id { swipedRowID = nil }
        if case .name(let id) = focusedField, id == player.id { focusedField = nil }
        withAnimation(.snappy(duration: 0.22, extraBounce: 0.0)) {
            settlement.players.removeAll { $0.id == player.id }
            settlement.clearAdjustments()
        }
        player.settlement = nil
        modelContext.delete(player)
        AppTheme.hapticSelection()
        scheduleSave()
    }

    private func applyProposal(_ proposal: BalanceProposal) {
        onMarkEdited(settlement)
        let map = proposal.adjustmentByPlayerID
        for player in settlement.players {
            player.adjustment = map[player.id] ?? 0
        }
        hasPendingChanges = true
        flushSaveIfNeeded()
    }

    private func autoSyncMeToPersonalLedger() {
        guard let mePlayer = settlement.sortedPlayers.first(where: \.isMe) else {
            if let syncedID = settlement.syncedSessionID {
                if let existing = findSyncedSession(id: syncedID) {
                    modelContext.delete(existing)
                }
                settlement.syncedSessionID = nil
            }
            return
        }

        let summary = SettlementEngine.summary(for: settlement.playerRecords)
        let record = mePlayer.record
        let note: String = {
            if record.hasAdjustment {
                return L10n.fmt(
                    "settlement.sync.note_adj",
                    fallback: "全员对局同步（%lld人局，原始%@，配平%@）",
                    summary.playerCount,
                    AppFormatters.signedCurrency(record.rawNet),
                    AppFormatters.signedCurrency(record.adjustment)
                )
            }
            return L10n.fmt("settlement.sync.note", fallback: "全员对局同步（%lld人局）", summary.playerCount)
        }()

        let syncedLocation = settlement.location.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? L10n.tr("common.other", fallback: "其他")
            : settlement.location

        if let syncedID = settlement.syncedSessionID,
           let existing = findSyncedSession(id: syncedID) {
            existing.date = settlement.date
            existing.location = syncedLocation
            existing.blinds = ""
            existing.durationHours = settlement.durationHours
            existing.buyIn = nil
            existing.cashOut = nil
            existing.netProfit = record.finalNet
            existing.notes = note
        } else {
            let newSession = GameSession(
                date: settlement.date,
                createdAt: Date(),
                blinds: "",
                durationHours: settlement.durationHours,
                netProfit: record.finalNet,
                buyIn: nil,
                cashOut: nil,
                location: syncedLocation,
                notes: note
            )
            modelContext.insert(newSession)
            settlement.syncedSessionID = newSession.id
        }
    }

    private func findSyncedSession(id: UUID) -> GameSession? {
        let descriptor = FetchDescriptor<GameSession>(predicate: #Predicate { $0.id == id })
        if let fetched = try? modelContext.fetch(descriptor).first {
            return fetched
        }
        return sessions.first(where: { $0.id == id })
    }

    private func copyToClipboard(_ text: String) {
        UIPasteboard.general.string = text
    }

    private static func formatEditableNumber(_ value: Double) -> String {
        if abs(value.rounded() - value) < 0.001 {
            return "\(Int(value.rounded()))"
        }
        return String(format: "%.1f", value)
    }
}

// MARK: - Auto-Select-All Numeric TextField

private struct SelectAllNumericTextField: UIViewRepresentable {
    let placeholder: String
    @Binding var text: String
    let alignment: NSTextAlignment
    let fontWeight: UIFont.Weight
    let onFocusChange: (Bool) -> Void
    let onEditingEnded: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> UITextField {
        let tf = UITextField(frame: .zero)
        tf.placeholder = placeholder
        tf.text = text
        tf.textAlignment = alignment
        tf.keyboardType = .decimalPad
        tf.borderStyle = .none
        tf.backgroundColor = .clear
        tf.textColor = .label
        tf.adjustsFontSizeToFitWidth = true
        tf.minimumFontSize = 11
        tf.font = Self.makeRoundedMonospacedFont(weight: fontWeight)
        tf.delegate = context.coordinator
        tf.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        tf.addTarget(
            context.coordinator,
            action: #selector(Coordinator.textDidChange(_:)),
            for: .editingChanged
        )

        let toolbar = UIToolbar()
        toolbar.sizeToFit()
        let flex = UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil)
        let done = UIBarButtonItem(
            title: L10n.tr("common.done", fallback: "完成"),
            style: .done,
            target: context.coordinator,
            action: #selector(Coordinator.doneTapped)
        )
        toolbar.items = [flex, done]
        tf.inputAccessoryView = toolbar

        context.coordinator.textField = tf
        return tf
    }

    func updateUIView(_ uiView: UITextField, context: Context) {
        context.coordinator.parent = self
        if !context.coordinator.isEditing && uiView.text != text {
            uiView.text = text
        }
    }

    private static func makeRoundedMonospacedFont(weight: UIFont.Weight) -> UIFont {
        let base = UIFont.monospacedDigitSystemFont(ofSize: 15, weight: weight)
        if let descriptor = base.fontDescriptor.withDesign(.rounded) {
            return UIFont(descriptor: descriptor, size: 15)
        }
        return base
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: SelectAllNumericTextField
        var isEditing: Bool = false
        weak var textField: UITextField?

        init(_ parent: SelectAllNumericTextField) {
            self.parent = parent
        }

        @objc func textDidChange(_ sender: UITextField) {
            let value = sender.text ?? ""
            if parent.text != value {
                parent.text = value
            }
        }

        @objc func doneTapped() {
            textField?.resignFirstResponder()
        }

        func textFieldDidBeginEditing(_ textField: UITextField) {
            isEditing = true
            parent.onFocusChange(true)
            DispatchQueue.main.async {
                textField.selectAll(nil)
            }
        }

        func textFieldDidEndEditing(_ textField: UITextField) {
            isEditing = false
            parent.onFocusChange(false)
            parent.onEditingEnded()
        }
    }
}

// MARK: - Smooth Swipe-Left To Delete Wrapper (ScrollView-safe)

private struct SwipeToDeleteRow<Content: View>: View {
    let rowID: UUID
    @Binding var openRowID: UUID?
    let onDelete: () -> Void
    @ViewBuilder let content: () -> Content

    private enum DragAxis {
        case undecided
        case horizontal
        case vertical
    }

    private let actionWidth: CGFloat = 74
    private let fullSwipeThreshold: CGFloat = 170

    @State private var offsetX: CGFloat = 0
    @State private var dragStartOffset: CGFloat = 0
    @State private var dragAxis: DragAxis = .undecided
    @State private var isDragging: Bool = false

    private var isOpen: Bool {
        openRowID == rowID
    }

    var body: some View {
        ZStack(alignment: .trailing) {
            if offsetX < -1 {
                Button(role: .destructive) {
                    onDelete()
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: "trash.fill")
                            .font(.caption.weight(.semibold))
                        Text(L10n.tr("common.delete", fallback: "删除"))
                            .font(.caption2.weight(.semibold))
                    }
                    .foregroundStyle(.white)
                    .frame(width: max(actionWidth, -offsetX))
                    .frame(maxHeight: .infinity)
                    .background(Color.red)
                }
                .buttonStyle(.plain)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            content()
                .background(AppTheme.cardBackground)
                .offset(x: offsetX)
                .contentShape(Rectangle())
                .onTapGesture {
                    if isOpen {
                        withAnimation(.snappy(duration: 0.22)) {
                            offsetX = 0
                            openRowID = nil
                        }
                    }
                }
                .simultaneousGesture(
                    DragGesture(minimumDistance: 14, coordinateSpace: .local)
                        .onChanged { value in
                            if !isDragging {
                                isDragging = true
                                dragStartOffset = offsetX
                                dragAxis = .undecided
                            }

                            if dragAxis == .undecided {
                                let dx = abs(value.translation.width)
                                let dy = abs(value.translation.height)
                                if dx > dy * 1.35 && dx > 10 {
                                    dragAxis = .horizontal
                                    if openRowID != nil && openRowID != rowID {
                                        withAnimation(.snappy(duration: 0.2)) {
                                            openRowID = nil
                                        }
                                    }
                                } else if dy >= dx && dy > 10 {
                                    dragAxis = .vertical
                                } else {
                                    return
                                }
                            }

                            guard dragAxis == .horizontal else { return }

                            let raw = dragStartOffset + value.translation.width
                            if raw > 0 {
                                offsetX = 0
                            } else if raw < -actionWidth {
                                let extra = (-raw - actionWidth) * 0.45
                                offsetX = -(actionWidth + extra)
                            } else {
                                offsetX = raw
                            }
                        }
                        .onEnded { value in
                            let wasHorizontal = (dragAxis == .horizontal)
                            isDragging = false
                            dragAxis = .undecided
                            guard wasHorizontal else { return }

                            let projected = dragStartOffset + value.predictedEndTranslation.width
                            if -offsetX > fullSwipeThreshold || -projected > fullSwipeThreshold + 40 {
                                withAnimation(.snappy(duration: 0.2)) {
                                    offsetX = -actionWidth
                                }
                                onDelete()
                            } else if -offsetX > actionWidth * 0.45 || -projected > actionWidth * 0.75 {
                                withAnimation(.snappy(duration: 0.22)) {
                                    offsetX = -actionWidth
                                    openRowID = rowID
                                }
                            } else {
                                withAnimation(.snappy(duration: 0.22)) {
                                    offsetX = 0
                                    if openRowID == rowID {
                                        openRowID = nil
                                    }
                                }
                            }
                        }
                )
        }
        .clipped()
        .onChange(of: openRowID) { _, newID in
            if newID != rowID && offsetX != 0 && !isDragging {
                withAnimation(.snappy(duration: 0.22)) {
                    offsetX = 0
                }
            }
        }
        .onDisappear {
            isDragging = false
            dragAxis = .undecided
        }
        .contextMenu {
            Button(role: .destructive) {
                onDelete()
            } label: {
                Label(L10n.tr("settlement.delete_player", fallback: "删除玩家"), systemImage: "trash")
            }
        }
        .accessibilityAction(named: L10n.tr("settlement.delete_player", fallback: "删除玩家")) {
            onDelete()
        }
    }
}

// MARK: - Inline Editable Player Row

private struct InlineSettlementPlayerRow: View {
    let player: SettlementPlayer
    let perHandBuyIn: Double
    let profitColorScheme: ProfitColorScheme
    var focusedField: FocusState<InlinePlayerField?>.Binding
    let onAnyFieldFocused: () -> Void
    let onChangeName: (String) -> Void
    let onChangeBuyIn: (Double) -> Void
    let onQuickAddHand: () -> Void
    let onChangeCashOut: (Double) -> Void

    @Environment(\.colorScheme) private var colorScheme

    @State private var nameText: String = ""
    @State private var handsText: String = ""
    @State private var cashOutText: String = ""
    @State private var isHandsFocused: Bool = false
    @State private var isCashOutFocused: Bool = false
    @State private var didInitialize: Bool = false

    private let fieldHeight: CGFloat = 34

    private var currentHands: Double {
        perHandBuyIn > 0 ? (player.buyIn / perHandBuyIn) : 0
    }

    private var netColor: Color {
        AppTheme.profitColor(
            for: player.record.finalNet,
            scheme: profitColorScheme,
            colorScheme: colorScheme
        )
    }

    var body: some View {
        let record = player.record

        HStack(alignment: .center, spacing: 6) {
            TextField(L10n.tr("settlement.player_name_placeholder", fallback: "玩家名"), text: $nameText)
                .font(.subheadline.weight(.medium))
                .focused(focusedField, equals: .name(player.id))
                .submitLabel(.done)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity)
                .frame(height: fieldHeight)
                .background(fieldBackground(isFocused: focusedField.wrappedValue == .name(player.id)))
                .onChange(of: nameText) { _, newValue in
                    guard didInitialize else { return }
                    onChangeName(newValue)
                }

            // 买入（紧凑 2 位数手数框 + 快速 +1 手，与名称/带出严格水平对齐）
            HStack(spacing: 4) {
                handsInputField
                    .padding(.horizontal, 4)
                    .frame(width: 38, height: fieldHeight)
                    .background(fieldBackground(isFocused: isHandsFocused))

                Button {
                    onQuickAddHand()
                } label: {
                    Image(systemName: "plus")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 28, height: fieldHeight)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.accentColor.opacity(0.14))
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.tr("settlement.quick_add_hand_a11y", fallback: "快速加一手"))
            }
            .frame(width: 70)

            cashOutInputField
                .padding(.horizontal, 7)
                .frame(width: 72, height: fieldHeight)
                .background(fieldBackground(isFocused: isCashOutFocused))

            VStack(alignment: .trailing, spacing: 1) {
                Text(AppFormatters.signedCurrency(record.finalNet))
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(netColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                if record.hasAdjustment {
                    Text(L10n.fmt("settlement.adj_short", fallback: "配%@", AppFormatters.signedCurrency(record.adjustment)))
                        .font(.system(size: 9, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(width: 58, alignment: .trailing)
        }
        .onAppear {
            guard !didInitialize else { return }
            nameText = player.name
            handsText = Self.formatEditableHands(currentHands)
            cashOutText = Self.formatEditableAmount(player.cashOut)
            didInitialize = true
        }
        .onChange(of: player.name) { _, newValue in
            if focusedField.wrappedValue != .name(player.id), nameText != newValue {
                nameText = newValue
            }
        }
        .onChange(of: player.buyIn) { _, _ in
            if !isHandsFocused {
                handsText = Self.formatEditableHands(currentHands)
            }
        }
        .onChange(of: perHandBuyIn) { _, _ in
            if !isHandsFocused {
                handsText = Self.formatEditableHands(currentHands)
            }
        }
        .onChange(of: player.cashOut) { _, newValue in
            if !isCashOutFocused {
                cashOutText = Self.formatEditableAmount(newValue)
            }
        }
        .onChange(of: handsText) { _, newValue in
            guard didInitialize, isHandsFocused else { return }
            let hands = Self.parseAmount(newValue)
            onChangeBuyIn(hands * perHandBuyIn)
        }
        .onChange(of: cashOutText) { _, newValue in
            guard didInitialize, isCashOutFocused else { return }
            onChangeCashOut(Self.parseAmount(newValue))
        }
    }

    private var handsInputField: some View {
        SelectAllNumericTextField(
            placeholder: "0",
            text: $handsText,
            alignment: .center,
            fontWeight: .semibold,
            onFocusChange: { focused in
                isHandsFocused = focused
                if focused {
                    focusedField.wrappedValue = nil
                    onAnyFieldFocused()
                }
            },
            onEditingEnded: {
                handsText = Self.formatEditableHands(currentHands)
            }
        )
    }

    private var cashOutInputField: some View {
        SelectAllNumericTextField(
            placeholder: "0",
            text: $cashOutText,
            alignment: .right,
            fontWeight: .medium,
            onFocusChange: { focused in
                isCashOutFocused = focused
                if focused {
                    focusedField.wrappedValue = nil
                    onAnyFieldFocused()
                }
            },
            onEditingEnded: {
                cashOutText = Self.formatEditableAmount(player.cashOut)
            }
        )
    }

    private func fieldBackground(isFocused: Bool) -> some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(AppTheme.tertiaryBackground)
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(isFocused ? Color.accentColor.opacity(0.75) : Color.clear, lineWidth: 1)
            )
    }

    private static func parseAmount(_ text: String) -> Double {
        let cleaned = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: "")
        guard let value = Double(cleaned), value.isFinite else { return 0 }
        return max(value, 0)
    }

    private static func formatEditableHands(_ value: Double) -> String {
        if abs(value.rounded() - value) < 0.001 {
            return "\(Int(value.rounded()))"
        }
        let roundedTwo = (value * 100).rounded() / 100
        if abs((roundedTwo * 10).rounded() - roundedTwo * 10) < 0.001 {
            return String(format: "%.1f", roundedTwo)
        }
        return String(format: "%.2f", roundedTwo)
    }

    private static func formatEditableAmount(_ value: Double) -> String {
        if abs(value.rounded() - value) < 0.001 {
            return "\(Int(value.rounded()))"
        }
        return String(format: "%.1f", value)
    }
}

// MARK: - Share Poster View & Preview Sheet

private struct SettlementShareCardView: View {
    let title: String
    let perHandBuyIn: Double
    let endedDurationHours: Double?
    let players: [SettlementPlayerRecord]
    let summary: SettlementSummary
    let transfers: [TransferInstruction]
    let profitColorScheme: ProfitColorScheme

    @Environment(\.colorScheme) private var colorScheme

    private var rankedPlayers: [SettlementPlayerRecord] {
        players.sorted { lhs, rhs in
            if abs(lhs.finalNet - rhs.finalNet) > 0.005 {
                return lhs.finalNet > rhs.finalNet
            }
            return lhs.orderIndex < rhs.orderIndex
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Branded Header (App Icon + App Name + Slogan)
            HStack(alignment: .center, spacing: 11) {
                Image("AppLogo")
                    .resizable()
                    .scaledToFill()
                    .frame(width: 40, height: 40)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.8)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text(AppBranding.displayName)
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(.primary)

                    Text(AppBranding.slogan)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                Text(statusText)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(statusColor)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        Capsule(style: .continuous)
                            .fill(statusColor.opacity(0.14))
                    )
            }

            Divider()
                .opacity(0.6)

            // Game Metadata
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.primary)

                HStack(spacing: 8) {
                    metaPill(L10n.fmt("settlement.share_img.per_hand", fallback: "每手 %@", AppFormatters.plainCurrency(perHandBuyIn)))
                    metaPill(L10n.fmt("settlement.share_img.players", fallback: "%lld 人局", summary.playerCount))
                    if let endedDurationHours {
                        metaPill(L10n.fmt("settlement.share_img.duration", fallback: "时长 %@h", String(format: "%.1f", endedDurationHours)))
                    }
                }
            }

            // KPI Strip
            HStack(spacing: 0) {
                kpiColumn(title: L10n.tr("settlement.total_buyin", fallback: "总初始分"), value: AppFormatters.plainCurrency(summary.totalBuyIn), color: .primary)
                Divider().frame(height: 28)
                kpiColumn(title: L10n.tr("settlement.total_cashout", fallback: "总结束分"), value: AppFormatters.plainCurrency(summary.totalCashOut), color: .primary)
                Divider().frame(height: 28)
                kpiColumn(title: L10n.tr("settlement.diff.balanced", fallback: "差额"), value: discrepancyValue, color: statusColor)
            }
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(AppTheme.tertiaryBackground)
            )

            // Player Standings
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.tr("settlement.section.players", fallback: "全员积分"))
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.primary)

                HStack(spacing: 6) {
                    Text(L10n.tr("common.player", fallback: "玩家"))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(L10n.tr("settlement.col.buyin", fallback: "初始分"))
                        .frame(width: 68, alignment: .trailing)
                    Text(L10n.tr("settlement.col.cashout", fallback: "结束分"))
                        .frame(width: 62, alignment: .trailing)
                    Text(L10n.tr("settlement.col.net", fallback: "净分"))
                        .frame(width: 68, alignment: .trailing)
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)

                Divider()

                VStack(spacing: 0) {
                    ForEach(Array(rankedPlayers.enumerated()), id: \.element.id) { index, player in
                        let netColor = AppTheme.profitColor(
                            for: player.finalNet,
                            scheme: profitColorScheme,
                            colorScheme: colorScheme
                        )
                        let hands = perHandBuyIn > 0 ? (player.buyIn / perHandBuyIn) : 0

                        HStack(spacing: 6) {
                            HStack(spacing: 6) {
                                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                    .fill(netColor)
                                    .frame(width: 3, height: 18)

                                Text(player.name.isEmpty ? L10n.tr("settlement.unnamed_player", fallback: "未命名玩家") : player.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            VStack(alignment: .trailing, spacing: 0) {
                                Text(AppFormatters.plainCurrency(player.buyIn))
                                    .font(.system(.caption, design: .rounded, weight: .medium))
                                    .monospacedDigit()
                                    .foregroundStyle(.primary)
                                Text(L10n.fmt("settlement.share_img.hands", fallback: "%@手", Self.formatHands(hands)))
                                    .font(.system(size: 9, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                            .frame(width: 68, alignment: .trailing)

                            Text(AppFormatters.plainCurrency(player.cashOut))
                                .font(.system(.caption, design: .rounded, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .frame(width: 62, alignment: .trailing)

                            VStack(alignment: .trailing, spacing: 0) {
                                Text(AppFormatters.signedCurrency(player.finalNet))
                                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                                    .monospacedDigit()
                                    .foregroundStyle(netColor)

                                if player.hasAdjustment {
                                    Text(L10n.fmt("settlement.adj_short", fallback: "配%@", AppFormatters.signedCurrency(player.adjustment)))
                                        .font(.system(size: 9, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .frame(width: 68, alignment: .trailing)
                        }
                        .padding(.vertical, 7)

                        if index < rankedPlayers.count - 1 {
                            Divider().opacity(0.45)
                        }
                    }
                }
            }

            if summary.isSettled && !transfers.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.tr("settlement.section.transfers", fallback: "积分冲抵方案"))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)

                    VStack(spacing: 6) {
                        ForEach(transfers) { transfer in
                            HStack(spacing: 8) {
                                Text(transfer.fromName.isEmpty ? L10n.tr("settlement.unnamed_player", fallback: "未命名玩家") : transfer.fromName)
                                    .font(.subheadline.weight(.semibold))
                                Image(systemName: "arrow.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                Text(transfer.toName.isEmpty ? L10n.tr("settlement.unnamed_player", fallback: "未命名玩家") : transfer.toName)
                                    .font(.subheadline.weight(.semibold))
                                Spacer()
                                Text(AppFormatters.plainCurrency(transfer.amount))
                                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                                    .monospacedDigit()
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(AppTheme.tertiaryBackground)
                            )
                        }
                    }
                }
            }

            HStack {
                Spacer()
                Text(L10n.fmt("settlement.share_img.footer", fallback: "%@ · 多人对局积分汇总", AppBranding.displayName))
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.top, 2)
        }
        .padding(20)
        .frame(width: 390)
        .background(AppTheme.cardBackground)
    }

    private var statusText: String {
        if summary.isSettled {
            return summary.hasAdjustments
                ? L10n.tr("settlement.status.balanced_adj", fallback: "已按比例配平")
                : L10n.tr("settlement.status.balanced_exact", fallback: "总分已平")
        }
        switch summary.discrepancyState {
        case .balanced: return L10n.tr("settlement.status.balanced_exact", fallback: "总分已平")
        case .shortage: return L10n.tr("settlement.status.has_shortage", fallback: "存在分差缺口")
        case .surplus: return L10n.tr("settlement.status.has_surplus", fallback: "存在分差盈余")
        }
    }

    private var statusColor: Color {
        if summary.isSettled { return .green }
        switch summary.discrepancyState {
        case .balanced: return .green
        case .shortage: return .orange
        case .surplus: return .blue
        }
    }

    private var discrepancyValue: String {
        if summary.isSettled { return "0" }
        switch summary.discrepancyState {
        case .balanced: return "0"
        case .shortage(let amount): return "-\(AppFormatters.plainCurrency(amount))"
        case .surplus(let amount): return "+\(AppFormatters.plainCurrency(amount))"
        }
    }

    private func metaPill(_ text: String) -> some View {
        Text(text)
            .font(.caption2.weight(.medium))
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                Capsule(style: .continuous)
                    .fill(AppTheme.tertiaryBackground)
            )
    }

    private func kpiColumn(title: String, value: String, color: Color) -> some View {
        VStack(spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(.headline, design: .rounded, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(color)
        }
        .frame(maxWidth: .infinity)
    }

    private static func formatHands(_ value: Double) -> String {
        if abs(value.rounded() - value) < 0.001 {
            return "\(Int(value.rounded()))"
        }
        return String(format: "%.1f", value)
    }
}

private struct SettlementShareImagePreviewSheet: View {
    let title: String
    let image: UIImage?
    @State private var isPresentingShare: Bool = false

    @Environment(\.dismiss) private var dismiss
    @State private var didSaveToPhotos: Bool = false
    @State private var saveErrorMessage: String? = nil

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if let image {
                    ScrollView {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
                            .padding(16)
                    }

                    HStack(spacing: 12) {
                        Button {
                            Task {
                                do {
                                    try await SettlementPhotoSaver.save(image: image)
                                    AppTheme.hapticImpact()
                                    didSaveToPhotos = true
                                    try? await Task.sleep(for: .seconds(2))
                                    didSaveToPhotos = false
                                } catch {
                                    saveErrorMessage = error.localizedDescription
                                }
                            }
                        } label: {
                            Label(
                                didSaveToPhotos
                                    ? L10n.tr("settlement.photo.saved", fallback: "已保存到相册")
                                    : L10n.tr("settlement.photo.save_btn", fallback: "保存到手机"),
                                systemImage: didSaveToPhotos ? "checkmark" : "square.and.arrow.down"
                            )
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                        }
                        .buttonStyle(.bordered)

                        Button {
                            guard !isPresentingShare else { return }
                            isPresentingShare = true
                            AppTheme.hapticImpact()
                            let itemSource = ShareImageActivityItemSource(
                                image: image,
                                title: L10n.fmt("settlement.photo.share_title", fallback: "%@ 积分汇总", title)
                            )
                            SystemSharePresenter.present(items: [itemSource]) {
                                isPresentingShare = false
                            }
                        } label: {
                            Label(L10n.tr("settlement.photo.share_btn", fallback: "分享图片"), systemImage: "square.and.arrow.up")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isPresentingShare)
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                } else {
                    ContentUnavailableView(L10n.tr("settlement.photo.unavailable", fallback: "无法生成图片"), systemImage: "photo")
                }
            }
            .background(AppTheme.groupedBackground)
            .navigationTitle(L10n.tr("settlement.photo.preview_title", fallback: "汇总图预览"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.tr("common.close", fallback: "关闭")) { dismiss() }
                }
            }
            .alert(
                L10n.tr("settlement.photo.error_title", fallback: "无法保存图片"),
                isPresented: Binding(
                    get: { saveErrorMessage != nil },
                    set: { if !$0 { saveErrorMessage = nil } }
                )
            ) {
                Button(L10n.tr("common.ok", fallback: "知道了"), role: .cancel) {
                    saveErrorMessage = nil
                }
            } message: {
                Text(saveErrorMessage ?? "")
            }
        }
    }
}

private enum SettlementPhotoSaver {
    private enum SaveError: LocalizedError {
        case permissionDenied
        case encodingFailed

        var errorDescription: String? {
            switch self {
            case .permissionDenied:
                return L10n.fmt("settlement.photo.permission_denied", fallback: "请在系统「设置 → 隐私与安全性 → 照片」中允许「%@」添加照片到相册。", AppBranding.displayName)
            case .encodingFailed:
                return L10n.tr("settlement.photo.encoding_failed", fallback: "图片编码失败，请稍后重试。")
            }
        }
    }

    static func save(image: UIImage) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            throw SaveError.permissionDenied
        }
        // Encode PNG off the main thread so saving a high-DPI settlement card never stalls UI scrolling.
        let pngData: Data = try await Task.detached(priority: .userInitiated) {
            guard let data = image.pngData() else {
                throw SaveError.encodingFailed
            }
            return data
        }.value

        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCreationRequest.forAsset()
            request.addResource(with: .photo, data: pngData, options: nil)
        }
    }
}
