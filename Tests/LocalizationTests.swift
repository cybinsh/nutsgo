import Foundation

private var failures: [String] = []

private func expect(_ condition: @autoclosure () -> Bool, _ message: String, file: String = #file, line: Int = #line) {
    if !condition() {
        let entry = "FAIL [\(file):\(line)] \(message)"
        failures.append(entry)
        fputs("\(entry)\n", stderr)
    }
}

private func expectEqual<T: Equatable>(
    _ actual: T,
    _ expected: T,
    _ message: String,
    file: String = #file,
    line: Int = #line
) {
    if actual != expected {
        let entry = "FAIL [\(file):\(line)] \(message) — got \(actual), expected \(expected)"
        failures.append(entry)
        fputs("\(entry)\n", stderr)
    }
}

private func extractCatalog(at path: String) -> [String: [String: String]] {
    guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
          let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let strings = json["strings"] as? [String: Any] else {
        expect(false, "Unable to parse xcstrings at \(path)")
        return [:]
    }

    var result: [String: [String: String]] = [:]
    for (key, rawEntry) in strings {
        guard let entry = rawEntry as? [String: Any] else { continue }
        if (entry["shouldTranslate"] as? Bool) == false { continue }
        guard let locs = entry["localizations"] as? [String: Any] else { continue }
        var langMap: [String: String] = [:]
        for (lang, rawLoc) in locs {
            if let locDict = rawLoc as? [String: Any],
               let unit = locDict["stringUnit"] as? [String: Any],
               let value = unit["value"] as? String {
                langMap[lang] = value
            }
        }
        result[key] = langMap
    }
    return result
}

private func extractFormatSpecifiers(_ text: String) -> [String] {
    let regex = try! NSRegularExpression(pattern: "%(?:%|@|lld|ld|d|(?:\\.\\d+)?f)")
    let ns = text as NSString
    let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
    return matches
        .map { ns.substring(with: $0.range) }
        .filter { $0 != "%%" }
}

private func collectAllSwiftFiles(under root: String) -> [String] {
    let fm = FileManager.default
    guard let enumerator = fm.enumerator(atPath: root) else { return [] }
    var files: [String] = []
    while let item = enumerator.nextObject() as? String {
        if item.hasSuffix(".swift") {
            files.append("\(root)/\(item)")
        }
    }
    return files.sorted()
}

@main
struct LocalizationTests {
    static func main() {
        testLanguageResolutionAndRegionalDefaults()
        testCatalogCompletenessAndFormatParity()
        testSourceKeyReferencesExistInCatalog()
        testTieredComplianceAcrossCatalogsAndStrategyEngine()
        testLiveRuntimeLanguageSwitching()
        testAppStoreReviewBrandingAndLocalization()

        L10n.clearTestingCatalog()

        if failures.isEmpty {
            print("ALL LOCALIZATION TESTS PASSED (6 suites)")
        } else {
            fputs("FAILED \(failures.count) assertions\n", stderr)
            exit(1)
        }
    }

