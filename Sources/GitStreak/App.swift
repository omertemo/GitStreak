import AppKit
import Combine
import SwiftUI
import UserNotifications

/// Kenarlıksız, uygulamayı öne getirmeyen masaüstü paneli.
final class DesktopPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Widget'ın sürüklenmesi ve tıklanması. SwiftUI tıklama ile sürüklemeyi ayırt eder:
/// 3 pt'den az hareket = tıklama (ayrıntılar), fazlası = paneli taşıma.
@MainActor
final class PanelController: ObservableObject {
    static let frameName = "GitStreakPanel"
    weak var panel: NSPanel?
    var onShowDetails: () -> Void = {}

    private var dragStartMouse: NSPoint?
    private var dragStartOrigin = NSPoint.zero

    func dragChanged() {
        guard let panel else { return }
        let mouse = NSEvent.mouseLocation
        guard let start = dragStartMouse else {
            dragStartMouse = mouse
            dragStartOrigin = panel.frame.origin
            return
        }
        panel.setFrameOrigin(NSPoint(x: dragStartOrigin.x + mouse.x - start.x,
                                     y: dragStartOrigin.y + mouse.y - start.y))
    }

    func dragEnded() {
        dragStartMouse = nil
        panel?.saveFrame(usingName: Self.frameName)
    }

    func showDetails() { onShowDetails() }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    let store = Store()
    let panelController = PanelController()
    private var panel: DesktopPanel!
    private var detailsWindow: NSWindow?
    private var cancellables = Set<AnyCancellable>()

    /// Masaüstü ikonlarının hemen üstü, normal pencerelerin altı.
    private static let desktopLevel = NSWindow.Level(
        rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        NSApp.mainMenu = Self.makeMainMenu()
        if AppBundle.isBundled { UNUserNotificationCenter.current().delegate = self }
        Notifier.requestAuthorization()

        panelController.onShowDetails = { [weak self] in self?.showDetails() }
        makePanel()
        store.$alwaysOnTop
            .sink { [weak self] onTop in
                self?.panel.level = onTop ? .floating : Self.desktopLevel
            }
            .store(in: &cancellables)
        store.start()
    }

    private func makePanel() {
        let size = WidgetView.size
        panel = DesktopPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = false // taşıma PanelController'da
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]

        let effect = NSVisualEffectView(frame: NSRect(origin: .zero, size: size))
        effect.material = .popover
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = WidgetView.cornerRadius
        effect.layer?.cornerCurve = .continuous
        effect.layer?.masksToBounds = true

        let root = WidgetView()
            .environmentObject(store)
            .environmentObject(panelController)
        let hosting = NSHostingView(rootView: root)
        hosting.frame = effect.bounds
        hosting.autoresizingMask = [.width, .height]
        effect.addSubview(hosting)
        panel.contentView = effect
        panelController.panel = panel

        if panel.setFrameUsingName(PanelController.frameName) {
            // Kayıtlı konumu koru ama boyutu güncel tasarıma göre ayarla (sol üst köşe sabit).
            let old = panel.frame
            panel.setFrame(NSRect(x: old.minX, y: old.maxY - size.height,
                                  width: size.width, height: size.height), display: false)
        } else if let screen = NSScreen.main {
            let vf = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(x: vf.maxX - size.width - 24, y: vf.maxY - size.height - 24))
        }
        panel.orderFrontRegardless()
        panel.invalidateShadow()
    }

    private func showDetails() {
        store.prepareDetails()
        if detailsWindow == nil {
            let host = NSHostingController(rootView: DetailsView().environmentObject(store))
            let window = NSWindow(contentViewController: host)
            window.title = "GitStreak"
            window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isMovableByWindowBackground = true
            window.isReleasedWhenClosed = false
            window.center()
            detailsWindow = window
        }
        NSApp.activate()
        detailsWindow?.makeKeyAndOrderFront(nil)
    }

    /// Menü çubuğu görünmese de ⌘C/⌘V/⌘W gibi kısayolların çalışması için gerekli.
    private static func makeMainMenu() -> NSMenu {
        let main = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "GitStreak'ten çık",
                        action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Düzen")
        edit.addItem(withTitle: "Geri al", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Yinele", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Kes", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Kopyala", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Yapıştır", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Tümünü seç", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)

        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Pencere")
        windowMenu.addItem(withTitle: "Kapat", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowItem.submenu = windowMenu
        main.addItem(windowItem)
        return main
    }

    // Bildirime tıklanınca GitHub profilini aç.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        Task { @MainActor in self.store.openProfile() }
        completionHandler()
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}

/// `GitStreak --snapshot out.png [--light] [--details]`:
/// widget'ı (veya ayrıntı penceresini) gerçek veriyle PNG'ye çizer (önizleme/test için).
enum RenderMode {
    /// `--snapshot` ile PNG üretilirken true.
    nonisolated(unsafe) static var isSnapshot = false
}

@MainActor
enum Snapshot {
    static func run(path: String, dark: Bool, details: Bool) {
        RenderMode.isSnapshot = true
        Task { @MainActor in
            let store = Store()
            await store.refresh()
            store.prepareDetails()
            let bg = dark ? Color(white: 0.16) : Color(white: 0.96)
            let content: AnyView = details
                ? AnyView(DetailsView().environmentObject(store)
                    .background(bg, in: RoundedRectangle(cornerRadius: 12)))
                : AnyView(WidgetView().environmentObject(store).environmentObject(PanelController())
                    .background(bg, in: RoundedRectangle(cornerRadius: WidgetView.cornerRadius,
                                                         style: .continuous)))
            let view = content
                .environment(\.colorScheme, dark ? .dark : .light)
                .padding(20)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            guard let cg = renderer.cgImage,
                  let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])
            else { print("render başarısız"); exit(1) }
            try? png.write(to: URL(fileURLWithPath: path))
            if let err = store.errorMessage { print("uyarı: \(err)") }
            print("✓ \(path)  seri=\(store.stats.current) en_uzun=\(store.stats.longest) bugün=\(store.stats.todayCount)")
            exit(0)
        }
    }
}
