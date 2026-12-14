import SwiftUI
import SwiftData

struct SessionDetailView: View {
    let session: GameSession
    let allRecords: [SessionRecord]
    let onEdit: () -> Void

    @Query(sort: \GameSettlement.createdAt, order: .reverse) private var settlements: [GameSettlement]
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.colorScheme) private var colorScheme

    @State private var showTransfers: Bool = false

    private var record: SessionRecord {
        session.record
    }

    private var matchedSettlement: GameSettlement? {
        guard let matchedID = SettlementEngine.matchSettlementID(
            for: record,
            in: settlements,
            id: \.id,
            date: \.date,
            location: \.location,
            syncedSessionID: \.syncedSessionID,
            players: \.playerRecords
        ) else {
            return nil
        }
        return settlements.first(where: { $0.id == matchedID })
    }

    private var cumulativePoint: CumulativePoint? {
        SessionAnalyticsEngine.cumulativeSeries(for: allRecords).first { $0.id == session.id }
    }

    private var profitColor: Color {
        AppTheme.profitColor(
            for: record.netProfit,
            scheme: preferences.profitColorScheme,
            colorScheme: colorScheme
        )
    }

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                headerCard
                metricsGrid
                if let settlement = matchedSettlement {
                    tableStandingsCard(settlement: settlement)
                }
                if let point = cumulativePoint {
                    cumulativeContextCard(point: point)
                }
                notesCard
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(AppTheme.groupedBackground)
        .navigationTitle(L10n.tr("session_detail.nav_title", fallback: "战绩详情"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(L10n.tr("session_detail.nav_title", fallback: "战绩详情"))
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(.primary)
            }

            ToolbarItem(placement: .topBarTrailing) {
                Button(L10n.tr("common.edit", fallback: "编辑")) {
                    AppTheme.hapticImpact()
                    onEdit()
                }
            }
        }
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(record.outcome.label)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(profitColor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        Capsule(style: .continuous)
                            .fill(profitColor.opacity(0.14))
                    )

                Spacer()

                Text(AppFormatters.fullDate(record.date))
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            Text(AppFormatters.signedCurrency(record.netProfit))
                .font(.system(size: 40, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(profitColor)

            Label(record.location.isEmpty ? L10n.tr("common.other", fallback: "其他") : record.location, systemImage: "mappin.and.ellipse")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCard(padding: 18)
    }

    private var metricsGrid: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            MetricCardView(
                title: L10n.tr("session_detail.hourly", fallback: "本场时均"),
                value: AppFormatters.signedHourly(record.hourlyRate),
                valueColor: profitColor
            )

            MetricCardView(
                title: L10n.tr("session_detail.duration", fallback: "对局时长"),
                value: AppFormatters.hours(record.durationHours)
            )
        }
    }

    private func cumulativeContextCard(point: CumulativePoint) -> some View {
        let cumColor = AppTheme.profitColor(
            for: point.cumulativeProfit,
            scheme: preferences.profitColorScheme,
            colorScheme: colorScheme
        )

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(L10n.tr("session_detail.cum_header", fallback: "历史累计上下文"))
                    .font(.headline)
                Spacer()
                Text(L10n.fmt("common.session_ordinal", fallback: "第 %lld 场", point.index))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.tr("session_detail.cum_net", fallback: "截至本场累计净分"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(AppFormatters.signedCurrency(point.cumulativeProfit))
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(cumColor)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .trailing, spacing: 4) {
                    Text(L10n.tr("session_detail.cum_hours_hourly", fallback: "累计时长 · 累计时均"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("\(AppFormatters.hours(point.cumulativeHours)) · \(AppFormatters.signedHourly(point.cumulativeHourlyRate))")
                        .font(.system(.subheadline, design: .rounded, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                }
            }
        }
        .appCard()
    }

    private var notesCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.tr("session_detail.notes_header", fallback: "复盘备注"))
                .font(.headline)

            let trimmed = record.notes.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                Text(L10n.tr("session_detail.notes_empty", fallback: "暂无备注，点击右上角「编辑」可补充本场关键节点或复盘心得。"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                Text(trimmed)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCard()
    }

    private func tableStandingsCard(settlement: GameSettlement) -> some View {
        let playerRecords = settlement.playerRecords
        let summary = SettlementEngine.summary(for: playerRecords)
        let rankedPlayers = playerRecords.sorted { lhs, rhs in
            if abs(lhs.finalNet - rhs.finalNet) > 0.005 {
                return lhs.finalNet > rhs.finalNet
            }
            return lhs.orderIndex < rhs.orderIndex
        }
        let transfers = summary.isSettled ? SettlementEngine.computeTransfers(for: playerRecords) : []

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.tr("session_detail.table_standings", fallback: "本局全员战况"))
                        .font(.headline)
                    Text(L10n.fmt("session_detail.table_meta", fallback: "%lld 人局 · 总初始分 %@", summary.playerCount, AppFormatters.plainCurrency(summary.totalBuyIn)))
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if summary.hasAdjustments {
                    Text(L10n.tr("settlement.status.balanced_adj", fallback: "已按比例配平"))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.green)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color.green.opacity(0.14))
                        )
                }
            }

            VStack(spacing: 0) {
                ForEach(Array(rankedPlayers.enumerated()), id: \.element.id) { index, player in
                    let playerColor = AppTheme.profitColor(
                        for: player.finalNet,
                        scheme: preferences.profitColorScheme,
                        colorScheme: colorScheme
                    )

                    HStack(spacing: 10) {
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(playerColor)
                            .frame(width: 3.5, height: 34)

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(player.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                if player.isMe {
                                    Text(L10n.tr("common.me", fallback: "我"))
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1.5)
                                        .background(
                                            Capsule(style: .continuous)
                                                .fill(Color.accentColor)
                                        )
                                }
                            }

                            Text(L10n.fmt("session_detail.player_in_out", fallback: "起 %@ · 终 %@", AppFormatters.plainCurrency(player.buyIn), AppFormatters.plainCurrency(player.cashOut)))
                                .font(.caption2)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        VStack(alignment: .trailing, spacing: 2) {
                            Text(AppFormatters.signedCurrency(player.finalNet))
                                .font(.system(.headline, design: .rounded, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(playerColor)

                            if player.hasAdjustment {
                                Text(L10n.fmt("session_detail.player_raw_adj", fallback: "原%@ 配%@", AppFormatters.signedCurrency(player.rawNet), AppFormatters.signedCurrency(player.adjustment)))
                                    .font(.system(size: 10, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(.vertical, 9)

                    if index < rankedPlayers.count - 1 {
                        Divider()
                            .padding(.leading, 14)
                    }
                }
            }

            if !transfers.isEmpty {
                Divider()

                DisclosureGroup(L10n.fmt("session_detail.transfers_disclosure", fallback: "最简结算明细（%lld 笔）", transfers.count), isExpanded: $showTransfers) {
                    VStack(spacing: 0) {
                        ForEach(Array(transfers.enumerated()), id: \.element.id) { index, transfer in
                            HStack(spacing: 8) {
                                Text(transfer.fromName)
                                    .font(.caption.weight(.semibold))
                                Image(systemName: "arrow.right")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                Text(transfer.toName)
                                    .font(.caption.weight(.semibold))
                                Spacer()
                                Text(AppFormatters.plainCurrency(transfer.amount))
                                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                                    .monospacedDigit()
                            }
                            .padding(.vertical, 6)

                            if index < transfers.count - 1 {
                                Divider().opacity(0.4)
                            }
                        }
                    }
                    .padding(.top, 4)
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            }
        }
        .appCard()
    }
}
