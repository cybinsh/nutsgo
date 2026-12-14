import SwiftUI
import UIKit

// MARK: - Protected Tab Lock Screen

struct PasscodeLockView: View {
    var isActive: Bool = true
    var subtitle: String = L10n.tr("passcode.lock_subtitle", fallback: "请输入 4 位密码查看记录与统计")

    @Environment(\.scenePhase) private var scenePhase
    @Environment(AppLockManager.self) private var appLock
    @State private var enteredPin: String = ""
    @State private var errorMessage: String? = nil
    @State private var shakeTrigger: CGFloat = 0
    @State private var didAttemptAutoBiometrics: Bool = false

    var body: some View {
        ZStack {
            AppTheme.groupedBackground
                .ignoresSafeArea()

            VStack(spacing: 22) {
                Spacer(minLength: 16)

                VStack(spacing: 12) {
                    appIconBadge(size: 72, cornerRadius: 17)

                    Text(AppBranding.displayName)
                        .font(.system(.title2, design: .rounded, weight: .bold))

                    Text(errorMessage ?? subtitle)
                        .font(.subheadline)
                        .foregroundStyle(errorMessage == nil ? Color.secondary : Color.red)
                        .animation(.easeInOut(duration: 0.2), value: errorMessage)
                }

                PasscodeDotsView(
                    count: AppLockManager.passcodeLength,
                    filled: enteredPin.count,
                    isError: errorMessage != nil
                )
                .modifier(ShakeEffect(animatableData: shakeTrigger))

                PasscodeKeypadView(
                    biometryImage: (appLock.isBiometricsEnabled && appLock.supportsBiometrics) ? appLock.biometrySystemImage : nil,
                    onDigit: handleDigit,
                    onDelete: handleDelete,
                    onBiometrics: triggerBiometrics
                )

                Spacer(minLength: 24)
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 16)
        }
        .task(id: "\(scenePhase)-\(isActive)") {
            if scenePhase == .background || !isActive {
                didAttemptAutoBiometrics = false
                return
            }
            guard scenePhase == .active, isActive, !didAttemptAutoBiometrics else { return }
            didAttemptAutoBiometrics = true
            if appLock.isBiometricsEnabled && appLock.supportsBiometrics {
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled, scenePhase == .active, isActive else { return }
                _ = await appLock.authenticateWithBiometrics()
            }
        }
    }

    private func handleDigit(_ digit: String) {
        guard enteredPin.count < AppLockManager.passcodeLength else { return }
        if errorMessage != nil { errorMessage = nil }
        enteredPin.append(digit)
        AppTheme.hapticSelection()

        if enteredPin.count == AppLockManager.passcodeLength {
            let pin = enteredPin
            if appLock.unlock(with: pin) {
                AppTheme.hapticImpact()
            } else {
                triggerError(L10n.tr("passcode.error.wrong", fallback: "密码不正确，请重试"))
            }
        }
    }

    private func handleDelete() {
        guard !enteredPin.isEmpty else { return }
        enteredPin.removeLast()
        AppTheme.hapticSelection()
    }

    private func triggerBiometrics() {
        Task {
            _ = await appLock.authenticateWithBiometrics()
        }
    }

    private func triggerError(_ message: String) {
        errorMessage = message
        triggerErrorHaptic()
        withAnimation(.default) {
            shakeTrigger += 1
        }
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            enteredPin = ""
        }
    }
}

// MARK: - App Switcher Privacy Shield

struct PrivacyShieldView: View {
    var body: some View {
        ZStack {
            AppTheme.groupedBackground
                .ignoresSafeArea()

            VStack(spacing: 12) {
                appIconBadge(size: 72, cornerRadius: 17)

                Text(AppBranding.displayName)
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(.primary)
            }
        }
    }
}

private func appIconBadge(size: CGFloat, cornerRadius: CGFloat) -> some View {
    Image("AppLogo")
        .resizable()
        .scaledToFill()
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.8)
        )
        .shadow(color: Color.black.opacity(0.12), radius: 10, x: 0, y: 4)
}

// MARK: - Passcode Setup / Change / Disable Sheet

enum PasscodeSheetMode: String, Identifiable {
    case enable
    case change
    case disable

