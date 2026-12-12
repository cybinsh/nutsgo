import SwiftUI

struct AnalyticsView: View {
    let sessions: [GameSession]
    let onAddTap: () -> Void

    @Environment(AppPreferences.self) private var preferences
    @Environment(\.colorScheme) private var colorScheme

    @State private var timeRange: AnalyticsTimeRange = .all

    private let twoColumns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    private let threeColumns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 16) {
                    if sessions.isEmpty {
                        EmptyStateView(
                            title: "暂无统计数据",
                            subtitle: "录入对局战绩后，这里将展示累计曲线、月度对比、胜率分析与地点拆解。",
                            buttonTitle: "新增战绩",
                            action: onAddTap
                        )
                    } else {
                        let allRecords = sessions.map(\.record)
                        let scopedRecords = SessionAnalyticsEngine.filter(allRecords, timeRange: timeRange)

                        timeRangePicker

                        if scopedRecords.isEmpty {
                            EmptyStateView(
                                title: "该时间段暂无战绩",
                                subtitle: "切换至「全部」查看完整历史统计。"
                            )
                        } else {
                            let metrics = SessionAnalyticsEngine.overviewMetrics(for: scopedRecords)
                            let monthlySummaries = SessionAnalyticsEngine.monthlySummaries(for: scopedRecords, ascending: false)
                            let locationSummaries = SessionAnalyticsEngine.locationSummaries(for: scopedRecords)

                            overviewHeroCard(metrics: metrics)
                            CumulativeProfitChartCard(records: scopedRecords)
                            efficiencySection(metrics: metrics)
                            extremesSection(metrics: metrics)
                            advancedInsightsSection(metrics: metrics)
                            MonthlyProfitChartCard(summaries: monthlySummaries)
                            MonthlySummaryTableCard(summaries: monthlySummaries, totalMetrics: metrics)
                            LocationBreakdownCard(summaries: locationSummaries)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(AppTheme.groupedBackground)
            .appPageNavigationBar(title: "统计") {
                EmptyView()
            }
        }
    }

    private var timeRangePicker: some View {
        Picker("统计区间", selection: $timeRange) {
            ForEach(AnalyticsTimeRange.allCases) { range in
                Text(range.rawValue).tag(range)
            }
        }
        .pickerStyle(.segmented)
        .onChange(of: timeRange) { _, _ in
            AppTheme.hapticSelection()
        }
    }

    private func overviewHeroCard(metrics: OverviewMetrics) -> some View {
        let profitColor = AppTheme.profitColor(
            for: metrics.totalProfit,
            scheme: preferences.profitColorScheme,
            colorScheme: colorScheme
        )

        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center) {
                Text("累计净分")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)

                Spacer()

                Text("\(metrics.totalSessions) 场 · \(AppFormatters.hours(metrics.totalHours))")
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        Capsule(style: .continuous)
                            .fill(AppTheme.tertiaryBackground)
                    )
            }

            Text(AppFormatters.signedCurrency(metrics.totalProfit))
                .font(.system(size: 40, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(profitColor)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Divider()

            HStack(spacing: 0) {
                heroMiniMetric(
                    title: "时均净分",
                    value: AppFormatters.signedHourly(metrics.hourlyRate),
                    color: AppTheme.profitColor(
                        for: metrics.hourlyRate,
                        scheme: preferences.profitColorScheme,
                        colorScheme: colorScheme
                    )
                )

                Divider()
                    .frame(height: 32)

                heroMiniMetric(
                    title: "胜率",
                    value: AppFormatters.winRate(metrics.winRate),
                    subtitle: "\(metrics.winningSessions)胜\(metrics.losingSessions)负\(metrics.breakevenSessions > 0 ? "\(metrics.breakevenSessions)平" : "")",
                    color: .primary
                )

                Divider()
                    .frame(height: 32)

                heroMiniMetric(
                    title: "场均净分",
                    value: AppFormatters.signedCurrency(metrics.averageProfitPerSession, forceOneDecimal: true),
                    color: AppTheme.profitColor(
                        for: metrics.averageProfitPerSession,
                        scheme: preferences.profitColorScheme,
                        colorScheme: colorScheme
                    )
                )
            }
        }
        .appCard(padding: 18)
    }

    private func heroMiniMetric(
        title: String,
        value: String,
        subtitle: String? = nil,
        color: Color
    ) -> some View {
        VStack(alignment: .center, spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)

            Text(value)
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func efficiencySection(metrics: OverviewMetrics) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("效率与胜率")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 2)

            LazyVGrid(columns: twoColumns, spacing: 12) {
                MetricCardView(
                    title: "时均得分",
                    value: AppFormatters.signedHourly(metrics.hourlyRate),
                    subtitle: "净积分 \(AppFormatters.signedCurrency(metrics.totalProfit))",
                    valueColor: AppTheme.profitColor(
                        for: metrics.hourlyRate,
                        scheme: preferences.profitColorScheme,
                        colorScheme: colorScheme
                    )
                )

                MetricCardView(
                    title: "胜率",
                    value: AppFormatters.winRate(metrics.winRate),
                    subtitle: "\(metrics.winningSessions)胜 · \(metrics.losingSessions)负\(metrics.breakevenSessions > 0 ? " · \(metrics.breakevenSessions)平" : "")"
                )

                MetricCardView(
                    title: "总时长",
                    value: AppFormatters.hours(metrics.totalHours),
                    subtitle: "共 \(metrics.totalSessions) 场"
                )

                MetricCardView(
                    title: "场均积分",
                    value: AppFormatters.signedCurrency(metrics.averageProfitPerSession, forceOneDecimal: true),
                    subtitle: "单场平均净积分",
                    valueColor: AppTheme.profitColor(
                        for: metrics.averageProfitPerSession,
                        scheme: preferences.profitColorScheme,
                        colorScheme: colorScheme
                    )
                )
            }
        }
    }

    private func extremesSection(metrics: OverviewMetrics) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("积分极值与均值")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 2)

            LazyVGrid(columns: twoColumns, spacing: 12) {
                MetricCardView(
                    title: "单场最高得分",
                    value: metrics.maxWin.map { AppFormatters.signedCurrency($0) } ?? "—",
                    valueColor: metrics.maxWin != nil
                        ? AppTheme.positiveColor(scheme: preferences.profitColorScheme, colorScheme: colorScheme)
                        : .secondary
                )

                MetricCardView(
                    title: "单场最大失分",
                    value: metrics.maxLoss.map { AppFormatters.signedCurrency($0) } ?? "—",
                    valueColor: metrics.maxLoss != nil
                        ? AppTheme.negativeColor(scheme: preferences.profitColorScheme, colorScheme: colorScheme)
                        : .secondary
                )

                MetricCardView(
                    title: "胜场场均得分",
                    value: metrics.averageWin.map { AppFormatters.signedCurrency($0, forceOneDecimal: true) } ?? "—",
                    valueColor: metrics.averageWin != nil
                        ? AppTheme.positiveColor(scheme: preferences.profitColorScheme, colorScheme: colorScheme)
                        : .secondary
                )

                MetricCardView(
                    title: "负场场均失分",
                    value: metrics.averageLoss.map { AppFormatters.signedCurrency($0, forceOneDecimal: true) } ?? "—",
                    valueColor: metrics.averageLoss != nil
                        ? AppTheme.negativeColor(scheme: preferences.profitColorScheme, colorScheme: colorScheme)
                        : .secondary
                )
            }
        }
    }

    private func advancedInsightsSection(metrics: OverviewMetrics) -> some View {
        let streakSubtitle: String = {
            guard let outcome = metrics.currentStreakOutcome, metrics.currentStreakCount > 0 else {
                return "—"
            }
            switch outcome {
            case .win: return "当前 \(metrics.currentStreakCount) 连胜"
            case .loss: return "当前 \(metrics.currentStreakCount) 连负"
            case .breakeven: return "上场平局"
            }
        }()

        return VStack(alignment: .leading, spacing: 10) {
            Text("进阶洞察")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 2)

            LazyVGrid(columns: threeColumns, spacing: 10) {
                MetricCardView(
                    title: "得失比",
                    value: AppFormatters.ratio(metrics.profitLossRatio),
                    subtitle: "均得 / 均失"
                )

                MetricCardView(
                    title: "最长连胜",
                    value: "\(metrics.longestWinStreak) 场",
                    subtitle: streakSubtitle
                )

                MetricCardView(
                    title: "最大回撤",
                    value: metrics.maxDrawdown > 0
                        ? AppFormatters.signedCurrency(-metrics.maxDrawdown)
                        : "0",
                    subtitle: "峰值至谷底",
                    valueColor: metrics.maxDrawdown > 0
                        ? AppTheme.negativeColor(scheme: preferences.profitColorScheme, colorScheme: colorScheme)
                        : .secondary
                )
            }
        }
    }
}
