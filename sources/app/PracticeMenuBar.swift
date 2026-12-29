#if os(macOS)
import AppKit
import Combine

/// Customizes the system menus whose titles and visibility SwiftUI commands don't expose.
final class PracticeMenuBar: NSObject, NSApplicationDelegate {
    private var menuChanges: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let mainMenu = NSApp.mainMenu else { return }
        // SwiftUI can restore the system menus and order when it rebuilds the scene commands.
        let notifications = NotificationCenter.default
        menuChanges = notifications.publisher(
            for: NSMenu.didChangeItemNotification, object: mainMenu
        )
        .merge(with: notifications.publisher(for: NSMenu.didAddItemNotification, object: mainMenu))
        .receive(on: DispatchQueue.main)
        .sink { [weak self] _ in self?.configure(mainMenu) }
        configure(mainMenu)
    }

    /// Keep Edit shortcuts active and leave window commands in the native Window menu.
    func configure(_ mainMenu: NSMenu) {
        for item in mainMenu.items where !item.isHidden {
            guard let menu = item.submenu else { continue }
            if menu.items.contains(where: { $0.action == #selector(NSText.paste(_:)) }) {
                item.allowsKeyEquivalentWhenHidden = true
                item.isHidden = true
            }
        }

        // Keep the three practice menus together immediately after the application menu.
        for (offset, title) in ["统计", "载文", "练习"].enumerated() {
            let position = offset + 1
            guard let item = mainMenu.item(withTitle: title),
                mainMenu.index(of: item) != position, position < mainMenu.numberOfItems
            else { continue }
            mainMenu.removeItem(item)
            mainMenu.insertItem(item, at: position)
        }
    }
}
#endif
