import SwiftUI

struct LocalProfileEditorView: View {
    let sessionCount: Int
    let settlementCount: Int

    @Environment(\.dismiss) private var dismiss
    @Environment(AppPreferences.self) private var preferences
    @Environment(AppLockManager.self) private var appLock

    @State private var nickname: String = ""
    @State private var avatar: String = LocalUserProfile.defaultAvatar
    @State private var bio: String = ""
    @State private var didInitialize: Bool = false

    private let avatarColumns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 6)

    private var previewProfile: LocalUserProfile {
        LocalUserProfile(
            nickname: nickname,
            avatar: avatar,
            bio: bio
        )
    }

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(Color.accentColor.opacity(0.14))
                            .frame(width: 58, height: 58)

                        Text(previewProfile.avatar)
                            .font(.system(size: 30))
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(previewProfile.displayName)
                            .font(.headline)
                            .foregroundStyle(.primary)

                        if !previewProfile.trimmedBio.isEmpty {
                            Text(previewProfile.trimmedBio)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        } else {
                            Text(L10n.fmt("profile_editor.counts", fallback: "个人战绩 %lld 场 · 多人对局 %lld 局", sessionCount, settlementCount))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.vertical, 4)
            }

            Section(L10n.tr("profile_editor.choose_avatar", fallback: "选择头像")) {
                LazyVGrid(columns: avatarColumns, spacing: 10) {
                    ForEach(LocalUserProfile.presetAvatars, id: \.self) { symbol in
                        let isSelected = avatar == symbol
                        Button {
                            AppTheme.hapticSelection()
                            avatar = symbol
                        } label: {
                            Text(symbol)
                                .font(.system(size: 24))
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(isSelected ? Color.accentColor.opacity(0.18) : AppTheme.tertiaryBackground)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(isSelected ? Color.accentColor : Color.clear, lineWidth: 1.5)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
            }

            Section {
                HStack {
                    Text(L10n.tr("profile_editor.nickname", fallback: "昵称"))
                    Spacer()
                    TextField(L10n.tr("profile_editor.nickname_placeholder", fallback: "例如：老陈 / 我"), text: $nickname)
                        .multilineTextAlignment(.trailing)
                }

                HStack {
                    Text(L10n.tr("profile_editor.bio", fallback: "个性签名"))
                    Spacer()
                    TextField(L10n.tr("profile_editor.bio_placeholder", fallback: "选填，如：稳扎稳打"), text: $bio)
                        .multilineTextAlignment(.trailing)
                }
            } header: {
                Text(L10n.tr("profile_editor.info_header", fallback: "档案信息"))
            } footer: {
                Text(L10n.tr("profile_editor.info_footer", fallback: "档案仅保存在本机，无需联网登录。设置昵称后，新建多人对局将默认以此昵称作为「我」带入，并随全量备份一起保存。"))
            }
        }
        .navigationTitle(L10n.tr("profile.local_profile", fallback: "个人档案"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(L10n.tr("common.save", fallback: "保存")) {
                    if !appLock.isDecoyMode {
                        preferences.userProfile = previewProfile
                    }
                    AppTheme.hapticImpact()
                    dismiss()
                }
                .fontWeight(.semibold)
            }
        }
        .onAppear {
            guard !didInitialize else { return }
            didInitialize = true
            let source = appLock.isDecoyMode ? LocalUserProfile() : preferences.userProfile
            nickname = source.nickname
            avatar = source.avatar
            bio = source.bio
        }
    }
}
