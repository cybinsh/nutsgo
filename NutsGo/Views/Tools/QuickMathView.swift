import SwiftUI
import Charts

private struct PotCurvePoint: Identifiable {
    let multiplier: Double
    let requiredEquity: Double
    var id: Double { multiplier }
}

struct QuickMathView: View {
    @State private var selectedCategory: QuickMathCategory = .matchups
    @State private var selectedOuts: Int = 9
    @State private var potAmountText: String = "200"
    @State private var betAmountText: String = "100"

    private var quickOutsPresets: [(label: String, outs: Int)] {
        [
            (L10n.tr("quickmath.preset.4", fallback: "4 卡顺"), 4),
            (L10n.tr("quickmath.preset.8", fallback: "8 两头顺"), 8),
            (L10n.tr("quickmath.preset.9", fallback: "9 听花"), 9),
            (L10n.tr("quickmath.preset.12", fallback: "12 花+卡顺"), 12),
            (L10n.tr("quickmath.preset.15", fallback: "15 超级听牌"), 15)
        ]
    }

    private var parsedPot: Double {
        max(Double(potAmountText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 200, 1)
    }

    private var parsedBet: Double {
        max(Double(betAmountText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 100, 1)
    }

    private var potCurveData: [PotCurvePoint] {
        stride(from: 0.2, through: 2.0, by: 0.1).map { mult in
            let res = QuickMathEngine.calculatePotOdds(potBeforeBet: 100, betAmount: 100 * mult)
            return PotCurvePoint(multiplier: mult, requiredEquity: res.requiredEquity * 100)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker(L10n.tr("quickmath.cat_picker", fallback: "速算分类"), selection: Binding(
                get: { selectedCategory },
                set: { newValue in
                    withAnimation(.snappy(duration: 0.24)) {
                        selectedCategory = newValue
                    }
                }
            )) {
                ForEach(QuickMathCategory.allCases) { category in
                    Text(category.title).tag(category)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 10)
            .background(AppTheme.groupedBackground)
            .onChange(of: selectedCategory) { _, _ in
                AppTheme.hapticSelection()
            }

            TabView(selection: $selectedCategory) {
                pageScrollContainer { matchupsContent }
                    .tag(QuickMathCategory.matchups)

                pageScrollContainer { flopHitsContent }
                    .tag(QuickMathCategory.flopHits)

                pageScrollContainer { drawsContent }
                    .tag(QuickMathCategory.draws)

                pageScrollContainer { potOddsContent }
                    .tag(QuickMathCategory.potOdds)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(AppTheme.groupedBackground)
        .navigationTitle(L10n.tr("home.tool.quickmath.title", fallback: "概率速算"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func pageScrollContainer<Content: View>(
        @ViewBuilder content: () -> Content
    ) -> some View {
        ScrollView {
            LazyVStack(spacing: 14) {
                content()
            }
            .padding(.horizontal, 16)
            .padding(.top, 2)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    // MARK: - Tab 1: 成牌概率

    @ViewBuilder
    private var flopHitsContent: some View {
        flopHitsBarChartCard

        probabilitySectionCard(
            title: L10n.tr("quickmath.section.pocket_pairs", fallback: "口袋对"),
            items: QuickMathEngine.pocketPairFlopItems
        )

        probabilitySectionCard(
            title: L10n.tr("quickmath.section.non_pair", fallback: "非对子 / 同花 / 发牌"),
            items: QuickMathEngine.nonPairAndPreflopItems
        )
    }

    private var flopHitsBarChartCard: some View {
        let chartItems: [(label: String, pct: Double, accent: Bool)] = [
            (L10n.tr("quickmath.chart.set_flop", fallback: "翻牌中Set"), QuickMathEngine.hitAtLeastOne(targetCards: 2, drawCount: 3, deckSize: 50) * 100, true),
            (L10n.tr("quickmath.chart.set_river", fallback: "河牌中Set"), QuickMathEngine.hitAtLeastOne(targetCards: 2, drawCount: 5, deckSize: 50) * 100, true),
            (L10n.tr("quickmath.chart.kk_a", fallback: "KK见A"), QuickMathEngine.hitAtLeastOne(targetCards: 4, drawCount: 3, deckSize: 50) * 100, false),
            (L10n.tr("quickmath.chart.ak_pair", fallback: "AK中对"), QuickMathEngine.hitAtLeastOne(targetCards: 6, drawCount: 3, deckSize: 50) * 100, false),
            (L10n.tr("quickmath.chart.qq_ak", fallback: "QQ见AK"), QuickMathEngine.hitAtLeastOne(targetCards: 8, drawCount: 3, deckSize: 50) * 100, false),
            (L10n.tr("quickmath.chart.jj_akq", fallback: "JJ见AKQ"), QuickMathEngine.hitAtLeastOne(targetCards: 12, drawCount: 3, deckSize: 50) * 100, false)
        ]

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(L10n.tr("quickmath.chart.flop_overview", fallback: "翻牌概率一览"))
                    .font(.headline)
                Spacer()
                Text(L10n.tr("quickmath.chart.exact_combos", fallback: "精确组合"))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 11) {
                ForEach(chartItems, id: \.label) { item in
                    HStack(spacing: 10) {
                        Text(item.label)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(width: 72, alignment: .trailing)

                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule(style: .continuous)
                                    .fill(AppTheme.tertiaryBackground)
                                Capsule(style: .continuous)
                                    .fill(item.accent ? Color.accentColor : Color.teal.opacity(0.8))
                                    .frame(width: max(8, geo.size.width * min(item.pct / 65.0, 1.0)))
                            }
                        }
                        .frame(height: 10)

                        Text(String(format: "%.1f%%", item.pct))
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(item.accent ? Color.accentColor : .secondary)
                            .frame(width: 44, alignment: .trailing)
                    }
                }
            }
        }
        .appCard(padding: 16)
    }

    private func probabilitySectionCard(
        title: String,
        items: [ProbabilityReferenceItem]
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.headline)

            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    VStack(spacing: 6) {
                        HStack(alignment: .center, spacing: 8) {
                            Text(item.title)
                                .font(.subheadline.weight(item.highlight ? .bold : .medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)

                            Spacer(minLength: 6)

                            Text(formatPercent(item.probability))
                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(item.highlight ? Color.accentColor : .primary)
                                .frame(width: 54, alignment: .trailing)
                        }

                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule(style: .continuous)
                                    .fill(AppTheme.tertiaryBackground)
                                Capsule(style: .continuous)
                                    .fill(item.highlight ? Color.accentColor : Color.teal.opacity(0.65))
                                    .frame(width: max(4, geo.size.width * min(item.probability, 1.0)))
                            }
                        }
                        .frame(height: 4)
                    }
                    .padding(.vertical, 9)

                    if index < items.count - 1 {
                        Divider().opacity(0.45)
                    }
                }
            }
        }
        .appCard(padding: 16)
    }

    // MARK: - Tab 2: 听牌补牌

    @ViewBuilder
    private var drawsContent: some View {
        let calc = QuickMathEngine.calculateOuts(selectedOuts)

        // Compact Draw Table
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.tr("quickmath.draws.header", fallback: "常见听牌"))
                .font(.headline)

            HStack(spacing: 6) {
                Text(L10n.tr("quickmath.draws.col_draw", fallback: "听牌"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("Outs")
                    .frame(width: 36, alignment: .trailing)
                Text(L10n.tr("quickmath.draws.col_turn", fallback: "转牌"))
                    .frame(width: 50, alignment: .trailing)
                Text(L10n.tr("quickmath.draws.col_river", fallback: "河牌"))
                    .frame(width: 54, alignment: .trailing)
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)

            VStack(spacing: 0) {
                let draws = QuickMathEngine.commonDraws
                ForEach(Array(draws.enumerated()), id: \.element.id) { index, draw in
                    Button {
                        AppTheme.hapticSelection()
                        selectedOuts = draw.outs
                    } label: {
                        HStack(spacing: 6) {
                            Text(draw.name)
                                .font(.subheadline.weight(selectedOuts == draw.outs ? .bold : .medium))
                                .foregroundStyle(selectedOuts == draw.outs ? Color.accentColor : .primary)
                                .frame(maxWidth: .infinity, alignment: .leading)

                            Text("\(draw.outs)")
                                .font(.system(.caption, design: .rounded, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .frame(width: 36, alignment: .trailing)

                            Text(formatPercent(draw.flopToTurn))
                                .font(.system(.caption, design: .rounded, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .frame(width: 50, alignment: .trailing)

                            Text(formatPercent(draw.flopToRiver))
                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 54, alignment: .trailing)
                        }
                        .padding(.vertical, 9)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if index < draws.count - 1 {
                        Divider().opacity(0.45)
                    }
                }
            }
        }
        .appCard(padding: 16)

        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(L10n.tr("quickmath.outs.calc_title", fallback: "Outs 速算"))
                    .font(.headline)
                Spacer()
                Text("\(selectedOuts) Outs")
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(Color.accentColor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Color.accentColor.opacity(0.12))
                    )
            }

            Slider(
                value: Binding(
                    get: { Double(selectedOuts) },
                    set: { selectedOuts = Int($0.rounded()) }
                ),
                in: 1...18,
                step: 1
            )
            .tint(Color.accentColor)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(quickOutsPresets, id: \.outs) { preset in
                        let isSelected = selectedOuts == preset.outs
                        Button {
                            AppTheme.hapticSelection()
                            selectedOuts = preset.outs
                        } label: {
                            Text(preset.label)
                                .font(.caption.weight(isSelected ? .semibold : .medium))
                                .foregroundStyle(isSelected ? .white : .primary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(isSelected ? Color.accentColor : AppTheme.tertiaryBackground)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Dual Ring Gauges
            HStack(spacing: 12) {
                ringGaugeCard(
                    title: L10n.tr("quickmath.outs.flop_to_river", fallback: "翻牌 → 河牌"),
                    probability: calc.flopToRiver,
                    subline: L10n.fmt("quickmath.outs.rule4", fallback: "4x 估 %@", formatPercent(calc.ruleOf4Estimate)),
                    color: Color.accentColor
                )

                ringGaugeCard(
                    title: L10n.tr("quickmath.outs.turn_to_river", fallback: "转牌 → 河牌"),
                    probability: calc.turnToRiver,
                    subline: L10n.fmt("quickmath.outs.rule2", fallback: "2x 估 %@", formatPercent(calc.ruleOf2Estimate)),
                    color: .orange
                )
            }
        }
        .appCard(padding: 16)
    }

    private func ringGaugeCard(
        title: String,
        probability: Double,
        subline: String,
        color: Color
    ) -> some View {
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .stroke(color.opacity(0.16), lineWidth: 7)
                Circle()
                    .trim(from: 0, to: min(probability, 1.0))
                    .stroke(color, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 0.25), value: probability)

                Text(formatPercent(probability))
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
            }
            .frame(width: 68, height: 68)

            VStack(spacing: 2) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(subline)
                    .font(.system(size: 10, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .padding(.horizontal, 8)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(AppTheme.tertiaryBackground)
        )
    }

    // MARK: - Tab 3: 经典对决

    @ViewBuilder
    private var matchupsContent: some View {
        aaEquityChartCard

        matchupGroupCard(
            title: L10n.tr("quickmath.matchup.section_aa", fallback: "AA 对阵"),
            items: QuickMathEngine.aaMatchups
        )

        matchupGroupCard(
            title: L10n.tr("quickmath.matchup.section_classic", fallback: "高频翻前对抗"),
            items: QuickMathEngine.classicMatchups
        )
    }

    private var aaEquityChartCard: some View {
        let sortedAA = QuickMathEngine.aaMatchups.sorted { $0.heroEquity > $1.heroEquity }

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L10n.tr("quickmath.matchup.aa_chart_title", fallback: "AA 胜率对比"))
                    .font(.headline)
                Spacer()
                Text(L10n.tr("quickmath.matchup.aa_chart_note", fallback: "76s 最抗 AA"))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.orange)
            }

            Chart(sortedAA) { item in
                BarMark(
                    x: .value(L10n.tr("chart.axis.opponent", fallback: "对手"), item.villainHand),
                    yStart: .value(L10n.tr("chart.axis.baseline", fallback: "基准"), 65),
                    yEnd: .value(L10n.tr("chart.axis.equity", fallback: "胜率"), item.heroEquity * 100)
                )
                .foregroundStyle(
                    item.villainHand == "76s"
                        ? Color.orange
                        : Color.accentColor
                )
                .cornerRadius(5)
                .annotation(position: .top, spacing: 3) {
                    Text(String(format: "%.0f%%", item.heroEquity * 100))
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
            .chartYScale(domain: 65...102)
            .chartYAxis(.hidden)
            .chartPlotStyle { plotArea in
                plotArea.clipped()
            }
            .chartXAxis {
                AxisMarks { value in
                    AxisValueLabel {
                        if let label = value.as(String.self) {
                            Text(label)
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(.primary)
                        }
                    }
                }
            }
            .frame(height: 156)
        }
        .appCard(padding: 16)
    }

    private func matchupGroupCard(
        title: String,
        items: [MatchupReferenceItem]
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.headline)

            VStack(spacing: 11) {
                ForEach(items) { item in
                    VStack(spacing: 5) {
                        HStack(alignment: .firstTextBaseline) {
                            HStack(spacing: 5) {
                                Text("\(item.heroHand) vs \(item.villainHand)")
                                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                                    .foregroundStyle(.primary)
                                Text(item.tag)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer(minLength: 6)

                            let heroPct = (item.heroEquity * 1000).rounded() / 10
                            let villainPct = max(0, (100.0 - heroPct) * 10).rounded() / 10
                            HStack(spacing: 4) {
                                Text(String(format: "%.1f%%", heroPct))
                                    .foregroundStyle(Color.accentColor)
                                Text("/")
                                    .foregroundStyle(.tertiary)
                                Text(String(format: "%.1f%%", villainPct))
                                    .foregroundStyle(.secondary)
                            }
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .monospacedDigit()
                        }

                        GeometryReader { geo in
                            let heroWidth = max(4, geo.size.width * item.heroEquity)
                            HStack(spacing: 2) {
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(Color.accentColor)
                                    .frame(width: heroWidth)
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(AppTheme.tertiaryBackground)
                            }
                        }
                        .frame(height: 6)
                    }
                }
            }
        }
        .appCard(padding: 16)
    }

    // MARK: - Tab 4: 底池赔率

    @ViewBuilder
    private var potOddsContent: some View {
        let calc = QuickMathEngine.calculatePotOdds(
            potBeforeBet: parsedPot,
            betAmount: parsedBet
        )
        let currentMultiplier = min(max(parsedBet / parsedPot, 0.2), 2.0)

        // Pot Sizing -> Breakeven Equity Curve
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L10n.tr("quickmath.pot.curve_title", fallback: "下分尺度 → 所需胜率"))
                    .font(.headline)
                Spacer()
                Text("16.7% ~ 40%")
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            Chart {
                ForEach(potCurveData) { point in
                    AreaMark(
                        x: .value(L10n.tr("chart.axis.sizing", fallback: "尺度"), point.multiplier),
                        yStart: .value(L10n.tr("chart.axis.baseline", fallback: "基准"), 10),
                        yEnd: .value(L10n.tr("chart.axis.equity", fallback: "胜率"), point.requiredEquity)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color.accentColor.opacity(0.22), Color.accentColor.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .interpolationMethod(.catmullRom)

                    LineMark(
                        x: .value(L10n.tr("chart.axis.sizing", fallback: "尺度"), point.multiplier),
                        y: .value(L10n.tr("chart.axis.equity", fallback: "胜率"), point.requiredEquity)
                    )
                    .foregroundStyle(Color.accentColor)
                    .lineStyle(StrokeStyle(lineWidth: 2.2))
                    .interpolationMethod(.catmullRom)
                }

                PointMark(
                    x: .value(L10n.tr("chart.axis.current", fallback: "当前"), currentMultiplier),
                    y: .value(L10n.tr("chart.axis.equity", fallback: "胜率"), calc.requiredEquity * 100)
                )
                .foregroundStyle(.orange)
                .symbolSize(56)
            }
            .chartXScale(domain: 0.2...2.0)
            .chartYScale(domain: 10...45)
            .chartXAxis {
                AxisMarks(values: [0.33, 0.5, 0.75, 1.0, 1.5, 2.0]) { value in
                    AxisGridLine().foregroundStyle(.secondary.opacity(0.12))
                    AxisValueLabel {
                        if let v = value.as(Double.self) {
                            Text(v == 0.33 ? "1/3" : (v == 0.5 ? "1/2" : (v == 1.0 ? "1x" : String(format: "%.1fx", v))))
                                .font(.caption2)
                                .monospacedDigit()
                        }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: [15, 25, 35, 45]) { value in
                    AxisGridLine().foregroundStyle(.secondary.opacity(0.14))
                    AxisValueLabel {
                        if let v = value.as(Int.self) {
                            Text("\(v)%")
                                .font(.caption2)
                                .monospacedDigit()
                        }
                    }
                }
            }
            .frame(height: 146)
        }
        .appCard(padding: 16)

        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.tr("quickmath.pot.benchmarks_title", fallback: "尺度速查"))
                .font(.headline)

            VStack(spacing: 0) {
                let benchmarks = QuickMathEngine.potSizingBenchmarks
                ForEach(Array(benchmarks.enumerated()), id: \.element.label) { index, item in
                    let res = QuickMathEngine.calculatePotOdds(potBeforeBet: 100, betAmount: 100 * item.multiplier)
                    HStack {
                        Text(item.label)
                            .font(.subheadline.weight(.semibold))
                            .frame(width: 78, alignment: .leading)

                        Text(String(format: "%.1f : 1", res.oddsToOne))
                            .font(.system(.caption, design: .rounded, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)

                        Spacer()

                        Text(formatPercent(res.requiredEquity))
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(Color.accentColor)
                    }
                    .padding(.vertical, 8)

                    if index < benchmarks.count - 1 {
                        Divider().opacity(0.45)
                    }
                }
            }
        }
        .appCard(padding: 16)

        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(L10n.tr("quickmath.pot.calc_title", fallback: "跟分比例速算"))
                    .font(.headline)
                Spacer()
                Text(String(format: "%.1f : 1", calc.oddsToOne))
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(Color.accentColor)
            }

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.tr("quickmath.pot.pot_label", fallback: "底池"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField("200", text: $potAmountText)
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .monospacedDigit()
                        .keyboardType(.decimalPad)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(AppTheme.tertiaryBackground)
                        )
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.tr("quickmath.pot.bet_label", fallback: "对手下分"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField("100", text: $betAmountText)
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .monospacedDigit()
                        .keyboardType(.decimalPad)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(AppTheme.tertiaryBackground)
                        )
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(QuickMathEngine.potSizingBenchmarks, id: \.label) { item in
                        Button {
                            AppTheme.hapticSelection()
                            let value = (parsedPot * item.multiplier).rounded()
                            betAmountText = "\(Int(max(value, 1)))"
                        } label: {
                            Text(item.label)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.primary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(AppTheme.tertiaryBackground)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Visual Pot Composition Bar
            VStack(spacing: 6) {
                GeometryReader { geo in
                    let total = max(calc.totalPotAfterCall, 1)
                    let potW = geo.size.width * (calc.potBeforeBet / total)
                    let betW = geo.size.width * (calc.betAmount / total)
                    HStack(spacing: 2) {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.secondary.opacity(0.35))
                            .frame(width: max(4, potW))
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.orange.opacity(0.8))
                            .frame(width: max(4, betW))
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.accentColor)
                    }
                }
                .frame(height: 8)

