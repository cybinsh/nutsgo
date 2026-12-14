import SwiftUI

struct AppPageNavigationBar<LeadingContent: View, TrailingContent: View>: ViewModifier {
    let title: String
    @ViewBuilder let leading: () -> LeadingContent
    @ViewBuilder let trailing: () -> TrailingContent

    func body(content: Content) -> some View {
        content
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    leading()
                }

                ToolbarItem(placement: .principal) {
                    Text(title)
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }

                ToolbarItemGroup(placement: .topBarTrailing) {
                    trailing()
                }
            }
    }
}

extension View {
    func appPageNavigationBar<LeadingContent: View, TrailingContent: View>(
        title: String,
        @ViewBuilder leading: @escaping () -> LeadingContent,
        @ViewBuilder trailing: @escaping () -> TrailingContent
    ) -> some View {
        modifier(
            AppPageNavigationBar(
                title: title,
                leading: leading,
                trailing: trailing
            )
        )
    }

    func appPageNavigationBar<TrailingContent: View>(
        title: String,
        @ViewBuilder trailing: @escaping () -> TrailingContent
    ) -> some View {
        modifier(
            AppPageNavigationBar(
                title: title,
                leading: { EmptyView() },
                trailing: trailing
            )
        )
    }
}
