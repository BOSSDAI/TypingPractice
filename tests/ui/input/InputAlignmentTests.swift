#if os(macOS)
import SwiftUI
import Testing

@testable import TypingPractice

@MainActor
struct InputAlignmentTests {
    @Test(
        "Mixed-width mistakes keep the same insertion points and line breaks as correct text",
        arguments: [
            ("第一，第二。第３！完", "第一,第二.第3!完"),
            ("一A二,B三!4完", "一Ａ二，Ｂ三！４完"),
            ("中a文A测试123", "a中b文测试１２３"),
            ("甲　乙 Xy", "甲 乙　Ｘｙ"),
            ("👩‍💻甲，乙\n丙,丁", "👩‍💻甲,乙\n丙，丁"),
            ("一二三四五六七八九十一二三四五六七八九十", "一二ab五六七八九十a二三四五六七八yz"),
        ])
    func alignMistakes(passage: String, input: String) throws {
        let session = PracticeSession(passage: Passage(builtInText: passage))
        let window = makeWindow(session)
        defer { window.orderOut(nil) }
        let editor = try #require(window.firstResponder as? TypingTextView)
        let reference = try positions(of: passage, in: editor)
        editor.string = ""

        editor.insertText(input, replacementRange: NSRange(location: NSNotFound, length: 0))

        #expect(try positions(in: editor) == reference)
        #expect(editor.string == input)
        #expect(session.committedText == input)
        #expect(session.currentCorrectnessByPosition == zip(passage, input).map(==))
    }

    @Test("Width variants use the passage form on screen and keep the typed form on copy")
    func copyOriginalInput() throws {
        let passage = "甲，Ａb 1"
        let input = "甲,Aｂ　１"
        let session = PracticeSession(passageText: passage)
        let window = makeWindow(session)
        defer { window.orderOut(nil) }
        let editor = try #require(window.firstResponder as? TypingTextView)
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }

        editor.insertText(input, replacementRange: NSRange(location: NSNotFound, length: 0))
        editor.selectAll(nil)
        let copied = editor.writeSelection(to: pasteboard, types: editor.writablePasteboardTypes)
        let manager = try #require(editor.textLayoutManager)
        manager.ensureLayout(for: manager.documentRange)
        let fragment = try #require(manager.textLayoutFragment(for: manager.documentRange.location))

        #expect(copied)
        #expect(pasteboard.string(forType: .string) == input)
        #expect(fragment.textLineFragments.first?.attributedString.string == passage)
    }

    @Test("Editing before a newline realigns the shifted second paragraph")
    func shiftParagraph() throws {
        let session = PracticeSession(passageText: "甲乙\nＡb，c。")
        let window = makeWindow(session)
        defer { window.orderOut(nil) }
        let editor = try #require(window.firstResponder as? TypingTextView)
        let reference = try positions(of: "甲乙\nＡb，c", in: editor)
        editor.string = ""
        editor.insertText("甲\naＢ,ｃ", replacementRange: NSRange(location: NSNotFound, length: 0))
        _ = try positions(in: editor)

        editor.setSelectedRange(NSRange(location: 1, length: 0))
        editor.insertText("乙", replacementRange: NSRange(location: NSNotFound, length: 0))

        #expect(try positions(in: editor) == reference)
        #expect(session.cursorPosition == 2)
    }

    @Test("The IME keeps its marked text until commit, and backspace deletes the original input")
    func confirmThenDelete() throws {
        let session = PracticeSession(passageText: "我，今天")
        let window = makeWindow(session)
        defer { window.orderOut(nil) }
        let editor = try #require(window.firstResponder as? TypingTextView)
        let reference = try positions(of: "我，", in: editor)
        editor.string = ""
        let selection = NSRange(location: NSNotFound, length: 0)
        editor.insertText("我", replacementRange: selection)

        editor.setMarkedText(
            "abc", selectedRange: NSRange(location: 3, length: 0), replacementRange: selection)

        let manager = try #require(editor.textLayoutManager)
        manager.ensureLayout(for: manager.documentRange)
        let fragment = try #require(manager.textLayoutFragment(for: manager.documentRange.location))
        #expect(fragment.textLineFragments.first?.attributedString.string == "我abc")
        #expect(editor.hasMarkedText())
        #expect(session.committedText == "我")

        editor.insertText(",", replacementRange: selection)

        #expect(try positions(in: editor) == reference)
        #expect(editor.selectedRange().location == 2)
        #expect(session.committedText == "我,")

        editor.deleteBackward(nil)

        #expect(editor.string == "我")
        #expect(session.committedText == "我")
        #expect(session.cursorPosition == 1)
    }

    private func makeWindow(_ session: PracticeSession) -> NSWindow {
        let view = TypingInputView(session: session) { _ in }.frame(width: 180, height: 220)
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.orderBack(nil)
        return window
    }

    private func positions(of text: String? = nil, in editor: TypingTextView) throws -> [CGPoint] {
        if let text { editor.string = text }
        let manager = try #require(editor.textLayoutManager)
        manager.ensureLayout(for: manager.documentRange)
        var positions: [CGPoint] = []
        manager.enumerateTextLayoutFragments(from: manager.documentRange.location) { fragment in
            for line in fragment.textLineFragments {
                for index in line.characterRange.lowerBound...line.characterRange.upperBound {
                    let position = line.locationForCharacter(at: index)
                    positions.append(
                        CGPoint(
                            x: position.x,
                            y: position.y + line.typographicBounds.minY
                                + fragment.layoutFragmentFrame.minY))
                }
            }
            return true
        }
        try #require(!positions.isEmpty)
        return positions
    }
}
#endif
