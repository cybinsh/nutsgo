import SwiftUI
import Charts

struct MonthlyProfitChartCard: View {
    let summaries: [MonthlySummary]

    @Environment(AppPreferences.self) private var preferences
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedMonthKey: String?

    private var chronologicalSummaries: [MonthlySummary] {
        summaries.sorted { $0.monthKey < $1.monthKey }
    }

    private var selectedSummary: MonthlySummary? {
        guard let selectedMonthKey else { return nil }
        return chronologicalSummaries.first { $0.monthKey == selectedMonthKey }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(L10n.tr("chart.monthly.title", fallback: "月度积分对比"))
                        .font(.headline)
                    Spacer()
                    if selectedSummary == nil {
                        Text(L10n.tr("chart.monthly.hold_hint", fallback: "按住柱条查看详情"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                if let item = selectedSummary {
                    let color = AppTheme.profitColor(
                        for: item.totalProfit,
                        scheme: preferences.profitColorScheme,
                        colorScheme: colorScheme
                    )
                    HStack(spacing: 10) {
                        Text(AppFormatters.monthTitle(item.monthKey))
                            .font(.caption.weight(.semibold))
                        Text(L10n.fmt("chart.monthly.selected_meta", fallback: "%lld场 · 胜率%@", item.sessionCount, AppFormatters.winRate(item.winRate)))
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(AppFormatters.signedCurrency(item.totalProfit))
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(color)
                        Text(AppFormatters.signedHourly(item.hourlyRate))
                            .font(.caption2)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(AppTheme.tertiaryBackground)
                    )
                }
            }

            if chronologicalSummaries.isEmpty {
                Text(L10n.tr("chart.monthly.empty", fallback: "暂无月度数据"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 160)
            } else {
                Chart {
                    RuleMark(y: .value(L10n.tr("chart.axis.zero", fallback: "零轴"), 0))
                        .foregroundStyle(Color.secondary.opacity(0.35))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))

                    ForEach(chronologicalSummaries) { item in
                        let barColor = AppTheme.profitColor(
                            for: item.totalProfit,
                            scheme: preferences.profitColorScheme,
                            colorScheme: colorScheme
                        )
                        let isDimmed = selectedMonthKey != nil && selectedMonthKey != item.monthKey

                        BarMark(
                            x: .value(L10n.tr("table.monthly.col_month", fallback: "月份"), item.monthKey),
                            y: .value(L10n.tr("chart.axis.monthly_points", fallback: "月度积分"), item.totalProfit)
                        )
                        .foregroundStyle(barColor.opacity(isDimmed ? 0.35 : 0.92))
                        .cornerRadius(6)
                    }
                }
                .chartXSelection(value: $selectedMonthKey)
                .chartXAxis {
                    AxisMarks(values: chronologicalSummaries.map(\.monthKey)) { value in
                        AxisValueLabel {
                            if let key = value.as(String.self) {
                                Text(AppFormatters.shortMonthLabel(key))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                            .foregroundStyle(Color.secondary.opacity(0.18))
                        AxisValueLabel {
                            if let amount = value.as(Double.self) {
                                Text(compactYAxisLabel(amount))
                                    .font(.caption2)
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .frame(height: 196)
            }
        }
        .appCard()
        .onChange(of: selectedMonthKey) { oldValue, newValue in
            if newValue != nil && oldValue != newValue {
                AppTheme.hapticSelection()
            }
        }
    }

    private func compactYAxisLabel(_ value: Double) -> String {
        if abs(value) >= 1000 {
            let k = value / 1000.0
            let sign = value > 0 ? "+" : "-"
            if abs(k.rounded() - k) < 0.05 {
                return "\(sign)\(Int(abs(k).rounded()))k"
            }
            return String(format: "%@%.1fk", sign, abs(k))
        }
        return AppFormatters.signedCurrency(value)
    }
}
