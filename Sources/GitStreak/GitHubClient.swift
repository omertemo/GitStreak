import Foundation

enum GitHubError: LocalizedError {
    case noToken
    case http(Int)
    case graphQL(String)
    case decoding
    case invalidUsername
    case userNotFound(String)

    var errorDescription: String? {
        switch self {
        case .noToken: return "GitHub oturumu bulunamadı. Terminalde `gh auth login` çalıştır."
        case .http(401): return "GitHub token'ı geçersiz. `gh auth login` ile yeniden giriş yap."
        case .http(let code): return "GitHub isteği başarısız (HTTP \(code))."
        case .graphQL(let msg): return "GitHub hatası: \(msg)"
        case .decoding: return "GitHub yanıtı okunamadı."
        case .invalidUsername: return "Geçersiz kullanıcı adı. Yalnızca harf, rakam ve tire kullanılabilir."
        case .userNotFound(let u): return "GitHub'da \"\(u)\" adında bir kullanıcı bulunamadı."
        }
    }
}

struct FetchResult {
    let login: String
    let years: Set<Int>
    let days: [String: ContributionDay]
    /// Hesap değiştiyse önbellek tamamen yenilenmeli.
    let replaceAll: Bool
}

actor GitHubClient {
    private var token: String?

    /// Token sırası: GITHUB_TOKEN ortam değişkeni → ~/.config/gitstreak/token → `gh auth token`.
    private func resolveToken() throws -> String {
        if let token { return token }
        if let env = ProcessInfo.processInfo.environment["GITHUB_TOKEN"], !env.isEmpty {
            token = env
            return env
        }
        let file = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/gitstreak/token")
        if let s = try? String(contentsOf: file, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty {
            token = s
            return s
        }
        for path in ["/opt/homebrew/bin/gh", "/usr/local/bin/gh", "/usr/bin/gh"]
        where FileManager.default.isExecutableFile(atPath: path) {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: path)
            p.arguments = ["auth", "token", "--hostname", "github.com"]
            let out = Pipe()
            p.standardOutput = out
            p.standardError = Pipe()
            try p.run()
            let data = out.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            if p.terminationStatus == 0,
               let s = String(data: data, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty {
                token = s
                return s
            }
        }
        throw GitHubError.noToken
    }

    private func graphQL(_ query: String) async throws -> [String: Any] {
        let t = try resolveToken()
        var req = URLRequest(url: URL(string: "https://api.github.com/graphql")!)
        req.httpMethod = "POST"
        req.timeoutInterval = 30
        req.setValue("bearer \(t)", forHTTPHeaderField: "Authorization")
        req.setValue("GitStreak", forHTTPHeaderField: "User-Agent")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: ["query": query])

        let (data, resp) = try await URLSession.shared.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            if status == 401 { token = nil }
            throw GitHubError.http(status)
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw GitHubError.decoding
        }
        if let errors = json["errors"] as? [[String: Any]],
           let msg = errors.first?["message"] as? String {
            throw GitHubError.graphQL(msg)
        }
        guard let d = json["data"] as? [String: Any] else { throw GitHubError.decoding }
        return d
    }

    /// Katkı takvimini çeker. Önbellekte olan eski yıllar tekrar istenmez;
    /// içinde bulunulan yıl ve bir önceki yıl her seferinde yenilenir.
    /// `user` nil ise token sahibinin (viewer) takvimi çekilir.
    func fetch(user: String?, cachedLogin: String?, cachedYears: Set<Int>) async throws -> FetchResult {
        let rootKey: String
        let root: String
        if let user {
            guard user.range(of: "^[A-Za-z0-9](?:[A-Za-z0-9-]{0,38})$", options: .regularExpression) != nil
            else { throw GitHubError.invalidUsername }
            rootKey = "user"
            root = "user(login: \"\(user)\")"
        } else {
            rootKey = "viewer"
            root = "viewer"
        }

        let meta: [String: Any]
        do {
            meta = try await graphQL(
                "query { \(root) { login contributionsCollection { contributionYears } } }")
        } catch GitHubError.graphQL(let msg) where user != nil && msg.contains("Could not resolve to a User") {
            throw GitHubError.userNotFound(user!)
        }
        guard let viewer = meta[rootKey] as? [String: Any],
              let login = viewer["login"] as? String,
              let cc = viewer["contributionsCollection"] as? [String: Any],
              let years = cc["contributionYears"] as? [Int]
        else { throw GitHubError.decoding }

        let now = Date()
        let currentYear = Day.calendar.component(.year, from: now)
        let replaceAll = login != cachedLogin
        var needed = Set(years).union([currentYear])
        if !replaceAll {
            needed = needed.filter { !cachedYears.contains($0) || $0 >= currentYear - 1 }
        }

        let iso = ISO8601DateFormatter()
        let fields = needed.sorted().map { y -> String in
            let to = y == currentYear ? iso.string(from: now) : "\(y)-12-31T23:59:59Z"
            return """
            y\(y): contributionsCollection(from: "\(y)-01-01T00:00:00Z", to: "\(to)") {
              contributionCalendar { weeks { contributionDays { date contributionCount contributionLevel } } }
            }
            """
        }.joined(separator: "\n")

        let data = try await graphQL("query { \(root) { \(fields) } }")
        guard let v = data[rootKey] as? [String: Any] else { throw GitHubError.decoding }

        let levelMap = ["NONE": 0, "FIRST_QUARTILE": 1, "SECOND_QUARTILE": 2,
                        "THIRD_QUARTILE": 3, "FOURTH_QUARTILE": 4]
        var days: [String: ContributionDay] = [:]
        for y in needed {
            guard let coll = v["y\(y)"] as? [String: Any],
                  let calendar = coll["contributionCalendar"] as? [String: Any],
                  let weeks = calendar["weeks"] as? [[String: Any]]
            else { throw GitHubError.decoding }
            for week in weeks {
                for day in week["contributionDays"] as? [[String: Any]] ?? [] {
                    guard let date = day["date"] as? String,
                          let count = day["contributionCount"] as? Int else { continue }
                    let level = levelMap[day["contributionLevel"] as? String ?? ""] ?? 0
                    days[date] = ContributionDay(count: count, level: count > 0 ? max(level, 1) : 0)
                }
            }
        }
        return FetchResult(login: login, years: needed, days: days, replaceAll: replaceAll)
    }
}
