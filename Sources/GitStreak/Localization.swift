import Foundation

/// Languages the user can pick in the details window. English is the default.
enum AppLanguage: String, CaseIterable, Identifiable {
    case en, tr, de, es, zh

    var id: String { rawValue }

    /// Shown in the language picker in the language's own script.
    var nativeName: String {
        switch self {
        case .en: return "English"
        case .tr: return "Türkçe"
        case .de: return "Deutsch"
        case .es: return "Español"
        case .zh: return "简体中文"
        }
    }

    /// Used for dates, weekday names and number formatting.
    var locale: Locale {
        switch self {
        case .en: return Locale(identifier: "en_US")
        case .tr: return Locale(identifier: "tr_TR")
        case .de: return Locale(identifier: "de_DE")
        case .es: return Locale(identifier: "es_ES")
        case .zh: return Locale(identifier: "zh_Hans_CN")
        }
    }

    var strings: Strings {
        switch self {
        case .en: return .en
        case .tr: return .tr
        case .de: return .de
        case .es: return .es
        case .zh: return .zh
        }
    }
}

/// Every user-facing string. Add new strings to all languages.
struct Strings {
    // Widget
    let dayStreak: String
    let todayCount: (Int) -> String
    let keepStreak: String
    let noneToday: String
    let connectionError: String
    let loading: String
    let contributions: (Int) -> String
    let days: (Int) -> String
    let refresh: String
    let refreshHelp: (String) -> String

    // Context menu
    let details: String
    let openProfile: String
    let alwaysOnTop: String
    let streakReminder: String
    let off: String
    let launchAtLogin: String
    let quit: String

    // Details window
    let streakTitle: (Int) -> String
    let waitingForData: String
    let statusToday: (Int) -> String
    let statusPending: String
    let statusNone: String
    let statusLoading: String
    let githubUsername: String
    let signedInAccount: (String?) -> String
    let apply: String
    let usernameHint: String
    let statistics: String
    let currentStreak: String
    let longestStreak: String
    let mostActiveDay: String
    let thisWeek: String
    let thisMonth: String
    let thisYear: String
    let lastWeeks: (Int) -> String
    let allTime: String
    let bestDay: String
    let settings: String
    let language: String
    let alwaysOnTopLong: String
    let launchAtLoginLong: String
    let lastUpdated: (String) -> String

    // Errors
    let errNoToken: String
    let errInvalidToken: String
    let errHTTP: (Int) -> String
    let errGitHub: (String) -> String
    let errDecoding: String
    let errInvalidUsername: String
    let errUserNotFound: (String) -> String

    // Notifications (`who` is "" or "@user: ")
    let notifAtRiskTitle: (_ who: String, _ days: Int) -> String
    let notifAtRiskBody: String
    let notifNoneTitle: (_ who: String) -> String
    let notifNoneBody: String

    // Hidden main menu (keyboard shortcuts)
    let menuEdit: String
    let undo: String
    let redo: String
    let cut: String
    let copy: String
    let paste: String
    let selectAll: String
    let menuWindow: String
    let close: String

    func describe(_ error: Error) -> String {
        guard let e = error as? GitHubError else { return error.localizedDescription }
        switch e {
        case .noToken: return errNoToken
        case .http(401): return errInvalidToken
        case .http(let code): return errHTTP(code)
        case .graphQL(let msg): return errGitHub(msg)
        case .decoding: return errDecoding
        case .invalidUsername: return errInvalidUsername
        case .userNotFound(let user): return errUserNotFound(user)
        }
    }
}

// MARK: - English

