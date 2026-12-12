import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

enum AppTheme {
    static var groupedBackground: Color {
        #if canImport(UIKit)
        Color(uiColor: .systemGroupedBackground)
        #else
        Color(nsColor: .windowBackgroundColor)
        #endif
    }

    static var cardBackground: Color {
        #if canImport(UIKit)
        Color(uiColor: .secondarySystemGroupedBackground)
        #else
        Color(nsColor: .controlBackgroundColor)
        #endif
    }

    static var tertiaryBackground: Color {
        #if canImport(UIKit)
        Color(uiColor: .tertiarySystemGroupedBackground)
        #else
        Color.secondary.opacity(0.12)
        #endif
    }

    static func positiveColor(scheme: ProfitColorScheme, colorScheme: ColorScheme) -> Color {
        switch scheme {
        case .redUpGreenDown:
            return colorScheme == .dark
                ? Color(red: 1.0, green: 0.35, blue: 0.32)
                : Color(red: 0.85, green: 0.19, blue: 0.15)
        case .greenUpRedDown:
            return colorScheme == .dark
                ? Color(red: 0.20, green: 0.83, blue: 0.60)
                : Color(red: 0.08, green: 0.56, blue: 0.28)
        }
    }

    static func negativeColor(scheme: ProfitColorScheme, colorScheme: ColorScheme) -> Color {
        switch scheme {
        case .redUpGreenDown:
            return colorScheme == .dark
                ? Color(red: 0.20, green: 0.83, blue: 0.60)
                : Color(red: 0.08, green: 0.56, blue: 0.28)
        case .greenUpRedDown:
            return colorScheme == .dark
                ? Color(red: 1.0, green: 0.35, blue: 0.32)
                : Color(red: 0.85, green: 0.19, blue: 0.15)
        }
    }

    static func profitColor(for value: Double, scheme: ProfitColorScheme, colorScheme: ColorScheme) -> Color {
        if value > 0.0001 {
            return positiveColor(scheme: scheme, colorScheme: colorScheme)
        } else if value < -0.0001 {
            return negativeColor(scheme: scheme, colorScheme: colorScheme)
        } else {
            return .secondary
        }
    }

    static func outcomeColor(_ outcome: SessionOutcome, scheme: ProfitColorScheme, colorScheme: ColorScheme) -> Color {
        switch outcome {
        case .win: return positiveColor(scheme: scheme, colorScheme: colorScheme)
        case .loss: return negativeColor(scheme: scheme, colorScheme: colorScheme)
        case .breakeven: return .secondary
        }
    }

    #if canImport(UIKit)
    @MainActor private static let selectionGenerator = UISelectionFeedbackGenerator()
    @MainActor private static let lightImpactGenerator = UIImpactFeedbackGenerator(style: .light)
    @MainActor private static let mediumImpactGenerator = UIImpactFeedbackGenerator(style: .medium)
    @MainActor private static let notificationGenerator = UINotificationFeedbackGenerator()
    #endif

    @MainActor
    static func hapticSelection() {
        #if canImport(UIKit)
        selectionGenerator.selectionChanged()
        #endif
    }

    @MainActor
    static func hapticImpact() {
        #if canImport(UIKit)
        lightImpactGenerator.impactOccurred()
        #endif
    }

    @MainActor
    static func hapticMediumImpact() {
        #if canImport(UIKit)
        mediumImpactGenerator.impactOccurred()
        #endif
    }

    @MainActor
    static func hapticSuccess() {
        #if canImport(UIKit)
        notificationGenerator.notificationOccurred(.success)
        #endif
    }
}

extension View {
    func appCard(padding: CGFloat = 16) -> some View {
        self
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(AppTheme.cardBackground)
            )
    }
}
