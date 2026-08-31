import XCTest
@testable import BrotherPaul

final class AppLauncherSurfaceTests: XCTestCase {
    // Launching/quitting real apps can't run headless; this only guards the
    // public surface so executors (Task 9–10) can compile against it.
    func testQuitUnknownAppReturnsFalse() {
        XCTAssertFalse(AppLauncher.quitApp(named: "NoSuchApp_ZZZ_12345"))
    }

    func testActivateUnknownAppReturnsFalse() {
        XCTAssertFalse(AppLauncher.activate(named: "NoSuchApp_ZZZ_12345"))
    }

    // Ending a session must not take the browser (and its unrelated tabs) down.
    func testQuitTargetsExcludeProtectedApps() {
        let targets = AppLauncher.quitTargets(
            in: ["Microsoft Teams", "Google Chrome", "Slack"],
            protected: AppConfig.defaultNeverQuitApps
        )
        XCTAssertEqual(targets, ["Microsoft Teams", "Slack"])
    }

    func testQuitTargetsMatchProtectedAppsCaseInsensitively() {
        let targets = AppLauncher.quitTargets(
            in: ["google chrome", "Slack"],
            protected: ["Google Chrome"]
        )
        XCTAssertEqual(targets, ["Slack"])
    }

    func testQuitTargetsKeepEverythingWhenProtectionListIsEmpty() {
        let apps = ["Google Chrome", "Slack"]
        XCTAssertEqual(AppLauncher.quitTargets(in: apps, protected: []), apps)
    }

    func testDefaultConfigProtectsChrome() {
        XCTAssertTrue(AppConfig.default.neverQuitApps.contains("Google Chrome"))
    }

    // Configs written before this setting existed must not start quitting Chrome.
    func testLegacyConfigWithoutNeverQuitKeyDefaultsToProtectingBrowsers() throws {
        let json = """
        {
          "hideOthersAfterLaunch": true,
          "defaultMode": "Full",
          "modes": [{"name": "Full", "apps": ["Google Chrome"], "urls": []}]
        }
        """
        let config = try JSONDecoder().decode(AppConfig.self, from: Data(json.utf8))
        XCTAssertEqual(config.neverQuitApps, AppConfig.defaultNeverQuitApps)
    }
}
