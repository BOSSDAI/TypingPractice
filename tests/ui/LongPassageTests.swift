#if os(macOS)
import SwiftUI
import Testing

@testable import TypingPractice

@MainActor
struct LongPassageTests {
    // Each line has 29 characters, including one supplementary Unicode scalar.
    private let text =
        String(repeating: String(repeating: "字", count: 28) + "𠮷\n", count: 99)
        + String(repeating: "字", count: 30)

    @Test("The passage viewport follows the cursor through a long exercise and back to the start")
    func scrollThroughLongPassage() async throws {
        let session = PracticeSession(passageText: text)
        var viewport = CGRect.zero
        var contentHeight: CGFloat = 0
        let view = PassageTextView(session: session, attemptID: 0)
            .frame(width: 600, height: 160)
            .onScrollGeometryChange(for: ScrollGeometry.self) {
                $0
            } action: { _, geometry in
                viewport = geometry.visibleRect
                contentHeight = geometry.contentSize.height
            }
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.orderBack(nil)
        defer { window.orderOut(nil) }

        try await waitUntil { contentHeight > viewport.height && viewport.height > 0 }

        #expect(viewport.minY == 0)

        session.updateCommittedText(String(text.prefix(1_500)))

        try await waitUntil { viewport.contains(CGPoint(x: 10, y: contentHeight / 2)) }

        session.updateCommittedText(String(text.prefix(2_999)))

        try await waitUntil { viewport.maxY >= contentHeight - 1 }

        session.movePassageCursor(to: 0)

        try await waitUntil { viewport.minY == 0 }
    }

    @Test("The next line is visible before typing the last character of the current line")
    func keepNeighboringLinesVisible() async throws {
        let line = "一二三四五六七八九十"
        let lines = Array(repeating: line, count: 10)
        let session = PracticeSession(passageText: lines.joined(separator: "\n"))
        var viewport = CGRect.zero
        var contentHeight: CGFloat = 0
        let view = PassageTextView(session: session, attemptID: 0)
            .frame(width: 500, height: 120)
            .onScrollGeometryChange(for: ScrollGeometry.self) {
                $0
            } action: { _, geometry in
                viewport = geometry.visibleRect
                contentHeight = geometry.contentSize.height
            }
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.orderBack(nil)
        defer { window.orderOut(nil) }
        try await waitUntil { contentHeight > viewport.height && viewport.height > 0 }
        let lineHeight = contentHeight / CGFloat(lines.count)
        let thirdLineEnd = 2 * (line.count + 1) + line.count - 1

        session.updateCommittedText(String(session.passage.text.prefix(thirdLineEnd)))

        try await waitUntil { viewport.maxY >= 4 * lineHeight - PassageScroll.cursorClearance }
        #expect(viewport.minY <= lineHeight)

        session.updateCommittedText(String(session.passage.text.prefix(8 * (line.count + 1))))
        try await waitUntil { viewport.maxY >= contentHeight - PassageScroll.cursorClearance }

        session.movePassageCursor(to: thirdLineEnd)

        try await waitUntil { viewport.minY <= lineHeight }
        #expect(viewport.maxY >= 4 * lineHeight - PassageScroll.cursorClearance)
    }

    @Test("Resizing both panels keeps the next wrapped line in view without another keystroke")
    func resizePracticeWindow() async throws {
        var viewport = CGRect.zero
        let view = PracticeView()
            .onScrollGeometryChange(for: CGRect.self) {
                $0.visibleRect
            } action: { _, rect in
                viewport = rect
            }
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        let defaultSize = WindowConfiguration.defaultSize
        window.setContentSize(CGSize(width: defaultSize.width, height: defaultSize.height + 240))
        window.orderBack(nil)
        defer { window.orderOut(nil) }
        // The hosting controller may report the minimum window layout first.
        try await waitUntil { viewport.width > WindowConfiguration.minimumSize.width }
        let initialSize = viewport.size
        let passage = String(repeating: "字", count: 1_000)
        let editor = try #require(window.firstResponder as? PracticeEditor)
        editor.onLoad?(passage)
        try await waitUntil {
            (window.firstResponder as? PracticeEditor)?.session?.passage.text == passage
                && viewport.size == initialSize
        }
        let activeEditor = try #require(window.firstResponder as? PracticeEditor)
        let input = try #require(activeEditor.enclosingScrollView)
        activeEditor.session?.updateCommittedText(String(passage.prefix(500)))
        try await waitUntil { viewport.size == initialSize && viewport.minY > 0 }
        let tallViewport = viewport
        let tallInputHeight = input.bounds.height

        window.setContentSize(defaultSize)

        try await waitUntil {
            viewport.width == tallViewport.width && viewport.height < tallViewport.height
                && viewport.maxY >= tallViewport.maxY - 1
        }
        #expect(input.bounds.height < tallInputHeight)
        #expect(activeEditor.session?.cursorPosition == 500)
    }

    private func waitUntil(
        _ condition: () -> Bool,
        sourceLocation: SourceLocation = #_sourceLocation
    ) async throws {
        let deadline = ContinuousClock.now + .seconds(2)
        while !condition() && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        try #require(condition(), sourceLocation: sourceLocation)
    }

    @Test(
        "Composition, correction and scoring in a 3,000-character exercise",
        arguments: [0, 1_500, 2_998])
    func correctComposedText(at position: Int) throws {
        let session = PracticeSession(passageText: text)
        let editor = PracticeEditor()
        let coordinator = TypingInputView.Coordinator(session: session)
        defer { _ = coordinator }
        editor.session = session
        editor.delegate = coordinator
        let prefix = String(text.prefix(position))
        editor.string = prefix
        editor.setSelectedRange(NSRange(location: prefix.utf16.count, length: 0))
        session.updateCommittedText(prefix)
        let selection = NSRange(location: NSNotFound, length: 0)
        let backspace = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: 0, context: nil, characters: "\u{7f}",
                charactersIgnoringModifiers: "\u{7f}",
                isARepeat: false, keyCode: 51))

        session.recordKeystroke()
        editor.setMarkedText(
            "zi", selectedRange: NSRange(location: 2, length: 0),
            replacementRange: selection)

        #expect(editor.hasMarkedText())
        #expect(session.committedText == prefix)
        #expect(session.cursorPosition == position)

        editor.insertText("自", replacementRange: selection)

        #expect(session.positionsEverIncorrect == [position])
        #expect(session.cursorPosition == position + 1)

        editor.keyDown(with: backspace)

        #expect(session.cursorPosition == position)
        #expect(session.committedText == prefix)
        #expect(session.makeStatisticsSnapshot().backspaceCount == 1)

        session.recordKeystroke()
        editor.insertText("字字", replacementRange: selection)

        #expect(session.correctCharacterCount == position + 2)
        #expect(session.cursorPosition == position + 2)
        #expect(session.isCompleted == (position == 2_998))
        #expect(session.makeStatisticsSnapshot().effectiveKeystrokeCount == 1)
    }
}
#endif
