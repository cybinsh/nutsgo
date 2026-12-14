import SwiftUI
import Charts

struct CumulativeProfitChartCard: View {
    let records: [SessionRecord]

    @Environment(AppPreferences.self) private var preferences
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedWindow: OverviewChartWindow = .all
    @State private var selectedIndex: Int?

    private var points: [CumulativePoint] {
        SessionAnalyticsEngine.cumulativeSeries(for: records, window: selectedWindow)
    }

    private var selectedPoint: CumulativePoint? {
        guard let selectedIndex else { return nil }
        return points.first { $0.index == selectedIndex }
            ?? points.min(by: { abs($0.index - selectedIndex) < abs($1.index - selectedIndex) })
    }

    private var windowTotalProfit: Double {
        points.last?.cumulativeProfit ?? 0
    }

    private var lineColor: Color {
        if windowTotalProfit > 0.0001 {
            return AppTheme.positiveColor(scheme: preferences.profitColorScheme, colorScheme: colorScheme)
        } else if windowTotalProfit < -0.0001 {
            return AppTheme.negativeColor(scheme: preferences.profitColorScheme, colorScheme: colorScheme)
        } else {
            return .accentColor
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            headerView

            if points.isEmpty {
                Text(L10n.tr("chart.cum.empty", fallback: "当前时间段暂无战绩记录"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 170)
            } else {
                chartView
                    .frame(height: 196)
            }
        }
        .appCard()
        .onChange(of: selectedIndex) { oldValue, newValue in
            if newValue != nil && oldValue != newValue {
                AppTheme.hapticSelection()
            }
        }
        .onChange(of: selectedWindow) { _, _ in
            selectedIndex = nil
            AppTheme.hapticSelection()
        }
        .onChange(of: records.map(\.id)) { _, _ in
            selectedIndex = nil
        }
    }

    private var headerView: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.tr("chart.cum.title", fallback: "累计净分走势"))
                        .font(.headline)

                    if let point = selectedPoint {
                        HStack(spacing: 6) {
                            Text("\(AppFormatters.fullDate(point.session.date)) · \(point.session.location)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    } else {
                        HStack(spacing: 6) {
                            Text(L10n.fmt("chart.cum.window_count", fallback: "%@ %lld 场", selectedWindow.title, points.count))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(AppFormatters.signedCurrency(windowTotalProfit))
                                .font(.system(.caption, design: .rounded, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(AppTheme.profitColor(
                                    for: windowTotalProfit,
                                    scheme: preferences.profitColorScheme,
                                    colorScheme: colorScheme
                                ))
                        }
                    }
                }

                Spacer(minLength: 8)

                Picker(L10n.tr("chart.cum.window_picker", fallback: "走势窗口"), selection: $selectedWindow) {
                    ForEach(OverviewChartWindow.allCases) { window in
                        Text(window.title).tag(window)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 168)
            }

            if let point = selectedPoint {
                HStack(spacing: 12) {
                    Label {
                        Text(L10n.fmt("chart.cum.single_val", fallback: "单场 %@", AppFormatters.signedCurrency(point.session.netProfit)))
                            .font(.system(.caption, design: .rounded, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(AppTheme.profitColor(
                                for: point.session.netProfit,
                                scheme: preferences.profitColorScheme,
                                colorScheme: colorScheme
                            ))
                    } icon: {
                        Image(systemName: "circle.fill")
                            .font(.system(size: 6))
                            .foregroundStyle(AppTheme.profitColor(
                                for: point.session.netProfit,
                                scheme: preferences.profitColorScheme,
                                colorScheme: colorScheme
                            ))
                    }

                    Text(L10n.fmt("chart.cum.total_val", fallback: "累计 %@", AppFormatters.signedCurrency(point.cumulativeProfit)))
                        .font(.system(.caption, design: .rounded, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(AppTheme.profitColor(
                            for: point.cumulativeProfit,
                            scheme: preferences.profitColorScheme,
                            colorScheme: colorScheme
                        ))

                    Spacer()

                    Text(L10n.fmt("common.session_ordinal", fallback: "第 %lld 场", point.index))
                        .font(.caption2)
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
    }

    private var chartView: some View {
        let axisZero = L10n.tr("chart.axis.zero", fallback: "零轴")
        let axisSession = L10n.tr("table.monthly.col_sessions", fallback: "场次")
        let axisBaseline = L10n.tr("chart.axis.baseline", fallback: "基准")
        let axisCum = L10n.tr("chart.axis.cum_points", fallback: "累计积分")
        let axisSelected = L10n.tr("chart.axis.selected", fallback: "选中场次")
        return Chart {
            RuleMark(y: .value(axisZero, 0))
                .foregroundStyle(Color.secondary.opacity(0.35))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))

            ForEach(points) { point in
                AreaMark(
                    x: .value(axisSession, point.index),
                    yStart: .value(axisBaseline, 0),
                    yEnd: .value(axisCum, point.cumulativeProfit)
                )
                .interpolationMethod(.monotone)
                .foregroundStyle(
                    LinearGradient(
                        colors: [lineColor.opacity(0.22), lineColor.opacity(0.02)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

                LineMark(
                    x: .value(axisSession, point.index),
                    y: .value(axisCum, point.cumulativeProfit)
                )
                .interpolationMethod(.monotone)
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                .foregroundStyle(lineColor)

                if points.count == 1 {
                    PointMark(
                        x: .value(axisSession, point.index),
                        y: .value(axisCum, point.cumulativeProfit)
                    )
                    .foregroundStyle(lineColor)
                    .symbolSize(50)
                }
            }

            if let point = selectedPoint {
                RuleMark(x: .value(axisSelected, point.index))
                    .foregroundStyle(Color.secondary.opacity(0.45))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))

                PointMark(
                    x: .value(axisSelected, point.index),
                    y: .value(axisCum, point.cumulativeProfit)
                )
                .foregroundStyle(lineColor)
                .symbolSize(64)
            }
        }
        .chartXSelection(value: $selectedIndex)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { value in
                AxisValueLabel {
                    if let idx = value.as(Int.self),
                       let match = points.first(where: { $0.index == idx }) {
                        Text(AppFormatters.shortDate(match.session.date))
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
