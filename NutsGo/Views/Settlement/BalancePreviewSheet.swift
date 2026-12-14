import SwiftUI

struct BalancePreviewSheet: View {
    let proposalResult: Result<BalanceProposal, BalanceProposalError>
    let onConfirm: (BalanceProposal) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        NavigationStack {
            Group {
                switch proposalResult {
                case .success(let proposal):
                    proposalContent(proposal)
                case .failure(let error):
                    errorContent(error)
                }
            }
            .background(AppTheme.groupedBackground)
            .navigationTitle(L10n.tr("balance.nav_title", fallback: "分差配平确认"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.tr("common.cancel", fallback: "取消")) {
                        dismiss()
                    }
                }
            }
        }
    }

    private func proposalContent(_ proposal: BalanceProposal) -> some View {
        let isShortage: Bool
        let titleText: String
        let detailText: String

        switch proposal.state {
        case .shortage(let amount):
            isShortage = true
            titleText = L10n.fmt("balance.shortage_title", fallback: "分差缺口 %@", AppFormatters.plainCurrency(amount))
            detailText = L10n.fmt("balance.shortage_detail", fallback: "由以下 %lld 位正收益玩家按比例平摊（最大余数法取整到 1 单位），不会修改原始初始分与结算分记录。", proposal.allocations.count)
        case .surplus(let amount):
            isShortage = false
            titleText = L10n.fmt("balance.surplus_title", fallback: "分差盈余 %@", AppFormatters.plainCurrency(amount))
            detailText = L10n.fmt("balance.surplus_detail", fallback: "按负收益比例分配给以下 %lld 位负收益玩家（最大余数法取整到 1 单位），不会修改原始初始分与结算分记录。", proposal.allocations.count)
        case .balanced:
            isShortage = false
            titleText = L10n.tr("settlement.status.balanced_exact", fallback: "总分已平")
            detailText = ""
        }

        return ScrollView {
            VStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: isShortage ? "exclamationmark.triangle.fill" : "plus.circle.fill")
                            .foregroundStyle(isShortage ? .orange : .blue)
                        Text(titleText)
                            .font(.headline)
                    }

                    Text(detailText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .appCard()

                VStack(alignment: .leading, spacing: 10) {
                    Text(L10n.tr("balance.breakdown_header", fallback: "分摊明细（请核对）"))
                        .font(.headline)

                    HStack(spacing: 4) {
                        Text(L10n.tr("common.player", fallback: "玩家"))
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(L10n.tr("balance.col_raw", fallback: "原始"))
                            .frame(width: 64, alignment: .trailing)
                        Text(L10n.tr("balance.col_share", fallback: "占比"))
                            .frame(width: 48, alignment: .trailing)
                        Text(L10n.tr("balance.col_adj", fallback: "调整"))
                            .frame(width: 58, alignment: .trailing)
                        Text(L10n.tr("balance.col_final", fallback: "最终"))
                            .frame(width: 66, alignment: .trailing)
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)

                    Divider()

                    ForEach(Array(proposal.allocations.enumerated()), id: \.element.id) { index, item in
                        HStack(spacing: 4) {
                            Text(item.name)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)

                            Text(AppFormatters.signedCurrency(item.rawNet))
                                .font(.system(.caption, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .frame(width: 64, alignment: .trailing)

                            Text(AppFormatters.winRate(item.shareRatio))
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .frame(width: 48, alignment: .trailing)

                            Text(AppFormatters.signedCurrency(item.adjustment))
                                .font(.system(.caption, design: .rounded, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(AppTheme.profitColor(
                                    for: item.adjustment,
                                    scheme: preferences.profitColorScheme,
                                    colorScheme: colorScheme
                                ))
                                .frame(width: 58, alignment: .trailing)

                            Text(AppFormatters.signedCurrency(item.finalNet))
                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(AppTheme.profitColor(
                                    for: item.finalNet,
                                    scheme: preferences.profitColorScheme,
                                    colorScheme: colorScheme
                                ))
                                .frame(width: 66, alignment: .trailing)
                        }
                        .padding(.vertical, 6)

                        if index < proposal.allocations.count - 1 {
                            Divider().opacity(0.5)
                        }
                    }
                }
                .appCard()

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.tr("balance.zero_sum_title", fallback: "总分零和校验"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(L10n.fmt(
                            "balance.zero_sum_detail",
                            fallback: "原始差额 %@ → 配平后总和 %@",
                            AppFormatters.signedCurrency(proposal.totalRawNetBefore),
                            AppFormatters.signedCurrency(proposal.totalFinalNetAfter)
                        ))
                            .font(.system(.subheadline, design: .rounded, weight: .semibold))
                            .monospacedDigit()
                    }
                    Spacer()
                    Image(systemName: "checkmark.seal.fill")
                        .font(.title2)
                        .foregroundStyle(.green)
                }
                .appCard()

                Button {
                    AppTheme.hapticImpact()
                    onConfirm(proposal)
                    dismiss()
                } label: {
                    Text(L10n.tr("balance.confirm_btn", fallback: "确认应用配平"))
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(16)
        }
    }

    private func errorContent(_ error: BalanceProposalError) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.circle.fill")
                .font(.system(size: 44))
                .foregroundStyle(.orange)

            Text(L10n.tr("balance.cannot_title", fallback: "无法按比例配平"))
                .font(.headline)

            Text(error.localizedDescription)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button(L10n.tr("balance.back_btn", fallback: "返回核对积分")) {
                dismiss()
            }
            .buttonStyle(.borderedProminent)
            .padding(.top, 6)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
