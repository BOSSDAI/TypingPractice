#if os(macOS)
import AppKit
import Testing
@testable import TypingPractice

@MainActor
struct TypingTextViewTests {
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

    @Test("Disabled Backspace leaves a paused attempt paused and unscored")
    func ignorePausedBackspace() throws {
        let (session, editor, event) = try preparePausedEditor(
            for: "\u{7f}", backspaceDisabled: true)

        editor.keyDown(with: event)

        #expect(session.isPaused)
        #expect(!editor.isEditable)
        #expect(session.makeStatisticsSnapshot().totalKeystrokeCount == 1)
        #expect(session.makeStatisticsSnapshot().backspaceCount == 0)
    }

    @Test(
        "Disabling Backspace protects committed text even with modifiers or auto-repeat",
        arguments: [NSEvent.ModifierFlags(), .option, .command], [false, true])
    func ignoreBackspace(modifiers: NSEvent.ModifierFlags, repeating: Bool) throws {
        let editor = TypingTextView()
        let session = PracticeSession(passageText: "清晨。")
        editor.session = session
        editor.string = "清晨"
        editor.setSelectedRange(NSRange(location: 2, length: 0))
        session.setBackspaceDisabled(true)
        let event = try keyEvent("\u{7f}", code: 51, modifiers: modifiers, repeating: repeating)

        editor.keyDown(with: event)

        #expect(editor.string == "清晨")
        #expect(editor.selectedRange() == NSRange(location: 2, length: 0))
        #expect(!session.isRunning)
        #expect(session.makeStatisticsSnapshot().totalKeystrokeCount == 0)
    }

    @Test(
        "Blocked Backspace and Escape preserve marked text and pending keystrokes",
        arguments: [(UInt16(51), "\u{7f}"), (UInt16(53), "\u{1b}")])
    func preserveComposition(keyCode: UInt16, key: String) throws {
        let session = PracticeSession(passageText: "清晨")
        let editor = TypingTextView()
        let coordinator = TypingInputView.Coordinator(session: session)
        defer { _ = coordinator }
        editor.session = session
        editor.delegate = coordinator
        editor.textStorage?.delegate = coordinator
        session.setBackspaceDisabled(true)
        let selection = NSRange(location: NSNotFound, length: 0)
        session.recordKeystroke()
        editor.setMarkedText(
            "qing", selectedRange: NSRange(location: 4, length: 0), replacementRange: selection)
        let event = try keyEvent(key, code: keyCode)

        editor.keyDown(with: event)

        #expect(editor.hasMarkedText())
        #expect(editor.string == "qing")
        #expect(session.committedText.isEmpty)

        editor.insertText("清", replacementRange: selection)

        #expect(session.committedText == "清")
        #expect(session.positionsEditedBeforeCommit.isEmpty)
        #expect(session.makeStatisticsSnapshot().totalKeystrokeCount == 1)
        #expect(session.makeStatisticsSnapshot().effectiveKeystrokeCount == 1)
        #expect(session.makeStatisticsSnapshot().backspaceCount == 0)
    }