    var id: String { rawValue }

    var navigationTitle: String {
        switch self {
        case .enable: return L10n.tr("passcode.mode.enable", fallback: "设置隐私密码")
        case .change: return L10n.tr("passcode.mode.change", fallback: "修改隐私密码")
        case .disable: return L10n.tr("passcode.mode.disable", fallback: "关闭隐私密码")
        }
    }
}

struct PasscodeSetupSheet: View {
    let mode: PasscodeSheetMode
    let onCompleted: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(AppLockManager.self) private var appLock

    private enum Step {
        case verifyCurrent
        case enterNew
        case confirmNew
    }

    @State private var step: Step = .enterNew
    @State private var enteredPin: String = ""
    @State private var firstNewPin: String = ""
    @State private var errorMessage: String? = nil
    @State private var shakeTrigger: CGFloat = 0
    @State private var didInitialize: Bool = false

    private var promptText: String {
        switch step {
        case .verifyCurrent:
            return mode == .disable
                ? L10n.tr("passcode.prompt.verify_disable", fallback: "请输入当前密码以关闭隐私锁")
                : L10n.tr("passcode.prompt.verify_current", fallback: "请先验证当前 4 位隐私密码")
        case .enterNew:
            return mode == .change
                ? L10n.tr("passcode.prompt.enter_change", fallback: "请输入新的 4 位隐私密码")
                : L10n.tr("passcode.prompt.enter_new", fallback: "请设置 4 位数字隐私密码")
        case .confirmNew:
            return L10n.tr("passcode.prompt.confirm_new", fallback: "请再次输入密码以确认")
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 26) {
                Spacer(minLength: 16)

                VStack(spacing: 12) {
                    appIconBadge(size: 56, cornerRadius: 13)

                    Text(errorMessage ?? promptText)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(errorMessage == nil ? Color.secondary : Color.red)
                        .multilineTextAlignment(.center)
                }

                PasscodeDotsView(
                    count: AppLockManager.passcodeLength,
                    filled: enteredPin.count,
                    isError: errorMessage != nil
                )
                .modifier(ShakeEffect(animatableData: shakeTrigger))

                PasscodeKeypadView(
                    biometryImage: nil,
                    onDigit: handleDigit,
                    onDelete: handleDelete,
                    onBiometrics: {}
                )

                if mode != .disable {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "info.circle.fill")
                            .font(.caption)
                            .foregroundStyle(Color.accentColor)
                            .padding(.top, 1)

                        Text(L10n.tr("passcode.decoy_hint", fallback: "特殊密码提示：锁屏时输入 1234 可进入「空数据隐私模式」，不展示且不影响真实记录，因此 1234 不可设为常规隐私密码。"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(AppTheme.cardBackground)
                    )
                }

                Spacer(minLength: 12)
            }
            .padding(.horizontal, 28)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(AppTheme.groupedBackground)
            .navigationTitle(mode.navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.tr("common.cancel", fallback: "取消")) { dismiss() }
                }
            }
            .onAppear {
                guard !didInitialize else { return }
                didInitialize = true
                switch mode {
                case .enable:
                    step = .enterNew
                case .change, .disable:
                    step = .verifyCurrent
                }
            }
        }
    }

    private func handleDigit(_ digit: String) {
        guard enteredPin.count < AppLockManager.passcodeLength else { return }
        if errorMessage != nil { errorMessage = nil }
        enteredPin.append(digit)
        AppTheme.hapticSelection()

        guard enteredPin.count == AppLockManager.passcodeLength else { return }
        let pin = enteredPin

        switch step {
        case .verifyCurrent:
            if appLock.verifyPasscode(pin) {
                AppTheme.hapticImpact()
                if mode == .disable {
                    appLock.disablePasscode()
                    onCompleted(L10n.tr("passcode.done.disabled", fallback: "已关闭隐私密码。"))
                    dismiss()
                } else {
                    enteredPin = ""
                    step = .enterNew
                }
            } else {
                triggerError(L10n.tr("passcode.error.current_wrong", fallback: "当前密码不正确，请重新输入"))
            }

        case .enterNew:
            if pin == AppLockManager.decoyPasscode {
                triggerError(L10n.tr("passcode.error.decoy_reserved", fallback: "1234 为空数据模式保留密码，请设置其他 4 位密码"))
                return
            }
            firstNewPin = pin
            Task {
                try? await Task.sleep(for: .milliseconds(120))
                enteredPin = ""
                step = .confirmNew
            }

        case .confirmNew:
            if pin == firstNewPin {
                appLock.setPasscode(pin)
                AppTheme.hapticImpact()
                onCompleted(mode == .change
                            ? L10n.tr("passcode.done.changed", fallback: "已更新隐私密码。")
                            : L10n.tr("passcode.done.enabled", fallback: "已开启隐私密码，查看「记录」与「统计」及从后台返回受保护页面时生效。"))
                dismiss()
            } else {
                firstNewPin = ""
                triggerError(L10n.tr("passcode.error.mismatch", fallback: "两次输入的密码不一致，请重新设置"))
                Task {
                    try? await Task.sleep(for: .milliseconds(360))
                    step = .enterNew
                }
            }
        }
    }

    private func handleDelete() {
        guard !enteredPin.isEmpty else { return }
        enteredPin.removeLast()
        AppTheme.hapticSelection()
    }

    private func triggerError(_ message: String) {
        errorMessage = message
        triggerErrorHaptic()
        withAnimation(.default) {
            shakeTrigger += 1
        }
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            enteredPin = ""
        }
    }
}

