#if os(macOS)
import SwiftUI
import Testing

@testable import TypingPractice

// Exercise the requested content size even when the display is shorter than the test window.
private final class ResizablePracticeTestWindow: NSWindow {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}

@Suite(.serialized)
@MainActor
struct LongPassageTests {
    // Each line has 29 characters, including one supplementary Unicode scalar.
    private let text =
        String(repeating: String(repeating: "字", count: 28) + "𠮷\n", count: 99)
        + String(repeating: "字", count: 30)

    @Test(
        "A partial Chinese paragraph wraps with the passage even after half-width mistakes",
        arguments: [520, 620, 676], [false, true])
    func alignPartialParagraph(width: CGFloat, useHalfWidth: Bool) async throws {
        let passage = "“这般的么？”\n一张高鼻子的，眼光锐利的脸，这脸把稍带讽意的微笑，浮在唇上，凝然地看着吕马童的眉间，这样说了。吕马童不知何故，稍稍狼狈似的。"
        let session = PracticeSession(passageText: passage)
        var referenceLength = 0
        let view = VStack {
            PassageTextView(session: session, attemptID: 0)
                .onPreferenceChange(Text.LayoutKey.self) { layouts in
                    guard let layout = layouts.first?.layout, layout.count >= 2 else { return }
                    // Each character on this line is a single Chinese glyph.
                    referenceLength = layout[1].reduce(0) { $0 + $1.count }
                }
            TypingInputView(session: session) { _ in }
        }
        .frame(width: width, height: 480)
        .environment(\.practiceFont, NSFont.systemFont(ofSize: 21))
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.orderBack(nil)
        defer { window.orderOut(nil) }
        let editor = try #require(window.firstResponder as? TypingTextView)
        let manager = try #require(editor.textLayoutManager)
        let prefix = String(passage.prefix(41))
        let input = useHalfWidth ? prefix.replacingOccurrences(of: "，", with: ",") : prefix
        let typedLine = try #require(input.split(separator: "\n").last)

        editor.insertText(input, replacementRange: NSRange(location: NSNotFound, length: 0))
        try await waitUntil { referenceLength > 0 }
        manager.ensureLayout(for: manager.documentRange)

        let lastCharacter = try #require(
            manager.location(manager.documentRange.endLocation, offsetBy: -1))
        let paragraph = try #require(manager.textLayoutFragment(for: lastCharacter))
        let firstLine = try #require(paragraph.textLineFragments.first)
        #expect(firstLine.characterRange.length == min(referenceLength, typedLine.utf16.count))
        #expect(editor.string == input)
        #expect(session.correctCharacterCount == 41 - input.count { $0 == "," })
        let style = try #require(editor.typingAttributes[.paragraphStyle] as? NSParagraphStyle)
        #expect(style.lineSpacing == AppTheme.practiceLineSpacing)
        #expect(style.lineBreakStrategy.isEmpty)

