import AppKit
import ServiceManagement
import UserNotifications

/// Uygulama .app paketi olarak çalışıyorsa (bundle id varsa) sistem servisleri kullanılabilir.
enum AppBundle {
    static var isBundled: Bool { Bundle.main.bundleIdentifier != nil }
}

enum Notifier {
    static func requestAuthorization() {
        guard AppBundle.isBundled else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func send(title: String, body: String) {
        guard AppBundle.isBundled else {
            // Paketlenmemiş geliştirme çalıştırmasında AppleScript bildirimi.
            let esc = { (s: String) in s.replacingOccurrences(of: "\"", with: "\\\"") }
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            p.arguments = ["-e", "display notification \"\(esc(body))\" with title \"\(esc(title))\""]
            try? p.run()
            return
        }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(identifier: "streak-reminder", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}

enum LoginItem {
    static var isEnabled: Bool {
        AppBundle.isBundled && SMAppService.mainApp.status == .enabled
    }

    static var statusDescription: String {
        guard AppBundle.isBundled else { return "paketlenmemiş (yalnızca .app içinden çalışır)" }
        switch SMAppService.mainApp.status {
        case .enabled: return "açık"
        case .notRegistered: return "kapalı"
        case .requiresApproval: return "onay bekliyor (Sistem Ayarları > Genel > Giriş Öğeleri)"
        case .notFound: return "bulunamadı"
        @unknown default: return "bilinmiyor"
        }
    }

    static func set(_ enabled: Bool) {
        guard AppBundle.isBundled else { return }
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("GitStreak: giriş öğesi ayarlanamadı: \(error)")
        }
    }
}
