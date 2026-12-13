import SwiftUI

struct AppPageNavigationBar<TrailingContent: View>: ViewModifier {
    let title: String
    @ViewBuilder let trailing: () -> TrailingContent

    func body(content: Content) -> some View {
        content
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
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
    func appPageNavigationBar<TrailingContent: View>(
        title: String,
        @ViewBuilder trailing: @escaping () -> TrailingContent
    ) -> some View {
        modifier(
            AppPageNavigationBar(
                title: title,
                trailing: trailing
            )
        )
    }
}