// MARK: - Reusable Dots & Keypad Components

private struct PasscodeDotsView: View {
    let count: Int
    let filled: Int
    let isError: Bool

    var body: some View {
        HStack(spacing: 20) {
            ForEach(0..<count, id: \.self) { index in
                Circle()
                    .fill(index < filled ? (isError ? Color.red : Color.accentColor) : Color.clear)
                    .frame(width: 14, height: 14)
                    .overlay(
                        Circle()
                            .strokeBorder(
                                isError ? Color.red : (index < filled ? Color.accentColor : Color.secondary.opacity(0.45)),
                                lineWidth: 1.5
                            )
                    )
                    .scaleEffect(index < filled ? 1.08 : 1.0)
                    .animation(.spring(duration: 0.18), value: filled)
            }
        }
        .padding(.vertical, 8)
    }
}

private struct PasscodeKeypadView: View {
    let biometryImage: String?
    let onDigit: (String) -> Void
    let onDelete: () -> Void
    let onBiometrics: () -> Void

    private let rows: [[String]] = [
        ["1", "2", "3"],
        ["4", "5", "6"],
        ["7", "8", "9"]
    ]

    var body: some View {
        VStack(spacing: 16) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: 24) {
                    ForEach(row, id: \.self) { digit in
                        digitButton(digit)
                    }
                }
            }

            HStack(spacing: 24) {
                if let biometryImage {
                    Button(action: onBiometrics) {
                        Image(systemName: biometryImage)
                            .font(.title2.weight(.medium))
                            .foregroundStyle(Color.accentColor)
                            .frame(width: 72, height: 72)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.tr("passcode.a11y.biometrics", fallback: "使用生物识别解锁"))
                } else {
                    Color.clear
                        .frame(width: 72, height: 72)
                }

                digitButton("0")

                Button(action: onDelete) {
                    Image(systemName: "delete.left")
                        .font(.title3.weight(.medium))
                        .foregroundStyle(.primary)
                        .frame(width: 72, height: 72)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.tr("common.delete", fallback: "删除"))
            }
        }
    }

    private func digitButton(_ digit: String) -> some View {
        Button {
            onDigit(digit)
        } label: {
            Text(digit)
                .font(.system(size: 28, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .frame(width: 72, height: 72)
                .background(
                    Circle()
                        .fill(AppTheme.cardBackground)
                        .shadow(color: Color.black.opacity(0.06), radius: 4, x: 0, y: 2)
                )
        }
        .buttonStyle(.plain)
    }
}

private struct ShakeEffect: GeometryEffect {
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        let offset = sin(animatableData * .pi * 4) * 10
        return ProjectionTransform(CGAffineTransform(translationX: offset, y: 0))
    }
}

private func triggerErrorHaptic() {
    let generator = UINotificationFeedbackGenerator()
    generator.notificationOccurred(.error)
}
