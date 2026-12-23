import AppKit
import Foundation

@MainActor
final class Store: ObservableObject {
    @Published private(set) var login: String?
    @Published private(set) var days: [String: ContributionDay] = [:]
    @Published private(set) var stats = StreakStats()
    @Published private(set) var isLoading = false
    @Published private(set) var lastError: Error?
    @Published private(set) var lastUpdated: Date?
    /// Day under the mouse in the grid.
    @Published var hoveredDay: Date?

    /// Tracked user; empty means the account signed in with gh (viewer).
    @Published private(set) var username: String
    /// Text field in the details window.
    @Published var usernameDraft = ""
    @Published private(set) var usernameErrorValue: Error?
    /// Login of the gh account (for the placeholder text).
    @Published private(set) var viewerLogin: String?

    @Published var language: AppLanguage {
        didSet {
            defaults.set(language.rawValue, forKey: Keys.language)
            Day.configure(locale: language.locale)
        }
    }
    /// 0 = off, otherwise the reminder hour (local time).
    @Published var reminderHour: Int {
        didSet { defaults.set(reminderHour, forKey: Keys.reminderHour) }
    }
    @Published var alwaysOnTop: Bool {
        didSet { defaults.set(alwaysOnTop, forKey: Keys.alwaysOnTop) }
    }
    @Published var launchAtLogin: Bool {
        didSet { LoginItem.set(launchAtLogin) }
    }

    /// Strings in the selected language.
    var s: Strings { language.strings }
    var hasData: Bool { !days.isEmpty }
    var errorMessage: String? { lastError.map(s.describe) }
    var usernameError: String? { usernameErrorValue.map(s.describe) }
    var usernameDraftChanged: Bool { Self.normalize(usernameDraft) != username }
    var lastUpdatedText: String? { lastUpdated.map(Day.updatedLabel) }

    private enum Keys {
        static let language = "language"
        static let reminderHour = "reminderHour"
        static let alwaysOnTop = "alwaysOnTop"
        static let lastReminderDay = "lastReminderDay"
        static let username = "username"
        static let viewerLogin = "viewerLogin"
    }

    private let defaults = UserDefaults.standard
    private let client = GitHubClient()
    private var fetchedYears: Set<Int> = []
    private var lastRefreshAttempt = Date.distantPast
    private var timer: Timer?
    private var reminderInFlight = false
    private static let refreshInterval: TimeInterval = 15 * 60

    init() {
        defaults.register(defaults: [Keys.reminderHour: 20, Keys.alwaysOnTop: false,
                                     Keys.language: AppLanguage.en.rawValue])
        language = AppLanguage(rawValue: defaults.string(forKey: Keys.language) ?? "") ?? .en
        reminderHour = defaults.integer(forKey: Keys.reminderHour)
        alwaysOnTop = defaults.bool(forKey: Keys.alwaysOnTop)
        username = defaults.string(forKey: Keys.username) ?? ""
        viewerLogin = defaults.string(forKey: Keys.viewerLogin)
        launchAtLogin = LoginItem.isEnabled
        Day.configure(locale: language.locale)
        loadCache()
        recompute()
    }

