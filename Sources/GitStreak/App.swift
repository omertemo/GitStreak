import AppKit
import Combine
import SwiftUI
import UserNotifications

/// Borderless desktop panel that doesn't activate the app.
final class DesktopPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Dragging and clicking the widget. SwiftUI tells them apart:
/// moving less than 3 pt is a click (details), more moves the panel.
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

    /// Just above desktop icons, below normal windows.
    private static let desktopLevel = NSWindow.Level(
        rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        store.$language
            .sink { lang in NSApp.mainMenu = Self.makeMainMenu(lang.strings) }
            .store(in: &cancellables)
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
        panel.isMovableByWindowBackground = false // PanelController handles moving
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]

        let effect = NSVisualEffectView(frame: NSRect(origin: .zero, size: size))
        effect.material = .popover
        effect.blendingMode = .behindWindow
        effect.state = .active
        // The behind-window blur ignores layer.cornerRadius and stays rectangular, leaving faint
        // square corners on the desktop. maskImage clips the blur itself; the layer mask still
        // clips the SwiftUI content.
        effect.maskImage = Self.roundedMask(radius: WidgetView.cornerRadius)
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
            // Keep the saved position but apply the current size (top-left corner fixed).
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

    /// Stretchable rounded-rect mask for NSVisualEffectView.maskImage. Uses the same continuous
    /// corner curve as the layer mask and the snapshot renderer, so all outlines coincide.
    private static func roundedMask(radius: CGFloat) -> NSImage {
        // A continuous corner runs ~1.53×radius along each edge, so the caps must cover that.
        let inset = (radius * 1.6).rounded(.up)
        let edge = inset * 2 + 1
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let path = RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: rect)
            ctx.addPath(path.cgPath)
            ctx.setFillColor(NSColor.black.cgColor)
            ctx.fillPath()
            return true
        }
        image.capInsets = NSEdgeInsets(top: inset, left: inset, bottom: inset, right: inset)
        image.resizingMode = .stretch
        return image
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

    /// The menu bar is hidden, but this keeps shortcuts like ⌘C/⌘V/⌘W working.
    private static func makeMainMenu(_ t: Strings) -> NSMenu {
        let main = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: t.quit,
                        action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: t.menuEdit)
        edit.addItem(withTitle: t.undo, action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: t.redo, action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: t.cut, action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: t.copy, action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: t.paste, action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: t.selectAll, action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)

        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: t.menuWindow)
        windowMenu.addItem(withTitle: t.close, action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowItem.submenu = windowMenu
        main.addItem(windowItem)
        return main
    }

    // Clicking the notification opens the GitHub profile.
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

enum RenderMode {
    /// True while rendering a PNG with `--snapshot`.
    nonisolated(unsafe) static var isSnapshot = false
}

/// `GitStreak --snapshot out.png [--light] [--details] [--lang en|tr|de|es|zh] [--hover]`:
/// renders the widget (or the details window) with real data to a PNG, for previews and tests.
@MainActor
enum Snapshot {
    static func run(path: String, dark: Bool, details: Bool, language: AppLanguage?, hover: Bool) {
        RenderMode.isSnapshot = true
        Task { @MainActor in
            let store = Store()
            if let language { store.language = language }
            await store.refresh()
            store.prepareDetails()
            if hover { store.hoveredDay = Day.add(-1, to: Day.today) }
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
            else { print("render failed"); exit(1) }
            try? png.write(to: URL(fileURLWithPath: path))
            if let err = store.errorMessage { print("warning: \(err)") }
            print("✓ \(path)  streak=\(store.stats.current) longest=\(store.stats.longest) today=\(store.stats.todayCount)")
            exit(0)
        }
    }
}