    private func keyEvent(
        _ key: String, code: UInt16, modifiers: NSEvent.ModifierFlags = [], repeating: Bool = false
    ) throws -> NSEvent {
        try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0,
                windowNumber: 0, context: nil, characters: key,
                charactersIgnoringModifiers: key, isARepeat: repeating, keyCode: code))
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
        let editor = TypingTextView()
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

    @Test("A replacement after a multi-scalar emoji scores only the confirmed phrase")
    func replaceMarkedTextInMiddle() {
        let session = PracticeSession(passageText: "清👩‍💻晨阳光")
        let editor = TypingTextView()
        editor.string = "清👩‍💻城羊"
        session.updateCommittedText(editor.string)
        let coordinator = TypingInputView.Coordinator(session: session)
        defer { _ = coordinator }
        editor.session = session
        editor.delegate = coordinator
        editor.textStorage?.delegate = coordinator
        let replacement = NSRange(location: "清👩‍💻".utf16.count, length: 1)
        let selection = NSRange(location: NSNotFound, length: 0)
        session.recordKeystroke()

        editor.setMarkedText(
            "chen", selectedRange: NSRange(location: 4, length: 0), replacementRange: replacement)

        #expect(session.committedText == "清👩‍💻城羊")
        #expect(session.typingProgress.count == 1)

        editor.insertText("晨", replacementRange: selection)

        #expect(session.committedText == "清👩‍💻晨羊")
        #expect(session.cursorPosition == 3)
        #expect(session.correctCharacterCount == 3)
        #expect(session.positionsEverIncorrect == [2, 3])
        #expect(session.makeStatisticsSnapshot().effectiveKeystrokeCount == 1)
    }

    @Test("Clearing the last code with Backspace marks only the next committed phrase")
    func retypeComposition() throws {
        let session = PracticeSession(passageText: "清晨阳光")
        let editor = TypingTextView()
        let coordinator = TypingInputView.Coordinator(session: session)
        defer { _ = coordinator }
        editor.session = session
        editor.delegate = coordinator
        editor.textStorage?.delegate = coordinator
        let insertion = NSRange(location: NSNotFound, length: 0)
        session.recordKeystroke()
        editor.setMarkedText("x", selectedRange: NSRange(location: 1, length: 0), replacementRange: insertion)

        editor.keyDown(with: try keyEvent("\u{7f}", code: 51))
        #expect(!editor.hasMarkedText())
        #expect(session.committedText.isEmpty)
        session.recordKeystroke()
        session.recordKeystroke()
        editor.setMarkedText("qc", selectedRange: NSRange(location: 2, length: 0), replacementRange: insertion)
        editor.insertText("清晨", replacementRange: insertion)
        editor.insertText("阳光", replacementRange: insertion)

        #expect(session.committedText == "清晨阳光")
        #expect(session.positionsEditedBeforeCommit == [0, 1])
        #expect(PassageHighlighter.counts(in: session) == [.editedBeforeCommit: 2, .correct: 2])
        #expect(session.makeStatisticsSnapshot().effectiveKeystrokeCount == 2)
        #expect(session.makeStatisticsSnapshot().backspaceCount == 1)
    }

    @Test("Editing marked text highlights only the committed phrase after a combined character")
    func correctCompositionBeforeCommit() {
        let session = PracticeSession(passageText: "👩‍💻清晨阳光")
        let editor = TypingTextView()
        let coordinator = TypingInputView.Coordinator(session: session)
        defer { _ = coordinator }
        editor.session = session
        editor.delegate = coordinator
        editor.textStorage?.delegate = coordinator
        let selection = NSRange(location: NSNotFound, length: 0)
        editor.insertText("👩‍💻", replacementRange: selection)
        session.recordKeystroke()
        editor.setMarkedText(
            "qx", selectedRange: NSRange(location: 2, length: 0),
            replacementRange: selection)

        session.recordKeystroke(isBackspace: true, isComposing: editor.hasMarkedText())
        editor.setMarkedText(
            "q", selectedRange: NSRange(location: 1, length: 0),
            replacementRange: selection)

        #expect(session.positionsEditedBeforeCommit.isEmpty)

        session.recordKeystroke()
        editor.insertText("清晨", replacementRange: selection)
        editor.insertText("阳", replacementRange: selection)

        #expect(session.positionsEditedBeforeCommit == [1, 2])
        #expect(
            session.mistakeTerms == [
                MistakeTerm(text: "清晨", range: 1..<3, mistakePositions: [1, 2])
            ])
        #expect(session.makeStatisticsSnapshot().backspaceCount == 1)
        #expect(session.makeStatisticsSnapshot().errorCount == 0)
    }

    @Test(
        "Only the final IME selection defines a correction between two multi-scalar characters",
        arguments: [true, false])
    func identifySelectedTerm(replacePhrase: Bool) {
        let session = PracticeSession(passage: Passage(builtInText: "👩‍💻喜好𠮷春。"))
        let editor = TypingTextView()
        let coordinator = TypingInputView.Coordinator(session: session)
        defer { _ = coordinator }
        editor.session = session
        editor.delegate = coordinator
        editor.textStorage?.delegate = coordinator
        let selection = NSRange(location: NSNotFound, length: 0)
        editor.insertText("👩‍💻", replacementRange: selection)
        editor.insertText("喜号", replacementRange: selection)
        editor.insertText("𠮷天", replacementRange: selection)
        let term = replacePhrase ? "喜好" : "好"
        let prefix = replacePhrase ? "👩‍💻" : "👩‍💻喜"
        let range = NSRange(location: prefix.utf16.count, length: term.utf16.count)

        editor.setMarkedText(
            "h", selectedRange: NSRange(location: 1, length: 0),
            replacementRange: range)
        editor.setMarkedText(
            "hao", selectedRange: NSRange(location: 3, length: 0),
            replacementRange: selection)
        #expect(session.mistakeTerms.map(\.text) == ["喜好", "𠮷春"])
        editor.insertText(term, replacementRange: selection)
        editor.setSelectedRange(NSRange(location: editor.string.utf16.count, length: 0))
        editor.insertText("。", replacementRange: selection)

        #expect(session.isCompleted)
        #expect(session.committedText == "👩‍💻喜好𠮷天。")
        #expect(
            session.mistakeTerms == [
                MistakeTerm(text: term, range: (replacePhrase ? 1 : 2)..<3, mistakePositions: [2]),
                MistakeTerm(text: "𠮷春", range: 3..<5, mistakePositions: [4]),
            ])
    }

    @Test("An edit inside a combined character keeps the rest of the input intact")
    func removeCombiningMark() throws {
        let session = PracticeSession(passageText: "清e晨")
        let editor = TypingTextView()
        editor.string = "清e\u{301}"
        session.updateCommittedText(editor.string)
        let coordinator = TypingInputView.Coordinator(session: session)
        let storage = try #require(editor.textStorage)
        storage.delegate = coordinator

        storage.replaceCharacters(in: NSRange(location: 2, length: 1), with: "")
        coordinator.textDidChange(Notification(name: NSText.didChangeNotification, object: editor))

        #expect(session.committedText == "清e")
        #expect(session.correctCharacterCount == 2)
        #expect(session.positionsEverIncorrect == [1])
    }

    @Test("Return inserts a newline and counts as a typing key")
    func typeNewline() throws {
        let editor = TypingTextView()
        let session = PracticeSession(passageText: "你\n好")
        editor.session = session
        editor.string = "你"
        editor.setSelectedRange(NSRange(location: 1, length: 0))
        session.updateCommittedText(editor.string)
        let coordinator = TypingInputView.Coordinator(session: session)
        editor.delegate = coordinator
        editor.textStorage?.delegate = coordinator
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
    @Test(
        "Shift-Return toggles pause without inserting text or counting keystrokes",
        arguments: [UInt16(36), UInt16(76)])
    func togglePauseWithShiftReturn(_ keyCode: UInt16) throws {
        let editor = TypingTextView()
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
        let editor = TypingTextView()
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

    private func preparePausedEditor(for key: String, backspaceDisabled: Bool = false) throws -> (
        PracticeSession, TypingTextView, NSEvent
    ) {
        let session = PracticeSession(passageText: "测试")
        let editor = TypingTextView()
        editor.session = session
        session.setBackspaceDisabled(backspaceDisabled)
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
