import Foundation
import Observation

/// Which languages the user reads and watches in: the extension and source languages Browse shows,
/// and the subtitles the player picks.
@Observable
final class ContentLanguagePreferences {
    static let shared = ContentLanguagePreferences()

    /// Source languages shown in Browse and the extension lists; nil shows every language.
    private(set) var enabledLanguages: Set<String>?
    /// The subtitle language the player picks first, as extensions name it ("English", "Español").
    var preferredSubtitleLanguage: String {
        didSet { defaults.set(preferredSubtitleLanguage, forKey: Keys.subtitleLanguage) }
    }
    /// Whether the player turns subtitles on when a video has them.
    var showsSubtitlesByDefault: Bool {
        didSet { defaults.set(showsSubtitlesByDefault, forKey: Keys.subtitlesOn) }
    }

    private let defaults: UserDefaults

    private enum Keys {
        static let languages = "nobu_enabled_source_languages"
        static let subtitleLanguage = "nobu_preferred_subtitle_language"
        static let subtitlesOn = "nobu_subtitles_on_by_default"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        enabledLanguages = (defaults.array(forKey: Keys.languages) as? [String]).map(Set.init)
        preferredSubtitleLanguage = defaults.string(forKey: Keys.subtitleLanguage) ?? Self.deviceLanguageName
        showsSubtitlesByDefault = defaults.object(forKey: Keys.subtitlesOn) as? Bool ?? true
    }

    // MARK: - Source languages

    func isEnabled(_ language: String) -> Bool {
        guard let enabledLanguages else { return true }
        return enabledLanguages.contains(Self.normalized(language))
    }

    /// Whether an extension covering `languages` is shown: any of its languages is enabled, and
    /// extensions for every language ("all", "multi") follow the "all" switch.
    func isEnabled(anyOf languages: [String]) -> Bool {
        guard enabledLanguages != nil else { return true }
        if languages.isEmpty { return true }
        return languages.contains { isEnabled($0) }
    }

    func setEnabled(_ language: String, _ enabled: Bool, among known: [String]) {
        let key = Self.normalized(language)
        var set = enabledLanguages ?? Set(known.map(Self.normalized))
        if enabled { set.insert(key) } else { set.remove(key) }
        if Set(known.map(Self.normalized)).isSubset(of: set) {
            enabledLanguages = nil
        } else {
            enabledLanguages = set
        }
        save()
    }

    func enableAll() {
        enabledLanguages = nil
        save()
    }

    func disableAll() {
        enabledLanguages = []
        save()
    }

    private func save() {
        if let enabledLanguages {
            defaults.set(enabledLanguages.sorted(), forKey: Keys.languages)
        } else {
            defaults.removeObject(forKey: Keys.languages)
        }
    }

    // MARK: - Subtitles

    /// Whether a track named `language` ("English", "English [CC]", "en-US") is in the preferred language.
    func matchesPreferredSubtitleLanguage(_ language: String) -> Bool {
        let preferred = preferredSubtitleLanguage.trimmingCharacters(in: .whitespaces)
        guard !preferred.isEmpty else { return false }
        if language.localizedCaseInsensitiveContains(preferred) { return true }
        // Codes ("en", "eng", "en-US") against the preferred language's name.
        let code = language.split(whereSeparator: { !$0.isLetter }).first.map(String.init)?.lowercased() ?? ""
        guard code.count == 2 || code.count == 3 else { return false }
        let name = Locale(identifier: "en").localizedString(forLanguageCode: code) ?? ""
        return !name.isEmpty && name.localizedCaseInsensitiveContains(preferred)
    }

    // MARK: - Names

    /// The device language's English name, which is how most extensions name subtitle tracks.
    static var deviceLanguageName: String {
        let code = Locale.current.language.languageCode?.identifier ?? "en"
        return Locale(identifier: "en").localizedString(forLanguageCode: code) ?? "English"
    }

    static func normalized(_ language: String) -> String {
        language.trimmingCharacters(in: .whitespaces).lowercased()
    }

    /// "English", "Japanese", "All languages" for a source language code.
    static func displayName(_ language: String) -> String {
        switch normalized(language) {
        case "all": return String(localized: "All languages")
        case "multi": return String(localized: "Multiple languages")
        case "other", "": return String(localized: "Other")
        default:
            let code = language.replacingOccurrences(of: "_", with: "-")
            return Locale.current.localizedString(forIdentifier: code)
                ?? Locale.current.localizedString(forLanguageCode: code)
                ?? language.uppercased()
        }
    }

    /// Languages sorted the way the lists show them: "all" first, then by name.
    static func sorted(_ languages: some Sequence<String>) -> [String] {
        Set(languages.map(normalized)).sorted { lhs, rhs in
            if lhs == "all" { return rhs != "all" }
            if rhs == "all" { return false }
            return displayName(lhs).localizedCaseInsensitiveCompare(displayName(rhs)) == .orderedAscending
        }
    }
}
