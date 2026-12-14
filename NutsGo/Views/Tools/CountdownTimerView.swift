import SwiftUI
import AudioToolbox
import UIKit

struct CountdownTimerView: View {
    @Environment(\.colorScheme) private var colorScheme

    @State private var mode: CountdownMode = .shotClock
    @State private var totalSeconds: TimeInterval = TimeInterval(CountdownMode.shotClock.defaultSeconds)
    @State private var remainingSeconds: TimeInterval = TimeInterval(CountdownMode.shotClock.defaultSeconds)
    @State private var isRunning: Bool = false
    @State private var endDate: Date? = nil
    @State private var roundNumber: Int = 1
    @State private var soundEnabled: Bool = true
    @State private var lastWarnedWholeSecond: Int? = nil
    @State private var expiredPulse: Bool = false
    @State private var tickTask: Task<Void, Never>? = nil

    private var progress: Double {
        CountdownTimerEngine.progress(remaining: remainingSeconds, total: totalSeconds)
    }

    private var urgency: CountdownUrgency {
        CountdownTimerEngine.urgency(remaining: remainingSeconds, total: totalSeconds)
    }

    private var ringColor: Color {
        switch urgency {
        case .normal: return .accentColor
        case .warning: return .orange
        case .critical, .expired: return Color(red: 0.90, green: 0.24, blue: 0.27)
        }
    }

