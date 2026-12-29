#if os(macOS)
import AppKit
import Combine

/// Customizes the system menus whose titles and visibility SwiftUI commands don't expose.
final class PracticeMenuBar: NSObject, NSApplicationDelegate {
    private var menuChanges: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let mainMenu = NSApp.mainMenu else { return }
        // SwiftUI can restore the system titles and order when it rebuilds the scene commands.
        let notifications = NotificationCenter.default
        menuChanges = notifications.publisher(
            for: NSMenu.didChangeItemNotification, object: mainMenu
        )
        .merge(with: notifications.publisher(for: NSMenu.didAddItemNotification, object: mainMenu))
        .receive(on: DispatchQueue.main)
        .sink { [weak self] _ in self?.configure(mainMenu) }
        configure(mainMenu)
    }

    /// Keep the native window commands and editing shortcuts in the responder chain.
    func configure(_ mainMenu: NSMenu) {
        for item in mainMenu.items {
            guard let menu = item.submenu else { continue }
            if item.title != "载文",
                menu.items.contains(where: { $0.action == #selector(NSWindow.performClose(_:)) })
            {
                item.title = "载文"
                menu.title = item.title
            } else if !item.isHidden,
                menu.items.contains(where: { $0.action == #selector(NSText.paste(_:)) })
            {
                item.allowsKeyEquivalentWhenHidden = true
                item.isHidden = true
            }
        }

        // SwiftUI places custom menus after View. Keep the system menus and their shortcuts intact.
        guard let passage = mainMenu.item(withTitle: "载文") else { return }
        if let statistics = mainMenu.item(withTitle: "统计"),
            mainMenu.index(of: statistics) + 1 != mainMenu.index(of: passage)
        {
            mainMenu.removeItem(statistics)
            mainMenu.insertItem(statistics, at: mainMenu.index(of: passage))
        }
        if let practice = mainMenu.item(withTitle: "练习"),
            mainMenu.index(of: practice) != mainMenu.index(of: passage) + 1
        {
            mainMenu.removeItem(practice)
            mainMenu.insertItem(practice, at: mainMenu.index(of: passage) + 1)
        }
    }
}
#endif
