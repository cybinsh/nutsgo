import SwiftUI

struct SessionRowView: View {
    let record: SessionRecord

    @Environment(AppPreferences.self) private var preferences
    @Environment(\.colorScheme) private var colorScheme

    private var semanticColor: Color {
        AppTheme.profitColor(
            for: record.netProfit,
            scheme: preferences.profitColorScheme,
            colorScheme: colorScheme
        )
    }

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(semanticColor)
                .frame(width: 3.5, height: 38)

            VStack(alignment: .leading, spacing: 4) {
                Text(record.location.isEmpty ? L10n.tr("common.other", fallback: "其他") : record.location)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text("\(AppFormatters.fullDate(record.date)) · \(AppFormatters.hours(record.durationHours))")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)

                if !record.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(record.notes)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 3) {
                Text(AppFormatters.signedCurrency(record.netProfit))
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(semanticColor)

                Text(AppFormatters.signedHourly(record.hourlyRate))
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
    }
}
