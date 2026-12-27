import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import UIKit

struct ProfileView: View {
    let sessions: [GameSession]
    let settlements: [GameSettlement]

    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL
    @Environment(AppPreferences.self) private var preferences
    @Environment(AppLockManager.self) private var appLock
    @Environment(TipJarStore.self) private var tipJar

    @State private var showClearAllConfirmation: Bool = false
    @State private var showBackupImporter: Bool = false
    @State private var pendingImportArchive: AppBackupArchive? = nil
    @State private var statusBanner: String? = nil
    @State private var passcodeSheetMode: PasscodeSheetMode? = nil
    @State private var pendingBackupExportAfterAuth: Bool = false
    @State private var showPrivacyPasscodeHelp: Bool = false
    @State private var showLanguageSheet: Bool = false

    private let contactEmail = AppBranding.contactEmail

    private var activeProfile: LocalUserProfile {
        preferences.userProfile
    }

    var body: some View {
        @Bindable var prefs = preferences
        @Bindable var lock = appLock

        NavigationStack {
            List {
                profileSection
                tipJarSpotlightSection
                securitySection(lock: $lock)
                preferencesSection(prefs: $prefs)
                dataManagementSection
                supportSection
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(12)
            .contentMargins(.top, 8, for: .scrollContent)
            .appPageNavigationBar(title: L10n.tr("tab.profile", fallback: "我的")) {
                EmptyView()
            }
            .sheet(item: $passcodeSheetMode, onDismiss: handlePasscodeSheetDismissed) { mode in
                PasscodeSetupSheet(mode: mode) { message in
                    if mode == .verifyBackup {
                        pendingBackupExportAfterAuth = true
                    } else if let message {
                        statusBanner = message
                    }
                }
            }
            .sheet(isPresented: $showLanguageSheet) {
                LanguagePickerSheet(selectedLanguage: preferences.language) { newLang in
                    guard newLang != preferences.language else { return }
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(160))
                        preferences.language = newLang
                    }
                }
            }
            .fileImporter(
                isPresented: $showBackupImporter,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                handleBackupFileSelection(result)
            }
            .confirmationDialog(
                L10n.tr("profile.restore.title", fallback: "选择数据恢复方式"),
                isPresented: Binding(
                    get: { pendingImportArchive != nil },
                    set: { if !$0 { pendingImportArchive = nil } }
                ),
                titleVisibility: .visible,
                presenting: pendingImportArchive
            ) { archive in
                Button(L10n.tr("profile.restore.merge", fallback: "合并导入（保留本机现有数据）")) {
                    executeRestore(archive: archive, mode: .merge)
                }
                Button(L10n.tr("profile.restore.replace", fallback: "覆盖恢复（替换全部本机数据）"), role: .destructive) {
                    executeRestore(archive: archive, mode: .replace)
                }
                Button(L10n.tr("common.cancel", fallback: "取消"), role: .cancel) {
                    pendingImportArchive = nil
                }
            } message: { archive in
                Text(L10n.fmt(
                    "profile.restore.msg",
                    fallback: "备份日期：%@\n包含 %lld 场个人战绩、%lld 局多人对局。",
                    AppFormatters.fullDate(archive.exportedAt),
                    archive.sessions.count,
                    archive.settlements.count
                ))
            }
            .alert(L10n.tr("profile.clear.title", fallback: "确认清除所有数据？"), isPresented: $showClearAllConfirmation) {
                Button(L10n.tr("profile.clear.confirm", fallback: "确认清除"), role: .destructive) {
                    do {
                        try AppBackupService.clearAllData(
                            context: modelContext,
                            preferences: preferences
                        )
                        statusBanner = L10n.tr("profile.clear.done", fallback: "已清除所有战绩、多人对局与个人档案数据。")
                        AppTheme.hapticImpact()
                    } catch {
                        statusBanner = L10n.fmt("profile.clear.failed", fallback: "清除失败：%@", error.localizedDescription)
                    }
                }
                Button(L10n.tr("common.cancel", fallback: "取消"), role: .cancel) {}
            } message: {
                Text(L10n.fmt(
                    "profile.clear.msg",
                    fallback: "将清空本机 %lld 场个人战绩、%lld 局多人对局及个人档案（隐私密码与偏好设置不受影响）。此操作无法撤销，建议先备份 JSON。",
                    sessions.count,
                    settlements.count
                ))
            }
        }
    }

    // MARK: - 1. 个人档案（精简外露）

    private var profileSection: some View {
        Section {
            NavigationLink {
                LocalProfileEditorView(
                    sessionCount: sessions.count,
                    settlementCount: settlements.count
                )
            } label: {
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(Color.accentColor.opacity(0.14))
                            .frame(width: 38, height: 38)

                        Text(activeProfile.avatar)
                            .font(.system(size: 20))
                    }

                    Text(activeProfile.isConfigured ? activeProfile.displayName : L10n.tr("profile.local_profile", fallback: "个人档案"))
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Spacer(minLength: 8)

                    Text(activeProfile.isConfigured
                         ? L10n.tr("profile.local_profile", fallback: "个人档案")
                         : L10n.tr("profile.go_setup", fallback: "去设置"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)
            }
        }
    }

    // MARK: - 2. 打赏作者（首屏露出）

    private var tipJarSpotlightSection: some View {
        Section {
            NavigationLink {
                TipJarView()
            } label: {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color.orange.opacity(0.24),
                                        Color.yellow.opacity(0.14)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 42, height: 42)

                        Image(systemName: "cup.and.saucer.fill")
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(.orange)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(L10n.tr("tip.nav_title", fallback: "打赏作者"))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)

                            if tipJar.tipCount > 0 {
                                Text(L10n.fmt("tip.supported_count", fallback: "已支持 %lld 次", tipJar.tipCount))
                                    .font(.caption2.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(.orange)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(
                                        Capsule(style: .continuous)
                                            .fill(Color.orange.opacity(0.16))
                                    )
                            }
                        }

                        Text(L10n.tr("profile.tip_banner_sub", fallback: "独立开发、纯净无广告 · 请作者喝杯咖啡"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    Text(tipJar.tipCount > 0
                         ? L10n.tr("profile.tip_cta_again", fallback: "继续支持")
                         : L10n.tr("profile.tip_cta", fallback: "去支持"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color.orange.opacity(0.14))
                        )
                }
                .padding(.vertical, 4)
            }
        }
    }

    // MARK: - 3. 安全与隐私

    private func securitySection(lock: Bindable<AppLockManager>) -> some View {
        Section {
            if appLock.isPasscodeEnabled {
                HStack {
                    Label(L10n.tr("profile.security.passcode", fallback: "隐私密码"), systemImage: "lock.fill")
                    Spacer()
                    Text(L10n.tr("profile.security.enabled", fallback: "已开启"))
                        .font(.subheadline)
                        .foregroundStyle(.green)
                }

                if appLock.supportsBiometrics {
                    Toggle(isOn: lock.isBiometricsEnabled) {
                        Label(L10n.fmt("profile.security.use_biometrics", fallback: "使用 %@ 解锁", appLock.biometryTitle), systemImage: appLock.biometrySystemImage)
                    }
                }

                Button {
                    passcodeSheetMode = .change
                } label: {
                    Label(L10n.tr("passcode.mode.change", fallback: "修改隐私密码"), systemImage: "key.fill")
                }

                Button {
                    AppTheme.hapticImpact()
                    appLock.lockIfNeeded()
                } label: {
                    Label(L10n.tr("profile.security.lock_now", fallback: "立即锁定"), systemImage: "lock.rotation")
                }

                Button(role: .destructive) {
                    passcodeSheetMode = .disable
                } label: {
                    Label(L10n.tr("passcode.mode.disable", fallback: "关闭隐私密码"), systemImage: "lock.open")
                }
            } else {
                Button {
                    passcodeSheetMode = .enable
                } label: {
                    Label(L10n.tr("profile.security.enable_btn", fallback: "开启 4 位隐私密码"), systemImage: "lock.badge.plus")
                }
            }
        } header: {
            HStack(spacing: 5) {
                Text(L10n.tr("profile.section.security", fallback: "安全与隐私"))

                Button {
                    AppTheme.hapticSelection()
                    showPrivacyPasscodeHelp = true
                } label: {
                    Image(systemName: "info.circle")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(3)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.tr("profile.security.help_title", fallback: "隐私密码说明"))
                .popover(isPresented: $showPrivacyPasscodeHelp, arrowEdge: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L10n.tr("profile.security.help_title", fallback: "隐私密码说明"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)

                        Text(L10n.tr("profile.security.help_body", fallback: "开启后，查看「记录」与「统计」及从后台返回受保护页面时需要验证密码，并在多任务切换视图中自动遮蔽隐私内容。密码仅保存在本机，若遗忘需卸载重装 App。"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(14)
                    .frame(width: 268, alignment: .leading)
                    .presentationCompactAdaptation(.popover)
                }
            }
            .textCase(nil)
        }
    }

    // MARK: - 3. 偏好设置

    private func preferencesSection(prefs: Bindable<AppPreferences>) -> some View {
        Section {
            Button {
                AppTheme.hapticSelection()
                showLanguageSheet = true
            } label: {
                HStack(spacing: 8) {
                    Text(L10n.tr("profile.pref.language", fallback: "显示语言"))
                        .foregroundStyle(.primary)
                    Spacer(minLength: 8)
                    Text(preferences.language.displayName)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            HStack(spacing: 12) {
                Text(L10n.tr("profile.pref.appearance", fallback: "外观模式"))
                Spacer(minLength: 8)
                Picker(L10n.tr("profile.pref.appearance", fallback: "外观模式"), selection: prefs.appearanceMode) {
                    ForEach(AppAppearanceMode.allCases) { mode in
                        Text(mode.shortTitle).tag(mode)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 196)
                .onChange(of: preferences.appearanceMode) { _, _ in
                    AppTheme.hapticSelection()
                }
            }

            HStack(spacing: 12) {
                Text(L10n.tr("profile.pref.color_scheme", fallback: "积分配色"))
                Spacer(minLength: 8)
                Picker(L10n.tr("profile.pref.color_scheme", fallback: "积分配色"), selection: prefs.profitColorScheme) {
                    ForEach(ProfitColorScheme.allCases) { scheme in
                        Text(scheme.shortTitle).tag(scheme)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 196)
                .onChange(of: preferences.profitColorScheme) { _, _ in
                    AppTheme.hapticSelection()
                }
            }
        } header: {
            Text(L10n.tr("profile.section.preferences", fallback: "偏好设置"))
        }
    }

    // MARK: - 4. 数据管理

    private var dataManagementSection: some View {
        Section {
            Button {
                requestBackupExport()
            } label: {
                Label(L10n.tr("profile.data.export", fallback: "备份全部数据（JSON）"), systemImage: "externaldrive.badge.icloud")
            }

            Button {
                showBackupImporter = true
            } label: {
                Label(L10n.tr("profile.data.import", fallback: "从备份恢复数据（JSON）"), systemImage: "tray.and.arrow.down")
            }

            Button(role: .destructive) {
                showClearAllConfirmation = true
            } label: {
                Label(L10n.tr("profile.data.clear", fallback: "清除所有数据"), systemImage: "trash")
            }
        } header: {
            Text(L10n.tr("profile.section.data", fallback: "数据管理"))
        } footer: {
            if let statusBanner {
                Text(statusBanner)
            } else {
                Text(L10n.tr("profile.data.footer", fallback: "所有数据均保存在本机。JSON 备份包含个人档案、全部战绩与多人对局，可用于离线防丢与换机无损迁移。"))
            }
        }
    }

    // MARK: - 5. 支持与反馈

    private var supportSection: some View {
        Section {
            Button {
                AppTheme.hapticSelection()
                openURL(AppBranding.appStoreReviewURL)
            } label: {
                HStack {
                    Label {
                        Text(L10n.tr("profile.support.rate", fallback: "在 App Store 评分"))
                            .foregroundStyle(.primary)
                    } icon: {
                        Image(systemName: "star.bubble")
                    }
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }

            NavigationLink {
                ContactUsView(email: contactEmail)
            } label: {
                HStack {
                    Label(L10n.tr("profile.support.contact", fallback: "联系我们"), systemImage: "envelope")
                    Spacer()
                    Text(contactEmail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            NavigationLink {
                PrivacyPolicyView()
            } label: {
                Label(L10n.tr("profile.support.privacy", fallback: "隐私说明"), systemImage: "hand.raised")
            }

            HStack {
                Label(L10n.tr("profile.support.version", fallback: "版本信息"), systemImage: "info.circle")
                Spacer()
                Text("v\(AppBranding.versionText)")
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text(L10n.tr("profile.section.support", fallback: "支持与反馈"))
        }
    }

    // MARK: - Helpers

    private func requestBackupExport() {
        if appLock.isPasscodeEnabled {
            pendingBackupExportAfterAuth = false
            passcodeSheetMode = .verifyBackup
        } else {
            exportBackupOnDemand()
        }
    }

    private func handlePasscodeSheetDismissed() {
        guard pendingBackupExportAfterAuth else { return }
        pendingBackupExportAfterAuth = false
        exportBackupOnDemand()
    }

    private func exportBackupOnDemand() {
        do {
            let url = try AppBackupService.writeTemporaryBackup(
                profile: activeProfile,
                sessions: sessions,
                settlements: settlements
            )
            SystemSharePresenter.present(items: [url])
        } catch {
            statusBanner = L10n.fmt("profile.backup.export_failed", fallback: "生成备份失败：%@", error.localizedDescription)
        }
    }

    private func handleBackupFileSelection(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let didAccess = url.startAccessingSecurityScopedResource()
            defer {
                if didAccess {
                    url.stopAccessingSecurityScopedResource()
                }
            }
            do {
                let data = try Data(contentsOf: url)
                let archive = try AppBackupCodec.decode(data)
                pendingImportArchive = archive
            } catch {
                statusBanner = L10n.fmt("profile.backup.read_failed", fallback: "读取备份失败：%@", error.localizedDescription)
            }
        case .failure(let error):
            statusBanner = L10n.fmt("profile.backup.pick_failed", fallback: "选择文件失败：%@", error.localizedDescription)
        }
    }

    private func executeRestore(archive: AppBackupArchive, mode: BackupRestoreMode) {
        pendingImportArchive = nil
        do {
            let summary = try AppBackupService.restore(
                archive: archive,
                mode: mode,
                context: modelContext,
                preferences: preferences
            )
            statusBanner = summary.message
            AppTheme.hapticImpact()
        } catch {
            statusBanner = L10n.fmt("profile.backup.restore_failed", fallback: "恢复失败：%@", error.localizedDescription)
        }
    }
}

private struct ContactUsView: View {
    let email: String

    @Environment(\.openURL) private var openURL
    @State private var didCopyEmail: Bool = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 14) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(Color.blue.opacity(0.14))
                            .frame(width: 68, height: 68)

                        Image(systemName: "envelope.fill")
                            .font(.system(size: 30, weight: .semibold))
                            .foregroundStyle(.blue)
                    }

                    Text(L10n.tr("profile.support.contact", fallback: "联系我们"))
                        .font(.title3.weight(.bold))

                    Text(L10n.tr("contact.subtitle", fallback: "遇到问题或有新功能建议，欢迎通过以下邮箱联系我："))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    Text(email)
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(.primary)
                        .textSelection(.enabled)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(AppTheme.tertiaryBackground)
                        )
                }
                .frame(maxWidth: .infinity)
                .appCard(padding: 22)

                VStack(spacing: 10) {
                    Button {
                        copyEmail()
                    } label: {
                        Label(
                            didCopyEmail
                                ? L10n.tr("contact.copied_email", fallback: "已复制邮箱地址")
                                : L10n.tr("contact.copy_email", fallback: "复制邮箱地址"),
                            systemImage: didCopyEmail ? "checkmark" : "doc.on.doc"
                        )
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(.borderedProminent)

                    if let mailURL = URL(string: "mailto:\(email)") {
                        Button {
                            openURL(mailURL) { accepted in
                                if !accepted {
                                    copyEmail()
                                }
                            }
                        } label: {
                            Label(L10n.tr("contact.open_mail", fallback: "打开邮件发送反馈"), systemImage: "paperplane")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                        }
                        .buttonStyle(.bordered)
                    }

                    Button {
                        openURL(AppBranding.supportURL)
                    } label: {
                        Label(L10n.tr("contact.open_support", fallback: "访问在线支持与常见问题"), systemImage: "safari")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding(16)
        }
        .background(AppTheme.groupedBackground)
        .navigationTitle(L10n.tr("profile.support.contact", fallback: "联系我们"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func copyEmail() {
        UIPasteboard.general.string = email
        AppTheme.hapticImpact()
        didCopyEmail = true
        Task {
            try? await Task.sleep(for: .seconds(2))
            didCopyEmail = false
        }
    }
}

private struct PrivacyPolicyView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                policyBlock(
                    title: L10n.tr("privacy.p1.title", fallback: "1. 本地存储，无账号注册"),
                    body: L10n.fmt("privacy.p1.body", fallback: "「%@」是一款纯本地记录与统计工具。你的个人档案、战绩记录、多人对局及隐私密码均仅保存在你自己的设备本地，不会上传至开发者服务器。", AppBranding.displayName)
                )

                policyBlock(
                    title: L10n.tr("privacy.p2.title", fallback: "2. 系统权限说明"),
                    body: L10n.tr("privacy.p2.body", fallback: "• 面容 ID / 触控 ID：仅在开启隐私密码后用于本机快速解锁，生物特征信息由 Apple 系统安全处理，本应用无法获取。\n• 照片（仅添加权限）：仅在你主动点击保存对局汇总长图到相册时使用，本应用不会读取你相册中的任何现有照片。")
                )

                policyBlock(
                    title: L10n.tr("privacy.p3.title", fallback: "3. 数据导出与删除"),
                    body: L10n.tr("privacy.p3.body", fallback: "你可以随时在「我的 → 数据管理」中导出全量 JSON 备份，或一键清除本机全部战绩、多人对局与个人档案数据。")
                )

                policyBlock(
                    title: L10n.tr("privacy.p4.title", fallback: "4. 应用内购买（自愿打赏）"),
                    body: L10n.tr("privacy.p4.body", fallback: "「打赏作者」采用 Apple 官方 StoreKit 应用内购买完成，交易与支付信息全部由 Apple 处理，本应用不会收集你的银行卡、账单或身份信息。")
                )

                policyBlock(
                    title: L10n.tr("privacy.p5.title", fallback: "5. 联系我们"),
                    body: L10n.fmt("privacy.p5.body", fallback: "如对隐私政策有任何疑问，欢迎发送邮件至 %@。", AppBranding.contactEmail)
                )

                Link(destination: AppBranding.privacyPolicyURL) {
                    HStack(spacing: 10) {
                        Image(systemName: "safari")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                        Text(L10n.tr("privacy.open_online", fallback: "查看在线完整版隐私政策"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .appCard(padding: 16)
                }
                .buttonStyle(.plain)
            }
            .padding(16)
        }
        .background(AppTheme.groupedBackground)
        .navigationTitle(L10n.tr("profile.support.privacy", fallback: "隐私说明"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func policyBlock(title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.primary)
            Text(body)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineSpacing(3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCard(padding: 16)
    }
}

private struct LanguagePickerSheet: View {
    let selectedLanguage: AppLanguage
    let onSelect: (AppLanguage) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    languageRow(.system)
                }

                Section(L10n.tr("lang.section.all", fallback: "全部语言")) {
                    ForEach(AppLanguage.explicitLanguages) { lang in
                        languageRow(lang)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle(L10n.tr("lang.sheet_title", fallback: "选择语言"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.tr("common.close", fallback: "关闭")) {
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func languageRow(_ language: AppLanguage) -> some View {
        let isSelected = language == selectedLanguage
        return Button {
            AppTheme.hapticSelection()
            dismiss()
            onSelect(language)
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(language.displayName)
                        .font(.body.weight(isSelected ? .semibold : .regular))
                        .foregroundStyle(.primary)
                    Text(language.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 8)

                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color.accentColor)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
