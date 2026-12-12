import SwiftUI

private enum HomeToolKind: String, Identifiable {
    case equity
    case callFold
    case timer
    case quickMath

    var id: String { rawValue }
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
    let onStartGameTap: () -> Void

    @State private var emblemPatternIndex: Int = 0
    @State private var emblemPulse: Bool = false
    @State private var pulseResetTask: Task<Void, Never>? = nil

    private static let emblemPatterns: [[CGFloat]] = [
        [16, 26, 21, 36],
        [32, 18, 34, 22],
        [20, 36, 16, 30],
        [36, 24, 32, 18],
        [24, 30, 36, 26]
    ]

    private let toolItems: [HomeToolItem] = [
        HomeToolItem(
            kind: .equity,
            title: "胜率计算",
            subtitle: "翻前 / 翻后模拟",
            systemImage: "desktopcomputer",
            tint: .orange
        ),
        HomeToolItem(
            kind: .callFold,
            title: "Call / Fold",
            subtitle: "关键决策参考",
            systemImage: "sparkles",
            tint: .purple
        ),
        HomeToolItem(
            kind: .timer,
            title: "倒计时",
            subtitle: "回合 / 行动计时",
            systemImage: "timer",
            tint: .red
        ),
        HomeToolItem(
            kind: .quickMath,
            title: "概率速算",
            subtitle: "成牌 / 买花 / 胜率速查",
            systemImage: "percent",
            tint: .teal
        )
    ]

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        NavigationStack {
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
            .appPageNavigationBar(title: "首页") {
                EmptyView()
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

                // Subtle emerald-cyan ambient glow behind geek bar emblem
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(red: 0.16, green: 0.80, blue: 0.58).opacity(emblemPulse ? 0.46 : 0.24),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 2,
                            endRadius: 72
                        )
                    )
                    .frame(width: 144, height: 144)
                    .scaleEffect(emblemPulse ? 1.18 : 1.0)
                    .offset(x: 124, y: 0)
                    .animation(.spring(response: 0.32, dampingFraction: 0.62), value: emblemPulse)

                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(AppBranding.displayName)
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)

                        Text("牌桌决策 · 多人结算 · 战绩统计")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Color.white.opacity(0.76))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 8)

                    geekBarsEmblem
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
            }
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.white.opacity(emblemPulse ? 0.18 : 0.09), lineWidth: 0.8)
            )
            .shadow(color: Color.black.opacity(0.14), radius: 10, x: 0, y: 5)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(AppBranding.displayName)，点击播放徽标动效")
    }

    private func triggerEmblemTap() {
        AppTheme.hapticImpact()
        emblemPatternIndex = (emblemPatternIndex + 1) % Self.emblemPatterns.count
        emblemPulse = true
        pulseResetTask?.cancel()
        pulseResetTask = Task {
            try? await Task.sleep(for: .milliseconds(210))
            guard !Task.isCancelled else { return }
            emblemPulse = false
        }
    }

    private var geekBarsEmblem: some View {
        let heights = Self.emblemPatterns[emblemPatternIndex]
        return HStack(alignment: .bottom, spacing: 5) {
            ForEach(0..<heights.count, id: \.self) { index in
                let height = heights[index]
                let normalizedOpacity = 0.42 + Double((height - 16) / 20) * 0.58
                geekBar(height: height, opacity: min(max(normalizedOpacity, 0.42), 1.0))
                    .animation(
                        .spring(response: 0.34, dampingFraction: 0.54)
                            .delay(Double(index) * 0.032),
                        value: emblemPatternIndex
                    )
            }
        }
        .frame(height: 36, alignment: .bottom)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(emblemPulse ? 0.11 : 0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.white.opacity(emblemPulse ? 0.22 : 0.08), lineWidth: 0.6)
                )
        )
        .scaleEffect(emblemPulse ? 1.08 : 1.0)
        .animation(.spring(response: 0.26, dampingFraction: 0.58), value: emblemPulse)
        .accessibilityHidden(true)
    }

    private func geekBar(height: CGFloat, opacity: Double) -> some View {
        RoundedRectangle(cornerRadius: 3, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [
                        Color(red: 0.22, green: 0.90, blue: 0.64).opacity(opacity),
                        Color(red: 0.14, green: 0.68, blue: 0.96).opacity(opacity * 0.85)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .frame(width: 7, height: height)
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

                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(.green)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("开一局")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.primary)

                    Text("立即新建多人对局并实时计分")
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
            Text("实用工具")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 2)

            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(toolItems) { item in
                    NavigationLink {
                        switch item.kind {
                        case .equity:
                            EquityCalculatorView()
                        case .callFold:
                            CallFoldView()
                        case .timer:
                            CountdownTimerView()
                        case .quickMath:
                            QuickMathView()
                        }
                    } label: {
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
