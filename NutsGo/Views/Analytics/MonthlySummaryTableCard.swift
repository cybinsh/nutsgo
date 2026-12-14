import SwiftUI

struct MonthlySummaryTableCard: View {
    let summaries: [MonthlySummary]
    let totalMetrics: OverviewMetrics

    @Environment(AppPreferences.self) private var preferences
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.tr("table.monthly.title", fallback: "月度战绩汇总"))
                .font(.headline)

            VStack(spacing: 0) {
                headerRow
                    .padding(.bottom, 8)

                Divider()

                ForEach(Array(summaries.enumerated()), id: \.element.id) { index, item in
                    dataRow(
                        month: item.monthKey,
                        sessions: "\(item.sessionCount)",
                        winRate: AppFormatters.winRate(item.winRate),
                        hours: AppFormatters.hours(item.totalHours),
                        profit: item.totalProfit,
                        hourly: item.hourlyRate,
                        isBold: false
                    )
                    .padding(.vertical, 9)

                    if index < summaries.count - 1 {
                        Divider()
                            .opacity(0.5)
                    }
                }

                Divider()
                    .padding(.top, 2)

                dataRow(
                    month: L10n.tr("common.total", fallback: "合计"),
                    sessions: "\(totalMetrics.totalSessions)",
                    winRate: AppFormatters.winRate(totalMetrics.winRate),
                    hours: AppFormatters.hours(totalMetrics.totalHours),
                    profit: totalMetrics.totalProfit,
                    hourly: totalMetrics.hourlyRate,
                    isBold: true
                )
                .padding(.top, 10)
            }
        }
        .appCard()
    }

    private var headerRow: some View {
        HStack(spacing: 4) {
            Text(L10n.tr("table.monthly.col_month", fallback: "月份"))
                .frame(width: 64, alignment: .leading)
            Text(L10n.tr("table.monthly.col_sessions", fallback: "场次"))
                .frame(width: 34, alignment: .trailing)
            Text(L10n.tr("table.monthly.col_winrate", fallback: "胜率"))
                .frame(width: 48, alignment: .trailing)
            Text(L10n.tr("table.monthly.col_hours", fallback: "时长"))
                .frame(width: 44, alignment: .trailing)
            Text(L10n.tr("table.monthly.col_points", fallback: "积分"))
                .frame(maxWidth: .infinity, alignment: .trailing)
            Text(L10n.tr("table.monthly.col_hourly", fallback: "时均"))
                .frame(width: 68, alignment: .trailing)
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.secondary)
    }

    private func dataRow(
        month: String,
        sessions: String,
        winRate: String,
        hours: String,
        profit: Double,
        hourly: Double,
        isBold: Bool
    ) -> some View {
        let profitColor = AppTheme.profitColor(
            for: profit,
            scheme: preferences.profitColorScheme,
            colorScheme: colorScheme
        )

        return HStack(spacing: 4) {
            Text(month)
                .frame(width: 64, alignment: .leading)
                .font(isBold ? .caption.weight(.bold) : .caption.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(.primary)

            Text(sessions)
                .frame(width: 34, alignment: .trailing)
                .font(isBold ? .caption.weight(.semibold) : .caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)

            Text(winRate)
                .frame(width: 48, alignment: .trailing)
                .font(isBold ? .caption.weight(.semibold) : .caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)

            Text(hours)
                .frame(width: 44, alignment: .trailing)
                .font(isBold ? .caption.weight(.semibold) : .caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)

            Text(AppFormatters.signedCurrency(profit))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .font(.system(.caption, design: .rounded, weight: isBold ? .bold : .semibold))
                .monospacedDigit()
                .foregroundStyle(profitColor)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Text(AppFormatters.signedCurrency(hourly, forceOneDecimal: true))
                .frame(width: 68, alignment: .trailing)
                .font(.system(.caption, design: .rounded, weight: isBold ? .semibold : .regular))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }
}
