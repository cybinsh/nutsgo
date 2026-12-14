import SwiftUI

// MARK: - Strategy Semantic Palette

private enum StrategyPalette {
    static let aggressive = Color(red: 0.898, green: 0.282, blue: 0.302) // #E5484D
    static let call = Color(red: 0.169, green: 0.659, blue: 0.463)       // #2BA876

    static func foldCell(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? Color(white: 0.19) : Color(white: 0.90)
    }

    static func foldLegend(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? Color(white: 0.36) : Color(white: 0.76)
    }
}

// MARK: - Strategy Tab Root View

struct StrategyView: View {
    @Environment(\.colorScheme) private var colorScheme

    @State private var tableSize: StrategyTableSize = .sixMax
    @State private var scenario: StrategyScenario = .rfi
    @State private var heroPosition: TablePosition = .btn
    @State private var villainPosition: TablePosition? = nil
    @State private var selectedHandCode: String? = nil
    @State private var showMatrixGuide: Bool = false

    private var availableHeroes: [TablePosition] {
        PreflopRangeEngine.availableHeroPositions(tableSize: tableSize, scenario: scenario)
    }

    private var availableVillains: [TablePosition] {
        PreflopRangeEngine.availableVillainPositions(
            tableSize: tableSize,
            scenario: scenario,
            heroPosition: heroPosition
        )
    }