extension Strings {
    static let en: Strings = {
        let contributions = { (n: Int) in n == 1 ? "1 contribution" : "\(n) contributions" }
        return Strings(
            dayStreak: "day streak",
            todayCount: { "\($0) today" },
            keepStreak: "Keep it alive!",
            noneToday: "None yet today",
            connectionError: "Connection error",
            loading: "Loading…",
            contributions: contributions,
            days: { $0 == 1 ? "1 day" : "\($0) days" },
            refresh: "Refresh",
            refreshHelp: { "Refresh · last updated \($0)" },
            details: "Details…",
            openProfile: "Open GitHub Profile",
            alwaysOnTop: "Always on Top",
            streakReminder: "Streak Reminder",
            off: "Off",
            launchAtLogin: "Launch at Login",
            quit: "Quit GitStreak",
            streakTitle: { "\($0)-day streak" },
            waitingForData: "Waiting for data",
            statusToday: { "\(contributions($0)) today" },
            statusPending: "No contributions yet today. Make one before midnight to keep your streak.",
            statusNone: "No contributions yet today",
            statusLoading: "Loading contributions…",
            githubUsername: "GitHub username",
            signedInAccount: { $0.map { "Signed-in account (@\($0))" } ?? "Signed-in account" },
            apply: "Apply",
            usernameHint: "Leave empty to track the account signed in with gh. For other users, only contributions shown on their profile are counted.",
            statistics: "Statistics",
            currentStreak: "Current streak",
            longestStreak: "Longest streak",
            mostActiveDay: "Most active day",
            thisWeek: "This week",
            thisMonth: "This month",
            thisYear: "This year",
            lastWeeks: { "Last \($0) weeks" },
            allTime: "All time",
            bestDay: "Best day",
            settings: "Settings",
            language: "Language",
            alwaysOnTopLong: "Keep widget above other windows",
            launchAtLoginLong: "Launch at login",
            lastUpdated: { "Last updated: \($0)" },
            errNoToken: "No GitHub session found. Run `gh auth login` in Terminal.",
            errInvalidToken: "GitHub token is invalid. Sign in again with `gh auth login`.",
            errHTTP: { "GitHub request failed (HTTP \($0))." },
            errGitHub: { "GitHub error: \($0)" },
            errDecoding: "Couldn't read the GitHub response.",
            errInvalidUsername: "Invalid username. Only letters, numbers and hyphens are allowed.",
            errUserNotFound: { "No GitHub user named “\($0)” was found." },
            notifAtRiskTitle: { who, n in "🔥 \(who)\(n)-day streak at risk" },
            notifAtRiskBody: "No GitHub contributions yet today. Push a commit before the day ends!",
            notifNoneTitle: { "\($0)No contributions yet today" },
            notifNoneBody: "Make a contribution today to start a new streak.",
            menuEdit: "Edit", undo: "Undo", redo: "Redo", cut: "Cut", copy: "Copy",
            paste: "Paste", selectAll: "Select All", menuWindow: "Window", close: "Close")
    }()
}

// MARK: - Türkçe

