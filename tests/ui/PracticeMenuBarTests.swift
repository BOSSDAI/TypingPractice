#if os(macOS)
import AppKit
import Testing

@testable import TypingPractice

@MainActor
struct PracticeMenuBarTests {
    @Test("Practice menus appear in order while preserving window and editing commands")
    func orderPracticeMenus() {
        let menuBar = PracticeMenuBar()
        let main = NSMenu()
        main.addItem(withTitle: "跟打器", action: nil, keyEquivalent: "")
        let edit = main.addItem(withTitle: "编辑", action: nil, keyEquivalent: "")
        main.addItem(withTitle: "显示", action: nil, keyEquivalent: "")
        main.addItem(withTitle: "统计", action: nil, keyEquivalent: "")
        let passage = main.addItem(withTitle: "载文", action: nil, keyEquivalent: "")
        main.addItem(withTitle: "练习", action: nil, keyEquivalent: "")
        let window = main.addItem(withTitle: "窗口", action: nil, keyEquivalent: "")
        main.addItem(withTitle: "帮助", action: nil, keyEquivalent: "")
        window.submenu = NSMenu(title: window.title)
        edit.submenu = NSMenu(title: edit.title)
        passage.submenu = NSMenu(title: passage.title)
        passage.submenu?.addItem(withTitle: "内置文章…", action: nil, keyEquivalent: "")
        let close = window.submenu?.addItem(
            withTitle: "关闭", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let paste = edit.submenu?.addItem(
            withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")

        menuBar.configure(main)

        #expect(
            main.items.filter { !$0.isHidden }.map(\.title)
                == ["跟打器", "统计", "载文", "练习", "显示", "窗口", "帮助"])
        #expect(passage.submenu?.items.map(\.title) == ["内置文章…"])
        #expect(window.submenu?.items.first === close)
        #expect(edit.allowsKeyEquivalentWhenHidden)
        #expect(edit.submenu?.items.first === paste)
    }
}
#endif
