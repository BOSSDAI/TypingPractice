#if os(macOS)
import SwiftUI
import Testing

@testable import TypingPractice

@MainActor
@Suite(.serialized)
struct PairedLinesTests {
    private let passage = "“这般的么？”\n一张高鼻子的，眼光锐利的脸，这脸把稍带讽意的微笑，浮在唇上，凝然地看着吕马童的眉间，这样说了。吕马童不知何故，稍稍狼狈似的。"
    private let insertion = NSRange(location: NSNotFound, length: 0)

    @Test("Partial Chinese commits never rebalance preceding pairs", arguments: [520, 620, 676])
    func chineseComposition(width: CGFloat) async throws {
        let (window, editor, pairs) = try await openEditor(passage, width: width)
        defer { window.orderOut(nil) }
        let session = try #require(editor.session)
        let reference = try #require(pairs.lines)
        #expect(reference.rows.first?.range == 0..<8)
        #expect(reference.rows.count >= 3)

        let input = passage.replacingOccurrences(of: "，", with: ",")
        for (position, character) in input.prefix(48).enumerated() {
            editor.setMarkedText(
                "zh", selectedRange: NSRange(location: 2, length: 0), replacementRange: insertion)
            #expect(session.committedCharacterCount == position)
            #expect(pairs.lines?.slots == reference.slots)
            editor.insertText(String(character), replacementRange: insertion)

            let target = reference.slots[position + 1]
            let caret = try #require(pairs.caretRect)
            #expect(caret.minX == target.minX)
            #expect(caret.minY > target.maxY)
            #expect(caret.minY < target.minY + reference.stride)
            let visible = pairs.visibleRect
            try #require(
                visible.contains(caret), "visible \(visible), caret \(caret), at \(position)")
            #expect(pairs.lines?.slots == reference.slots)
        }
        #expect(session.committedText == String(input.prefix(48)))
        #expect(session.correctCharacterCount == 48 - input.prefix(48).count { $0 == "," })
    }

    @Test("Vertical arrows use the visible rows at every width", arguments: [520, 620, 676])
    func verticalMovement(width: CGFloat) async throws {
        let (window, editor, pairs) = try await openEditor(
            String(repeating: "甲", count: 160), width: width)
        defer { window.orderOut(nil) }
        editor.insertText(String(repeating: "甲", count: 110), replacementRange: insertion)
        let rows = try #require(pairs.lines?.rows)
        let start = rows[2].range.lowerBound + 5
        editor.setSelectedRange(NSRange(location: start, length: 0))

        let up = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [.function, .numericPad],
                timestamp: 0, windowNumber: window.windowNumber, context: nil,
                characters: "\u{f700}", charactersIgnoringModifiers: "\u{f700}",
                isARepeat: false, keyCode: 126))
        editor.keyDown(with: up)

        #expect(
            editor.selectedRange() == NSRange(location: rows[1].range.lowerBound + 5, length: 0))
        #expect(pairs.caretRect?.minX == pairs.lines?.slots[start].minX)

        editor.moveDown(nil)

        #expect(editor.selectedRange() == NSRange(location: start, length: 0))
    }

    @Test("Shift extends and shrinks across a short line without losing the original column")
    func extendAcrossShortRow() async throws {
        let text = "春夏秋冬\n𠮷\n春夏秋冬\n晴"
        let (window, editor, _) = try await openEditor(text, width: 520)
        defer { window.orderOut(nil) }
        editor.insertText(String(text.dropLast()), replacementRange: insertion)
        let start = "春夏秋".utf16.count
        editor.setSelectedRange(NSRange(location: start, length: 0))

        editor.moveDownAndModifySelection(nil)

        #expect(editor.selectedRange() == NSRange(start..<"春夏秋冬\n𠮷".utf16.count))

        editor.moveDownAndModifySelection(nil)

        #expect(editor.selectedRange() == NSRange(start..<"春夏秋冬\n𠮷\n春夏秋".utf16.count))

        editor.moveUpAndModifySelection(nil)
        editor.moveUpAndModifySelection(nil)

        #expect(editor.selectedRange() == NSRange(location: start, length: 0))
    }

    @Test("Down stops at the end of committed text, including an incomplete last row")
    func partialLastRow() async throws {
        let (window, editor, _) = try await openEditor("春夏秋冬\n风雨雷电\n晴", width: 520)
        defer { window.orderOut(nil) }
        editor.insertText("春夏秋冬\n风", replacementRange: insertion)
        editor.setSelectedRange(NSRange(location: 3, length: 0))

        editor.moveDown(nil)

        #expect(editor.selectedRange() == NSRange(location: 6, length: 0))

        editor.moveUp(nil)

        #expect(editor.selectedRange() == NSRange(location: 3, length: 0))
    }

    @Test(
        "A final commit exposes only the extra text and keeps the original row layout",
        arguments: ["", "人", "人民", "👩‍💻e\u{301}", "\n"])
    func extraInput(suffix: String) async throws {
        let (window, editor, pairs) = try await openEditor("中国", width: 520)
        defer { window.orderOut(nil) }
        let session = try #require(editor.session)
        let originalSlots = try #require(pairs.lines?.slots)

        editor.insertText("中国" + suffix, replacementRange: insertion)

        #expect(session.isCompleted)
        #expect(session.extraInput == suffix)
        #expect(session.makeStatisticsSnapshot().errorCount == suffix.count)
        #expect(pairs.lines?.slots == originalSlots)
    }

    @Test("Changing layout keeps the same editor, selection, IME and attempt")
    func switchPresentation() async throws {
        let suite = "PairedLinesTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let workspace = PracticeWorkspace.forTesting()
        workspace.loadPassage(passage)
        let session = workspace.session
        let view = PracticeView(workspace: workspace).defaultAppStorage(defaults)
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.setContentSize(WindowConfiguration.minimumSize)
        window.orderBack(nil)
        defer { window.orderOut(nil) }
        let editor = try #require(window.firstResponder as? TypingTextView)
        editor.insertText("“", replacementRange: insertion)
        editor.setMarkedText(
            "zhe", selectedRange: NSRange(location: 3, length: 0), replacementRange: insertion)

        func switchLayout(_ paired: Bool) async throws {
            defaults.set(paired, forKey: "practice.pairedLines")
            let deadline = ContinuousClock.now + .seconds(2)
            while (editor.pairedView != nil) != paired && ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(16))
            }
            #expect((editor.pairedView != nil) == paired)
            #expect(window.firstResponder === editor)
            #expect(workspace.session === session)
        }

        try await switchLayout(true)
        let pairs = try #require(editor.pairedView)
        #expect(!pairs.moveVertically(by: -1, extending: false))
        #expect(editor.hasMarkedText())
        #expect(session.committedText == "“")
        editor.insertText("这般", replacementRange: insertion)
        #expect(session.committedText == "“这般")
        editor.deleteBackward(nil)
        #expect(session.committedText == "“这")
        editor.insertText("般", replacementRange: insertion)
        editor.setSelectedRange(NSRange(location: 1, length: 1))

        try await switchLayout(false)
        #expect(editor.selectedRange() == NSRange(location: 1, length: 1))
        #expect(editor.string == "“这般")
        #expect(session.isRunning)
    }

    private func openEditor(_ passage: String, width: CGFloat) async throws
        -> (NSWindow, TypingTextView, PairedLinesView)
    {
        let session = PracticeSession(passageText: passage)
        let view = TypingInputView(session: session, pairedLines: true) { _ in }
            .frame(width: width, height: 260)
            .environment(\.practiceFont, NSFont.systemFont(ofSize: 21))
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.setContentSize(CGSize(width: width, height: 260))
        window.orderBack(nil)
        let editor = try #require(window.firstResponder as? TypingTextView)
        let pairs = try #require(editor.pairedView)
        let deadline = ContinuousClock.now + .seconds(2)
        while pairs.visibleRect.width < width - 20 && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(16))
        }
        return (window, editor, pairs)
    }
}
#endif
