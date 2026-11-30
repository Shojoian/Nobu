import Foundation
import Observation

/// Which Library titles are checked for new chapters and episodes.
@Observable
final class LibraryUpdateRules {
    static let shared = LibraryUpdateRules()

    /// Only these categories; empty is all of them. "default" is titles in no category.
    var included: Set<String> { didSet { defaults.set(Array(included), forKey: Keys.included) } }
    var excluded: Set<String> { didSet { defaults.set(Array(excluded), forKey: Keys.excluded) } }
    /// Leaves out titles with something unread.
    var skipsUnread: Bool { didSet { defaults.set(skipsUnread, forKey: Keys.unread) } }
    /// Leaves out titles that weren't started.
    var skipsNotStarted: Bool { didSet { defaults.set(skipsNotStarted, forKey: Keys.notStarted) } }

    static let defaultCategory = "default"

    private let defaults: UserDefaults

    private enum Keys {
        static let included = "nobu_update_categories"
        static let excluded = "nobu_update_categories_excluded"
        static let unread = "nobu_update_skips_unread"
        static let notStarted = "nobu_update_skips_not_started"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        included = Set(defaults.stringArray(forKey: Keys.included) ?? [])
        excluded = Set(defaults.stringArray(forKey: Keys.excluded) ?? [])
        skipsUnread = defaults.bool(forKey: Keys.unread)
        skipsNotStarted = defaults.bool(forKey: Keys.notStarted)
    }

    func admits(_ title: SavedTitle) -> Bool {
        let own = title.categories ?? []
        let categories = Set(own.isEmpty ? [Self.defaultCategory] : own)
        if !excluded.isDisjoint(with: categories) { return false }
        if !included.isEmpty, included.isDisjoint(with: categories) { return false }
        if skipsUnread, (title.unreadCount ?? 0) > 0 { return false }
        if skipsNotStarted, !title.isStarted { return false }
        return true
    }

    enum Choice: String, CaseIterable {
        case normal
        case only
        case never
    }

    func choice(_ id: String) -> Choice {
        if excluded.contains(id) { return .never }
        return included.contains(id) ? .only : .normal
    }

    func set(_ choice: Choice, _ id: String) {
        included.remove(id)
        excluded.remove(id)
        if choice == .only { included.insert(id) }
        if choice == .never { excluded.insert(id) }
    }
}

/// Chapters a list skips over.
nonisolated enum ChapterGaps {
    /// How many whole numbers are missing between the first and the last.
    static func missing(in numbers: [Float]) -> Int {
        let whole = Set(numbers.filter { $0 >= 0 }.map { Int($0.rounded(.down)) }).sorted()
        guard let first = whole.first, let last = whole.last else { return 0 }
        // Numbers by volume, season or year would make it up.
        guard last - first < whole.count * 4 + 20 else { return 0 }
        return last - first + 1 - whole.count
    }

    /// How many whole numbers lie between two neighbors.
    static func between(_ lower: Double?, _ upper: Double?) -> Int {
        guard let lower, let upper, lower >= 0, upper >= 0 else { return 0 }
        return max(0, Int(upper.rounded(.down)) - Int(lower.rounded(.down)) - 1)
    }
}

/// When the next chapter or episode of a saved title is likely, from how often they came.
nonisolated enum ReleaseForecast {
    static func next(_ items: [ExtensionItem], now: Date = Date()) -> Date? {
        let days = Set(items.filter { $0.dateUpload > 0 }.map { Int($0.dateUpload / 86_400_000) }).sorted().suffix(10)
        guard days.count >= 3, let last = days.last else { return nil }
        let gaps = zip(days, days.dropFirst()).map { $1 - $0 }.sorted()
        let usual = max(gaps[gaps.count / 2], 1)
        // Months apart is no schedule.
        guard usual <= 45 else { return nil }
        let today = Int(now.timeIntervalSince1970 / 86_400)
        var day = last + usual
        // Late: today or tomorrow, unless it stopped long ago.
        guard today - last <= usual * 4 + 14 else { return nil }
        while day < today { day += usual }
        return Date(timeIntervalSince1970: TimeInterval(day) * 86_400 + 43_200)
    }
}

/// How long reading and watching took, by day.
@Observable
final class ReadingClock {
    static let shared = ReadingClock()

    nonisolated struct Day: Codable, Sendable, Identifiable, Hashable {
        /// "2026-11-30".
        let id: String
        var manga: TimeInterval = 0
        var anime: TimeInterval = 0

        var total: TimeInterval { manga + anime }
    }

    private(set) var days: [Day]
    private var started: (kind: ExtensionKind, date: Date)?
    private static let file = "reading-time.json"
    /// A longer stretch is a phone left open.
    private static let longest: TimeInterval = 4 * 3600

    private init() {
        days = ExtensionDataFile.load([Day].self, from: Self.file) ?? []
    }

    func start(_ kind: ExtensionKind) {
        guard ExtensionServices.settings?.incognitoMode != true else { return }
        started = (kind, Date())
    }

    func stop() {
        guard let started else { return }
        self.started = nil
        let seconds = min(Date().timeIntervalSince(started.date), Self.longest)
        guard seconds > 5 else { return }
        let id = Self.id(of: started.date)
        var day = days.first { $0.id == id } ?? Day(id: id)
        if started.kind == .anime { day.anime += seconds } else { day.manga += seconds }
        days.removeAll { $0.id == id }
        days.append(day)
        days.sort { $0.id < $1.id }
        ExtensionDataFile.save(days, to: Self.file)
    }

    /// Days from a backup; where both know a day, the longer one counts.
    func restore(_ list: [Day]) {
        guard !list.isEmpty else { return }
        var merged = Dictionary(days.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for day in list where day.total > merged[day.id]?.total ?? 0 { merged[day.id] = day }
        days = merged.values.sorted { $0.id < $1.id }
        ExtensionDataFile.save(days, to: Self.file)
    }

    var totalManga: TimeInterval { days.reduce(0) { $0 + $1.manga } }
    var totalAnime: TimeInterval { days.reduce(0) { $0 + $1.anime } }

    /// The last `count` days, oldest first, with those nothing was read on.
    func recent(_ count: Int) -> [Day] {
        let calendar = Calendar.current
        return (0..<count).reversed().compactMap { back in
            calendar.date(byAdding: .day, value: -back, to: Date()).map { date in
                let id = Self.id(of: date)
                return days.first { $0.id == id } ?? Day(id: id)
            }
        }
    }

    private static func id(of date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}
