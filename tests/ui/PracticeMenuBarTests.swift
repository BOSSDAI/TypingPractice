#if os(macOS)
import AppKit
import Testing

@testable import TypingPractice

@MainActor
struct PracticeMenuBarTests {
    @Test("The loader keeps the native window commands and Edit keeps its shortcuts")
    func configureSystemMenus() {
        let menuBar = PracticeMenuBar()
        let main = NSMenu()
        let file = main.addItem(withTitle: "文件", action: nil, keyEquivalent: "")
        let edit = main.addItem(withTitle: "编辑", action: nil, keyEquivalent: "")
        let data = main.addItem(withTitle: "数据", action: nil, keyEquivalent: "")
        file.submenu = NSMenu(title: file.title)
        edit.submenu = NSMenu(title: edit.title)
        data.submenu = NSMenu(title: data.title)
        let close = file.submenu?.addItem(
            withTitle: "关闭", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let paste = edit.submenu?.addItem(
            withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")

        menuBar.configure(main)

        #expect(main.items.filter { !$0.isHidden }.map(\.title) == ["载文", "数据"])
        #expect(file.submenu?.title == "载文")
        #expect(file.submenu?.items.first === close)
        #expect(edit.allowsKeyEquivalentWhenHidden)
        #expect(edit.submenu?.items.first === paste)
    }
}
#endif
