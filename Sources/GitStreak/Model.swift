import Foundation

/// Date helpers. All math uses the local time zone and weeks start on Monday.
/// Display formatting follows the app language set with `configure(locale:)`.
enum Day {
    nonisolated(unsafe) private(set) static var locale = Locale(identifier: "en_US")
    nonisolated(unsafe) private(set) static var calendar = makeCalendar(locale)
    nonisolated(unsafe) private static var shortDateFormatter = makeFormatter("MMMd", locale)
    nonisolated(unsafe) private static var longDateFormatter = makeFormatter("yMMMd", locale)
    nonisolated(unsafe) private static var timeFormatter = makeFormatter("jjmm", locale)
    nonisolated(unsafe) private static var dateTimeFormatter = makeFormatter("MMMdjjmm", locale)

    /// Locale-independent `yyyy-MM-dd` keys, matching GitHub's contribution dates.
    private static let keyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func configure(locale: Locale) {
        self.locale = locale
        calendar = makeCalendar(locale)
        shortDateFormatter = makeFormatter("MMMd", locale)
        longDateFormatter = makeFormatter("yMMMd", locale)
        timeFormatter = makeFormatter("jjmm", locale)
        dateTimeFormatter = makeFormatter("MMMdjjmm", locale)
    }

    private static func makeCalendar(_ locale: Locale) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.locale = locale
        c.timeZone = .current
        c.firstWeekday = 2
        return c
    }

    private static func makeFormatter(_ template: String, _ locale: Locale) -> DateFormatter {
        let f = DateFormatter()
        f.locale = locale
        f.setLocalizedDateFormatFromTemplate(template)
        return f
    }

    static func key(_ date: Date) -> String { keyFormatter.string(from: date) }
    static func date(_ key: String) -> Date? { keyFormatter.date(from: key) }
    /// e.g. "Dec 9", "9 Ara", "12月9日"
    static func shortLabel(_ date: Date) -> String { shortDateFormatter.string(from: date) }
    /// e.g. "Dec 7, 2026"
    static func longLabel(_ date: Date) -> String { longDateFormatter.string(from: date) }
    /// Time only for today, otherwise date and time.
    static func updatedLabel(_ date: Date) -> String {
        (calendar.isDateInToday(date) ? timeFormatter : dateTimeFormatter).string(from: date)
    }
    static func add(_ days: Int, to date: Date) -> Date {
        calendar.date(byAdding: .day, value: days, to: date)!
    }
    static func startOfWeek(_ date: Date) -> Date {
        calendar.dateInterval(of: .weekOfYear, for: date)!.start
    }
    /// Full weekday name for a Calendar weekday (1 = Sunday).
    static func weekdayName(_ weekday: Int) -> String {
        calendar.standaloneWeekdaySymbols[weekday - 1].capitalized(with: locale)
    }
    /// Short weekday name for a Calendar weekday (1 = Sunday).
    static func shortWeekdayName(_ weekday: Int) -> String {
        calendar.shortStandaloneWeekdaySymbols[weekday - 1].capitalized(with: locale)
    }
    static func number(_ n: Int) -> String {
        n.formatted(.number.locale(locale))
    }
    static var today: Date { calendar.startOfDay(for: Date()) }
}

struct ContributionDay: Codable, Hashable {
    let count: Int
    /// GitHub's contributionLevel: 0 (none) … 4 (busiest quartile)
    let level: Int
}

struct StreakStats: Equatable {
    var current = 0
    var longest = 0
    var todayCount = 0
    /// No contribution today yet, but the streak from yesterday can still be saved.
    var todayPending = false
    var thisYear = 0
    var thisMonth = 0
    var thisWeek = 0
    /// Sum over all cached years.
    var total = 0
    var bestDay: String?
    var bestDayCount = 0
    /// Weekday with the most contributions in the last 365 days (Calendar weekday, 1 = Sunday).
    var mostActiveWeekday: Int?

    static func compute(counts: [String: Int], now: Date = Date()) -> StreakStats {
        var s = StreakStats()
        let cal = Day.calendar
        let today = cal.startOfDay(for: now)

        // Current streak: if today has no contribution yet, the day isn't over, so count from yesterday.
        s.todayCount = counts[Day.key(today)] ?? 0
        var cursor = s.todayCount > 0 ? today : Day.add(-1, to: today)
        while (counts[Day.key(cursor)] ?? 0) > 0 {
            s.current += 1
            cursor = Day.add(-1, to: cursor)
        }
        s.todayPending = s.todayCount == 0 && s.current > 0

        // Longest streak
        var run = 0
        var prevKey: String?
        for key in counts.filter({ $0.value > 0 }).keys.sorted() {
            if let p = prevKey, let pd = Day.date(p), Day.key(Day.add(1, to: pd)) == key {
                run += 1
            } else {
                run = 1
            }
            s.longest = max(s.longest, run)
            prevKey = key
        }
        s.longest = max(s.longest, s.current)

        let year = cal.component(.year, from: today)
        let weekStart = Day.startOfWeek(today)
        let monthStart = cal.dateInterval(of: .month, for: today)!.start
        let yearAgo = Day.add(-364, to: today)
        var weekdayTotals: [Int: Int] = [:]
        for (key, count) in counts where count > 0 {
            guard let d = Day.date(key) else { continue }
            s.total += count
            if count > s.bestDayCount || (count == s.bestDayCount && key > (s.bestDay ?? "")) {
                s.bestDayCount = count
                s.bestDay = key
            }
            if cal.component(.year, from: d) == year { s.thisYear += count }
            if d >= monthStart && d <= today { s.thisMonth += count }
            if d >= weekStart && d <= today { s.thisWeek += count }
            if d >= yearAgo { weekdayTotals[cal.component(.weekday, from: d), default: 0] += count }
        }
        s.mostActiveWeekday = weekdayTotals.max { $0.value < $1.value }?.key
        return s
    }
}