    private var isExpired: Bool {
        urgency == .expired
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                modePicker
                circularGaugeCard
                controlButtonsRow
                presetsCard
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
        }
        .background(AppTheme.groupedBackground)
        .navigationTitle(L10n.tr("home.tool.timer.title", fallback: "倒计时"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    AppTheme.hapticSelection()
                    soundEnabled.toggle()
                } label: {
                    Image(systemName: soundEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                        .foregroundStyle(soundEnabled ? Color.accentColor : Color.secondary)
                }
                .accessibilityLabel(soundEnabled
                                    ? L10n.tr("timer.sound_off_a11y", fallback: "关闭提示音")
                                    : L10n.tr("timer.sound_on_a11y", fallback: "开启提示音"))
            }
        }
        .onDisappear {
            stopTickLoop()
            setScreenAwake(false)
        }
    }

    // MARK: - Mode Picker

    private var modePicker: some View {
        Picker(L10n.tr("timer.mode_picker", fallback: "计时模式"), selection: $mode) {
            ForEach(CountdownMode.allCases) { item in
                Text(item.title).tag(item)
            }
        }
        .pickerStyle(.segmented)
        .onChange(of: mode) { _, newMode in
            AppTheme.hapticSelection()
            switchMode(to: newMode)
        }
    }

    // MARK: - Circular Progress Gauge

    private var circularGaugeCard: some View {
        VStack(spacing: 14) {
            if mode == .roundTimer {
                HStack(spacing: 10) {
                    Text(L10n.fmt("timer.round_number", fallback: "第 %lld 回合", roundNumber))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)

                    Button {
                        AppTheme.hapticSelection()
                        roundNumber += 1
                        resetTimer(autoStart: false)
                    } label: {
                        Text(L10n.tr("timer.next_round", fallback: "下一回合"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(Color.accentColor.opacity(0.12))
                            )
                    }
                    .buttonStyle(.plain)
                }
            }

            ZStack {
                // Soft ambient glow when critical/expired
                if urgency == .critical || urgency == .expired {
                    Circle()
                        .fill(ringColor.opacity(expiredPulse ? 0.22 : 0.08))
                        .frame(width: 246, height: 246)
                        .blur(radius: 22)
                }

                // Track ring
                Circle()
                    .stroke(AppTheme.tertiaryBackground, lineWidth: 14)
                    .frame(width: 224, height: 224)

                // Active progress ring
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(
                        AngularGradient(
                            gradient: Gradient(colors: [ringColor.opacity(0.65), ringColor]),
                            center: .center,
                            startAngle: .degrees(0),
                            endAngle: .degrees(360)
                        ),
                        style: StrokeStyle(lineWidth: 14, lineCap: .round)
                    )
                    .frame(width: 224, height: 224)
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: isRunning ? 0.05 : 0.25), value: progress)

                // Center readout
                VStack(spacing: 6) {
                    Text(CountdownTimerEngine.formattedClock(remaining: remainingSeconds))
                        .font(.system(size: 52, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(isExpired ? ringColor : .primary)
                        .contentTransition(.numericText())
                        .scaleEffect(urgency == .critical && expiredPulse ? 1.04 : 1.0)

                    statusBadge
                }
            }
            .frame(height: 250)

            // Fine duration stepper when paused/idle
            HStack(spacing: 16) {
                Button {
                    AppTheme.hapticSelection()
                    adjustBaseDuration(by: -mode.adjustStepSeconds)
                } label: {
                    Image(systemName: "minus.circle.fill")
                        .font(.title3)
                        .foregroundStyle(isRunning ? Color.secondary.opacity(0.4) : Color.secondary)
                }
                .buttonStyle(.plain)
                .disabled(isRunning)

                Text(L10n.fmt("timer.total_duration", fallback: "总时长 %@", CountdownTimerEngine.formattedClock(remaining: totalSeconds)))
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)

                Button {
                    AppTheme.hapticSelection()
                    adjustBaseDuration(by: mode.adjustStepSeconds)
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                        .foregroundStyle(isRunning ? Color.secondary.opacity(0.4) : Color.secondary)
                }
                .buttonStyle(.plain)
                .disabled(isRunning)
            }
        }
        .frame(maxWidth: .infinity)
        .appCard(padding: 18)
    }

    private var statusBadge: some View {
        let text: String
        let color: Color
        if isExpired {
            text = L10n.tr("timer.status.expired", fallback: "时间到")
            color = ringColor
        } else if isRunning {
            text = urgency == .critical
                ? L10n.tr("timer.status.critical", fallback: "最后冲刺")
                : L10n.tr("timer.status.running", fallback: "计时中 · 屏幕常亮")
            color = ringColor
        } else if remainingSeconds < totalSeconds {
            text = L10n.tr("timer.status.paused", fallback: "已暂停")
            color = .orange
        } else {
            text = L10n.tr("timer.status.ready", fallback: "准备就绪")
            color = .secondary
        }

        return Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(
                Capsule(style: .continuous)
                    .fill(color.opacity(0.13))
            )
    }

    // MARK: - Primary Controls

    private var controlButtonsRow: some View {
        HStack(spacing: 12) {
            Button {
                AppTheme.hapticSelection()
                resetTimer(autoStart: false)
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.headline.weight(.semibold))
                    Text(L10n.tr("common.reset", fallback: "重置"))
                        .font(.caption2.weight(.semibold))
                }
                .foregroundStyle(.primary)
                .frame(width: 72, height: 56)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(AppTheme.cardBackground)
                        .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.2 : 0.05), radius: 5, x: 0, y: 2)
                )
            }
            .buttonStyle(.plain)

            Button {
                AppTheme.hapticImpact()
                if isExpired {
                    resetTimer(autoStart: true)
                } else if isRunning {
                    pauseTimer()
                } else {
                    startTimer()
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: isExpired ? "arrow.clockwise" : (isRunning ? "pause.fill" : "play.fill"))
                        .font(.headline)
                    Text(isExpired
                         ? L10n.tr("timer.btn.restart", fallback: "再来一轮")
                         : (isRunning
                            ? L10n.tr("timer.btn.pause", fallback: "暂停")
                            : (remainingSeconds < totalSeconds
                               ? L10n.tr("timer.btn.resume", fallback: "继续")
                               : L10n.tr("timer.btn.start", fallback: "开始"))))
                        .font(.headline.weight(.semibold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(isRunning ? Color.orange : ringColor)
                        .shadow(color: (isRunning ? Color.orange : ringColor).opacity(0.28), radius: 8, x: 0, y: 4)
                )
            }
            .buttonStyle(.plain)

            Button {
                AppTheme.hapticImpact()
                extendTimer()
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "plus.circle.fill")
                        .font(.headline.weight(.semibold))
                    Text(mode.extendLabel)
                        .font(.caption2.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .foregroundStyle(Color.accentColor)
                .frame(width: 76, height: 56)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(AppTheme.cardBackground)
                        .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.2 : 0.05), radius: 5, x: 0, y: 2)
                )
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Quick Presets Card

    private var presetsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(L10n.tr("timer.presets_header", fallback: "快捷预设"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(L10n.tr("timer.presets_hint", fallback: "最后 5 秒自动震动提醒"))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            HStack(spacing: 8) {
                ForEach(mode.presetsSeconds, id: \.self) { seconds in
                    let isSelected = abs(totalSeconds - TimeInterval(seconds)) < 0.5
                    Button {
                        AppTheme.hapticSelection()
                        applyPreset(seconds: seconds)
                    } label: {
                        Text(CountdownTimerEngine.presetLabel(seconds: seconds))
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(isSelected ? .white : .primary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(isSelected ? Color.accentColor : AppTheme.tertiaryBackground)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .appCard(padding: 16)
    }

    // MARK: - Timer Engine & Lifecycle

    private func switchMode(to newMode: CountdownMode) {
        stopTickLoop()
        setScreenAwake(false)
        isRunning = false
        endDate = nil
        lastWarnedWholeSecond = nil
        expiredPulse = false
        let secs = TimeInterval(newMode.defaultSeconds)
        totalSeconds = secs
        remainingSeconds = secs
        if newMode == .roundTimer {
            roundNumber = 1
        }
    }

    private func applyPreset(seconds: Int) {
        stopTickLoop()
        setScreenAwake(false)
        isRunning = false
        endDate = nil
        lastWarnedWholeSecond = nil
        expiredPulse = false
        let secs = TimeInterval(seconds)
        totalSeconds = secs
        remainingSeconds = secs
    }

    private func adjustBaseDuration(by delta: Int) {
        guard !isRunning else { return }
        let updated = CountdownTimerEngine.clampedDuration(Int(totalSeconds) + delta, for: mode)
        totalSeconds = TimeInterval(updated)
        remainingSeconds = TimeInterval(updated)
        lastWarnedWholeSecond = nil
    }

    private func startTimer() {
        guard remainingSeconds > 0 else {
            resetTimer(autoStart: true)
            return
        }
        endDate = Date().addingTimeInterval(remainingSeconds)
        isRunning = true
        expiredPulse = false
        setScreenAwake(true)
        startTickLoop()
    }

    private func pauseTimer() {
        if let endDate {
            remainingSeconds = CountdownTimerEngine.remainingSeconds(until: endDate, now: Date())
        }
        endDate = nil
        isRunning = false
        stopTickLoop()
        setScreenAwake(false)
    }

    private func resetTimer(autoStart: Bool) {
        stopTickLoop()
        endDate = nil
        isRunning = false
        remainingSeconds = totalSeconds
        lastWarnedWholeSecond = nil
        expiredPulse = false
        if autoStart {
            startTimer()
        } else {
            setScreenAwake(false)
        }
    }

    private func extendTimer() {
        let extra = TimeInterval(mode.extendSeconds)
        if isExpired {
            totalSeconds = extra
            remainingSeconds = extra
            lastWarnedWholeSecond = nil
            expiredPulse = false
            startTimer()
            return
        }

        if isRunning, let currentEnd = endDate {
            let newEnd = currentEnd.addingTimeInterval(extra)
            endDate = newEnd
            let updatedRemaining = CountdownTimerEngine.remainingSeconds(until: newEnd, now: Date())
            remainingSeconds = updatedRemaining
            totalSeconds = max(totalSeconds, updatedRemaining)
        } else {
            remainingSeconds += extra
            totalSeconds = max(totalSeconds, remainingSeconds)
        }
    }

    private func startTickLoop() {
        stopTickLoop()
        tickTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(50))
                guard !Task.isCancelled, isRunning, let targetEnd = endDate else { break }

                let now = Date()
                let nextRemaining = CountdownTimerEngine.remainingSeconds(until: targetEnd, now: now)
                remainingSeconds = nextRemaining

                let whole = Int(ceil(nextRemaining))
                if whole >= 1 && whole <= 5 && lastWarnedWholeSecond != whole {
                    lastWarnedWholeSecond = whole
                    AppTheme.hapticSelection()
                    playTickSound()
                    withAnimation(.easeInOut(duration: 0.22)) {
                        expiredPulse.toggle()
                    }
                }

                if nextRemaining <= 0 {
                    handleTimerExpired()
                    break
                }
            }
        }
    }

    private func stopTickLoop() {
        tickTask?.cancel()
        tickTask = nil
    }

    private func handleTimerExpired() {
        isRunning = false
        endDate = nil
        remainingSeconds = 0
        stopTickLoop()
        setScreenAwake(false)
        triggerExpiredFeedback()
        withAnimation(.easeInOut(duration: 0.6).repeatCount(4, autoreverses: true)) {
            expiredPulse = true
        }
    }

    private func setScreenAwake(_ awake: Bool) {
        UIApplication.shared.isIdleTimerDisabled = awake
    }

    private func playTickSound() {
        guard soundEnabled else { return }
        AudioServicesPlaySystemSound(1104)
    }

    private func triggerExpiredFeedback() {
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.warning)
        guard soundEnabled else { return }
        AudioServicesPlaySystemSound(1005)
    }
}

#Preview {
    NavigationStack {
        CountdownTimerView()
    }
}
