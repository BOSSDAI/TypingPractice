#if os(macOS)
import AppKit
import Testing

@MainActor
struct AppUpdatesTests {
    @Test("Both update commands are available without an active practice session")
    func applicationMenu() throws {
        let menu = try #require(NSApp.mainMenu?.items.first?.submenu)

        let manual = try #require(menu.item(withTitle: "检查更新…"))
        let automatic = try #require(menu.item(withTitle: "自动检查更新"))

        #expect(manual.isEnabled)
        #expect(automatic.isEnabled)
    }

    @Test("A fresh install requires consent for checks and for installation")
    func updateConsent() throws {
        let settings = try #require(Bundle.main.infoDictionary)

        #expect(settings["SUEnableAutomaticChecks"] as? Bool == false)
        #expect(settings["SUAllowsAutomaticUpdates"] as? Bool == false)
    }

    @Test("The sandboxed app requires a signed feed and verifies downloads before extraction")
    func signedUpdates() throws {
        let settings = try #require(Bundle.main.infoDictionary)
        let publicKey = try #require(settings["SUPublicEDKey"] as? String)

        #expect(Data(base64Encoded: publicKey)?.count == 32)
        #expect(settings["SURequireSignedFeed"] as? Bool == true)
        #expect(settings["SURequireFeedBundleIdentifier"] as? Bool == true)
        #expect(settings["SUVerifyUpdateBeforeExtraction"] as? Bool == true)
        #expect(settings["SUEnableInstallerLauncherService"] as? Bool == true)
    }
}
#endif
