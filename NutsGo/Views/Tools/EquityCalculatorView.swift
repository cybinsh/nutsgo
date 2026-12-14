import SwiftUI

private enum EquitySlot: Int, CaseIterable, Hashable {
    case p1First = 0
    case p1Second = 1
    case p2First = 2
    case p2Second = 3
    case flop1 = 4
    case flop2 = 5
    case flop3 = 6
    case turn = 7
    case river = 8

    var displayName: String {
        switch self {
        case .p1First: return L10n.tr("equity.slot.p1_1", fallback: "P1 手牌 1")
        case .p1Second: return L10n.tr("equity.slot.p1_2", fallback: "P1 手牌 2")
        case .p2First: return L10n.tr("equity.slot.p2_1", fallback: "P2 手牌 1")
        case .p2Second: return L10n.tr("equity.slot.p2_2", fallback: "P2 手牌 2")
        case .flop1: return L10n.tr("equity.slot.flop1", fallback: "翻牌 1")
        case .flop2: return L10n.tr("equity.slot.flop2", fallback: "翻牌 2")
        case .flop3: return L10n.tr("equity.slot.flop3", fallback: "翻牌 3")
        case .turn: return L10n.tr("equity.slot.turn", fallback: "转牌")
        case .river: return L10n.tr("equity.slot.river", fallback: "河牌")
        }
    }

    var isP1: Bool { self == .p1First || self == .p1Second }
    var isP2: Bool { self == .p2First || self == .p2Second }
}

struct EquityCalculatorView: View {
    @Environment(\.colorScheme) private var colorScheme

    @State private var slots: [PlayingCard?] = Array(repeating: nil, count: EquitySlot.allCases.count)
    @State private var activeSlot: EquitySlot = .p1First
    @State private var result: HoldemEquityResult? = nil
    @State private var isCalculating: Bool = false

    private var usedCardIDs: Set<Int> {
        Set(slots.compactMap { $0?.id })
    }

    private var p1Cards: [PlayingCard] {
        [slots[EquitySlot.p1First.rawValue], slots[EquitySlot.p1Second.rawValue]].compactMap { $0 }
    }

    private var p2Cards: [PlayingCard] {
        [slots[EquitySlot.p2First.rawValue], slots[EquitySlot.p2Second.rawValue]].compactMap { $0 }
    }

    private var boardCards: [PlayingCard] {
        (EquitySlot.flop1.rawValue...EquitySlot.river.rawValue).compactMap { slots[$0] }
    }

    private var hasAnyCard: Bool {
        slots.contains { $0 != nil }
    }

