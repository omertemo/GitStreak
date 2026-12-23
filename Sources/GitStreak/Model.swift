import Foundation

/// Tarih yardımcıları: tüm hesaplar yerel saat diliminde, hafta Pazartesi başlar.
enum Day {
    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "tr_TR")
        c.timeZone = .current
        c.firstWeekday = 2
        return c
    }()

    private static let keyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = calendar
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let labelFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = calendar
        f.locale = Locale(identifier: "tr_TR")
        f.dateFormat = "EEE d MMM"
        return f
    }()

    static func key(_ date: Date) -> String { keyFormatter.string(from: date) }
    static func date(_ key: String) -> Date? { keyFormatter.date(from: key) }
    static func label(_ date: Date) -> String { labelFormatter.string(from: date) }
    static func add(_ days: Int, to date: Date) -> Date {
        calendar.date(byAdding: .day, value: days, to: date)!
    }
    static func startOfWeek(_ date: Date) -> Date {
        calendar.dateInterval(of: .weekOfYear, for: date)!.start
    }
    static func weekdayName(_ weekday: Int) -> String {
        calendar.weekdaySymbols[weekday - 1]
    }
    static var today: Date { calendar.startOfDay(for: Date()) }
}

struct ContributionDay: Codable, Hashable {
    let count: Int
    /// GitHub'ın contributionLevel değeri: 0 (yok) … 4 (en yoğun çeyrek)
    let level: Int
}

struct StreakStats: Equatable {
    var current = 0
    var longest = 0
    var todayCount = 0
    /// Bugün henüz katkı yok ama dünden devam eden seri hâlâ kurtarılabilir.
    var todayPending = false
    var thisYear = 0
    var thisMonth = 0
    var thisWeek = 0
    /// Önbellekteki tüm yılların toplamı.
    var total = 0
    var bestDay: String?
    var bestDayCount = 0
    /// Son 365 günde en çok katkı yapılan haftanın günü (Calendar weekday, 1 = Pazar).
    var mostActiveWeekday: Int?

    static func compute(counts: [String: Int], now: Date = Date()) -> StreakStats {
        var s = StreakStats()
        let cal = Day.calendar
        let today = cal.startOfDay(for: now)

        // Mevcut seri: bugün katkı yoksa gün henüz bitmediği için dünden saymaya başla.
        s.todayCount = counts[Day.key(today)] ?? 0
        var cursor = s.todayCount > 0 ? today : Day.add(-1, to: today)
        while (counts[Day.key(cursor)] ?? 0) > 0 {
            s.current += 1
            cursor = Day.add(-1, to: cursor)
        }
        s.todayPending = s.todayCount == 0 && s.current > 0

        // En uzun seri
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
