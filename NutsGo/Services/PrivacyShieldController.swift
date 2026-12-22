import UIKit

/// Covers all windows (including presented `.sheet`, `.fullScreenCover`, and `.alert` modals)
/// synchronously inside UIKit lifecycle notifications, BEFORE iOS captures the app-switcher
/// snapshot. This prevents stale app content from flashing when returning from background.
@MainActor
final class PrivacyShieldController {
    private weak var appLock: AppLockManager?
    private weak var preferences: AppPreferences?
    private var shieldWindow: UIWindow?
    nonisolated(unsafe) private var observers: [NSObjectProtocol] = []

    init(appLock: AppLockManager, preferences: AppPreferences) {
        self.appLock = appLock
        self.preferences = preferences
        registerNotifications()
    }

    deinit {
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    private func registerNotifications() {
        let nc = NotificationCenter.default

        // Use queue: nil so callbacks run synchronously inline when posted on the main thread
        // before UIKit advances to app-switcher snapshotting, while safely hopping to MainActor
        // if ever posted off the main thread.
        observers.append(
            nc.addObserver(
                forName: UIApplication.willResignActiveNotification,
                object: nil,
                queue: nil
            ) { [weak self] _ in
                Self.performOnMainActor {
                    self?.handleWillResignActive()
                }
            }
        )

        observers.append(
            nc.addObserver(
                forName: UIApplication.didEnterBackgroundNotification,
                object: nil,
                queue: nil
            ) { [weak self] _ in
                Self.performOnMainActor {
                    self?.handleDidEnterBackground()
                }
            }
        )

        observers.append(
            nc.addObserver(
                forName: UIApplication.didBecomeActiveNotification,
                object: nil,
                queue: nil
            ) { [weak self] _ in
                Self.performOnMainActor {
                    self?.handleDidBecomeActive()
                }
            }
        )
    }

    nonisolated private static func performOnMainActor(_ work: @escaping @MainActor @Sendable () -> Void) {
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                work()
            }
        } else {
            Task { @MainActor in
                work()
            }
        }
    }

    private func handleWillResignActive() {
        guard let appLock, appLock.isPasscodeEnabled else { return }
        // Only cover while unlocked and currently viewing a protected tab (战绩 / 统计).
        if appLock.isUnlocked && appLock.isOnProtectedTab {
            showShieldWindow()
        }
    }

    private func handleDidEnterBackground() {
        guard let appLock, appLock.isPasscodeEnabled else { return }
        if appLock.isUnlocked && appLock.isOnProtectedTab {
            showShieldWindow()
        }
        appLock.lockIfNeeded()
    }

    private func handleDidBecomeActive() {
        guard shieldWindow != nil else { return }
        // Wait one runloop turn so SwiftUI commits PasscodeLockView (or ContentView) before removing the shield.
        DispatchQueue.main.async { [weak self] in
            guard UIApplication.shared.applicationState == .active else { return }
            self?.hideShieldWindow()
        }
    }

    private func showShieldWindow() {
        if let existing = shieldWindow {
            existing.overrideUserInterfaceStyle = preferences?.appearanceMode.userInterfaceStyle ?? .unspecified
            existing.isHidden = false
            existing.layoutIfNeeded()
            CATransaction.flush()
            return
        }

        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: {
            $0.activationState == .foregroundActive || $0.activationState == .foregroundInactive
        }) ?? scenes.first else {
            return
        }

        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert + 1
        window.overrideUserInterfaceStyle = preferences?.appearanceMode.userInterfaceStyle ?? .unspecified
        window.backgroundColor = .systemGroupedBackground
        window.rootViewController = makeShieldViewController()
        window.isHidden = false
        window.layoutIfNeeded()
        CATransaction.flush()
        shieldWindow = window
    }

    private func hideShieldWindow() {
        shieldWindow?.isHidden = true
        shieldWindow?.rootViewController = nil
        shieldWindow = nil
    }

    private func makeShieldViewController() -> UIViewController {
        let controller = UIViewController()
        controller.view.backgroundColor = .systemGroupedBackground

        let iconContainer = UIView()
        iconContainer.translatesAutoresizingMaskIntoConstraints = false
        iconContainer.layer.cornerRadius = 18
        iconContainer.layer.cornerCurve = .continuous
        iconContainer.clipsToBounds = true

        if let appLogo = UIImage(named: "AppLogo") {
            let logoView = UIImageView(image: appLogo)
            logoView.translatesAutoresizingMaskIntoConstraints = false
            logoView.contentMode = .scaleAspectFill
            iconContainer.addSubview(logoView)
            NSLayoutConstraint.activate([
                logoView.leadingAnchor.constraint(equalTo: iconContainer.leadingAnchor),
                logoView.trailingAnchor.constraint(equalTo: iconContainer.trailingAnchor),
                logoView.topAnchor.constraint(equalTo: iconContainer.topAnchor),
                logoView.bottomAnchor.constraint(equalTo: iconContainer.bottomAnchor)
            ])
        } else {
            let accentColor = UIColor(named: "AccentColor") ?? .systemBlue
            iconContainer.backgroundColor = accentColor.withAlphaComponent(0.14)
            let iconConfig = UIImage.SymbolConfiguration(pointSize: 28, weight: .semibold)
            let iconView = UIImageView(image: UIImage(systemName: "lock.fill", withConfiguration: iconConfig))
            iconView.translatesAutoresizingMaskIntoConstraints = false
            iconView.tintColor = accentColor
            iconView.contentMode = .scaleAspectFit
            iconContainer.addSubview(iconView)
            NSLayoutConstraint.activate([
                iconView.centerXAnchor.constraint(equalTo: iconContainer.centerXAnchor),
                iconView.centerYAnchor.constraint(equalTo: iconContainer.centerYAnchor)
            ])
        }

        let titleLabel = UILabel()
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.text = AppBranding.displayName
        titleLabel.textColor = .label
        titleLabel.textAlignment = .center
        if let roundedDescriptor = UIFont.preferredFont(forTextStyle: .title2)
            .fontDescriptor
            .withDesign(.rounded)?
            .withSymbolicTraits(.traitBold) {
            titleLabel.font = UIFont(descriptor: roundedDescriptor, size: 0)
        } else {
            titleLabel.font = .boldSystemFont(ofSize: 22)
        }

        let stack = UIStackView(arrangedSubviews: [iconContainer, titleLabel])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 12

        controller.view.addSubview(stack)

        NSLayoutConstraint.activate([
            iconContainer.widthAnchor.constraint(equalToConstant: 72),
            iconContainer.heightAnchor.constraint(equalToConstant: 72),
            stack.centerXAnchor.constraint(equalTo: controller.view.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: controller.view.centerYAnchor)
        ])

        return controller
    }
}