    private var currentSpot: PreflopRangeSpot? {
        PreflopRangeEngine.spot(
            tableSize: tableSize,
            scenario: scenario,
            heroPosition: heroPosition,
            villainPosition: villainPosition
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    scenarioFilterCard

                    if let spot = currentSpot {
                        rangeStatsCard(spot: spot)
                        matrixCard(spot: spot)
                        bottomInsightCard(spot: spot)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 10)
                .padding(.bottom, 24)
            }
            .background(AppTheme.groupedBackground)
            .appPageNavigationBar(title: L10n.tr("tab.strategy", fallback: "策略")) {
                Button {
                    AppTheme.hapticSelection()
                    showMatrixGuide = true
                } label: {
                    Image(systemName: "questionmark.circle")
                        .font(.body.weight(.semibold))
                }
                .accessibilityLabel(L10n.tr("strategy.guide.a11y", fallback: "矩阵读法说明"))
            }
            .sheet(isPresented: $showMatrixGuide) {
                StrategyGuideSheet()
            }
        }
    }

    // MARK: - 1. Scenario Filter Card

    private var scenarioFilterCard: some View {
        VStack(spacing: 10) {
            // Row 1: Table size + Scenario segmented pills
            HStack(spacing: 8) {
                compactSegmentBar(
                    items: StrategyTableSize.allCases,
                    selection: tableSize,
                    label: { $0.title }
                ) { newSize in
                    selectTableSize(newSize)
                }
                .frame(width: 108)

                compactSegmentBar(
                    items: StrategyScenario.allCases,
                    selection: scenario,
                    label: { $0.title }
                ) { newScenario in
                    selectScenario(newScenario)
                }
                .frame(maxWidth: .infinity)
            }

            // Row 2: Hero position selector
            positionSelectorRow(
                title: L10n.tr("strategy.hero_pos", fallback: "我的位置"),
                positions: availableHeroes,
                selected: heroPosition,
                style: .hero
            ) { pos in
                selectHeroPosition(pos)
            }

            // Row 3: Villain position selector (Facing Open / Facing 3-Bet)
            if scenario.requiresVillain {
                positionSelectorRow(
                    title: scenario.villainSelectorLabel,
                    positions: availableVillains,
                    selected: villainPosition,
                    style: .villain
                ) { pos in
                    selectVillainPosition(pos)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .appCard(padding: 12)
        .animation(.snappy(duration: 0.22), value: scenario)
    }

    private func compactSegmentBar<Item: Identifiable & Equatable>(
        items: [Item],
        selection: Item,
        label: @escaping (Item) -> String,
        onSelect: @escaping (Item) -> Void
    ) -> some View {
        HStack(spacing: 2) {
            ForEach(items) { item in
                let isSelected = item == selection
                Button {
                    guard !isSelected else { return }
                    AppTheme.hapticSelection()
                    onSelect(item)
                } label: {
                    Text(label(item))
                        .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? .primary : .secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .padding(.horizontal, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(isSelected ? AppTheme.cardBackground : Color.clear)
                                .shadow(
                                    color: isSelected ? Color.black.opacity(colorScheme == .dark ? 0.28 : 0.08) : .clear,
                                    radius: 2,
                                    x: 0,
                                    y: 1
                                )
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(AppTheme.tertiaryBackground)
        )
    }

    private enum PositionChipStyle {
        case hero
        case villain
    }

    private func positionSelectorRow(
        title: String,
        positions: [TablePosition],
        selected: TablePosition?,
        style: PositionChipStyle,
        onSelect: @escaping (TablePosition) -> Void
    ) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .frame(width: 56, alignment: .leading)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(positions) { pos in
                        let isSelected = pos == selected
                        Button {
                            guard !isSelected else { return }
                            AppTheme.hapticSelection()
                            onSelect(pos)
                        } label: {
                            Text(pos.shortCode)
                                .font(.system(size: 12, weight: isSelected ? .bold : .semibold, design: .rounded))
                                .foregroundStyle(chipForeground(isSelected: isSelected, style: style))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(chipBackground(isSelected: isSelected, style: style))
                                )
                                .overlay(
                                    Capsule(style: .continuous)
                                        .strokeBorder(chipBorder(isSelected: isSelected, style: style), lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(title) \(pos.shortCode) \(pos.localizedName)")
                    }
                }
            }
        }
    }

    private func chipForeground(isSelected: Bool, style: PositionChipStyle) -> Color {
        guard isSelected else { return .primary }
        switch style {
        case .hero: return .white
        case .villain: return Color.accentColor
        }
    }

    private func chipBackground(isSelected: Bool, style: PositionChipStyle) -> Color {
        guard isSelected else { return AppTheme.tertiaryBackground }
        switch style {
        case .hero: return Color.accentColor
        case .villain: return Color.accentColor.opacity(colorScheme == .dark ? 0.22 : 0.14)
        }
    }

    private func chipBorder(isSelected: Bool, style: PositionChipStyle) -> Color {
        guard isSelected, style == .villain else { return .clear }
        return Color.accentColor.opacity(0.65)
    }

    // MARK: - 2. Range Stats Summary Bar

    private func rangeStatsCard(spot: PreflopRangeSpot) -> some View {
        let stats = spot.stats
        let foldColor = StrategyPalette.foldLegend(for: colorScheme)

        return VStack(spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                Text(spot.spotTitle)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)

                Spacer(minLength: 4)

                Text(L10n.tr("strategy.depth_badge", fallback: "常规深度 100x"))
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        Capsule(style: .continuous)
                            .fill(AppTheme.tertiaryBackground)
                    )
            }

            // Stacked proportional action bar
            GeometryReader { proxy in
                let totalWidth = max(proxy.size.width, 1)
                let aggW = totalWidth * stats.aggressivePercentage
                let callW = totalWidth * stats.callPercentage
                let foldW = max(0, totalWidth - aggW - callW)

                HStack(spacing: 0) {
                    if aggW > 0 {
                        Rectangle()
                            .fill(StrategyPalette.aggressive)
                            .frame(width: aggW)
                    }
                    if callW > 0 {
                        Rectangle()
                            .fill(StrategyPalette.call)
                            .frame(width: callW)
                    }
                    if foldW > 0 {
                        Rectangle()
                            .fill(foldColor)
                            .frame(width: foldW)
                    }
                }
                .clipShape(Capsule(style: .continuous))
                .animation(.easeOut(duration: 0.24), value: spot.id)
            }
            .frame(height: 8)

            // Legend columns with exact percentages and combo counts
            HStack(spacing: 8) {
                statLegendColumn(
                    label: spot.scenario.aggressiveLabel,
                    color: StrategyPalette.aggressive,
                    percentage: stats.aggressivePercentage,
                    combos: stats.aggressiveCombos
                )

                if spot.scenario.supportsCall {
                    statLegendColumn(
                        label: spot.scenario.callLabel,
                        color: StrategyPalette.call,
                        percentage: stats.callPercentage,
                        combos: stats.callCombos
                    )
                }

                statLegendColumn(
                    label: spot.scenario.foldLabel,
                    color: foldColor,
                    percentage: stats.foldPercentage,
                    combos: stats.foldCombos
                )
            }
        }
        .appCard(padding: 12)
    }

    private func statLegendColumn(
        label: String,
        color: Color,
        percentage: Double,
        combos: Double
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Circle()
                    .fill(color)
                    .frame(width: 7, height: 7)

                Text(label)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Spacer(minLength: 2)

                Text(formatPercent(percentage))
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
            }

            Text(L10n.fmt("strategy.combos_count", fallback: "%@ 组合", formatCombos(combos)))
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .padding(.leading, 12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(AppTheme.tertiaryBackground.opacity(0.7))
        )
    }

    // MARK: - 3. 13x13 Matrix Card

    private func matrixCard(spot: PreflopRangeSpot) -> some View {
        PreflopMatrixGridView(
            spot: spot,
            selectedHandCode: selectedHandCode,
            onSelectCell: { code in
                AppTheme.hapticSelection()
                withAnimation(.snappy(duration: 0.18)) {
                    if selectedHandCode == code {
                        selectedHandCode = nil
                    } else {
                        selectedHandCode = code
                    }
                }
            }
        )
        .appCard(padding: 8)
    }

    // MARK: - 4. Bottom Hand Detail / Spot Summary Card

    @ViewBuilder
    private func bottomInsightCard(spot: PreflopRangeSpot) -> some View {
        if let code = selectedHandCode, let cell = StartingHandCell.cellByCode[code] {
            handDetailCard(cell: cell, spot: spot)
        } else {
            spotOverviewCard(spot: spot)
        }
    }

    private func spotOverviewCard(spot: PreflopRangeSpot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                Label(L10n.tr("strategy.spot_overview", fallback: "局面思路"), systemImage: "lightbulb.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.primary)

                Spacer()

                Text(positionBadgeText(for: spot))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        Capsule(style: .continuous)
                            .fill(AppTheme.tertiaryBackground)
                    )
            }

            Text(spot.summaryNote)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 5) {
                Image(systemName: "hand.tap")
                    .font(.caption2)
                Text(L10n.tr("strategy.tap_hint", fallback: "轻点矩阵中任意手牌查看动作频率与策略要点"))
                    .font(.caption2)
            }
            .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCard(padding: 14)
    }

    private func handDetailCard(cell: StartingHandCell, spot: PreflopRangeSpot) -> some View {
        let freq = spot.frequency(for: cell.code)
        let note = PreflopRangeEngine.strategyNote(for: cell.code, in: spot)
        let foldColor = StrategyPalette.foldLegend(for: colorScheme)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                Text(cell.code)
                    .font(.system(.title3, design: .rounded, weight: .heavy))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(AppTheme.tertiaryBackground)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.fmt("strategy.hand_type_combos", fallback: "%@ · %lld 组合", cell.type.localizedName, cell.combos))
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.primary)

                    Text(spot.spotTitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                if freq.isMixed {
                    Text(L10n.tr("strategy.mixed_badge", fallback: "混合策略"))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color.accentColor.opacity(0.14))
                        )
                }

                Button {
                    AppTheme.hapticSelection()
                    withAnimation(.snappy(duration: 0.18)) {
                        selectedHandCode = nil
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.tr("strategy.back_overview_a11y", fallback: "返回局面总览"))
            }

            VStack(spacing: 8) {
                actionFrequencyBar(
                    label: spot.scenario.aggressiveLabel,
                    color: StrategyPalette.aggressive,
                    frequency: freq.aggressive,
                    totalCombos: cell.combos
                )

                if spot.scenario.supportsCall {
                    actionFrequencyBar(
                        label: spot.scenario.callLabel,
                        color: StrategyPalette.call,
                        frequency: freq.call,
                        totalCombos: cell.combos
                    )
                }

                actionFrequencyBar(
                    label: spot.scenario.foldLabel,
                    color: foldColor,
                    frequency: freq.fold,
                    totalCombos: cell.combos
                )
            }

            Text(note)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(AppTheme.tertiaryBackground.opacity(0.75))
                )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCard(padding: 14)
    }

    private func actionFrequencyBar(
        label: String,
        color: Color,
        frequency: Double,
        totalCombos: Int
    ) -> some View {
        let expectedCombos = Double(totalCombos) * frequency

        return HStack(spacing: 10) {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.primary)
                .frame(width: 48, alignment: .leading)
                .lineLimit(1)
                .minimumScaleFactor(0.85)

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(AppTheme.tertiaryBackground)

                    if frequency > 0.001 {
                        Capsule(style: .continuous)
                            .fill(color)
                            .frame(width: max(6, proxy.size.width * frequency))
                    }
                }
            }
            .frame(height: 8)

            Text("\(Int((frequency * 100.0).rounded()))% · \(formatHandCombos(expectedCombos))")
                .font(.system(.caption, design: .rounded, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(frequency > 0.001 ? .primary : .tertiary)
                .frame(width: 90, alignment: .trailing)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
    }

    // MARK: - Selection Handlers

    private func selectTableSize(_ newSize: StrategyTableSize) {
        tableSize = newSize
        let resolved = PreflopRangeEngine.resolvedSelection(
            tableSize: newSize,
            scenario: scenario,
            preferredHero: heroPosition,
            preferredVillain: villainPosition
        )
        heroPosition = resolved.hero
        villainPosition = resolved.villain
    }

    private func selectScenario(_ newScenario: StrategyScenario) {
        scenario = newScenario
        let resolved = PreflopRangeEngine.resolvedSelection(
            tableSize: tableSize,
            scenario: newScenario,
            preferredHero: heroPosition,
            preferredVillain: villainPosition
        )
        heroPosition = resolved.hero
        villainPosition = resolved.villain
    }

    private func selectHeroPosition(_ newHero: TablePosition) {
        heroPosition = newHero
        let resolved = PreflopRangeEngine.resolvedSelection(
            tableSize: tableSize,
            scenario: scenario,
            preferredHero: newHero,
            preferredVillain: villainPosition
        )
        heroPosition = resolved.hero
        villainPosition = resolved.villain
    }

    private func selectVillainPosition(_ newVillain: TablePosition) {
        villainPosition = newVillain
    }

    // MARK: - Formatting Helpers

    private func positionBadgeText(for spot: PreflopRangeSpot) -> String {
        if let villain = spot.villainPosition {
            return "\(spot.heroPosition.localizedName) vs \(villain.localizedName)"
        }
        return "\(spot.heroPosition.shortCode) · \(spot.heroPosition.localizedName)"
    }

    private func formatPercent(_ value: Double) -> String {
        String(format: "%.1f%%", value * 100.0)
    }

    private func formatCombos(_ value: Double) -> String {
        let roundedInt = value.rounded()
        if abs(value - roundedInt) < 0.05 {
            return "\(Int(roundedInt))"
        }
        return String(format: "%.1f", value)
    }

    private func formatHandCombos(_ value: Double) -> String {
        let roundedInt = value.rounded()
        if abs(value - roundedInt) < 0.05 {
            return L10n.fmt("strategy.hand_combos_compact", fallback: "%@组合", "\(Int(roundedInt))")
        }
        return L10n.fmt("strategy.hand_combos_compact", fallback: "%@组合", String(format: "%.1f", value))
    }
}

