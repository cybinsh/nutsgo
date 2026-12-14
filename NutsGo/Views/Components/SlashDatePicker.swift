import SwiftUI

/// Displays a `YYYY/MM/DD` date pill and opens a native system popover bubble
/// with a graphical calendar on tap (no secondary navigation push).
struct SlashDatePicker: View {
    let title: String
    let titleFont: Font
    let titleColor: Color
    let date: Date
    let onSelectDate: (Date) -> Void

    @State private var showPopover: Bool = false

    init(
        title: String = L10n.tr("common.date", fallback: "日期"),
        titleFont: Font = .body,
        titleColor: Color = .primary,
        date: Date,
        onSelectDate: @escaping (Date) -> Void
    ) {
        self.title = title
        self.titleFont = titleFont
        self.titleColor = titleColor
        self.date = date
        self.onSelectDate = onSelectDate
    }

    init(
        title: String = L10n.tr("common.date", fallback: "日期"),
        titleFont: Font = .body,
        titleColor: Color = .primary,
        selection: Binding<Date>
    ) {
        self.title = title
        self.titleFont = titleFont
        self.titleColor = titleColor
        self.date = selection.wrappedValue
        self.onSelectDate = { newDate in
            selection.wrappedValue = newDate
        }
    }

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Text(title)
                .font(titleFont)
                .foregroundStyle(titleColor)

            Spacer()

            Button {
                AppTheme.hapticSelection()
                showPopover = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "calendar")
                        .font(.caption)
                        .foregroundStyle(Color.accentColor)
                    Text(AppFormatters.fullDate(date))
                        .font(.system(.subheadline, design: .rounded, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(AppTheme.tertiaryBackground)
                )
            }
            .buttonStyle(.plain)
            .popover(isPresented: $showPopover) {
                VStack(spacing: 0) {
                    DatePicker(
                        L10n.tr("common.select_date", fallback: "选择日期"),
                        selection: Binding(
                            get: { date },
                            set: { newValue in
                                guard !Calendar.current.isDate(date, inSameDayAs: newValue) else { return }
                                AppTheme.hapticSelection()
                                onSelectDate(newValue)
                            }
                        ),
                        displayedComponents: .date
                    )
                    .labelsHidden()
                    .datePickerStyle(.graphical)
                    .padding(.horizontal, 10)
                    .padding(.top, 6)

                    Divider()
                        .opacity(0.45)

                    HStack {
                        Button(L10n.tr("common.today", fallback: "今天")) {
                            let today = Date()
                            if !Calendar.current.isDate(date, inSameDayAs: today) {
                                onSelectDate(today)
                            }
                            AppTheme.hapticSelection()
                        }
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Color.accentColor)

                        Spacer()

                        Button(L10n.tr("common.done", fallback: "完成")) {
                            AppTheme.hapticSelection()
                            showPopover = false
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }
                .frame(width: 320)
                .fixedSize(horizontal: false, vertical: true)
                .presentationCompactAdaptation(.popover)
            }
        }
    }
}