    func start() {
        Task { await refresh() }
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    private func tick() {
        recompute() // keep the streak right across midnight
        if Date().timeIntervalSince(lastRefreshAttempt) >= Self.refreshInterval {
            Task { await refresh() }
        }
        Task { await checkReminder() }
    }

    @discardableResult
    func refresh() async -> Bool {
        while isLoading { try? await Task.sleep(for: .milliseconds(100)) }
        isLoading = true
        lastRefreshAttempt = Date()
        defer { isLoading = false }
        do {
            let user = username.isEmpty ? nil : username
            let result = try await client.fetch(user: user, cachedLogin: login, cachedYears: fetchedYears)
            if result.replaceAll {
                days = [:]
                fetchedYears = []
            }
            login = result.login
            if user == nil {
                viewerLogin = result.login
                defaults.set(result.login, forKey: Keys.viewerLogin)
            }
            days.merge(result.days) { _, new in new }
            fetchedYears.formUnion(result.years)
            lastError = nil
            lastUpdated = Date()
            recompute()
            saveCache()
            return true
        } catch {
            lastError = error
            return false
        }
    }

    private func recompute() {
        let new = StreakStats.compute(counts: days.mapValues(\.count))
        if new != stats { stats = new }
    }

    /// Total contributions in the last `weeks` weeks of the grid (including this week).
    func total(lastWeeks weeks: Int) -> Int {
        var d = Day.add(-(weeks - 1) * 7, to: Day.startOfWeek(Day.today))
        var sum = 0
        while d <= Day.today {
            sum += days[Day.key(d)]?.count ?? 0
            d = Day.add(1, to: d)
        }
        return sum
    }

    func openProfile() {
        let path = login.map { "https://github.com/\($0)" } ?? "https://github.com"
        NSWorkspace.shared.open(URL(string: path)!)
    }

    // MARK: - Username

    private static func normalize(_ s: String) -> String {
        var t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.hasPrefix("@") { t.removeFirst() }
        if let r = t.range(of: "github.com/") { t = String(t[r.upperBound...]) }
        return t.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    /// Reset the text field to the current value when the details window opens.
    func prepareDetails() {
        usernameDraft = username
        usernameErrorValue = nil
    }

    /// Tries the new user; if it isn't found or the request fails, keeps the previous one.
    func applyUsername() async {
        let new = Self.normalize(usernameDraft)
        usernameDraft = new
        guard new != username else { return }
        let old = username
        username = new
        usernameErrorValue = nil
        if await refresh() {
            defaults.set(new, forKey: Keys.username)
            defaults.removeObject(forKey: Keys.lastReminderDay)
        } else {
            usernameErrorValue = lastError
            username = old
            lastError = nil
        }
    }

    // MARK: - Reminder

    private func checkReminder() async {
        guard reminderHour > 0, !reminderInFlight else { return }
        let now = Date()
        guard Day.calendar.component(.hour, from: now) >= reminderHour else { return }
        let todayKey = Day.key(now)
        guard defaults.string(forKey: Keys.lastReminderDay) != todayKey else { return }

        reminderInFlight = true
        defer { reminderInFlight = false }

        // Get fresh data first; don't warn based on stale data.
        if now.timeIntervalSince(lastRefreshAttempt) > 5 * 60 { await refresh() }
        guard let updated = lastUpdated, now.timeIntervalSince(updated) < 30 * 60 else { return }

        defaults.set(todayKey, forKey: Keys.lastReminderDay)
        guard stats.todayCount == 0 else { return }

        let who = username.isEmpty ? "" : "@\(login ?? username): "
        if stats.current > 0 {
            Notifier.send(title: s.notifAtRiskTitle(who, stats.current), body: s.notifAtRiskBody)
        } else {
            Notifier.send(title: s.notifNoneTitle(who), body: s.notifNoneBody)
        }
    }

    // MARK: - Cache

    private struct CacheFile: Codable {
        let login: String?
        let years: [Int]
        let days: [String: ContributionDay]
        let updated: Date?
    }

    private var cacheURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("GitStreak", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("cache.json")
    }

    private func loadCache() {
        guard let data = try? Data(contentsOf: cacheURL),
              let cache = try? JSONDecoder().decode(CacheFile.self, from: data) else { return }
        login = cache.login
        fetchedYears = Set(cache.years)
        days = cache.days
        lastUpdated = cache.updated
    }

    private func saveCache() {
        let cache = CacheFile(login: login, years: fetchedYears.sorted(), days: days, updated: lastUpdated)
        if let data = try? JSONEncoder().encode(cache) {
            try? data.write(to: cacheURL, options: .atomic)
        }
    }
}
