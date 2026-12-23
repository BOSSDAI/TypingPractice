#if os(macOS)
import AppKit
import Testing
@testable import TypingPractice

@MainActor
struct PracticeEditorTests {
    @Test("Letters, digits and punctuation resume typing", arguments: ["a", "7", "，", ".", "+"])
    func resumeOnTyping(_ key: String) throws {
        let (session, editor, event) = try preparePausedEditor(for: key)

        editor.keyDown(with: event)

        #expect(session.isRunning)
        #expect(editor.isEditable)
        #expect(session.makeStatisticsSnapshot().totalKeystrokeCount == 2)
        #expect(session.makeStatisticsSnapshot().backspaceCount == 0)
    }

    @Test("Backspace resumes typing and counts as a deletion")
    func resumeOnBackspace() throws {
        let (session, editor, event) = try preparePausedEditor(for: "\u{7f}")

        editor.keyDown(with: event)

        #expect(session.isRunning)
        #expect(editor.isEditable)
        #expect(session.makeStatisticsSnapshot().totalKeystrokeCount == 2)
        #expect(session.makeStatisticsSnapshot().backspaceCount == 1)
    }

    @Test("Space and the left arrow leave the editor paused", arguments: [" ", "\u{f702}"])
    func stayPausedOnNonTypingKey(_ key: String) throws {
        let (session, editor, event) = try preparePausedEditor(for: key)

        editor.keyDown(with: event)

        #expect(session.isPaused)
        #expect(!session.isRunning)
        #expect(!editor.isEditable)
        #expect(session.makeStatisticsSnapshot().totalKeystrokeCount == 1)
        #expect(session.makeStatisticsSnapshot().backspaceCount == 0)
    }

    @Test("Pasting loads a passage without modifying editor text")
    func loadClipboardPassage() {
        let board = NSPasteboard.withUniqueName()
        defer {
            board.releaseGlobally()
        }
        let editor = PracticeEditor()
        editor.string = "你"
        var loaded: String?
        editor.onLoad = {
            loaded = $0
        }
        board.setString("新的原文", forType: .string)

        editor.loadPassage(from: board)

        #expect(loaded == "新的原文")
        #expect(editor.string == "你")
    }

    @Test("Return pauses and resumes without inserting text or counting keystrokes")
    func togglePauseWithReturn() throws {
        let editor = PracticeEditor()
        let session = PracticeSession(referenceText: "你好")
        editor.session = session
        session.recordKeystroke()
        let event = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: 0, context: nil, characters: "\r", charactersIgnoringModifiers: "\r",
                isARepeat: false, keyCode: 36))

        editor.keyDown(with: event)

        #expect(session.isPaused)

        // Mirror the SwiftUI update before sending Return a second time.
        editor.isEditable = false
        editor.keyDown(with: event)

        #expect(session.isRunning)
        #expect(editor.string.isEmpty)
        #expect(session.makeStatisticsSnapshot().totalKeystrokeCount == 1)
    }

    private func preparePausedEditor(for key: String) throws -> (
        PracticeSession, PracticeEditor, NSEvent
    ) {
        let session = PracticeSession(referenceText: "测试")
        let editor = PracticeEditor()
        editor.session = session
        session.recordKeystroke()
        session.togglePause()
        editor.isEditable = false
        let event = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: 0, context: nil, characters: key, charactersIgnoringModifiers: key,
                isARepeat: false, keyCode: key == "\u{7f}" ? 51 : 0))
        return (session, editor, event)
    }
}
#endif
