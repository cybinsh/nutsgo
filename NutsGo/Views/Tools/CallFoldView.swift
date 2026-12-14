import SwiftUI

struct CallFoldView: View {
    @Environment(\.colorScheme) private var colorScheme

    @State private var callPercentage: Double = 50
    @State private var currentRoll: CallFoldRoll? = nil
    @State private var history: [CallFoldRoll] = []

    // Animation state
    @State private var isSpinning: Bool = false
    @State private var rotationDegrees: Double = 0
    @State private var cardScale: CGFloat = 1.0
    @State private var rippleScale: CGFloat = 0.85
    @State private var rippleOpacity: Double = 0.0
    @State private var flashingNumber: Int? = nil
    @State private var spinTask: Task<Void, Never>? = nil

    private let presets: [Int] = [30, 50, 70]

    private var intCallPct: Int {
        CallFoldEngine.clampedCallPercentage(Int(callPercentage.rounded()))
    }

    private var intFoldPct: Int {
        100 - intCallPct
    }

    private var accentThemeColor: Color {
        guard let decision = currentRoll?.decision, !isSpinning else {
            return .purple
        }
        return decision == .call ? .green : Color(red: 0.90, green: 0.24, blue: 0.27)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                decisionStage
                primaryActionButton
                frequencyCard
                if !history.isEmpty {
                    historyCard
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 16)
        }
        .background(AppTheme.groupedBackground)
        .navigationTitle("Call / Fold")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .onDisappear {
            spinTask?.cancel()
        }
    }

    // MARK: - Animated 3D Decision Card Stage

    private var decisionStage: some View {
        ZStack {
            // Soft expanding reveal pulse ring
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .stroke(accentThemeColor.opacity(rippleOpacity), lineWidth: 3)
                .frame(width: 224, height: 274)
                .scaleEffect(rippleScale)

            // Ambient radial glow behind the card
            Circle()
                .fill(accentThemeColor.opacity(isSpinning ? 0.18 : (currentRoll == nil ? 0.10 : 0.16)))
                .frame(width: 230, height: 230)
                .blur(radius: 36)
                .animation(.easeInOut(duration: 0.35), value: accentThemeColor)

            // Interactive 3D flipping decision card
            Button {
                triggerRoll()
            } label: {
                decisionCardFace
                    .frame(width: 214, height: 264)
                    .scaleEffect(cardScale)
                    .rotation3DEffect(
                        .degrees(rotationDegrees),
                        axis: (x: 0, y: 1, z: 0),
                        perspective: 0.45
                    )
            }
            .buttonStyle(.plain)
            .disabled(isSpinning)
            .accessibilityLabel(currentRoll.map {
                L10n.fmt("callfold.result_a11y", fallback: "结果 %@，再次点击重新决策", $0.decision.title)
            } ?? L10n.tr("callfold.idle_a11y", fallback: "点击开始 Call 或 Fold 决策"))
        }
        .frame(maxWidth: .infinity)
        .frame(height: 296)
    }

    private var decisionCardFace: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(cardSurfaceGradient)
                .shadow(
                    color: accentThemeColor.opacity(colorScheme == .dark ? 0.28 : 0.18),
                    radius: 18,
                    x: 0,
                    y: 10
                )

            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(accentThemeColor.opacity(0.32), lineWidth: 1.5)

            // Inner frame line for crisp playing-card feel
            RoundedRectangle(cornerRadius: 19, style: .continuous)
                .strokeBorder(accentThemeColor.opacity(0.14), lineWidth: 1)
                .padding(9)

            if isSpinning {
                spinningContent
            } else if let roll = currentRoll {
                revealedContent(roll)
            } else {
                idleContent
            }
        }
    }

    private var cardSurfaceGradient: LinearGradient {
        if colorScheme == .dark {
            return LinearGradient(
                colors: [Color(white: 0.16), Color(white: 0.11)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        } else {
            return LinearGradient(
                colors: [.white, Color(white: 0.97)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    private var idleContent: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(Color.purple.opacity(0.14))
                    .frame(width: 68, height: 68)

                Image(systemName: "sparkles")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(.purple)
            }

            VStack(spacing: 4) {
                Text("Call / Fold")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(.primary)

                Text(L10n.tr("callfold.idle_hint", fallback: "轻触卡片或下方按钮\n随机给出决策参考"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(20)
    }

    private var spinningContent: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(Color.purple.opacity(0.16))
                    .frame(width: 68, height: 68)

                Text(flashingNumber.map { String(format: "%02d", $0) } ?? "--")
                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.purple)
            }

            Text(L10n.tr("callfold.rolling", fallback: "决策中…"))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .padding(20)
    }

    private func revealedContent(_ roll: CallFoldRoll) -> some View {
        let color = roll.decision == .call ? Color.green : Color(red: 0.90, green: 0.24, blue: 0.27)
        let icon = roll.decision == .call ? "checkmark.circle.fill" : "xmark.circle.fill"

        return VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(color.opacity(0.15))
                    .frame(width: 66, height: 66)

                Image(systemName: icon)
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(color)
            }

            VStack(spacing: 2) {
                Text(roll.decision.title)
                    .font(.system(size: 36, weight: .heavy, design: .rounded))
                    .foregroundStyle(color)

                Text(roll.decision.chineseLabel)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.primary)
            }

            Text(roll.decision.tagline)
                .font(.caption)
                .foregroundStyle(.secondary)

            Text(L10n.fmt("callfold.roll_badge", fallback: "随机数 %lld · Call %lld%%", roll.rolledNumber, roll.callPercentage))
                .font(.caption2.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(color)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(
                    Capsule(style: .continuous)
                        .fill(color.opacity(0.12))
                )
        }
        .padding(18)
    }

    // MARK: - Primary Action Button

    private var primaryActionButton: some View {
        Button {
            triggerRoll()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: isSpinning ? "arrow.triangle.2.circlepath" : "sparkles")
                    .font(.headline)
                Text(isSpinning
                     ? L10n.tr("callfold.btn_flipping", fallback: "决策翻转中…")
                     : (currentRoll == nil ? L10n.tr("callfold.btn_start", fallback: "开始决策") : L10n.tr("callfold.btn_again", fallback: "再来一次")))
                    .font(.headline.weight(.semibold))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(isSpinning ? Color.purple.opacity(0.65) : accentThemeColor)
            )
            .shadow(color: accentThemeColor.opacity(0.24), radius: 8, x: 0, y: 4)
        }
        .buttonStyle(.plain)
        .disabled(isSpinning)
    }

    // MARK: - Mixed-Strategy Frequency Control

    private var frequencyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(L10n.tr("callfold.weight_header", fallback: "概率权重"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)

                Spacer()

                HStack(spacing: 10) {
                    Text("Call \(intCallPct)%")
                        .foregroundStyle(.green)
                    Text("·")
                        .foregroundStyle(.tertiary)
                    Text("Fold \(intFoldPct)%")
                        .foregroundStyle(Color(red: 0.90, green: 0.24, blue: 0.27))
                }
                .font(.caption.weight(.bold))
                .monospacedDigit()
            }

            // Dual-color visual split bar
            GeometryReader { geo in
                let callWidth = geo.size.width * CGFloat(intCallPct) / 100.0
                HStack(spacing: 2) {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Color.green.opacity(0.85))
                        .frame(width: max(8, callWidth - 1))

                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Color(red: 0.90, green: 0.24, blue: 0.27).opacity(0.85))
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 8)

            Slider(value: $callPercentage, in: 5...95, step: 5)
                .tint(.green)
                .disabled(isSpinning)

            HStack(spacing: 8) {
                ForEach(presets, id: \.self) { pct in
                    let isSelected = intCallPct == pct
                    Button {
                        AppTheme.hapticSelection()
                        withAnimation(.snappy(duration: 0.2)) {
                            callPercentage = Double(pct)
                        }
                    } label: {
                        Text("\(pct) / \(100 - pct)")
                            .font(.caption.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(isSelected ? .white : .primary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(isSelected ? Color.accentColor : AppTheme.tertiaryBackground)
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(isSpinning)
                }
            }
        }
        .appCard(padding: 16)
    }

    // MARK: - Compact Recent Roll History

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L10n.fmt("callfold.recent_header", fallback: "最近记录（%lld）", history.count))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)

                Spacer()

                Button(L10n.tr("common.clear", fallback: "清空")) {
                    AppTheme.hapticSelection()
                    withAnimation(.easeInOut(duration: 0.2)) {
                        history.removeAll()
                        currentRoll = nil
                    }
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .disabled(isSpinning)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(history) { item in
                        let color = item.decision == .call
                            ? Color.green
                            : Color(red: 0.90, green: 0.24, blue: 0.27)
                        HStack(spacing: 4) {
                            Text(item.decision.title)
                                .font(.caption2.weight(.bold))
                            Text("\(item.rolledNumber)")
                                .font(.caption2.weight(.medium))
                                .monospacedDigit()
                                .opacity(0.85)
                        }
                        .foregroundStyle(color)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(color.opacity(0.13))
                        )
                    }
                }
            }
        }
        .appCard(padding: 14)
    }

    // MARK: - Spin & Reveal Choreography

    private func triggerRoll() {
        guard !isSpinning else { return }

        spinTask?.cancel()
        isSpinning = true
        rippleScale = 0.92
        rippleOpacity = 0.0
        AppTheme.hapticImpact()

        let nextRoll = CallFoldEngine.roll(callPercentage: intCallPct)

        // Start smooth multi-turn 3D flip (2 full rotations = 720 degrees so face lands upright)
        withAnimation(.timingCurve(0.18, 0.88, 0.24, 1.0, duration: 0.85)) {
            rotationDegrees += 720
        }
        withAnimation(.easeOut(duration: 0.22)) {
            cardScale = 1.06
        }

        spinTask = Task {
            // Rapidly cycle preview numbers with soft ticking haptics while flipping
            for step in 0..<7 {
                guard !Task.isCancelled else { return }
                flashingNumber = Int.random(in: 1...100)
                if step % 2 == 1 {
                    AppTheme.hapticSelection()
                }
                try? await Task.sleep(for: .milliseconds(90))
            }

            guard !Task.isCancelled else { return }

            // Reveal decision right as the flip settles
            flashingNumber = nil
            currentRoll = nextRoll
            history.insert(nextRoll, at: 0)
            if history.count > 12 {
                history.removeLast()
            }
            isSpinning = false
            AppTheme.hapticImpact()

            // Crisp spring settle + radial pulse wave
            withAnimation(.spring(response: 0.34, dampingFraction: 0.62)) {
                cardScale = 1.0
            }

            rippleScale = 0.95
            rippleOpacity = 0.65
            withAnimation(.easeOut(duration: 0.55)) {
                rippleScale = 1.24
                rippleOpacity = 0.0
            }
        }
    }
}

#Preview {
    NavigationStack {
        CallFoldView()
    }
}
