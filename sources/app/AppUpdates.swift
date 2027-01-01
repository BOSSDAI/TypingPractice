#if os(macOS)
import AppKit
import Combine
import Sparkle

/// Owns the updater for the lifetime of the application, independent of the practice window.
final class AppUpdates: ObservableObject {
    private let updater: SPUUpdater
    private var startupError: Error?

    @Published private(set) var canCheck = false
    @Published private(set) var automaticChecks = false

    init() {
        let driver = UpdateUserDriver(hostBundle: .main, delegate: nil)
        updater = SPUUpdater(
            hostBundle: .main, applicationBundle: .main, userDriver: driver, delegate: nil)
        do {
            try updater.start()
            updater.publisher(for: \.canCheckForUpdates).assign(to: &$canCheck)
            updater.publisher(for: \.automaticallyChecksForUpdates).assign(to: &$automaticChecks)
        } catch {
            startupError = error
            canCheck = true
        }
    }

    /// Let Sparkle persist the user's choice and reschedule the next check.
    func setAutomaticChecks(_ enabled: Bool) {
        updater.automaticallyChecksForUpdates = enabled
    }

    /// Manual checks always give feedback, even when the installed build is current.
    func checkForUpdates() {
        if let startupError {
            NSAlert(error: startupError).runModal()
        } else if canCheck {
            updater.checkForUpdates()
        }
    }
}

/// Reuse the consent given in the update alert for the subsequent relaunch.
final class UpdateUserDriver: SPUStandardUserDriver {
    private var installRequested = false

    override func showUpdateFound(
        with appcastItem: SUAppcastItem, state: SPUUserUpdateState,
        reply: @escaping (SPUUserUpdateChoice) -> Void
    ) {
        super.showUpdateFound(with: appcastItem, state: state) { [weak self] choice in
            self?.installRequested = choice == .install
            reply(choice)
        }
    }

    override func showReadyToInstallAndRelaunch() async -> SPUUserUpdateChoice {
        guard installRequested else {
            return await super.showReadyToInstallAndRelaunch()
        }
        installRequested = false
        return .install
    }
}
#endif
