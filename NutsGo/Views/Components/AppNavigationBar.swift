import SwiftUI

struct AppPageNavigationBar<TrailingContent: View>: ViewModifier {
    let title: String
    let onBackTap: (() -> Void)?
    @ViewBuilder let trailing: () -> TrailingContent

    func body(content: Content) -> some View {
        content
            .navigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.visible, for: .navigationBar)
            #endif
            .toolbar {
                if let onBackTap {
                    ToolbarItem(placement: leadingPlacement) {
                        Button {
                            AppTheme.hapticSelection()
                            onBackTap()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "chevron.backward")
                                    .font(.body.weight(.semibold))
                                Text("返回")
                                    .font(.subheadline.weight(.medium))
                            }
                        }
                        .accessibilityLabel("返回")
                    }
                }

                ToolbarItem(placement: .principal) {
                    Text(title)
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }

                ToolbarItemGroup(placement: trailingPlacement) {
                    trailing()
                }
            }
    }

    private var leadingPlacement: ToolbarItemPlacement {
        #if os(iOS)
        .topBarLeading
        #else
        .navigation
        #endif
    }

    private var trailingPlacement: ToolbarItemPlacement {
        #if os(iOS)
        .topBarTrailing
        #else
        .automatic
        #endif
    }
}

extension View {
    func appPageNavigationBar<TrailingContent: View>(
        title: String,
        onBackTap: (() -> Void)? = nil,
        @ViewBuilder trailing: @escaping () -> TrailingContent
    ) -> some View {
        modifier(
            AppPageNavigationBar(
                title: title,
                onBackTap: onBackTap,
                trailing: trailing
            )
        )
    }
}
