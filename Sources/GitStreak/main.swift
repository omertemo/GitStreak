import AppKit

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let args = CommandLine.arguments

    if args.contains("--enable-login-item") || args.contains("--disable-login-item") {
        // Kurulum betikleri için: menüdeki "Girişte başlat" ile aynı API.
        LoginItem.set(args.contains("--enable-login-item"))
        print("login item: \(LoginItem.statusDescription)")
        exit(0)
    }

    if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
        app.setActivationPolicy(.prohibited)
        Snapshot.run(path: args[i + 1], dark: !args.contains("--light"), details: args.contains("--details"))
        app.run()
    } else {
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
        _ = delegate
    }
}
