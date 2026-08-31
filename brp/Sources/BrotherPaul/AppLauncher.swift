import AppKit
import UserNotifications

enum AppLauncher {

    /// Test seam: when set, `launch`/`end` record the session intent here and
    /// skip all real side effects (opening/quitting apps, posting banners).
    /// Always nil in production — acceptance tests install and reset it.
    static var sessionSink: ((_ verb: String, _ mode: LaunchMode) -> Void)?

    static func launch(mode: LaunchMode, hideOthers: Bool) {
        if let sessionSink {
            sessionSink("started", mode)
            return
        }

        NSLog("BrotherPaul: launching mode '%@' with %d app(s)", mode.name, mode.apps.count)

        for appName in mode.apps {
            launchApp(named: appName)
        }

        for urlString in mode.urls {
            if let url = URL(string: urlString) {
                NSWorkspace.shared.open(url)
            }
        }

        if hideOthers {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                hideOtherApps()
            }
        }

        notify(mode: mode, verb: "started", detail: nil)
    }

    /// Names in a mode's app list that ending the session should actually quit,
    /// i.e. everything except the user's protected apps (browsers by default).
    /// Pure — split out from `end` so it can be tested without running apps.
    static func quitTargets(in apps: [String], protected: [String]) -> [String] {
        apps.filter { app in
            !protected.contains { $0.caseInsensitiveCompare(app) == .orderedSame }
        }
    }

    /// Inverse of `launch`: for each app listed in the mode, find any matching
    /// running NSRunningApplication and send it a graceful Quit. Apps with
    /// unsaved work get their normal save prompt. Brother Paul never quits
    /// itself, and never quits an app on the protected list (browsers by
    /// default) — a mode's app list means "open these for me", and quitting the
    /// browser would take unrelated tabs down with the session.
    static func end(mode: LaunchMode, protected: [String]? = nil) {
        if let sessionSink {
            sessionSink("ended", mode)
            return
        }

        let protectedApps = protected ?? ConfigManager.shared.config.neverQuitApps
        let targets = quitTargets(in: mode.apps, protected: protectedApps)
        let skipped = mode.apps.count - targets.count

        NSLog("BrotherPaul: ending mode '%@' (%d configured app(s), %d protected)",
              mode.name, mode.apps.count, skipped)

        let myBundle = Bundle.main.bundleIdentifier
        let running = NSWorkspace.shared.runningApplications
        var quitCount = 0

        for appName in targets {
            let matches = running.filter { app in
                if app.bundleIdentifier == myBundle { return false }
                if let bid = app.bundleIdentifier,
                   bid.caseInsensitiveCompare(appName) == .orderedSame { return true }
                if let name = app.localizedName,
                   name.caseInsensitiveCompare(appName) == .orderedSame { return true }
                return false
            }
            if matches.isEmpty {
                NSLog("BrotherPaul: '%@' not running, nothing to quit", appName)
                continue
            }
            for app in matches {
                NSLog("BrotherPaul: quitting %@", app.localizedName ?? appName)
                _ = app.terminate()
                quitCount += 1
            }
        }

        // Distinguish "ended a session" from "nothing matched" — the latter is
        // almost always a config mismatch (apps list doesn't match what's
        // actually running) and was previously invisible to the user.
        var detail: String
        if mode.apps.isEmpty {
            detail = "no apps configured"
        } else if targets.isEmpty {
            detail = "all configured apps are protected"
        } else if quitCount == 0 {
            detail = "no matching apps were running"
        } else {
            detail = "\(quitCount) app\(quitCount == 1 ? "" : "s") quit"
        }
        if skipped > 0, !mode.apps.isEmpty, !targets.isEmpty {
            detail += ", \(skipped) kept open"
        }
        notify(mode: mode, verb: "ended", detail: detail)
    }

    /// Bring an already-running app to the front WITHOUT launching it.
    /// Returns true iff a running match (by bundle id or localized name) was activated.
    @discardableResult
    static func activate(named name: String) -> Bool {
        let myBundle = Bundle.main.bundleIdentifier
        let match = NSWorkspace.shared.runningApplications.first { app in
            if app.bundleIdentifier == myBundle { return false }
            if let bid = app.bundleIdentifier, bid.caseInsensitiveCompare(name) == .orderedSame { return true }
            if let n = app.localizedName, n.caseInsensitiveCompare(name) == .orderedSame { return true }
            return false
        }
        guard let app = match else { return false }
        return app.activate(options: [])
    }

    /// Quit a single running app by bundle id or localized name. Never quits Brother Paul.
    @discardableResult
    static func quitApp(named name: String) -> Bool {
        let myBundle = Bundle.main.bundleIdentifier
        let matches = NSWorkspace.shared.runningApplications.filter { app in
            if app.bundleIdentifier == myBundle { return false }
            if let bid = app.bundleIdentifier, bid.caseInsensitiveCompare(name) == .orderedSame { return true }
            if let n = app.localizedName, n.caseInsensitiveCompare(name) == .orderedSame { return true }
            return false
        }
        if matches.isEmpty { return false }
        for app in matches { _ = app.terminate() }
        return true
    }

    static func launchApp(named name: String) {
        let workspace = NSWorkspace.shared

        if let url = workspace.urlForApplication(withBundleIdentifier: name) {
            open(url: url)
            return
        }

        let candidates = [
            "/Applications/\(name).app",
            "/Applications/\(name)/\(name).app",
            "/System/Applications/\(name).app",
            ("~/Applications/\(name).app" as NSString).expandingTildeInPath
        ]

        for path in candidates {
            if FileManager.default.fileExists(atPath: path) {
                open(url: URL(fileURLWithPath: path))
                return
            }
        }

        NSLog("BrotherPaul: could not locate app '%@'", name)
    }

    private static func open(url: URL) {
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: config) { _, error in
            if let error = error {
                NSLog("BrotherPaul: failed to open %@ — %@", url.path, error.localizedDescription)
            }
        }
    }

    private static func hideOtherApps() {
        for app in NSWorkspace.shared.runningApplications {
            guard app.activationPolicy == .regular else { continue }
            if app.bundleIdentifier == Bundle.main.bundleIdentifier { continue }
            if app.isActive { continue }
            app.hide()
        }
    }

    private static func notify(mode: LaunchMode, verb: String, detail: String?) {
        // UNUserNotificationCenter requires a real .app bundle. When running via
        // `swift run` (bare executable, no bundle identifier) it throws an NSException,
        // so we log instead and only post a real banner once installed as BrotherPaul.app.
        guard Bundle.main.bundleIdentifier != nil else {
            let suffix = detail.map { " — \($0)" } ?? ""
            NSLog("BrotherPaul: %@ session %@%@ (no bundle — skipping notification)", mode.name, verb, suffix)
            return
        }

        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = "Brother Paul"
            let prefix = verb == "started" ? "Good morning. " : ""
            let suffix = detail.map { " — \($0)" } ?? ""
            content.body = "\(prefix)\(mode.name) session \(verb)\(suffix)."
            // Silent banner: no notification sound (avoids the startup/session beep).

            let request = UNNotificationRequest(
                identifier: UUID().uuidString,
                content: content,
                trigger: nil
            )
            center.add(request, withCompletionHandler: nil)
        }
    }
}
