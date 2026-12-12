import SwiftUI
import SwiftData

struct SessionEditorView: View {
    let existingSession: GameSession?
    let suggestedLocations: [String]

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.colorScheme) private var colorScheme

    @State private var isProfitSign: Bool = true
    @State private var directAmountText: String = ""

    @State private var date: Date = Date()
    @State private var durationText: String = "4"
    @State private var showCustomDurationEditor: Bool = false
    @State private var customDurationText: String = ""
    @State private var location: String = ""
    @State private var notes: String = ""

    @State private var showDeleteConfirmation: Bool = false
    @State private var didInitialize: Bool = false

    @FocusState private var isCustomDurationFocused: Bool

    private let durationPresets: [Double] = [2, 3, 4, 5, 6]

    private var isEditing: Bool {
        existingSession != nil
    }

    private var parsedDuration: Double? {
        guard let value = parseNumeric(durationText), value > 0 else { return nil }
        return value
    }

    private var isCustomDurationSelected: Bool {
        guard let current = parsedDuration else { return false }
        return !durationPresets.contains { abs($0 - current) < 0.001 }
    }

    private var computedNetProfit: Double? {
        guard let raw = parseNumeric(directAmountText), raw >= 0 else { return nil }
        if raw == 0 { return 0 }
        return isProfitSign ? raw : -raw
    }

    private var computedHourlyRate: Double? {
        guard let net = computedNetProfit, let hours = parsedDuration, hours > 0 else { return nil }
        return net / hours
    }

    private var canSave: Bool {
        computedNetProfit != nil && parsedDuration != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                profitEntrySection
                sessionInfoSection
                notesSection

                if isEditing {
                    Section {
                        Button(role: .destructive) {
                            showDeleteConfirmation = true
                        } label: {
                            HStack {
                                Spacer()
                                Label("删除此条战绩", systemImage: "trash")
                                    .font(.body.weight(.medium))
                                Spacer()
                            }
                        }
                    }
                }
            }
            .navigationTitle(isEditing ? "编辑战绩" : "新增战绩")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        saveSession()
                    }
                    .fontWeight(.semibold)
                    .disabled(!canSave)
                }
            }
            .onAppear {
                guard !didInitialize else { return }
                didInitialize = true
                configureInitialValues()
            }
            .alert("确认删除这条战绩？", isPresented: $showDeleteConfirmation) {
                Button("删除", role: .destructive) {
                    if let session = existingSession {
                        modelContext.delete(session)
                        try? modelContext.save()
                    }
                    dismiss()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("删除后将自动重新计算所有累计曲线与统计数据，且无法撤销。")
            }
        }
    }

    private var profitEntrySection: some View {
        Section {
            directNetInputs

            if let net = computedNetProfit {
                livePreviewRow(net: net, hourly: computedHourlyRate)
            }
        } header: {
            Text("本场积分变动")
        }
    }

    private var directNetInputs: some View {
        let signColor = isProfitSign
            ? AppTheme.positiveColor(scheme: preferences.profitColorScheme, colorScheme: colorScheme)
            : AppTheme.negativeColor(scheme: preferences.profitColorScheme, colorScheme: colorScheme)

        return HStack(spacing: 12) {
            Button {
                AppTheme.hapticSelection()
                isProfitSign.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: isProfitSign ? "plus" : "minus")
                        .font(.subheadline.weight(.bold))
                    Text(isProfitSign ? "正收益" : "负收益")
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(
                    Capsule(style: .continuous)
                        .fill(signColor)
                )
            }
            .buttonStyle(.plain)

            TextField(
                "",
                text: $directAmountText,
                prompt: Text("输入净分变动（0 代表平局）")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            )
            .font(.system(.title3, design: .rounded, weight: .bold))
            .monospacedDigit()
            .multilineTextAlignment(.trailing)
            #if os(iOS)
            .keyboardType(.decimalPad)
            #endif
        }
        .padding(.vertical, 4)
    }

    private func livePreviewRow(net: Double, hourly: Double?) -> some View {
        let color = AppTheme.profitColor(
            for: net,
            scheme: preferences.profitColorScheme,
            colorScheme: colorScheme
        )

        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("本场净分")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let hourly {
                    Text("预计时均 \(AppFormatters.signedHourly(hourly))")
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            Text(AppFormatters.signedCurrency(net))
                .font(.system(.title2, design: .rounded, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(color)
        }
        .padding(.vertical, 4)
    }

    private var sessionInfoSection: some View {
        Section("对局信息") {
            SlashDatePicker(selection: $date)

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("时长（小时）")
                    Spacer()
                    Text(parsedDuration.map { AppFormatters.hours($0) } ?? "未设置")
                        .font(.system(.subheadline, design: .rounded, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(parsedDuration != nil ? .primary : .secondary)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(durationPresets, id: \.self) { hours in
                            let isSelected = !showCustomDurationEditor && parsedDuration.map { abs($0 - hours) < 0.001 } == true
                            presetPill(
                                title: AppFormatters.hours(hours),
                                isSelected: isSelected
                            ) {
                                withAnimation(.snappy(duration: 0.2)) {
                                    showCustomDurationEditor = false
                                }
                                isCustomDurationFocused = false
                                durationText = formatEditableNumber(hours)
                            }
                        }

                        presetPill(
                            title: isCustomDurationSelected,
                            activeLabel: parsedDuration.map { "自定义 \(AppFormatters.hours($0))" } ?? "自定义",
                            isSelected: isCustomDurationSelected || showCustomDurationEditor
                        ) {
                            withAnimation(.snappy(duration: 0.2)) {
                                showCustomDurationEditor.toggle()
                            }
                            if showCustomDurationEditor {
                                customDurationText = parsedDuration.map { formatEditableNumber($0) } ?? ""
                                isCustomDurationFocused = true
                            } else {
                                isCustomDurationFocused = false
                            }
                        }
                    }
                }

                if showCustomDurationEditor {
                    HStack(spacing: 8) {
                        Text("自定义")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        TextField("如：3.5", text: $customDurationText)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold))
                            .monospacedDigit()
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                            .focused($isCustomDurationFocused)
                            .submitLabel(.done)
                            .onChange(of: customDurationText) { _, newValue in
                                if let parsed = parseNumeric(newValue), parsed > 0 {
                                    durationText = formatEditableNumber(parsed)
                                }
                            }
                            .onSubmit {
                                commitCustomDuration()
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(AppTheme.tertiaryBackground)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .strokeBorder(Color.accentColor.opacity(0.6), lineWidth: 1)
                                    )
                            )

                        Text("小时")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        Button("确定") {
                            commitCustomDuration()
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color.accentColor)
                        )
                        .buttonStyle(.plain)
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .padding(.vertical, 2)

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("地点")
                    Spacer()
                    TextField("如：活动室、朋友家", text: $location)
                        .multilineTextAlignment(.trailing)
                }

                if !suggestedLocations.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(suggestedLocations, id: \.self) { loc in
                                presetPill(
                                    title: loc,
                                    isSelected: location.trimmingCharacters(in: .whitespacesAndNewlines) == loc
                                ) {
                                    location = loc
                                }
                            }
                        }
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var notesSection: some View {
        Section("备注（选填）") {
            TextField("记录关键节点、决策复盘或心得笔记…", text: $notes, axis: .vertical)
                .lineLimit(3...6)
        }
    }

    private func presetPill(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            AppTheme.hapticSelection()
            action()
        } label: {
            Text(title)
                .font(.caption.weight(isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    Capsule(style: .continuous)
                        .fill(isSelected ? Color.accentColor : AppTheme.tertiaryBackground)
                )
        }
        .buttonStyle(.plain)
    }

    private func presetPill(title isCustomActive: Bool, activeLabel: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        presetPill(
            title: isCustomActive ? activeLabel : "自定义",
            isSelected: isSelected,
            action: action
        )
    }

    private func commitCustomDuration() {
        if let parsed = parseNumeric(customDurationText), parsed > 0 {
            durationText = formatEditableNumber(parsed)
        }
        isCustomDurationFocused = false
        withAnimation(.snappy(duration: 0.2)) {
            showCustomDurationEditor = false
        }
        AppTheme.hapticSelection()
    }

    private func configureInitialValues() {
        if let session = existingSession {
            date = session.date
            durationText = formatEditableNumber(session.durationHours)
            location = session.location
            notes = session.notes
            isProfitSign = session.netProfit >= 0
            directAmountText = formatEditableNumber(abs(session.netProfit))
        } else {
            durationText = formatEditableNumber(preferences.defaultDurationHours)
            location = suggestedLocations.first ?? ""
            date = Date()
        }
    }

    private func saveSession() {
        if showCustomDurationEditor, let parsed = parseNumeric(customDurationText), parsed > 0 {
            durationText = formatEditableNumber(parsed)
        }
        guard let netProfit = computedNetProfit, let durationHours = parsedDuration else { return }

        let cleanedLocation = location.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalLocation = cleanedLocation.isEmpty ? "其他" : cleanedLocation
        let cleanedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)

        if let session = existingSession {
            session.date = date
            session.blinds = ""
            session.durationHours = durationHours
            session.netProfit = netProfit
            session.buyIn = nil
            session.cashOut = nil
            session.location = finalLocation
            session.notes = cleanedNotes
        } else {
            let newSession = GameSession(
                date: date,
                createdAt: Date(),
                blinds: "",
                durationHours: durationHours,
                netProfit: netProfit,
                buyIn: nil,
                cashOut: nil,
                location: finalLocation,
                notes: cleanedNotes
            )
            modelContext.insert(newSession)
        }

        try? modelContext.save()
        AppTheme.hapticImpact()
        dismiss()
    }

    private func parseNumeric(_ text: String) -> Double? {
        let cleaned = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "¥", with: "")
            .replacingOccurrences(of: "+", with: "")
        guard !cleaned.isEmpty else { return nil }
        return Double(cleaned)
    }

    private func formatEditableNumber(_ value: Double) -> String {
        if abs(value.rounded() - value) < 0.001 {
            return "\(Int(value.rounded()))"
        }
        return String(format: "%.1f", value)
    }
}