// MARK: - 13x13 Interactive Starting Hand Matrix

struct PreflopMatrixGridView: View {
    let spot: PreflopRangeSpot
    let selectedHandCode: String?
    let onSelectCell: (String) -> Void

    @Environment(\.colorScheme) private var colorScheme

    private let cellSpacing: CGFloat = 1.5

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                GeometryReader { proxy in
                    let available = min(proxy.size.width, proxy.size.height)
                    let cellSide = max(floor((available - cellSpacing * 12) / 13.0), 14)
                    let gridSide = cellSide * 13 + cellSpacing * 12

                    VStack(spacing: cellSpacing) {
                        ForEach(0..<13, id: \.self) { row in
                            HStack(spacing: cellSpacing) {
                                ForEach(0..<13, id: \.self) { col in
                                    let cell = StartingHandCell.matrix[row][col]
                                    let freq = spot.frequency(for: cell.code)
                                    let isSelected = selectedHandCode == cell.code

                                    matrixCellButton(
                                        cell: cell,
                                        frequency: freq,
                                        side: cellSide,
                                        isSelected: isSelected
                                    )
                                    .zIndex(isSelected ? 1 : 0)
                                }
                            }
                        }
                    }
                    .frame(width: gridSide, height: gridSide)
                    .frame(width: proxy.size.width, height: proxy.size.height, alignment: .center)
                }
            }
    }

    private func matrixCellButton(
        cell: StartingHandCell,
        frequency: HandActionFrequency,
        side: CGFloat,
        isSelected: Bool
    ) -> some View {
        let foldColor = StrategyPalette.foldCell(for: colorScheme)
        let activeShare = frequency.continueFrequency
        let textColor: Color = activeShare >= 0.45
            ? .white
            : (colorScheme == .dark ? Color.white.opacity(0.68) : Color.black.opacity(0.65))
        let fontSize = max(8.0, min(11.0, side * 0.35))
        let cornerRadius: CGFloat = max(2.5, side * 0.13)

        return Button {
            onSelectCell(cell.code)
        } label: {
            ZStack {
                // Proportional horizontal fill for pure & mixed strategies
                HStack(spacing: 0) {
                    if frequency.aggressive > 0.001 {
                        Rectangle()
                            .fill(StrategyPalette.aggressive)
                            .frame(width: side * frequency.aggressive)
                    }
                    if frequency.call > 0.001 {
                        Rectangle()
                            .fill(StrategyPalette.call)
                            .frame(width: side * frequency.call)
                    }
                    if frequency.fold > 0.001 {
                        Rectangle()
                            .fill(foldColor)
                            .frame(maxWidth: .infinity)
                    }
                }
                .frame(width: side, height: side)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))

                // Subtle diagonal pocket-pair accent
                if cell.type == .pair && !isSelected {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(
                            colorScheme == .dark ? Color.white.opacity(0.16) : Color.black.opacity(0.10),
                            lineWidth: 0.6
                        )
                }

                Text(cell.code)
                    .font(.system(size: fontSize, weight: cell.type == .pair ? .bold : .semibold, design: .rounded))
                    .foregroundStyle(textColor)
                    .shadow(
                        color: activeShare >= 0.45 ? Color.black.opacity(0.22) : .clear,
                        radius: 1,
                        x: 0,
                        y: 0.5
                    )
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                    .padding(.horizontal, 1)
            }
            .frame(width: side, height: side)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        isSelected ? (colorScheme == .dark ? Color.white : Color.primary) : Color.clear,
                        lineWidth: isSelected ? 2.0 : 0
                    )
            )
            .scaleEffect(isSelected ? 1.08 : 1.0)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(cellAccessibilityLabel(cell: cell, frequency: frequency))
    }

    private func cellAccessibilityLabel(
        cell: StartingHandCell,
        frequency: HandActionFrequency
    ) -> String {
        let aggPct = Int((frequency.aggressive * 100).rounded())
        let callPct = Int((frequency.call * 100).rounded())
        let foldPct = Int((frequency.fold * 100).rounded())
        if spot.scenario.supportsCall {
            return L10n.fmt(
                "strategy.cell.a11y_full",
                fallback: "%@，%@ %lld%%，%@ %lld%%，%@ %lld%%",
                cell.code, spot.scenario.aggressiveLabel, aggPct, spot.scenario.callLabel, callPct, spot.scenario.foldLabel, foldPct
            )
        }
        return L10n.fmt(
            "strategy.cell.a11y_rfi",
            fallback: "%@，%@ %lld%%，%@ %lld%%",
            cell.code, spot.scenario.aggressiveLabel, aggPct, spot.scenario.foldLabel, foldPct
        )
    }
}

