import AppKit

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let args = CommandLine.arguments

    if args.contains("--enable-login-item") || args.contains("--disable-login-item") {
        // For install scripts: same API as "Launch at Login" in the menu.
        LoginItem.set(args.contains("--enable-login-item"))
        print("login item: \(LoginItem.statusDescription)")
        exit(0)
    }

    if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
        app.setActivationPolicy(.prohibited)
        let lang = args.firstIndex(of: "--lang").flatMap { $0 + 1 < args.count ? AppLanguage(rawValue: args[$0 + 1]) : nil }
        Snapshot.run(path: args[i + 1], dark: !args.contains("--light"), details: args.contains("--details"),
                     language: lang, hover: args.contains("--hover"))
        app.run()
    } else {
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
        _ = delegate
    }
}
