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

    @Test("Return inserts a newline and counts as a typing key")
    func typeNewline() throws {
        let editor = PracticeEditor()
        let session = PracticeSession(passageText: "你\n好")
        editor.session = session
        editor.string = "你"
        editor.setSelectedRange(NSRange(location: 1, length: 0))
        session.updateCommittedText(editor.string)
        let coordinator = TypingInputView.Coordinator(session: session)
        editor.delegate = coordinator
        let event = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: 0, context: nil, characters: "\r", charactersIgnoringModifiers: "\r",
                isARepeat: false, keyCode: 36))

        withExtendedLifetime(coordinator) {
            editor.keyDown(with: event)
        }

        #expect(session.isRunning)
        #expect(session.committedText == "你\n")
        #expect(session.makeStatisticsSnapshot().effectiveKeystrokeCount == 1)
    }

    /// - Parameter keyCode: The main Return key or the numeric keypad's Enter key.
    @Test("Shift-Return toggles pause without inserting text or counting keystrokes",
        arguments: [UInt16(36), UInt16(76)])
    func togglePauseWithShiftReturn(_ keyCode: UInt16) throws {
        let editor = PracticeEditor()
        let session = PracticeSession(passageText: "你好")
        editor.session = session
        session.recordKeystroke()
        let key = keyCode == 36 ? "\r" : "\u{3}"
        let event = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [.shift], timestamp: 0,
                windowNumber: 0, context: nil, characters: key, charactersIgnoringModifiers: key,
                isARepeat: false, keyCode: keyCode))

        editor.keyDown(with: event)

        #expect(session.isPaused)

        // Make the editor read-only as SwiftUI would while the session is paused.
        editor.isEditable = false

        editor.keyDown(with: event)

        #expect(session.isRunning)
        #expect(editor.string.isEmpty)
        #expect(session.makeStatisticsSnapshot().totalKeystrokeCount == 1)
    }

    @Test("Shift-Space leaves the practice session running")
    func keepTypingWithShiftSpace() throws {
        let editor = PracticeEditor()
        let session = PracticeSession(passageText: "你 好")
        editor.session = session
        session.recordKeystroke()
        let event = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [.shift], timestamp: 0,
                windowNumber: 0, context: nil, characters: " ", charactersIgnoringModifiers: " ",
                isARepeat: false, keyCode: 49))

        editor.keyDown(with: event)

        #expect(session.isRunning)
        #expect(!session.isPaused)
    }

    private func preparePausedEditor(for key: String) throws -> (
        PracticeSession, PracticeEditor, NSEvent
    ) {
        let session = PracticeSession(passageText: "测试")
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