                HStack {
                    legendDot(title: L10n.tr("quickmath.pot.legend_pot", fallback: "原池"), color: .secondary.opacity(0.5))
                    legendDot(title: L10n.tr("quickmath.pot.legend_bet", fallback: "对手下分"), color: .orange)
                    legendDot(title: L10n.fmt("quickmath.pot.legend_call", fallback: "你的跟分（%@）", formatPercent(calc.requiredEquity)), color: Color.accentColor)
                    Spacer()
                }
            }

            HStack(spacing: 0) {
                potResultColumn(
                    title: L10n.tr("quickmath.pot.res_equity", fallback: "最低胜率"),
                    value: formatPercent(calc.requiredEquity),
                    color: Color.accentColor
                )
                Divider().frame(height: 32)
                potResultColumn(
                    title: L10n.tr("quickmath.pot.res_odds", fallback: "池分比例"),
                    value: String(format: "%.1f : 1", calc.oddsToOne),
                    color: .primary
                )
                Divider().frame(height: 32)
                potResultColumn(
                    title: L10n.tr("quickmath.pot.res_outs", fallback: "最少 Outs"),
                    value: L10n.fmt("quickmath.pot.res_outs_val", fallback: "翻%lld / 转%lld", calc.minFlopOuts, calc.minTurnOuts),
                    color: .orange
                )
            }
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(AppTheme.tertiaryBackground)
            )
        }
        .appCard(padding: 16)
    }

    private func potResultColumn(title: String, value: String, color: Color) -> some View {
        VStack(spacing: 4) {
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

    private func legendDot(title: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text(title)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Formatting

    private func formatPercent(_ value: Double) -> String {
        let pct = value * 100.0
        if pct < 1.0 {
            return String(format: "%.2f%%", pct)
        }
        return String(format: "%.1f%%", pct)
    }
}