extension Strings {
    static let tr = Strings(
        dayStreak: "günlük seri",
        todayCount: { "Bugün \($0) katkı" },
        keepStreak: "Seriyi koru!",
        noneToday: "Bugün henüz yok",
        connectionError: "Bağlantı hatası",
        loading: "Yükleniyor…",
        contributions: { "\($0) katkı" },
        days: { "\($0) gün" },
        refresh: "Yenile",
        refreshHelp: { "Yenile · son güncelleme \($0)" },
        details: "Ayrıntılar…",
        openProfile: "GitHub profilini aç",
        alwaysOnTop: "Her zaman üstte",
        streakReminder: "Seri hatırlatması",
        off: "Kapalı",
        launchAtLogin: "Girişte başlat",
        quit: "GitStreak'ten çık",
        streakTitle: { "\($0) günlük seri" },
        waitingForData: "Veri bekleniyor",
        statusToday: { "Bugün \($0) katkı yapıldı" },
        statusPending: "Bugün henüz katkı yok: seriyi korumak için gün bitmeden bir katkı yap.",
        statusNone: "Bugün henüz katkı yok",
        statusLoading: "Katkılar yükleniyor…",
        githubUsername: "GitHub kullanıcı adı",
        signedInAccount: { $0.map { "Oturum açık hesap (@\($0))" } ?? "Oturum açık hesap" },
        apply: "Uygula",
        usernameHint: "Boş bırakırsan gh oturumundaki hesap izlenir. Başka bir kullanıcıda yalnızca profilinde görünen katkılar sayılır.",
        statistics: "İstatistikler",
        currentStreak: "Mevcut seri",
        longestStreak: "En uzun seri",
        mostActiveDay: "En aktif gün",
        thisWeek: "Bu hafta",
        thisMonth: "Bu ay",
        thisYear: "Bu yıl",
        lastWeeks: { "Son \($0) hafta" },
        allTime: "Tüm zamanlar",
        bestDay: "En iyi gün",
        settings: "Ayarlar",
        language: "Dil",
        alwaysOnTopLong: "Her zaman üstte göster",
        launchAtLoginLong: "Girişte otomatik başlat",
        lastUpdated: { "Son güncelleme: \($0)" },
        errNoToken: "GitHub oturumu bulunamadı. Terminalde `gh auth login` çalıştır.",
        errInvalidToken: "GitHub token'ı geçersiz. `gh auth login` ile yeniden giriş yap.",
        errHTTP: { "GitHub isteği başarısız (HTTP \($0))." },
        errGitHub: { "GitHub hatası: \($0)" },
        errDecoding: "GitHub yanıtı okunamadı.",
        errInvalidUsername: "Geçersiz kullanıcı adı. Yalnızca harf, rakam ve tire kullanılabilir.",
        errUserNotFound: { "GitHub'da \"\($0)\" adında bir kullanıcı bulunamadı." },
        notifAtRiskTitle: { who, n in "🔥 \(who)\(n) günlük seri tehlikede" },
        notifAtRiskBody: "Bugün henüz GitHub'a katkı yok. Gün bitmeden bir commit at!",
        notifNoneTitle: { "\($0)Bugün henüz katkı yok" },
        notifNoneBody: "Yeni bir seri başlatmak için bugün bir katkı yap.",
        menuEdit: "Düzen", undo: "Geri al", redo: "Yinele", cut: "Kes", copy: "Kopyala",
        paste: "Yapıştır", selectAll: "Tümünü seç", menuWindow: "Pencere", close: "Kapat")
}

// MARK: - Deutsch

extension Strings {
    static let de: Strings = {
        let contributions = { (n: Int) in n == 1 ? "1 Beitrag" : "\(n) Beiträge" }
        let days = { (n: Int) in n == 1 ? "1 Tag" : "\(n) Tage" }
        return Strings(
            dayStreak: "Tage in Folge",
            todayCount: { "Heute \($0)" },
            keepStreak: "Serie retten!",
            noneToday: "Heute noch nichts",
            connectionError: "Verbindungsfehler",
            loading: "Lädt…",
            contributions: contributions,
            days: days,
            refresh: "Aktualisieren",
            refreshHelp: { "Aktualisieren · zuletzt \($0)" },
            details: "Details…",
            openProfile: "GitHub-Profil öffnen",
            alwaysOnTop: "Immer im Vordergrund",
            streakReminder: "Serien-Erinnerung",
            off: "Aus",
            launchAtLogin: "Bei Anmeldung starten",
            quit: "GitStreak beenden",
            streakTitle: { "\(days($0)) in Folge" },
            waitingForData: "Warte auf Daten",
            statusToday: { "Heute \(contributions($0))" },
            statusPending: "Heute noch kein Beitrag. Leiste vor Mitternacht einen, um deine Serie zu halten.",
            statusNone: "Heute noch kein Beitrag",
            statusLoading: "Beiträge werden geladen…",
            githubUsername: "GitHub-Benutzername",
            signedInAccount: { $0.map { "Angemeldetes Konto (@\($0))" } ?? "Angemeldetes Konto" },
            apply: "Übernehmen",
            usernameHint: "Leer lassen, um das mit gh angemeldete Konto zu verfolgen. Bei anderen Nutzern zählen nur Beiträge, die in ihrem Profil sichtbar sind.",
            statistics: "Statistiken",
            currentStreak: "Aktuelle Serie",
            longestStreak: "Längste Serie",
            mostActiveDay: "Aktivster Tag",
            thisWeek: "Diese Woche",
            thisMonth: "Dieser Monat",
            thisYear: "Dieses Jahr",
            lastWeeks: { "Letzte \($0) Wochen" },
            allTime: "Insgesamt",
            bestDay: "Bester Tag",
            settings: "Einstellungen",
            language: "Sprache",
            alwaysOnTopLong: "Immer im Vordergrund anzeigen",
            launchAtLoginLong: "Bei Anmeldung automatisch starten",
            lastUpdated: { "Zuletzt aktualisiert: \($0)" },
            errNoToken: "Keine GitHub-Sitzung gefunden. Führe `gh auth login` im Terminal aus.",
            errInvalidToken: "Das GitHub-Token ist ungültig. Melde dich mit `gh auth login` erneut an.",
            errHTTP: { "GitHub-Anfrage fehlgeschlagen (HTTP \($0))." },
            errGitHub: { "GitHub-Fehler: \($0)" },
            errDecoding: "Die GitHub-Antwort konnte nicht gelesen werden.",
            errInvalidUsername: "Ungültiger Benutzername. Erlaubt sind nur Buchstaben, Ziffern und Bindestriche.",
            errUserNotFound: { "Kein GitHub-Nutzer namens „\($0)“ gefunden." },
            notifAtRiskTitle: { who, n in "🔥 \(who)Serie von \(days(n)) in Gefahr" },
            notifAtRiskBody: "Heute noch kein GitHub-Beitrag. Committe etwas, bevor der Tag endet!",
            notifNoneTitle: { "\($0)Heute noch kein Beitrag" },
            notifNoneBody: "Leiste heute einen Beitrag, um eine neue Serie zu starten.",
            menuEdit: "Bearbeiten", undo: "Widerrufen", redo: "Wiederholen", cut: "Ausschneiden",
            copy: "Kopieren", paste: "Einsetzen", selectAll: "Alles auswählen",
            menuWindow: "Fenster", close: "Schließen")
    }()
}