// MARK: - Matrix Guide Sheet

private struct StrategyGuideSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    guideSection(
                        title: L10n.tr("strategy.guide.matrix.title", fallback: "13×13 矩阵读法"),
                        icon: "square.grid.3x3.topleft.filled",
                        tint: Color.accentColor
                    ) {
                        VStack(alignment: .leading, spacing: 6) {
                            guideBullet(L10n.tr("strategy.guide.matrix.b1", fallback: "对角线（AA–22）：口袋对，每格含 6 种花色组合。"))
                            guideBullet(L10n.tr("strategy.guide.matrix.b2", fallback: "右上方（带 s）：同花起手牌（如 AKs），每格含 4 种组合。"))
                            guideBullet(L10n.tr("strategy.guide.matrix.b3", fallback: "左下方（带 o）：杂色起手牌（如 AKo），每格含 12 种组合。"))
                            guideBullet(L10n.tr("strategy.guide.matrix.b4", fallback: "全矩阵共 169 个起手牌格，严格对应全部 1,326 种发牌组合。"))
                        }
                    }

                    guideSection(
                        title: L10n.tr("strategy.guide.color.title", fallback: "颜色与混合频率"),
                        icon: "paintpalette.fill",
                        tint: StrategyPalette.aggressive
                    ) {
                        VStack(alignment: .leading, spacing: 8) {
                            colorRow(
                                color: StrategyPalette.aggressive,
                                title: L10n.tr("strategy.guide.color.agg.title", fallback: "珊瑚红 · 进攻动作"),
                                detail: L10n.tr("strategy.guide.color.agg.detail", fallback: "率先开池加分 / 面对开池 3-Bet / 面对 3-Bet 后 4-Bet")
                            )
                            colorRow(
                                color: StrategyPalette.call,
                                title: L10n.tr("strategy.guide.color.call.title", fallback: "翡翠绿 · 跟分防守"),
                                detail: L10n.tr("strategy.guide.color.call.detail", fallback: "面对开池或 3-Bet 时的跟分入池频率")
                            )
                            colorRow(
                                color: StrategyPalette.foldLegend(for: colorScheme),
                                title: L10n.tr("strategy.guide.color.fold.title", fallback: "中性灰 · 弃牌"),
                                detail: L10n.tr("strategy.guide.color.fold.detail", fallback: "退出当前牌局，等待更优起手牌")
                            )
                            Text(L10n.tr("strategy.guide.color.mixed", fallback: "当单格呈现双色拼接时，左右色块宽度即代表该手牌的混合动作比例。"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .padding(.top, 2)
                        }
                    }

                    guideSection(
                        title: L10n.tr("strategy.guide.depth.title", fallback: "常规深度 100x 假设"),
                        icon: "slider.horizontal.3",
                        tint: StrategyPalette.call
                    ) {
                        Text(L10n.tr("strategy.guide.depth.body", fallback: "内置范围基于常规深度 100x 均衡基准构建，覆盖 6人桌与 9人桌的率先开池、面对开池与面对 3-Bet 三大高频翻前场景。实桌对局中请结合对手松紧、入池人数与牌桌动态灵活微调。"))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineSpacing(3)
                    }
                }
                .padding(16)
            }
            .background(AppTheme.groupedBackground)
            .navigationTitle(L10n.tr("strategy.guide.nav_title", fallback: "翻前矩阵说明"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.tr("common.done", fallback: "完成")) {
                        dismiss()
                    }
                    .font(.subheadline.weight(.semibold))
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func guideSection<Content: View>(
        title: String,
        icon: String,
        tint: Color,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.primary)
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCard(padding: 14)
    }

    private func guideBullet(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Text("•")
                .font(.footnote.weight(.bold))
                .foregroundStyle(.secondary)
            Text(text)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineSpacing(2)
        }
    }

    private func colorRow(color: Color, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(color)
                .frame(width: 14, height: 14)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(detail)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

#Preview {
    StrategyView()
}
