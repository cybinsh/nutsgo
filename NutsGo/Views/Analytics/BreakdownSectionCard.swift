import SwiftUI

struct LocationBreakdownCard: View {
    let summaries: [LocationSummary]

    @Environment(AppPreferences.self) private var preferences
    @Environment(\.colorScheme) private var colorScheme

    private var maxMagnitude: Double {
        max(summaries.map { abs($0.totalProfit) }.max() ?? 1, 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L10n.tr("analytics.location.title", fallback: "按地点分析"))
                .font(.headline)

            VStack(spacing: 14) {
                ForEach(summaries) { item in
                    let color = AppTheme.profitColor(
                        for: item.totalProfit,
                        scheme: preferences.profitColorScheme,
                        colorScheme: colorScheme
                    )
                    let progress = min(max(abs(item.totalProfit) / maxMagnitude, 0.04), 1.0)

                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(item.location)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)

                            Text(L10n.fmt("analytics.location.meta", fallback: "%lld场 · %@", item.sessionCount, AppFormatters.winRate(item.winRate)))
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)

                            Spacer()

                            VStack(alignment: .trailing, spacing: 1) {
                                Text(AppFormatters.signedCurrency(item.totalProfit))
                                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                                    .monospacedDigit()
                                    .foregroundStyle(color)

                                Text("\(AppFormatters.hours(item.totalHours)) · \(AppFormatters.signedHourly(item.hourlyRate))")
                                    .font(.caption2)
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                        }

                        GeometryReader { proxy in
                            ZStack(alignment: .leading) {
                                Capsule(style: .continuous)
                                    .fill(AppTheme.tertiaryBackground)
                                    .frame(height: 6)

                                Capsule(style: .continuous)
                                    .fill(color.opacity(0.85))
                                    .frame(width: proxy.size.width * progress, height: 6)
                            }
                        }
                        .frame(height: 6)
                    }
                }
            }
        }
        .appCard()
    }
}
