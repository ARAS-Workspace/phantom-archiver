import AppKit

/// @witness UpdateCheckerTests
/// @witness LaunchQuestionsTests.testASkippedVersionStaysAwayOnlyFromTheDailyCheck
/// @witness LaunchQuestionsTests.testAWaitingUpdateAlertStaysAwayOnceTheMenuShowedIt
enum UpdateChecker {
    static let repo = "ARAS-Workspace/MacRAR"
    static let releasesPage = URL(string: "https://github.com/ARAS-Workspace/MacRAR/releases/latest")!
    static let lastCheckKey = "UpdateLastCheck"
    static let skipKey = "UpdateSkippedVersion"
    static var announced: Set<String> = []
    private static let interval: TimeInterval = 24 * 3600

    static var currentVersion: String {
        if let v = DebugVariable.version.value() { return v }
        return AppInfo.version
    }

    static func checkAutomatically() {
        if DebugVariable.noUpdateCheck.value() != nil { return }
        let last = UserDefaults.standard.double(forKey: lastCheckKey)
        if Date().timeIntervalSince1970 - last < interval { return }
        check(manual: false)
    }

    static func check(manual: Bool) {
        var req = URLRequest(url: URL(string: "https://api.github.com/repos/\(repo)/releases/latest")!)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("Phantom-Archiver/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 15
        URLSession.shared.dataTask(with: req) { data, _, error in
            MainLoop.later {
                let json = error == nil ? data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } : nil
                handle(release: json ?? [:], manual: manual)
            }
        }.resume()
    }

    /// @witness UpdateCheckerTests.testAPatchRoundReleaseIsNeverOfferedIsAKnownIssue
    /// @witness LaunchQuestionsTests.testAnUpdateCheckFromTheMenuAnswersAtOnce
    static func handle(release json: [String: Any], manual: Bool) {
        guard let tag = json["tag_name"] as? String else {
            if manual { Dialogs.error(loc.t("update_check_failed_title"), loc.t("update_check_failed_message")) }
            return
        }
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: lastCheckKey)
        let latest = version(fromTag: tag)
        if isNewer(latest, than: currentVersion) {
            if !manual, UserDefaults.standard.string(forKey: skipKey) == latest { return }
            let show = { present(latest: latest, page: page(of: json, tag: tag)) }
            if manual { show(); return }
            Dialogs.whenIdle {
                guard !announced.contains(latest) else { return }
                show()
            }
        } else if manual {
            Dialogs.info(loc.t("update_up_to_date_title"), loc.t("update_up_to_date_message", currentVersion))
        }
    }

    /// @witness UpdateCheckerTests.testReleaseTagsNameTheirVersion
    static func version(fromTag tag: String) -> String {
        for prefix in ["mac-v", "v"] where tag.hasPrefix(prefix) {
            return String(tag.dropFirst(prefix.count))
        }
        return tag
    }

    /// @witness UpdateCheckerTests.testVersionsAreOrderedByTheirReleaseNumbers
    static func isNewer(_ version: String, than other: String) -> Bool {
        releaseNumbers(other).lexicographicallyPrecedes(releaseNumbers(version))
    }

    private static func releaseNumbers(_ version: String) -> [Int] {
        var numbers = version.prefix { $0 != "-" && $0 != "+" }.split(separator: ".").compactMap { Int($0) }
        while numbers.count < 3 { numbers.append(0) }
        return numbers
    }

    /// @witness UpdateCheckerTests.testTheUpdateAlertOpensTheNewVersionsReleasePage
    /// @witness UpdateCheckerTests.testWithoutAnAddressTheTagsPageOpens
    /// @witness UpdateCheckerTests.testOnlyAPageOfTheAppsRepositoryOpens
    static func page(of release: [String: Any], tag: String) -> URL {
        if let given = (release["html_url"] as? String).flatMap(URL.init(string:)),
           given.scheme == "https", given.host == "github.com", given.path.hasPrefix("/\(repo)/") {
            return given
        }
        let path = tag.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? tag
        return URL(string: "https://github.com/\(repo)/releases/tag/\(path)") ?? releasesPage
    }

    static func question(latest: String) -> Question {
        var question = Question(topic: .update)
        question.title = loc.t("update_available_title", latest)
        question.message = loc.t("update_available_message", currentVersion)
        question.buttons.append(loc.t("update_open_download_page"))
        question.buttons.append(loc.t("later"))
        question.buttons.append(loc.t("update_skip_version"))
        return question
    }

    private static func present(latest: String, page: URL) {
        announced.insert(latest)
        switch Dialogs.ask(question(latest: latest)).button {
        case 0: Dialogs.open(page)
        case 2: UserDefaults.standard.set(latest, forKey: skipKey)
        default: break
        }
    }
}
