import SwiftUI

enum HomeToolKind: String, Identifiable, Hashable {
    case equity
    case callFold
    case timer
    case quickMath

    var id: String { rawValue }
}

enum HomeRoute: Hashable {
    case tool(HomeToolKind)
}

private struct HomeToolItem: Identifiable {
    let kind: HomeToolKind
    let title: String
    let subtitle: String
    let systemImage: String
    let tint: Color

    var id: HomeToolKind { kind }
}

struct HomeView: View {
    @Binding var navigationPath: [HomeRoute]
    let onStartGameTap: () -> Void

    @State private var emblemTapCount: Int = 0
    @State private var emblemPulse: Bool = false
    @State private var pulseResetTask: Task<Void, Never>? = nil

    private var toolItems: [HomeToolItem] {
        [
        HomeToolItem(
            kind: .equity,
            title: L10n.tr("home.tool.equity.title", fallback: "胜率计算"),
            subtitle: L10n.tr("home.tool.equity.sub", fallback: "翻前 / 翻后模拟"),
            systemImage: "desktopcomputer",
            tint: .orange
        ),
        HomeToolItem(
            kind: .callFold,
            title: L10n.tr("home.tool.callfold.title", fallback: "Call / Fold"),
            subtitle: L10n.tr("home.tool.callfold.sub", fallback: "关键决策参考"),
            systemImage: "sparkles",
            tint: .purple
        ),
        HomeToolItem(
            kind: .timer,
            title: L10n.tr("home.tool.timer.title", fallback: "倒计时"),
            subtitle: L10n.tr("home.tool.timer.sub", fallback: "回合 / 行动计时"),
            systemImage: "timer",
            tint: .red
        ),
        HomeToolItem(
            kind: .quickMath,
            title: L10n.tr("home.tool.quickmath.title", fallback: "概率速算"),
            subtitle: L10n.tr("home.tool.quickmath.sub", fallback: "成牌 / 买花 / 胜率速查"),
            systemImage: "percent",
            tint: .teal
        )
        ]
    }

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        NavigationStack(path: $navigationPath) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    showcaseBanner
                    startGameCard
                    toolsSection
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }
            .background(AppTheme.groupedBackground)
            .appPageNavigationBar(title: L10n.tr("tab.home", fallback: "首页")) {
                EmptyView()
            }
            .navigationDestination(for: HomeRoute.self) { route in
                switch route {
                case .tool(let kind):
                    switch kind {
                    case .equity:
                        EquityCalculatorView()
                    case .callFold:
                        CallFoldView()
                    case .timer:
                        CountdownTimerView()
                    case .quickMath:
                        QuickMathView()
                    }
                }
            }
        }
    }

    // MARK: - Minimalist Geek Showcase Banner

    private var showcaseBanner: some View {
        Button {
            triggerEmblemTap()
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.06, green: 0.08, blue: 0.12),
                                Color(red: 0.10, green: 0.14, blue: 0.20)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                // Subtle emerald-cyan ambient glow behind app emblem
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(red: 0.16, green: 0.80, blue: 0.58).opacity(emblemPulse ? 0.52 : 0.26),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 2,
                            endRadius: 72
                        )
                    )
                    .frame(width: 144, height: 144)
                    .scaleEffect(emblemPulse ? 1.22 : 1.0)
                    .offset(x: 124, y: 0)
                    .animation(.spring(response: 0.32, dampingFraction: 0.62), value: emblemPulse)

                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(AppBranding.displayName)
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)

                        Text(AppBranding.slogan)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Color.white.opacity(0.76))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 8)

                    appLogoEmblem
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
            }
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.white.opacity(emblemPulse ? 0.20 : 0.09), lineWidth: 0.8)
            )
            .shadow(color: Color.black.opacity(0.14), radius: 10, x: 0, y: 5)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.fmt("home.banner.a11y", fallback: "%@，点击播放徽标动效", AppBranding.displayName))
    }

    private func triggerEmblemTap() {
        AppTheme.hapticImpact()
        emblemTapCount += 1
        emblemPulse = true
        pulseResetTask?.cancel()
        pulseResetTask = Task {
            try? await Task.sleep(for: .milliseconds(260))
            guard !Task.isCancelled else { return }
            emblemPulse = false
        }
    }

    private var appLogoEmblem: some View {
        let tiltDirection: Double = emblemTapCount.isMultiple(of: 2) ? 1.0 : -1.0
        return Image("AppLogo")
            .resizable()
            .scaledToFill()
            .frame(width: 52, height: 52)
            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color(red: 0.22, green: 0.90, blue: 0.64).opacity(emblemPulse ? 0.85 : 0.42),
                                Color(red: 0.14, green: 0.68, blue: 0.96).opacity(emblemPulse ? 0.70 : 0.26)
                            ],
                            startPoint: .topTrailing,
                            endPoint: .bottomLeading
                        ),
                        lineWidth: emblemPulse ? 1.4 : 0.9
                    )
            )
            .shadow(
                color: Color(red: 0.16, green: 0.80, blue: 0.58).opacity(emblemPulse ? 0.45 : 0.20),
                radius: emblemPulse ? 12 : 6,
                x: 0,
                y: 2
            )
            .scaleEffect(emblemPulse ? 1.10 : 1.0)
            .rotation3DEffect(
                .degrees(emblemPulse ? 12 * tiltDirection : 0),
                axis: (x: 0.2, y: 1.0, z: 0.1),
                perspective: 0.6
            )
            .animation(.spring(response: 0.30, dampingFraction: 0.56), value: emblemPulse)
            .accessibilityHidden(true)
    }

    // MARK: - Start Game

    private var startGameCard: some View {
        Button {
            AppTheme.hapticImpact()
            onStartGameTap()
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.green.opacity(0.14))
                        .frame(width: 56, height: 56)

                    Image(systemName: "doc.badge.plus")
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(.green)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.tr("home.start_game.title", fallback: "记录新 Session"))
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.primary)

                    Text(L10n.tr("home.start_game.sub", fallback: "立即创建多人记分单并实时统计"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .appCard(padding: 18)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Tools

    private var toolsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.tr("home.tools.header", fallback: "实用工具"))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 2)

            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(toolItems) { item in
                    NavigationLink(value: HomeRoute.tool(item.kind)) {
                        VStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(item.tint.opacity(0.14))
                                    .frame(width: 48, height: 48)

                                Image(systemName: item.systemImage)
                                    .font(.system(size: 22, weight: .semibold))
                                    .foregroundStyle(item.tint)
                            }

                            VStack(spacing: 3) {
                                Text(item.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)

                                Text(item.subtitle)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .appCard(padding: 18)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
