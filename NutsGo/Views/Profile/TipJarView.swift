import SwiftUI
import StoreKit

struct TipJarView: View {
    @Environment(TipJarStore.self) private var tipJar
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedTier: TipTier = .coffee

    private var activeSelectedTier: TipTier {
        if tipJar.product(for: selectedTier) != nil {
            return selectedTier
        }
        return TipTier.allCases.first(where: { tipJar.product(for: $0) != nil }) ?? .coffee
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                heroCard
                tiersSection
                voluntaryNoteCard
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
        }
        .background(AppTheme.groupedBackground)
        .navigationTitle(L10n.tr("tip.nav_title", fallback: "打赏作者"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await tipJar.loadProductsIfNeeded()
        }
        .alert(
            L10n.tr("tip.thanks_title", fallback: "感谢你的支持"),
            isPresented: Binding(
                get: { tipJar.thankYouTier != nil },
                set: { if !$0 { tipJar.thankYouTier = nil } }
            ),
            presenting: tipJar.thankYouTier
        ) { _ in
            Button(L10n.tr("tip.thanks_btn", fallback: "收下祝福")) {
                tipJar.thankYouTier = nil
            }
        } message: { tier in
            Text(tier.thankYouMessage)
        }
        .alert(
            L10n.tr("common.notice", fallback: "提示"),
            isPresented: Binding(
                get: { tipJar.alertMessage != nil },
                set: { if !$0 { tipJar.alertMessage = nil } }
            )
        ) {
            Button(L10n.tr("common.ok", fallback: "知道了"), role: .cancel) {
                tipJar.alertMessage = nil
            }
        } message: {
            Text(tipJar.alertMessage ?? "")
        }
    }

    // MARK: - Hero Card

    private var heroCard: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.orange.opacity(colorScheme == .dark ? 0.28 : 0.18),
                                Color.amberWarm.opacity(colorScheme == .dark ? 0.18 : 0.10)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 64, height: 64)

                Image(systemName: "cup.and.saucer.fill")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(Color.orange)
            }

            VStack(spacing: 6) {
                Text(L10n.tr("tip.hero.title", fallback: "请作者喝杯咖啡"))
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.primary)

                Text(L10n.fmt("tip.hero.body", fallback: "「%@」是一款独立开发的纯本地记分与统计工具，纯净无广告。如果它在聚会记分时帮到了你，欢迎随心打赏支持后续打磨。", AppBranding.displayName))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
            }

            if tipJar.tipCount > 0 {
                HStack(spacing: 6) {
                    Image(systemName: "heart.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                    Text(L10n.fmt("tip.hero.count_badge", fallback: "已支持 %lld 次 · 感谢一路同行", tipJar.tipCount))
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.orange)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color.orange.opacity(colorScheme == .dark ? 0.20 : 0.12))
                )
                .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity)
        .appCard(padding: 20)
    }

    // MARK: - Tiers Section

    @ViewBuilder
    private var tiersSection: some View {
        switch tipJar.loadState {
        case .idle, .loading:
            VStack(spacing: 12) {
                ProgressView()
                    .controlSize(.regular)
                Text(L10n.tr("tip.loading", fallback: "正在连接 App Store 获取打赏档位…"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 32)
            .appCard(padding: 16)

        case .unavailable(let reason):
            VStack(spacing: 12) {
                Image(systemName: "wifi.exclamationmark")
                    .font(.title2)
                    .foregroundStyle(.secondary)

                Text(reason)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                Button {
                    AppTheme.hapticSelection()
                    Task {
                        await tipJar.loadProducts()
                    }
                } label: {
                    Label(L10n.tr("common.reload", fallback: "重新加载"), systemImage: "arrow.clockwise")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 24)
            .appCard(padding: 16)

        case .loaded:
            VStack(spacing: 12) {
                VStack(spacing: 10) {
                    ForEach(TipTier.allCases) { tier in
                        if let product = tipJar.product(for: tier) {
                            tierRow(tier: tier, product: product)
                        }
                    }
                }

                if let selectedProduct = tipJar.product(for: activeSelectedTier) {
                    purchaseButton(tier: activeSelectedTier, product: selectedProduct)
                }
            }
        }
    }

    private func displayTitle(for tier: TipTier, product: Product) -> String {
        let storeName = product.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return storeName.isEmpty ? tier.title : storeName
    }

    private func tierRow(tier: TipTier, product: Product) -> some View {
        let isSelected = activeSelectedTier == tier
        let isAnyPurchasing = tipJar.purchasingTier != nil
        let titleText = displayTitle(for: tier, product: product)

        return Button {
            AppTheme.hapticSelection()
            withAnimation(.snappy(duration: 0.2)) {
                selectedTier = tier
            }
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(
                            isSelected
                                ? Color.orange.opacity(colorScheme == .dark ? 0.24 : 0.14)
                                : AppTheme.tertiaryBackground
                        )
                        .frame(width: 46, height: 46)

                    Text(tier.emoji)
                        .font(.system(size: 24))
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(titleText)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)

                        if tier.isRecommended {
                            Text(L10n.tr("tip.recommended", fallback: "推荐"))
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(Color.orange)
                                )
                        }
                    }

                    Text(tier.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 8)

                HStack(spacing: 8) {
                    Text(product.displayPrice)
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(isSelected ? Color.orange : .primary)

                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(isSelected ? Color.orange : Color.secondary.opacity(0.4))
                }
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(AppTheme.cardBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.orange.opacity(0.75) : Color.clear,
                        lineWidth: 1.5
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(isAnyPurchasing)
        .opacity(isAnyPurchasing && !isSelected ? 0.6 : 1)
    }

    private func purchaseButton(tier: TipTier, product: Product) -> some View {
        let isPurchasing = tipJar.purchasingTier != nil

        return Button {
            AppTheme.hapticImpact()
            Task {
                await tipJar.purchase(tier)
            }
        } label: {
            HStack(spacing: 8) {
                if isPurchasing {
                    ProgressView()
                        .tint(.white)
                        .controlSize(.small)
                    Text(L10n.tr("tip.purchasing", fallback: "正在连接 App Store…"))
                        .font(.headline.weight(.semibold))
                } else {
                    Text("\(displayTitle(for: tier, product: product)) · \(product.displayPrice)")
                        .font(.headline.weight(.semibold))
                        .monospacedDigit()
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.orange)
            )
        }
        .buttonStyle(.plain)
        .disabled(isPurchasing)
        .padding(.top, 2)
    }

    // MARK: - Voluntary Footer

    private var voluntaryNoteCard: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "checkmark.shield.fill")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.top, 2)

            Text(L10n.tr("tip.voluntary_note", fallback: "打赏完全自愿，通过 Apple 应用内购买安全完成，纯属对独立开发者的心意支持，与会员权益或功能解锁无关。"))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineSpacing(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 6)
        .padding(.top, 2)
    }
}

private extension Color {
    static let amberWarm = Color(red: 1.0, green: 0.72, blue: 0.22)
}

#Preview {
    NavigationStack {
        TipJarView()
    }
    .environment(TipJarStore())
}