    private static func testLanguageResolutionAndRegionalDefaults() {
        expectEqual(AppLanguage.systemPreferredCode(preferredLanguages: ["zh-Hans-CN"]), "zh-Hans", "zh-Hans-CN -> zh-Hans")
        expectEqual(AppLanguage.systemPreferredCode(preferredLanguages: ["zh-Hant-TW"]), "zh-Hant", "zh-Hant-TW -> zh-Hant")
        expectEqual(AppLanguage.systemPreferredCode(preferredLanguages: ["zh-HK"]), "zh-Hant", "zh-HK -> zh-Hant")
        expectEqual(AppLanguage.systemPreferredCode(preferredLanguages: ["en-US"]), "en", "en-US -> en")
        expectEqual(AppLanguage.systemPreferredCode(preferredLanguages: ["ja-JP"]), "ja", "ja-JP -> ja")
        expectEqual(AppLanguage.systemPreferredCode(preferredLanguages: ["ko-KR"]), "ko", "ko-KR -> ko")
        expectEqual(AppLanguage.systemPreferredCode(preferredLanguages: ["th-TH"]), "th", "th-TH -> th")
        expectEqual(AppLanguage.systemPreferredCode(preferredLanguages: ["vi-VN"]), "vi", "vi-VN -> vi")
        expectEqual(AppLanguage.systemPreferredCode(preferredLanguages: ["es-MX"]), "es", "es-MX -> es")
        expectEqual(AppLanguage.systemPreferredCode(preferredLanguages: ["pt-BR"]), "pt-BR", "pt-BR -> pt-BR")
        expectEqual(AppLanguage.systemPreferredCode(preferredLanguages: ["pt-PT"]), "pt-BR", "pt-PT -> pt-BR")
        expectEqual(AppLanguage.systemPreferredCode(preferredLanguages: ["de-AT"]), "de", "de-AT -> de")
        expectEqual(AppLanguage.systemPreferredCode(preferredLanguages: ["fr-CA"]), "fr", "fr-CA -> fr")
        expectEqual(AppLanguage.systemPreferredCode(preferredLanguages: ["ar-SA"]), "en", "unsupported primary falls back to en")

        expectEqual(AppLanguage.zhHans.resolvedCode, "zh-Hans", "explicit zh-Hans")
        expectEqual(AppLanguage.zhHant.resolvedCode, "zh-Hant", "explicit zh-Hant")
        expectEqual(AppLanguage.en.resolvedCode, "en", "explicit en")
        expectEqual(AppLanguage.explicitLanguages.count, 11, "11 explicit B/C/D-tier languages")

        expect(AppLanguage.defaultUsesRedUp(locale: Locale(identifier: "zh_CN"), preferredLanguages: ["zh-Hans-CN"]), "CN defaults to red-up")
        expect(AppLanguage.defaultUsesRedUp(locale: Locale(identifier: "zh_TW"), preferredLanguages: ["zh-Hant-TW"]), "TW defaults to red-up")
        expect(!AppLanguage.defaultUsesRedUp(locale: Locale(identifier: "en_US"), preferredLanguages: ["en-US"]), "US defaults to green-up")
        expect(!AppLanguage.defaultUsesRedUp(locale: Locale(identifier: "en_GB"), preferredLanguages: ["en-GB"]), "GB defaults to green-up")
        expect(!AppLanguage.defaultUsesRedUp(locale: Locale(identifier: "ja_JP"), preferredLanguages: ["ja-JP"]), "JP defaults to green-up")
    }

    private static func testCatalogCompletenessAndFormatParity() {
        let mainCatalog = extractCatalog(at: "NutsGo/AppStrings.xcstrings")
        let infoCatalog = extractCatalog(at: "NutsGo/InfoPlist.xcstrings")
        let allCodes = AppLanguage.explicitLanguages.map(\.rawValue)

        expect(mainCatalog.count >= 650, "AppStrings.xcstrings populated (got \(mainCatalog.count) keys)")
        expect(infoCatalog["NSFaceIDUsageDescription"] != nil, "InfoPlist contains NSFaceIDUsageDescription")
        expect(infoCatalog["NSPhotoLibraryAddUsageDescription"] != nil, "InfoPlist contains NSPhotoLibraryAddUsageDescription")

        for (name, catalog) in [("AppStrings", mainCatalog), ("InfoPlist", infoCatalog)] {
            for (key, langs) in catalog {
                let zh = langs["zh-Hans"] ?? ""
                expect(!zh.isEmpty, "\(name) '\(key)' has non-empty zh-Hans")
                let zhSpecs = extractFormatSpecifiers(zh)

                for code in allCodes {
                    let val = langs[code] ?? ""
                    expect(!val.isEmpty, "\(name) '\(key)' has non-empty \(code)")
                    let specs = extractFormatSpecifiers(val)
                    expectEqual(specs, zhSpecs, "\(name) '\(key)' \(code) format specifiers match zh-Hans")
                }
            }
        }
    }