        // A single snapshot can miss a line that briefly shrinks, then fills up again.
        let selection = NSRange(location: NSNotFound, length: 0)
        for character in passage.dropFirst(prefix.count).prefix(6) {
            editor.setMarkedText(
                "zh", selectedRange: NSRange(location: 2, length: 0), replacementRange: selection)
            editor.insertText(String(character), replacementRange: selection)
            manager.ensureLayout(for: manager.documentRange)

            let end = try #require(
                manager.location(manager.documentRange.endLocation, offsetBy: -1))
            let updatedParagraph = try #require(manager.textLayoutFragment(for: end))
            #expect(
                updatedParagraph.textLineFragments.first?.characterRange.length == referenceLength)
        }
    }

    @Test("Term underlines bridge highlights and count supplementary ideographs only once")
    func underlineMixedTerms() async throws {
        let terms = ["喜好", "𠮷", "風景"]
        let session = PracticeSession(passage: Passage(practiceTerms: terms))
        session.updateCommittedText("喜错𠮷風")
        var marks: [CGRect] = []
        let view = PassageTextView(session: session, attemptID: 0)
            .frame(width: 300, height: 180)
            .onPreferenceChange(Text.LayoutKey.self) { layouts in
                guard let layout = layouts.first?.layout else { return }
                marks = layout.termUnderlines(for: terms)
            }

        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.orderBack(nil)
        defer { window.orderOut(nil) }
        try await waitUntil { !marks.isEmpty }

        try #require(marks.count == 3)
        #expect(marks[0].maxX < marks[1].minX)
        #expect(marks[1].maxX < marks[2].minX)
        #expect(marks[0].width > marks[1].width)
        #expect(marks[2].width > marks[1].width)
    }

    @Test("A wrapped term has one continuous underline on each visual line")
    func underlineWrappedTerm() async throws {
        let terms = [String(repeating: "字", count: 20)]
        let session = PracticeSession(passage: Passage(practiceTerms: terms))
        session.updateCommittedText("字字")
        var lineCount = 0
        var marks: [CGRect] = []
        let view = PassageTextView(session: session, attemptID: 0)
            .frame(width: 120, height: 240)
            .onPreferenceChange(Text.LayoutKey.self) { layouts in
                guard let layout = layouts.first?.layout else { return }
                lineCount = layout.count
                marks = layout.termUnderlines(for: terms)
            }

        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.orderBack(nil)
        defer { window.orderOut(nil) }
        try await waitUntil { lineCount > 1 }

        #expect(marks.count == lineCount)
        #expect(marks.allSatisfy { $0.width > 0 })
        #expect(Set(marks.map(\.minY)).count == lineCount)
    }

    @Test("Only explicit returns get a mark when a highlighted paragraph wraps")
    func markExplicitLineBreaks() async throws {
        let paragraph = String(repeating: "字", count: 24)
        let session = PracticeSession(passageText: "\(paragraph)\r\n你好👋\n末行")
        session.updateCommittedText(paragraph)
        var lineCount = 0
        var markedLines: [Int] = []
        let view = PassageTextView(session: session, attemptID: 0)
            .frame(width: 160, height: 300)
            .onPreferenceChange(Text.LayoutKey.self) { layouts in
                guard let layout = layouts.first?.layout else { return }
                lineCount = layout.count
                markedLines = layout.linesEndingInNewline
            }

        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.orderBack(nil)
        defer { window.orderOut(nil) }
        try await waitUntil { lineCount > 3 }

        #expect(markedLines == [lineCount - 3, lineCount - 2])
    }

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

    @Test(
        "The fifth row counts even when only part of it fits",
        arguments: [CGFloat(158.5), 168])
    func turnPassagePage(height: CGFloat) async throws {
        let line = "一二三四五六七八九十"
        let lines = Array(repeating: line, count: 8)
        let passage = lines.joined(separator: "\n")
        let session = PracticeSession(passageText: passage)
        var viewport = CGRect.zero
        var contentHeight: CGFloat = 0
        var showsHint = false
        let view = PassageTextView(session: session, attemptID: 0)
            .frame(width: 500, height: height)
            .onPreferenceChange(PassagePageTurnHint.self) { showsHint = $0 }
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
        let lineLength = line.count + 1
        #expect(!showsHint)

        session.updateCommittedText(String(passage.prefix(3 * lineLength - 2)))

        try await waitUntil { showsHint }
        #expect(viewport.minY == 0)

        session.updateCommittedText(String(passage.prefix(3 * lineLength)))

        try await waitUntil { abs(viewport.minY - 2 * lineHeight) <= 1 && !showsHint }

        session.updateCommittedText(String(passage.prefix(5 * lineLength - 2)))

        try await waitUntil { showsHint }

        session.updateCommittedText(String(passage.prefix(5 * lineLength)))

        try await waitUntil { abs(viewport.minY - 4 * lineHeight) <= 1 && !showsHint }

        session.movePassageCursor(to: 2 * lineLength)

        try await waitUntil { abs(viewport.minY - lineHeight) <= 1 }
        #expect(!showsHint)

        session.movePassageCursor(to: 0)

        try await waitUntil { viewport.minY == 0 }
    }

    /// These tests read the split panel's SwiftUI layout, regardless of the user's saved mode.
    private func splitPracticeView() throws -> some View {
        let defaults = try #require(UserDefaults(suiteName: "LongPassageTests-\(UUID().uuidString)"))
        return PracticeView(workspace: .forTesting()).defaultAppStorage(defaults)
    }

    @Test("Widening a wrapped line keeps its warning until the next page")
    func preservePageTurnHintAcrossWidthChanges() async throws {
        var showsHint = false
        var viewport = CGRect.zero
        var charactersPerLine = 0
        let view = try splitPracticeView()
            .onPreferenceChange(Text.LayoutKey.self) { layouts in
                // This passage uses one glyph per character. Measure its actual wrapping.
                guard let firstLine = layouts.first(where: { $0.layout.count > 3 })?.layout.first
                else { return }
                charactersPerLine = firstLine.reduce(0) { $0 + $1.count }
            }
            .onPreferenceChange(PassagePageTurnHint.self) { showsHint = $0 }
            .onScrollGeometryChange(for: CGRect.self) {
                $0.visibleRect
            } action: { _, rect in
                viewport = rect
            }
        let window = ResizablePracticeTestWindow(
            contentViewController: NSHostingController(rootView: view))
        let narrowSize = WindowConfiguration.minimumSize
        let wideSize = CGSize(
            width: WindowConfiguration.defaultSize.width, height: narrowSize.height)
        window.setContentSize(narrowSize)
        window.orderBack(nil)
        defer { window.orderOut(nil) }
        let passage = String(repeating: "字", count: 500)
        let editor = try #require(window.firstResponder as? TypingTextView)
        editor.onLoad?(passage)
        try await waitUntil {
            (window.firstResponder as? TypingTextView)?.session?.passage.text == passage
                && viewport.height > 0 && charactersPerLine > 0
        }
        let session = try #require((window.firstResponder as? TypingTextView)?.session)
        let narrowLineLength = charactersPerLine
        let secondLineMidpoint = narrowLineLength + narrowLineLength / 2
        session.updateCommittedText(String(passage.prefix(secondLineMidpoint)))

        try await waitUntil { showsHint }
        #expect(viewport.minY == 0)
        let initialViewportSize = viewport.size

        window.setContentSize(wideSize)

        try await waitUntil { viewport.width > initialViewportSize.width && showsHint }
        #expect(viewport.minY == 0)
        #expect(session.cursorPosition == secondLineMidpoint)

        // The cursor now sits in the first half of the wider line.
        session.updateCommittedText(String(passage.prefix(secondLineMidpoint + 1)))
        window.setContentSize(CGSize(width: wideSize.width, height: wideSize.height + 400))

        try await waitUntil { !showsHint && viewport.height > initialViewportSize.height }

        window.setContentSize(narrowSize)

        try await waitUntil { viewport.size == initialViewportSize && showsHint }

        session.updateCommittedText(String(passage.prefix(2 * narrowLineLength + 1)))

        try await waitUntil { viewport.minY > 0 && !showsHint }
    }

    @Test("Resizing both panels preserves the new page after a jump across wrapped lines")
    func resizePracticeWindow() async throws {
        var viewport = CGRect.zero
        let view = try splitPracticeView()
            .onScrollGeometryChange(for: CGRect.self) {
                $0.visibleRect
            } action: { _, rect in
                viewport = rect
            }
        let window = ResizablePracticeTestWindow(
            contentViewController: NSHostingController(rootView: view))
        let defaultSize = WindowConfiguration.defaultSize
        window.setContentSize(WindowConfiguration.minimumSize)
        window.orderBack(nil)
        defer { window.orderOut(nil) }
        let passage = String(repeating: "字", count: 1_000)
        let editor = try #require(window.firstResponder as? TypingTextView)
        editor.onLoad?(passage)
        try await waitUntil {
            (window.firstResponder as? TypingTextView)?.session?.passage.text == passage
                && viewport.height > 0
        }
        let activeEditor = try #require(window.firstResponder as? TypingTextView)
        let input = try #require(activeEditor.enclosingScrollView)
        let compactSize = viewport.size
        let compactInputHeight = input.bounds.height
        window.setContentSize(CGSize(width: defaultSize.width, height: defaultSize.height + 240))
        try await waitUntil {
            viewport.width > compactSize.width && viewport.height > compactSize.height
                && input.bounds.height > compactInputHeight
        }
        let initialSize = viewport.size
        activeEditor.session?.updateCommittedText(String(passage.prefix(500)))
        try await waitUntil { viewport.size == initialSize && viewport.minY > 0 }
        let tallViewport = viewport
        let tallInputHeight = input.bounds.height

        window.setContentSize(defaultSize)

        try await waitUntil {
            viewport.width == tallViewport.width && viewport.height < tallViewport.height
                && abs(viewport.minY - tallViewport.minY) <= 1
                && input.bounds.height < tallInputHeight
        }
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
        let editor = TypingTextView()
        editor.session = session
        let prefix = String(text.prefix(position))
        editor.string = prefix
        editor.setSelectedRange(NSRange(location: prefix.utf16.count, length: 0))
        session.updateCommittedText(prefix)
        let coordinator = TypingInputView.Coordinator(session: session)
        defer { _ = coordinator }
        editor.delegate = coordinator
        editor.textStorage?.delegate = coordinator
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