// MARK: - Español

extension Strings {
    static let es: Strings = {
        let contributions = { (n: Int) in n == 1 ? "1 contribución" : "\(n) contribuciones" }
        let days = { (n: Int) in n == 1 ? "1 día" : "\(n) días" }
        return Strings(
            dayStreak: "días seguidos",
            todayCount: { "\($0) hoy" },
            keepStreak: "¡Salva tu racha!",
            noneToday: "Nada hoy aún",
            connectionError: "Error de conexión",
            loading: "Cargando…",
            contributions: contributions,
            days: days,
            refresh: "Actualizar",
            refreshHelp: { "Actualizar · última actualización \($0)" },
            details: "Detalles…",
            openProfile: "Abrir perfil de GitHub",
            alwaysOnTop: "Siempre visible",
            streakReminder: "Recordatorio de racha",
            off: "Desactivado",
            launchAtLogin: "Abrir al iniciar sesión",
            quit: "Salir de GitStreak",
            streakTitle: { "Racha de \(days($0))" },
            waitingForData: "Esperando datos",
            statusToday: { "\(contributions($0)) hoy" },
            statusPending: "Aún no hay contribuciones hoy. Haz una antes de medianoche para mantener tu racha.",
            statusNone: "Aún no hay contribuciones hoy",
            statusLoading: "Cargando contribuciones…",
            githubUsername: "Usuario de GitHub",
            signedInAccount: { $0.map { "Cuenta con sesión iniciada (@\($0))" } ?? "Cuenta con sesión iniciada" },
            apply: "Aplicar",
            usernameHint: "Déjalo vacío para seguir la cuenta con sesión iniciada en gh. Para otros usuarios solo se cuentan las contribuciones visibles en su perfil.",
            statistics: "Estadísticas",
            currentStreak: "Racha actual",
            longestStreak: "Racha más larga",
            mostActiveDay: "Día más activo",
            thisWeek: "Esta semana",
            thisMonth: "Este mes",
            thisYear: "Este año",
            lastWeeks: { "Últimas \($0) semanas" },
            allTime: "Total histórico",
            bestDay: "Mejor día",
            settings: "Ajustes",
            language: "Idioma",
            alwaysOnTopLong: "Mostrar siempre por encima",
            launchAtLoginLong: "Abrir automáticamente al iniciar sesión",
            lastUpdated: { "Última actualización: \($0)" },
            errNoToken: "No se encontró una sesión de GitHub. Ejecuta `gh auth login` en la Terminal.",
            errInvalidToken: "El token de GitHub no es válido. Vuelve a iniciar sesión con `gh auth login`.",
            errHTTP: { "La solicitud a GitHub falló (HTTP \($0))." },
            errGitHub: { "Error de GitHub: \($0)" },
            errDecoding: "No se pudo leer la respuesta de GitHub.",
            errInvalidUsername: "Nombre de usuario no válido. Solo se permiten letras, números y guiones.",
            errUserNotFound: { "No se encontró ningún usuario de GitHub llamado «\($0)»." },
            notifAtRiskTitle: { who, n in "🔥 \(who)Tu racha de \(days(n)) está en peligro" },
            notifAtRiskBody: "Aún no hay contribuciones en GitHub hoy. ¡Haz un commit antes de que acabe el día!",
            notifNoneTitle: { "\($0)Aún no hay contribuciones hoy" },
            notifNoneBody: "Haz una contribución hoy para empezar una nueva racha.",
            menuEdit: "Edición", undo: "Deshacer", redo: "Rehacer", cut: "Cortar", copy: "Copiar",
            paste: "Pegar", selectAll: "Seleccionar todo", menuWindow: "Ventana", close: "Cerrar")
    }()
}