    private static func testSourceKeyReferencesExistInCatalog() {
        let mainCatalog = extractCatalog(at: "NutsGo/AppStrings.xcstrings")
        let regex = try! NSRegularExpression(pattern: #"L10n\.(?:tr|fmt)\(\s*"([a-z0-9_.]+)""#)
        var referencedKeys: Set<String> = []

        for file in collectAllSwiftFiles(under: "NutsGo") {
            guard let content = try? String(contentsOfFile: file, encoding: .utf8) else { continue }
            let ns = content as NSString
            let matches = regex.matches(in: content, range: NSRange(location: 0, length: ns.length))
            for match in matches {
                let key = ns.substring(with: match.range(at: 1))
                referencedKeys.insert(key)
                expect(mainCatalog[key] != nil, "Key '\(key)' referenced in \(file) exists in AppStrings.xcstrings")
            }
        }

        expectEqual(referencedKeys.count, mainCatalog.count, "No orphan keys in AppStrings.xcstrings")
    }

    private static func testTieredComplianceAcrossCatalogsAndStrategyEngine() {
        let forbiddenByLanguage: [AppLanguage: [String]] = [
            .zhHans: ["现金", "筹码", "盲注", "赌", "下注", "博彩", "真钱", "永久免费", "apple pay", "apple 支付", "买入", "带出", "划转", "赔率", "记账", "平账", "买花", "跑马", "结算"],
            .zhHant: ["現金", "賭博", "賭場", "博彩", "真錢", "永久免費", "apple pay", "apple 支付", "買入", "帶出", "劃轉", "賠率", "記帳", "記賬", "平帳", "平賬", "買花", "跑馬", "結算"],
            .en: ["real money", "cash game", "gambling", "casino", "wager", "betting", "deposit", "withdraw", "apple pay"],
            .ja: ["現金", "賭け", "ギャンブル", "カジノ", "換金", "apple pay"],
            .ko: ["현금", "도박", "카지노", "베팅", "환전", "apple pay"],
            .th: ["เงินสด", "เงินจริง", "พนัน", "คาสิโน", "เดิมพัน", "apple pay"],
            .vi: ["tiền mặt", "tiền thật", "cờ bạc", "sòng bạc", "cá cược", "apple pay"],
            .es: ["dinero real", "apuestas", "casino", "juego de azar", "depósito", "retiro", "apple pay"],
            .ptBR: ["dinheiro real", "apostas", "cassino", "jogo de azar", "depósito", "saque", "apple pay"],
            .de: ["echtgeld", "glücksspiel", "kasino", "casino", "wetten", "einzahlung", "auszahlung", "apple pay"],
            .fr: ["argent réel", "jeu d'argent", "casino", "dépôt", "retrait", "apple pay"]
        ]

        let catalogs = [
            extractCatalog(at: "NutsGo/AppStrings.xcstrings"),
            extractCatalog(at: "NutsGo/InfoPlist.xcstrings")
        ]

        for catalog in catalogs {
            for (key, langs) in catalog {
                for (lang, forbidden) in forbiddenByLanguage {
                    guard let raw = langs[lang.rawValue] else { continue }
                    let target = raw.lowercased()
                    for word in forbidden {
                        expect(!target.contains(word), "\(lang.rawValue) forbidden word '\(word)' in key '\(key)'")
                    }
                }
            }
        }

        // Validate ALL 86 spots x 169 hands across ALL 11 languages via live L10n catalog
        let loaded = L10n.loadCatalogForTesting(at: "NutsGo/AppStrings.xcstrings")
        expect(loaded, "Loaded AppStrings.xcstrings for runtime engine tests")

        for lang in AppLanguage.explicitLanguages {
            let forbidden = forbiddenByLanguage[lang] ?? []
            L10n.activeLanguage = lang
            for spot in PreflopRangeEngine.allSpots() {
                let title = spot.spotTitle.lowercased()
                let summary = spot.summaryNote.lowercased()
                for word in forbidden {
                    expect(!title.contains(word), "\(lang.rawValue) forbidden '\(word)' in title: \(spot.spotTitle)")
                    expect(!summary.contains(word), "\(lang.rawValue) forbidden '\(word)' in summary: \(spot.summaryNote)")
                }
                for cell in StartingHandCell.allCells {
                    let note = PreflopRangeEngine.strategyNote(for: cell.code, in: spot)
                    let target = note.lowercased()
                    for word in forbidden {
                        if target.contains(word) {
                            expect(false, "\(lang.rawValue) forbidden '\(word)' in note for \(spot.id) \(cell.code): \(note)")
                        }
                    }
                }
            }
        }
    }

    private static func testLiveRuntimeLanguageSwitching() {
        expect(L10n.loadCatalogForTesting(at: "NutsGo/AppStrings.xcstrings"), "Catalog loaded")

        // Chinese mode
        L10n.activeLanguage = .zhHans
        expectEqual(AppBranding.slogan, "策略分析 · 牌桌工具 · 记分统计", "zh-Hans slogan")
        expectEqual(AppFormatters.monthTitle("2026-12"), "2026年12月", "zh-Hans monthTitle")
        expectEqual(AppFormatters.shortMonthLabel("2026-12"), "12月", "zh-Hans shortMonthLabel")
        expectEqual(StrategyTableSize.sixMax.title, "6人桌", "zh-Hans 6-max")
        expectEqual(StrategyScenario.rfi.aggressiveLabel, "加分", "zh-Hans RFI aggressive")
        expectEqual(LocalUserProfile().displayName, "本机玩家", "zh-Hans default player")
        expectEqual(LocalUserProfile().settlementDisplayName, "我", "zh-Hans default me")
        expectEqual(CountdownMode.shotClock.title, "行动计时", "zh-Hans shot clock")
        expectEqual(CallFoldDecision.call.chineseLabel, "跟分", "zh-Hans call label")

        let btnSpot = PreflopRangeEngine.spot(tableSize: .sixMax, scenario: .rfi, heroPosition: .btn)!
        expect(btnSpot.spotTitle.contains("6人桌") && btnSpot.spotTitle.contains("率先开池"), "zh-Hans spotTitle")
        expect(btnSpot.summaryNote.contains("100x"), "zh-Hans summaryNote uses 100x")

        // Verify month formatting & live slogan/spot switching across all 11 languages
        let expectedMonths: [(AppLanguage, String, String)] = [
            (.zhHans, "2026年12月", "12月"),
            (.zhHant, "2026年12月", "12月"),
            (.en, "Dec 2026", "Dec"),
            (.ja, "2026年12月", "12月"),
            (.ko, "2026년 12월", "12월"),
            (.th, "ธ.ค. 2026", "ธ.ค."),
            (.vi, "Th12 2026", "Th12"),
            (.es, "Dic 2026", "Dic"),
            (.ptBR, "Dez 2026", "Dez"),
            (.de, "Dez 2026", "Dez"),
            (.fr, "Déc 2026", "Déc")
        ]
        for (lang, expTitle, expShort) in expectedMonths {
            L10n.activeLanguage = lang
            expectEqual(AppFormatters.monthTitle("2026-12"), expTitle, "\(lang.rawValue) monthTitle")
            expectEqual(AppFormatters.shortMonthLabel("2026-12"), expShort, "\(lang.rawValue) shortMonthLabel")
            expect(!AppBranding.slogan.isEmpty, "\(lang.rawValue) slogan non-empty")
            expect(btnSpot.spotTitle.contains("BTN"), "\(lang.rawValue) live spotTitle")
            let a5Note = PreflopRangeEngine.strategyNote(for: "A5s", in: btnSpot)
            expect(a5Note.contains("A5s"), "\(lang.rawValue) live strategyNote")
        }

        // English detailed spot-check
        L10n.activeLanguage = .en
        expectEqual(AppBranding.slogan, "Strategy · Table Tools · Score Analytics", "en slogan")
        expectEqual(btnSpot.spotTitle, "6-Max · BTN RFI", "en spotTitle updates live")
        expect(btnSpot.summaryNote.contains("100bb"), "en summaryNote uses 100bb")

        let sharePlayers = [
            SettlementPlayerRecord(name: "Me", buyIn: 200, cashOut: 400, isMe: true, orderIndex: 0),
            SettlementPlayerRecord(name: "Alex", buyIn: 200, cashOut: 0, isMe: false, orderIndex: 1)
        ]
        let summary = SettlementEngine.summary(for: sharePlayers)
        let transfers = SettlementEngine.computeTransfers(for: sharePlayers)
        let shareEn = SettlementEngine.formatShareText(
            date: Date(timeIntervalSince1970: 1_765_600_000),
            location: "Home Table",
            players: sharePlayers,
            summary: summary,
            transfers: transfers,
            appName: "NutsGo"
        )
        expect(shareEn.contains("Game Summary") && shareEn.contains("[Player Standings]"), "en share text localized")
    }

    private static func testAppStoreReviewBrandingAndLocalization() {
        expectEqual(AppBranding.appStoreID, "6852786307", "App Store ID matches configured Apple ID")
        expectEqual(
            AppBranding.appStoreReviewURL.absoluteString,
            "https://apps.apple.com/app/id6852786307?action=write-review",
            "App Store review URL matches write-review endpoint"
        )

        let components = URLComponents(url: AppBranding.appStoreReviewURL, resolvingAgainstBaseURL: false)
        expectEqual(components?.scheme, "https", "Review URL uses https")
        expectEqual(components?.host, "apps.apple.com", "Review URL host is apps.apple.com")
        expectEqual(components?.path, "/app/id\(AppBranding.appStoreID)", "Review URL path embeds App Store ID")
        let actionParam = components?.queryItems?.first(where: { $0.name == "action" })?.value
        expectEqual(actionParam, "write-review", "Review URL includes action=write-review")

        let mainCatalog = extractCatalog(at: "NutsGo/AppStrings.xcstrings")
        guard let rateLocalizations = mainCatalog["profile.support.rate"] else {
            expect(false, "AppStrings.xcstrings contains profile.support.rate")
            return
        }

        let prohibitedReviewTerms = [
            "5 star", "five star", "good review", "positive review",
            "好评", "好評", "五星", "5星", "5つ星", "별 5",
            "5 stern", "5 estrella", "5 étoile", "5 estrela", "5 ดาว", "5 sao"
        ]

        expect(L10n.loadCatalogForTesting(at: "NutsGo/AppStrings.xcstrings"), "Catalog loaded for rating key check")
        for lang in AppLanguage.explicitLanguages {
            let value = rateLocalizations[lang.rawValue] ?? ""
            expect(!value.isEmpty, "profile.support.rate has non-empty translation for \(lang.rawValue)")

            L10n.activeLanguage = lang
            let resolved = L10n.tr("profile.support.rate")
            expectEqual(resolved, value, "L10n resolves profile.support.rate for \(lang.rawValue)")

            let lower = value.lowercased()
            for forbidden in prohibitedReviewTerms {
                expect(!lower.contains(forbidden), "profile.support.rate (\(lang.rawValue)) must not contain '\(forbidden)'")
            }
        }

        L10n.activeLanguage = .zhHans
        expectEqual(L10n.tr("profile.support.rate"), "在 App Store 评分", "zh-Hans rating label")
        L10n.activeLanguage = .en
        expectEqual(L10n.tr("profile.support.rate"), "Rate NutsGo", "en rating label")
    }
}
