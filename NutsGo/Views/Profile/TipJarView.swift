import SwiftUI
import StoreKit

struct TipJarView: View {
    @Environment(TipJarStore.self) private var tipJar
    @Environment(AppLockManager.self) private var appLock
    @Environment(\.colorScheme) private var colorScheme

    private var visibleTipCount: Int {
        appLock.isDecoyMode ? 0 : tipJar.tipCount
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
        .navigationTitle("打赏作者")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task {
            await tipJar.loadProductsIfNeeded()
        }
        .alert(
            "感谢你的支持",
            isPresented: Binding(
                get: { tipJar.thankYouTier != nil },
                set: { if !$0 { tipJar.thankYouTier = nil } }
            ),
            presenting: tipJar.thankYouTier
        ) { _ in
            Button("收下祝福") {
                tipJar.thankYouTier = nil
            }
        } message: { tier in
            Text(tier.thankYouMessage)
        }
        .alert(
            "提示",
            isPresented: Binding(
                get: { tipJar.alertMessage != nil },
                set: { if !$0 { tipJar.alertMessage = nil } }
            )
        ) {
            Button("知道了", role: .cancel) {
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
                Text("请作者喝杯咖啡")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.primary)

                Text("「\(AppBranding.displayName)」是一款独立开发的纯本地记账工具，无广告、无订阅、全部核心功能免费。如果它在聚会记分时帮到了你，欢迎随心打赏支持后续打磨。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
            }

            if visibleTipCount > 0 {
                HStack(spacing: 6) {
                    Image(systemName: "heart.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                    Text("已支持 \(visibleTipCount) 次 · 感谢一路同行")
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
                Text("正在连接 App Store 获取打赏档位…")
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
                    Label("重新加载", systemImage: "arrow.clockwise")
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
            VStack(spacing: 10) {
                ForEach(TipTier.allCases) { tier in
                    if let product = tipJar.product(for: tier) {
                        tierRow(tier: tier, product: product)
                    }
                }
            }
        }
    }

    private func tierRow(tier: TipTier, product: Product) -> some View {
        let isPurchasingThis = tipJar.purchasingTier == tier
        let isAnyPurchasing = tipJar.purchasingTier != nil

        return Button {
            AppTheme.hapticImpact()
            Task {
                await tipJar.purchase(tier)
            }
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(
                            tier.isRecommended
                                ? Color.orange.opacity(colorScheme == .dark ? 0.24 : 0.14)
                                : AppTheme.tertiaryBackground
                        )
                        .frame(width: 46, height: 46)

                    Text(tier.emoji)
                        .font(.system(size: 24))
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(tier.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)

                        if tier.isRecommended {
                            Text("推荐")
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

                Group {
                    if isPurchasingThis {
                        ProgressView()
                            .controlSize(.small)
                            .frame(minWidth: 66, minHeight: 32)
                    } else {
                        Text(product.displayPrice)
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(tier.isRecommended ? .white : Color.accentColor)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(
                                        tier.isRecommended
                                            ? Color.orange
                                            : Color.accentColor.opacity(colorScheme == .dark ? 0.22 : 0.12)
                                    )
                            )
                    }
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
                        tier.isRecommended ? Color.orange.opacity(0.45) : Color.clear,
                        lineWidth: 1.2
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(isAnyPurchasing)
        .opacity(isAnyPurchasing && !isPurchasingThis ? 0.6 : 1)
    }

    // MARK: - Voluntary Footer

    private var voluntaryNoteCard: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "checkmark.shield.fill")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.top, 2)

            Text("打赏完全自愿，通过 Apple 应用内购买安全完成。App 全部功能均永久免费开放，打赏不会解锁额外付费限制。")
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
    .environment(AppLockManager())
}
