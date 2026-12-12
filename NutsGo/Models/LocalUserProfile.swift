import Foundation

struct LocalUserProfile: Codable, Equatable, Sendable {
    var nickname: String
    var avatar: String
    var bio: String
    var favoriteBlinds: String

    static let defaultAvatar = "♠️"
    static let presetAvatars: [String] = [
        "♠️", "♥️", "♣️", "♦️", "🃏", "🦈",
        "🦁", "🐺", "🦊", "🎯", "🏆", "😎"
    ]

    init(
        nickname: String = "",
        avatar: String = LocalUserProfile.defaultAvatar,
        bio: String = "",
        favoriteBlinds: String = ""
    ) {
        self.nickname = nickname
        self.avatar = avatar.isEmpty ? Self.defaultAvatar : avatar
        self.bio = bio
        self.favoriteBlinds = favoriteBlinds
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.nickname = try container.decodeIfPresent(String.self, forKey: .nickname) ?? ""
        let decodedAvatar = try container.decodeIfPresent(String.self, forKey: .avatar) ?? Self.defaultAvatar
        self.avatar = decodedAvatar.isEmpty ? Self.defaultAvatar : decodedAvatar
        self.bio = try container.decodeIfPresent(String.self, forKey: .bio) ?? ""
        self.favoriteBlinds = try container.decodeIfPresent(String.self, forKey: .favoriteBlinds) ?? ""
    }

    var trimmedNickname: String {
        nickname.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var trimmedBio: String {
        bio.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Display name shown on the Profile card.
    var displayName: String {
        trimmedNickname.isEmpty ? "本机玩家" : trimmedNickname
    }

    /// Display name used when automatically adding "Me" into a new multi-player settlement.
    var settlementDisplayName: String {
        trimmedNickname.isEmpty ? "我" : trimmedNickname
    }

    var isConfigured: Bool {
        !trimmedNickname.isEmpty || !trimmedBio.isEmpty || avatar != Self.defaultAvatar
    }
}
