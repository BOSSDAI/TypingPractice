#if os(macOS)
import AppKit
import Testing
@testable import TypingPractice

@MainActor
struct PracticeEditorTests {
    @Test(arguments: ["a", "7", "，", ".", "+", " ", "\u{7f}", "\u{f702}"])
    func typingResumesPausedAttempt(_ key: String) throws {
        let session = PracticeSession(passage: "测试")
        let editor = PracticeEditor()
        editor.session = session
        session.recordKey()
        session.togglePause()
        editor.isEditable = false
        let event = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: 0, context: nil, characters: key, charactersIgnoringModifiers: key,
                isARepeat: false, keyCode: key == "\u{7f}" ? 51 : 0))
        editor.keyDown(with: event)
        let resumes = ["a", "7", "，", ".", "+", "\u{7f}"].contains(key)
        #expect(session.statistics().backspaces == (key == "\u{7f}" ? 1 : 0))
        #expect(session.isRunning == resumes)
        #expect(editor.isEditable == resumes)
        #expect(session.statistics().keys == (resumes ? 2 : 1))
    }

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

    @Test func returnTogglesPauseWithoutCountingKeys() throws {
        let editor = PracticeEditor()
        let session = PracticeSession(passage: "你好")
        editor.session = session
        session.recordKey()
        let event = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: 0, context: nil, characters: "\r", charactersIgnoringModifiers: "\r",
                isARepeat: false, keyCode: 36))
        editor.keyDown(with: event)
        #expect(session.isPaused)
        editor.isEditable = false
        editor.keyDown(with: event)
        #expect(session.isRunning)
        #expect(editor.string.isEmpty)
        #expect(session.statistics().keys == 1)
    }
}
#endif
