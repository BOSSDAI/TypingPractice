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
        let file = main.addItem(withTitle: "文件", action: nil, keyEquivalent: "")
        let edit = main.addItem(withTitle: "编辑", action: nil, keyEquivalent: "")
        main.addItem(withTitle: "显示", action: nil, keyEquivalent: "")
        let statistics = main.addItem(withTitle: "统计", action: nil, keyEquivalent: "")
        main.addItem(withTitle: "练习", action: nil, keyEquivalent: "")
        main.addItem(withTitle: "窗口", action: nil, keyEquivalent: "")
        main.addItem(withTitle: "帮助", action: nil, keyEquivalent: "")
        file.submenu = NSMenu(title: file.title)
        edit.submenu = NSMenu(title: edit.title)
        statistics.submenu = NSMenu(title: statistics.title)
        let close = file.submenu?.addItem(
            withTitle: "关闭", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let paste = edit.submenu?.addItem(
            withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")

        menuBar.configure(main)

        #expect(
            main.items.filter { !$0.isHidden }.map(\.title)
                == ["跟打器", "统计", "载文", "练习", "显示", "窗口", "帮助"])
        #expect(file.submenu?.title == "载文")
        #expect(file.submenu?.items.first === close)
        #expect(edit.allowsKeyEquivalentWhenHidden)
        #expect(edit.submenu?.items.first === paste)
    }
}
#endif
