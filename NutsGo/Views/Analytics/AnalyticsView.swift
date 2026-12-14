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
        ScrollView {
            LazyVStack(spacing: 16) {
                if sessions.isEmpty {
                    EmptyStateView(
                        title: L10n.tr("analytics.empty.title", fallback: "暂无统计数据"),
                        subtitle: L10n.tr("analytics.empty.sub", fallback: "录入对局战绩后，这里将展示累计曲线、月度对比、胜率分析与地点拆解。"),
                        buttonTitle: L10n.tr("analytics.empty.btn", fallback: "新增战绩"),
                        action: onAddTap
                    )
                } else {
                    let allRecords = sessions.map(\.record)
                    let scopedRecords = SessionAnalyticsEngine.filter(allRecords, timeRange: timeRange)

                    timeRangePicker

                    if scopedRecords.isEmpty {
                        EmptyStateView(
                            title: L10n.tr("analytics.range_empty.title", fallback: "该时间段暂无战绩"),
                            subtitle: L10n.tr("analytics.range_empty.sub", fallback: "切换至「全部」查看完整历史统计。")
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
        .navigationTitle(L10n.tr("records.stats_btn", fallback: "统计"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }

    private var timeRangePicker: some View {
        Picker(L10n.tr("analytics.range_picker", fallback: "统计区间"), selection: $timeRange) {
            ForEach(AnalyticsTimeRange.allCases) { range in
                Text(range.title).tag(range)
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
                Text(L10n.tr("analytics.hero.cum_net", fallback: "累计净分"))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)

                Spacer()

                Text(L10n.fmt("analytics.hero.sessions_hours", fallback: "%lld 场 · %@", metrics.totalSessions, AppFormatters.hours(metrics.totalHours)))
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
                    title: L10n.tr("analytics.hero.hourly", fallback: "时均净分"),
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
                    title: L10n.tr("analytics.metric.win_rate", fallback: "胜率"),
                    value: AppFormatters.winRate(metrics.winRate),
                    subtitle: wldSubtitle(metrics: metrics, compact: true),
                    color: .primary
                )

                Divider()
                    .frame(height: 32)

                heroMiniMetric(
                    title: L10n.tr("analytics.hero.avg_session", fallback: "场均净分"),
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
            Text(L10n.tr("analytics.section.efficiency", fallback: "效率与胜率"))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 2)

            LazyVGrid(columns: twoColumns, spacing: 12) {
                MetricCardView(
                    title: L10n.tr("analytics.metric.hourly_rate", fallback: "时均得分"),
                    value: AppFormatters.signedHourly(metrics.hourlyRate),
                    subtitle: L10n.fmt("analytics.metric.net_points_sub", fallback: "净积分 %@", AppFormatters.signedCurrency(metrics.totalProfit)),
                    valueColor: AppTheme.profitColor(
                        for: metrics.hourlyRate,
                        scheme: preferences.profitColorScheme,
                        colorScheme: colorScheme
                    )
                )

                MetricCardView(
                    title: L10n.tr("analytics.metric.win_rate", fallback: "胜率"),
                    value: AppFormatters.winRate(metrics.winRate),
                    subtitle: wldSubtitle(metrics: metrics, compact: false)
                )

                MetricCardView(
                    title: L10n.tr("analytics.metric.total_hours", fallback: "总时长"),
                    value: AppFormatters.hours(metrics.totalHours),
                    subtitle: L10n.fmt("analytics.metric.total_sessions_sub", fallback: "共 %lld 场", metrics.totalSessions)
                )

                MetricCardView(
                    title: L10n.tr("analytics.metric.avg_session", fallback: "场均积分"),
                    value: AppFormatters.signedCurrency(metrics.averageProfitPerSession, forceOneDecimal: true),
                    subtitle: L10n.tr("analytics.metric.avg_session_sub", fallback: "单场平均净积分"),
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
            Text(L10n.tr("analytics.section.extremes", fallback: "积分极值与均值"))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 2)

            LazyVGrid(columns: twoColumns, spacing: 12) {
                MetricCardView(
                    title: L10n.tr("analytics.metric.max_win", fallback: "单场最高得分"),
                    value: metrics.maxWin.map { AppFormatters.signedCurrency($0) } ?? "—",
                    valueColor: metrics.maxWin != nil
                        ? AppTheme.positiveColor(scheme: preferences.profitColorScheme, colorScheme: colorScheme)
                        : .secondary
                )

                MetricCardView(
                    title: L10n.tr("analytics.metric.max_loss", fallback: "单场最大失分"),
                    value: metrics.maxLoss.map { AppFormatters.signedCurrency($0) } ?? "—",
                    valueColor: metrics.maxLoss != nil
                        ? AppTheme.negativeColor(scheme: preferences.profitColorScheme, colorScheme: colorScheme)
                        : .secondary
                )

                MetricCardView(
                    title: L10n.tr("analytics.metric.avg_win", fallback: "胜场场均得分"),
                    value: metrics.averageWin.map { AppFormatters.signedCurrency($0, forceOneDecimal: true) } ?? "—",
                    valueColor: metrics.averageWin != nil
                        ? AppTheme.positiveColor(scheme: preferences.profitColorScheme, colorScheme: colorScheme)
                        : .secondary
                )

                MetricCardView(
                    title: L10n.tr("analytics.metric.avg_loss", fallback: "负场场均失分"),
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
            case .win: return L10n.fmt("analytics.streak.win", fallback: "当前 %lld 连胜", metrics.currentStreakCount)
            case .loss: return L10n.fmt("analytics.streak.loss", fallback: "当前 %lld 连负", metrics.currentStreakCount)
            case .breakeven: return L10n.tr("analytics.streak.even", fallback: "上场平局")
            }
        }()

        return VStack(alignment: .leading, spacing: 10) {
            Text(L10n.tr("analytics.section.advanced", fallback: "进阶洞察"))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 2)

            LazyVGrid(columns: threeColumns, spacing: 10) {
                MetricCardView(
                    title: L10n.tr("analytics.metric.wl_ratio", fallback: "得失比"),
                    value: AppFormatters.ratio(metrics.profitLossRatio),
                    subtitle: L10n.tr("analytics.metric.wl_ratio_sub", fallback: "均得 / 均失")
                )

                MetricCardView(
                    title: L10n.tr("analytics.metric.longest_win", fallback: "最长连胜"),
                    value: L10n.fmt("analytics.metric.sessions_value", fallback: "%lld 场", metrics.longestWinStreak),
                    subtitle: streakSubtitle
                )

                MetricCardView(
                    title: L10n.tr("analytics.metric.max_drawdown", fallback: "最大回撤"),
                    value: metrics.maxDrawdown > 0
                        ? AppFormatters.signedCurrency(-metrics.maxDrawdown)
                        : "0",
                    subtitle: L10n.tr("analytics.metric.max_drawdown_sub", fallback: "峰值至谷底"),
                    valueColor: metrics.maxDrawdown > 0
                        ? AppTheme.negativeColor(scheme: preferences.profitColorScheme, colorScheme: colorScheme)
                        : .secondary
                )
            }
        }
    }

    private func wldSubtitle(metrics: OverviewMetrics, compact: Bool) -> String {
        if metrics.breakevenSessions > 0 {
            return compact
                ? L10n.fmt("analytics.wld.compact_tie", fallback: "%lld胜%lld负%lld平", metrics.winningSessions, metrics.losingSessions, metrics.breakevenSessions)
                : L10n.fmt("analytics.wld.wide_tie", fallback: "%lld胜 · %lld负 · %lld平", metrics.winningSessions, metrics.losingSessions, metrics.breakevenSessions)
        }
        return compact
            ? L10n.fmt("analytics.wld.compact", fallback: "%lld胜%lld负", metrics.winningSessions, metrics.losingSessions)
            : L10n.fmt("analytics.wld.wide", fallback: "%lld胜 · %lld负", metrics.winningSessions, metrics.losingSessions)
    }
}
