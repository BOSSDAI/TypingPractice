#if os(macOS)
import AppKit
import Testing
@testable import TypingPractice

@MainActor
struct PracticeEditorTests {
    @Test func clipboardLoadsPassageWithoutEditingInput() {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let editor = PracticeEditor()
        editor.string = "你"
        var loaded: String?
        editor.onLoad = { loaded = $0 }
        board.setString("新的原文", forType: .string)
        editor.loadPassage(from: board)
        #expect(loaded == "新的原文")
        #expect(editor.string == "你")
    }
}
#endif