    private var calculationKey: String {
        slots.map { $0.map { String($0.id) } ?? "_" }.joined(separator: ",")
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 12) {
                    matchupCard
                    communityCardsCard
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 12)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            cardPickerDock
        }
        .background(AppTheme.groupedBackground)
        .navigationTitle(L10n.tr("home.tool.equity.title", fallback: "胜率计算"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .task(id: calculationKey) {
            let p1 = p1Cards
            let p2 = p2Cards
            let board = boardCards

            guard p1.count == 2, p2.count == 2 else {
                result = nil
                isCalculating = false
                return
            }

            isCalculating = true
            let computed = await Task.detached(priority: .userInitiated) {
                HoldemEquityEngine.calculate(p1: p1, p2: p2, board: board)
            }.value

            guard !Task.isCancelled else { return }
            result = computed
            isCalculating = false
        }
    }

    // MARK: - 1. Unified P1 vs P2 Matchup Card

    private var matchupCard: some View {
        let p1Eq = result?.p1Equity
        let p2Eq = result?.p2Equity
        let p1Ahead = (p1Eq ?? 0) - (p2Eq ?? 0) > 0.0005
        let p2Ahead = (p2Eq ?? 0) - (p1Eq ?? 0) > 0.0005

        return VStack(spacing: 14) {
            HStack(spacing: 12) {
                // P1 Column
                VStack(spacing: 10) {
                    HStack(spacing: 6) {
                        Text("P1")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(activeSlot.isP1 ? Color.accentColor : .primary)

                        if p1Ahead {
                            leadBadge
                        }
                        Spacer(minLength: 0)
                    }

                    HStack(spacing: 8) {
                        slotCardButton(for: .p1First, height: 78)
                        slotCardButton(for: .p1Second, height: 78)
                    }
                }
                .frame(maxWidth: .infinity)

                // Center VS Divider
                VStack(spacing: 4) {
                    Rectangle()
                        .fill(Color.secondary.opacity(0.18))
                        .frame(width: 1, height: 22)

                    Text("VS")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(
                            Capsule(style: .continuous)
                                .fill(AppTheme.tertiaryBackground)
                        )

                    Rectangle()
                        .fill(Color.secondary.opacity(0.18))
                        .frame(width: 1, height: 22)
                }
                .padding(.top, 18)

                // P2 Column
                VStack(spacing: 10) {
                    HStack(spacing: 6) {
                        Spacer(minLength: 0)
                        if p2Ahead {
                            leadBadge
                        }
                        Text("P2")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(activeSlot.isP2 ? Color.accentColor : .primary)
                    }

                    HStack(spacing: 8) {
                        slotCardButton(for: .p2First, height: 78)
                        slotCardButton(for: .p2Second, height: 78)
                    }
                }
                .frame(maxWidth: .infinity)
            }

            Divider()

            // Live Equity Visual Bar + Percentages
            VStack(spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(formattedPercent(p1Eq))
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(p1Ahead ? Color.accentColor : (p1Eq == nil ? .secondary : .primary))

                    Spacer()

                    if isCalculating {
                        ProgressView()
                            .controlSize(.mini)
                    } else if let result {
                        Text(result.isExact
                             ? L10n.fmt("equity.exact_samples", fallback: "精确 · %lld 局", result.samples)
                             : L10n.fmt("equity.sim_samples", fallback: "模拟 · %lldk 次", result.samples / 1000))
                            .font(.caption2.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(AppTheme.tertiaryBackground)
                            )
                    } else {
                        Text(L10n.tr("equity.hint_select_cards", fallback: "选满双方手牌自动计算"))
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }

                    Spacer()

                    Text(formattedPercent(p2Eq))
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(p2Ahead ? .orange : (p2Eq == nil ? .secondary : .primary))
                }

                GeometryReader { geo in
                    let ratio = p1Eq ?? 0.5
                    let hasResult = result != nil
                    HStack(spacing: 2) {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(hasResult ? Color.accentColor : AppTheme.tertiaryBackground)
                            .frame(width: max(6, geo.size.width * ratio))
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(hasResult ? Color.orange.opacity(0.85) : AppTheme.tertiaryBackground)
                    }
                    .animation(.easeOut(duration: 0.22), value: ratio)
                }
                .frame(height: 7)

                HStack {
                    Text(L10n.fmt("equity.win_pct", fallback: "赢 %@", formattedPercent(result?.p1WinRate)))
                    Spacer()
                    Text(L10n.fmt("equity.tie_pct", fallback: "平 %@", formattedPercent(result?.tieRate)))
                    Spacer()
                    Text(L10n.fmt("equity.win_pct", fallback: "赢 %@", formattedPercent(result?.p2WinRate)))
                }
                .font(.caption2.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(.secondary)
            }
        }
        .appCard(padding: 16)
    }

    private var leadBadge: some View {
        Text(L10n.tr("equity.leading", fallback: "领先"))
            .font(.system(size: 10, weight: .bold, design: .rounded))
            .foregroundStyle(.green)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.green.opacity(0.14))
            )
    }

    // MARK: - 2. Community Cards Card

    private var communityCardsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L10n.tr("equity.board", fallback: "公共牌"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Spacer()

                Text(boardStageLabel)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 6) {
                communitySlotColumn(slot: .flop1, label: "Flop")
                communitySlotColumn(slot: .flop2, label: " ")
                communitySlotColumn(slot: .flop3, label: " ")
                communitySlotColumn(slot: .turn, label: "Turn")
                communitySlotColumn(slot: .river, label: "River")
            }
        }
        .appCard(padding: 14)
    }

    private var boardStageLabel: String {
        switch boardCards.count {
        case 0: return L10n.tr("equity.stage.preflop", fallback: "翻前")
        case 3: return L10n.tr("equity.stage.flop", fallback: "翻牌圈")
        case 4: return L10n.tr("equity.stage.turn", fallback: "转牌圈")
        case 5: return L10n.tr("equity.stage.river", fallback: "河牌圈")
        default: return L10n.fmt("equity.stage.selected", fallback: "已选 %lld 张", boardCards.count)
        }
    }

    private func communitySlotColumn(slot: EquitySlot, label: String) -> some View {
        VStack(spacing: 5) {
            slotCardButton(for: slot, height: 70)
            Text(label)
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    private func slotCardButton(for slot: EquitySlot, height: CGFloat) -> some View {
        let card = slots[slot.rawValue]
        let isSelected = activeSlot == slot

        return Button {
            AppTheme.hapticSelection()
            activeSlot = slot
        } label: {
            ZStack {
                if let card {
                    let tint = suitColor(card.suit)
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(filledCardBackground)
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .fill(tint.opacity(colorScheme == .dark ? 0.10 : 0.04))
                        )
                        .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.25 : 0.07), radius: 3, x: 0, y: 1.5)

                    VStack(spacing: 0) {
                        HStack {
                            Text(card.rank.shortLabel)
                                .font(.system(size: 17, weight: .bold, design: .rounded))
                                .monospacedDigit()
                            Spacer(minLength: 0)
                        }
                        Spacer(minLength: 0)
                        HStack {
                            Spacer(minLength: 0)
                            Text(card.suit.symbol)
                                .font(.system(size: 20))
                        }
                    }
                    .foregroundStyle(tint)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 6)
                } else {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(isSelected ? Color.accentColor.opacity(0.08) : AppTheme.tertiaryBackground.opacity(0.55))

                    Image(systemName: "plus")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isSelected ? Color.accentColor : Color.secondary.opacity(0.45))
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(Color.accentColor, lineWidth: 2)
                } else if card == nil {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(
                            Color.secondary.opacity(0.26),
                            style: StrokeStyle(lineWidth: 1, dash: [4, 3])
                        )
                } else {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(Color.secondary.opacity(0.16), lineWidth: 0.8)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(card.map { "\(slot.displayName) \($0.suit.symbol)\($0.rank.shortLabel)" } ?? L10n.fmt("equity.slot_empty_a11y", fallback: "%@ 空", slot.displayName))
    }

    // MARK: - 3. Minimalist 4-Suit Tinted Keyboard Dock

    private var cardPickerDock: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(Color.accentColor)
                        .frame(width: 6, height: 6)
                    Text(activeSlot.displayName)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    Capsule(style: .continuous)
                        .fill(AppTheme.tertiaryBackground)
                )

                Spacer()

                Button {
                    AppTheme.hapticSelection()
                    deleteCard()
                } label: {
                    Label(L10n.tr("common.delete", fallback: "删除"), systemImage: "delete.left")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(hasAnyCard ? Color.red : Color.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(hasAnyCard ? Color.red.opacity(0.11) : AppTheme.tertiaryBackground)
                        )
                }
                .buttonStyle(.plain)
                .disabled(!hasAnyCard)

                Button {
                    AppTheme.hapticImpact()
                    resetAll()
                } label: {
                    Label(L10n.tr("common.reset", fallback: "重置"), systemImage: "arrow.counterclockwise")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(hasAnyCard ? Color.primary : Color.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(AppTheme.tertiaryBackground)
                        )
                }
                .buttonStyle(.plain)
                .disabled(!hasAnyCard)
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)

            VStack(spacing: 6) {
                ForEach(CardSuit.allCases) { suit in
                    let tint = suitColor(suit)
                    HStack(spacing: 3) {
                        Text(suit.symbol)
                            .font(.system(size: 16))
                            .foregroundStyle(tint)
                            .frame(width: 22, height: 40)

                        ForEach(CardRank.descendingCases) { rank in
                            let card = PlayingCard(rank: rank, suit: suit)
                            let isUsed = usedCardIDs.contains(card.id)
                            keyboardRankKey(card: card, tint: tint, isUsed: isUsed)
                        }
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 10)
        }
        .background(
            UnevenRoundedRectangle(
                topLeadingRadius: 20,
                bottomLeadingRadius: 0,
                bottomTrailingRadius: 0,
                topTrailingRadius: 20,
                style: .continuous
            )
            .fill(AppTheme.cardBackground)
            .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.35 : 0.08), radius: 10, x: 0, y: -3)
        )
    }

    private func keyboardRankKey(card: PlayingCard, tint: Color, isUsed: Bool) -> some View {
        Button {
            AppTheme.hapticSelection()
            selectCard(card)
        } label: {
            Text(card.rank.shortLabel)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .monospacedDigit()
                .minimumScaleFactor(0.75)
                .lineLimit(1)
                .foregroundStyle(tint)
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(tint.opacity(colorScheme == .dark ? 0.14 : 0.09))
                )
                .opacity(isUsed ? 0.18 : 1.0)
        }
        .buttonStyle(.plain)
        .disabled(isUsed)
    }

    // MARK: - Slot State Actions

    private func selectCard(_ card: PlayingCard) {
        guard !usedCardIDs.contains(card.id) else { return }
        slots[activeSlot.rawValue] = card
        advanceToNextEmptySlot(after: activeSlot)
    }

    private func advanceToNextEmptySlot(after current: EquitySlot) {
        let all = EquitySlot.allCases
        let start = current.rawValue + 1

        if start < all.count {
            for idx in start..<all.count where slots[idx] == nil {
                activeSlot = all[idx]
                return
            }
        }
        for idx in 0..<current.rawValue where slots[idx] == nil {
            activeSlot = all[idx]
            return
        }
    }

    private func deleteCard() {
        if slots[activeSlot.rawValue] != nil {
            slots[activeSlot.rawValue] = nil
            return
        }

        let all = EquitySlot.allCases
        for idx in stride(from: activeSlot.rawValue - 1, through: 0, by: -1) {
            if slots[idx] != nil {
                slots[idx] = nil
                activeSlot = all[idx]
                return
            }
        }
        for idx in stride(from: all.count - 1, through: activeSlot.rawValue, by: -1) {
            if slots[idx] != nil {
                slots[idx] = nil
                activeSlot = all[idx]
                return
            }
        }
    }

    private func resetAll() {
        slots = Array(repeating: nil, count: EquitySlot.allCases.count)
        activeSlot = .p1First
        result = nil
        isCalculating = false
    }

    // MARK: - Adaptive Styling Helpers

    private var filledCardBackground: Color {
        colorScheme == .dark ? Color(white: 0.16) : .white
    }

    private func suitColor(_ suit: CardSuit) -> Color {
        switch suit {
        case .spades:
            return colorScheme == .dark ? Color(white: 0.92) : Color(red: 0.14, green: 0.16, blue: 0.20)
        case .hearts:
            return Color(red: 0.88, green: 0.20, blue: 0.24)
        case .clubs:
            return Color(red: 0.11, green: 0.65, blue: 0.36)
        case .diamonds:
            return Color(red: 0.14, green: 0.49, blue: 0.90)
        }
    }

    private func formattedPercent(_ value: Double?) -> String {
        guard let value else { return "--%" }
        return String(format: "%.1f%%", value * 100)
    }
}

#Preview {
    NavigationStack {
        EquityCalculatorView()
    }
}
