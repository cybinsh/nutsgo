import SwiftUI
import SwiftData

enum HomeToolKind: String, Identifiable, Hashable {
    case equity
    case callFold
    case timer
    case quickMath

    var id: String { rawValue }
}

enum HomeRoute: Hashable {
    case tool(HomeToolKind)
    case settlement(UUID)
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
    let sessions: [GameSession]
    let settlements: [GameSettlement]
    @Binding var navigationPath: [HomeRoute]
    @Binding var pendingSettlement: GameSettlement?
    @Binding var draftSettlementID: UUID?
    let onStartGameTap: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(AppLockManager.self) private var appLock

    @State private var emblemTapCount: Int = 0
    @State private var emblemPulse: Bool = false
    @State private var pulseResetTask: Task<Void, Never>? = nil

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

    private var suggestedLocations: [String] {
        SettlementCreationHelper.suggestedLocations(from: settlements)
    }

    private var lastGamePlayerCandidates: [SelectablePlayerCandidate] {
        SettlementCreationHelper.lastGamePlayerCandidates(from: settlements)
    }

    private var otherHistoricalPlayerCandidates: [SelectablePlayerCandidate] {
        SettlementCreationHelper.otherHistoricalPlayerCandidates(from: settlements)
    }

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
            .appPageNavigationBar(title: "首页") {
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
                case .settlement(let id):
                    if let target = resolveSettlement(id: id) {
                        SettlementDetailView(
                            settlement: target,
                            sessions: sessions,
                            suggestedLocations: suggestedLocations,
                            locationLastPerHand: SettlementCreationHelper.latestPerHandByLocation(
                                from: settlements,
                                excluding: target.id
                            ),
                            lastGamePlayerCandidates: lastGamePlayerCandidates,
                            otherHistoricalPlayerCandidates: otherHistoricalPlayerCandidates,
                            onSaveAndPersist: { settlement in
                                if draftSettlementID == settlement.id {
                                    draftSettlementID = nil
                                }
                                SettlementCreationHelper.saveAndPersist(
                                    settlement,
                                    context: modelContext,
                                    isDecoyMode: appLock.isDecoyMode
                                )
                            },
                            onMarkEdited: { settlement in
                                if draftSettlementID == settlement.id {
                                    draftSettlementID = nil
                                }
                            },
                            onDeleteSettlement: { settlement in
                                deleteSettlement(settlement)
                            }
                        )
                    } else {
                        EmptyStateView(
                            title: "该对局已删除",
                            subtitle: "请返回首页或前往战绩列表查看其他记录。"
                        )
                        .padding(16)
                        .background(AppTheme.groupedBackground)
                    }
                }
            }
            .onChange(of: navigationPath) { oldPath, newPath in
                guard let draftID = draftSettlementID else { return }
                if oldPath.contains(.settlement(draftID)) && !newPath.contains(.settlement(draftID)) {
                    discardUntouchedDraft(id: draftID)
                }
            }
        }
    }

    private func resolveSettlement(id: UUID) -> GameSettlement? {
        if let found = settlements.first(where: { $0.id == id }) {
            return found
        }
        if let pending = pendingSettlement, pending.id == id {
            return pending
        }
        return nil
    }

    private func discardUntouchedDraft(id: UUID) {
        draftSettlementID = nil
        if let target = resolveSettlement(id: id) {
            if pendingSettlement?.id == id {
                pendingSettlement = nil
            }
            SettlementCreationHelper.deleteSettlement(
                target,
                context: modelContext,
                isDecoyMode: appLock.isDecoyMode
            )
        }
    }

    private func deleteSettlement(_ settlement: GameSettlement) {
        let deletedID = settlement.id
        if draftSettlementID == deletedID {
            draftSettlementID = nil
        }
        navigationPath.removeAll { $0 == .settlement(deletedID) }
        if pendingSettlement?.id == deletedID {
            pendingSettlement = nil
        }
        SettlementCreationHelper.deleteSettlement(
            settlement,
            context: modelContext,
            isDecoyMode: appLock.isDecoyMode
        )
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

                        Text("牌桌决策 · 多人结算 · 战绩统计")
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
        .accessibilityLabel("\(AppBranding.displayName)，点击播放徽标动效")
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
                    Text("开始记分")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.primary)

                    Text("立即创建多人记分单并实时统计")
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