// MARK: - 简体中文

extension Strings {
    static let zh = Strings(
        dayStreak: "天连续",
        todayCount: { "今日 \($0)" },
        keepStreak: "保持连续！",
        noneToday: "今天还没有",
        connectionError: "连接错误",
        loading: "加载中…",
        contributions: { "\($0) 次贡献" },
        days: { "\($0) 天" },
        refresh: "刷新",
        refreshHelp: { "刷新 · 上次更新 \($0)" },
        details: "详情…",
        openProfile: "打开 GitHub 主页",
        alwaysOnTop: "始终置顶",
        streakReminder: "连续提醒",
        off: "关闭",
        launchAtLogin: "登录时启动",
        quit: "退出 GitStreak",
        streakTitle: { "连续 \($0) 天" },
        waitingForData: "等待数据",
        statusToday: { "今天已有 \($0) 次贡献" },
        statusPending: "今天还没有贡献。请在午夜前完成一次贡献以保持连续。",
        statusNone: "今天还没有贡献",
        statusLoading: "正在加载贡献…",
        githubUsername: "GitHub 用户名",
        signedInAccount: { $0.map { "已登录账号 (@\($0))" } ?? "已登录账号" },
        apply: "应用",
        usernameHint: "留空则跟踪 gh 中已登录的账号。对于其他用户，只统计其主页上可见的贡献。",
        statistics: "统计",
        currentStreak: "当前连续",
        longestStreak: "最长连续",
        mostActiveDay: "最活跃的一天",
        thisWeek: "本周",
        thisMonth: "本月",
        thisYear: "今年",
        lastWeeks: { "最近 \($0) 周" },
        allTime: "全部",
        bestDay: "最佳一天",
        settings: "设置",
        language: "语言",
        alwaysOnTopLong: "始终显示在最前面",
        launchAtLoginLong: "登录时自动启动",
        lastUpdated: { "上次更新：\($0)" },
        errNoToken: "未找到 GitHub 登录会话。请在终端运行 `gh auth login`。",
        errInvalidToken: "GitHub 令牌无效。请使用 `gh auth login` 重新登录。",
        errHTTP: { "GitHub 请求失败 (HTTP \($0))。" },
        errGitHub: { "GitHub 错误：\($0)" },
        errDecoding: "无法读取 GitHub 响应。",
        errInvalidUsername: "用户名无效。只能包含字母、数字和连字符。",
        errUserNotFound: { "未找到名为“\($0)”的 GitHub 用户。" },
        notifAtRiskTitle: { who, n in "🔥 \(who)连续 \(n) 天即将中断" },
        notifAtRiskBody: "今天还没有 GitHub 贡献。在今天结束前提交一次吧！",
        notifNoneTitle: { "\($0)今天还没有贡献" },
        notifNoneBody: "今天做一次贡献，开始新的连续记录。",
        menuEdit: "编辑", undo: "撤销", redo: "重做", cut: "剪切", copy: "拷贝",
        paste: "粘贴", selectAll: "全选", menuWindow: "窗口", close: "关闭")
}
