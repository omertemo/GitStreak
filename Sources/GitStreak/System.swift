import AppKit
import ServiceManagement
import UserNotifications

/// System services (notifications, login items) need the app to run as a .app bundle.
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
            // Unbundled dev run: fall back to an AppleScript notification.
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
        guard AppBundle.isBundled else { return "unbundled (only works from inside the .app)" }
        switch SMAppService.mainApp.status {
        case .enabled: return "enabled"
        case .notRegistered: return "disabled"
        case .requiresApproval: return "requires approval (System Settings > General > Login Items)"
        case .notFound: return "not found"
        @unknown default: return "unknown"
        }
    }

    static func set(_ enabled: Bool) {
        guard AppBundle.isBundled else { return }
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("GitStreak: couldn't update login item: \(error)")
        }
    }
}
