#if os(macOS)
import AppKit
import SwiftUI

/// A scrollable presentation of the passage and the native editor's committed text.
/// AppKit still owns editing, undo, composition, clipboard operations and scoring callbacks.
final class PairedLinesView: NSView {
    private weak var editor: TypingTextView?
    private let hint: Binding<Bool>
    private(set) var lines: PairedLineLayout?
    private var viewport = CGSize.zero
    private var lastCursor: Int?
    private var anchor = 0
    // Keep the desired column through short rows. AppKit's selection is in UTF-16.
    private struct VerticalMove {
        let x: CGFloat
        let anchor: Int
        let position: Int
        let selection: NSRange
    }
    private var verticalMove: VerticalMove?
    private let termEnds: Set<Int>
    override var isFlipped: Bool { true }

    init(editor: TypingTextView, hint: Binding<Bool>) {
        self.editor = editor
        self.hint = hint
        let passage = editor.session?.passage
        termEnds =
            passage?.practiceTerms == nil ? [] : Set(passage?.drillRanges?.map(\.upperBound) ?? [])
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel("原文")
        setAccessibilityValue(passage?.text)
    }

    required init?(coder: NSCoder) { nil }

    /// Only reflow on geometry changes. Never scroll back while the reader is browsing.
    func refresh() {
        guard let editor, let session = editor.session, let font = editor.font,
            let scroll = enclosingScrollView
        else { return }
        let size = scroll.contentSize
        guard size.width > 32, size.height > 0 else { return }
        let reflow = lines?.width != size.width || lines?.font != font
        if reflow {
            lines = PairedLineLayout(passage: session.passage.text, width: size.width, font: font)
        }
        guard let lines, !lines.rows.isEmpty else { return }
        needsDisplay = true
        if let verticalMove,
            reflow || editor.hasMarkedText() || editor.selectedRange() != verticalMove.selection
        {
            self.verticalMove = nil
        }
        let position = min(verticalMove?.position ?? session.cursorPosition, lines.slots.count - 1)
        guard reflow || viewport != size || lastCursor != position else { return }
        lastCursor = position
        viewport = size
        let top = scroll.contentView.bounds.minY
        let page = lines.page(for: position, viewport: size, previousTop: top)
        let documentSize = CGSize(width: size.width, height: page.height)
        if frame.size != documentSize { setFrameSize(documentSize) }
        if page.top != top { self.scroll(CGPoint(x: 0, y: page.top)) }
        if editor.hasMarkedText() { editor.inputContext?.invalidateCharacterCoordinates() }
        let warn = page.warn
        DispatchQueue.main.async { [weak self] in
            guard let self, hint.wrappedValue != warn else { return }
            hint.wrappedValue = warn
        }
    }

    private var markedText: NSAttributedString? {
        guard let editor, editor.hasMarkedText(), let font = lines?.font else { return nil }
        let storage = editor.string as NSString
        let range = editor.markedRange()
        guard range.location != NSNotFound, NSMaxRange(range) <= storage.length else { return nil }
        let text = storage.substring(with: range)
        return NSAttributedString(
            string: text,
            attributes: [
                .font: font, .foregroundColor: NSColor.labelColor,
                .underlineStyle: NSUnderlineStyle.single.rawValue,
            ])
    }

    var caretRect: CGRect? {
        guard let lines, let lastCursor else { return nil }
        var rect = lines.inputRect(at: lastCursor)
        rect.size.width = 2
        if let markedText {
            rect.origin.x = min(rect.minX + markedText.size().width, bounds.width - 2)
        }
        return rect
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let lines, let editor, let session = editor.session,
            let context = NSGraphicsContext.current?.cgContext
        else { return }
        let scheme: ColorScheme =
            effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? .dark : .light
        let colors = PassageHighlighter(colorScheme: scheme)
        let input = session.committedText
        let results = session.characterResults
        let selection =
            editor.selectedRange().length > 0 ? Range(editor.selectedRange(), in: input) : nil
        let first = max(0, Int(dirtyRect.minY / lines.stride))
        let end = min(lines.rows.count, Int(dirtyRect.maxY / lines.stride) + 1)
        guard first < end else { return }
        // Most edits are at the end of long passages. Walk from the nearer end.
        let start = min(lines.rows[first].range.lowerBound, session.committedCharacterCount)
        let remaining = session.committedCharacterCount - start
        var typed =
            start < remaining
            ? input.index(input.startIndex, offsetBy: start)
            : input.index(input.endIndex, offsetBy: -remaining)
        for row in lines.rows[first..<end] {
            // Echo matching runs from the same shaped line. Only actual mistakes need new glyphs.
            var matching: [CGRect] = []
            var run: CGRect = .null
            if !session.isCompleted, row.range.contains(session.cursorPosition) {
                NSColor.controlAccentColor.withAlphaComponent(0.24).setFill()
                CGRect(
                    x: 0, y: lines.inputRect(at: row.range.lowerBound).maxY + 2,
                    width: lines.width, height: 1
                ).fill()
            }
            for index in row.range {
                let slot = lines.slots[index]
                if typed < input.endIndex {
                    let result = results[index]
                    NSColor(colors.color(for: result)).setFill()
                    slot.fill()
                }
                drawAnnotations(at: index, in: slot, lines: lines)
                guard typed < input.endIndex else { continue }
                let target = lines.inputRect(at: index)
                if selection?.contains(typed) == true {
                    NSColor.selectedTextBackgroundColor.setFill()
                    target.fill()
                }
                let character = input[typed]
                if !character.isNewline
                    && (character == lines.characters[index]
                        || String(character).compare(
                            String(lines.characters[index]), options: .widthInsensitive)
                            == .orderedSame)
                {
                    run = run.union(target)
                } else {
                    if !run.isNull {
                        matching.append(run)
                        run = .null
                    }
                    drawInputGlyph(character, in: target, using: lines)
                }
                input.formIndex(after: &typed)
            }
            if !run.isNull { matching.append(run) }
            draw(row.line, baseline: row.originY + lines.baseline, in: context)
            if !matching.isEmpty {
                context.saveGState()
                context.clip(to: matching)
                context.setAlpha(0.78)
                draw(
                    row.line, baseline: row.originY + lines.baseline + lines.inputOffset,
                    in: context)
                context.restoreGState()
            }
        }
        guard !session.isCompleted, let caretRect, let lastCursor else { return }
        if let markedText {
            var rect = lines.inputRect(at: lastCursor)
            rect.size.width = min(markedText.size().width, bounds.width)
            rect.origin.x = min(rect.minX, bounds.width - rect.width)
            NSColor.textBackgroundColor.setFill()
            rect.fill()
            markedText.draw(at: rect.origin)
        }
        if window?.isKeyWindow == true, window?.firstResponder === editor,
            editor.selectedRange().length == 0
        {
            NSColor.controlAccentColor.setFill()
            caretRect.fill()
        }
    }

    private func drawAnnotations(at index: Int, in slot: CGRect, lines: PairedLineLayout) {
        if !termEnds.isEmpty {
            let inset = lines.lineHeight * 0.12
            let left = index == 0 || termEnds.contains(index) ? inset : 0
            let right = termEnds.contains(index + 1) ? inset : 0
            NSColor.labelColor.withAlphaComponent(0.32).setFill()
            CGRect(
                x: slot.minX + left, y: slot.maxY + 1,
                width: slot.width - left - right, height: 2
            ).fill()
        }
        if lines.characters[index].isNewline {
            drawReturnMark(in: slot)
        }
    }

    private func drawReturnMark(in slot: CGRect) {
        let mark = NSAttributedString(
            string: "↩",
            attributes: [
                .foregroundColor: NSColor.secondaryLabelColor,
                .font: NSFont.systemFont(ofSize: 13),
            ])
        let size = mark.size()
        mark.draw(at: CGPoint(x: slot.midX - size.width / 2, y: slot.midY - size.height / 2))
    }

    private func draw(_ line: CTLine, baseline: CGFloat, in context: CGContext) {
        context.saveGState()
        context.translateBy(x: 0, y: baseline)
        context.scaleBy(x: 1, y: -1)
        context.textMatrix = .identity
        context.textPosition = .zero
        NSColor.labelColor.setFill()
        CTLineDraw(line, context)
        context.restoreGState()
    }

    private func drawInputGlyph(_ typed: Character, in rect: CGRect, using lines: PairedLineLayout)
    {
        guard rect.width > 0, let context = NSGraphicsContext.current?.cgContext else { return }
        if typed.isNewline {
            drawReturnMark(in: rect)
            return
        }
        let glyph = CTLineCreateWithAttributedString(
            NSAttributedString(
                string: String(typed),
                attributes: [
                    .font: lines.font,
                    .foregroundColor: NSColor.labelColor.withAlphaComponent(0.78),
                ]))
        let advance = CTLineGetTypographicBounds(glyph, nil, nil, nil)
        guard advance > 0 else { return }
        context.saveGState()
        context.translateBy(
            x: rect.minX + max(0, rect.width - advance) / 2, y: rect.minY + lines.baseline)
        context.scaleBy(x: min(1, rect.width / advance), y: -1)
        context.textMatrix = .identity
        context.textPosition = .zero
        CTLineDraw(glyph, context)
        context.restoreGState()
    }

    /// Moves the active selection end using visible rows. Return false for native IME handling.
    func moveVertically(by delta: Int, extending: Bool) -> Bool {
        guard let editor, editor.isSelectable, !editor.hasMarkedText(),
            let session = editor.session,
            let lines, !lines.slots.isEmpty
        else { return false }
        let input = session.committedText
        let selection = editor.selectedRange()
        guard let range = Range(selection, in: input) else { return false }
        let previous = verticalMove?.selection == selection ? verticalMove : nil
        let edge = delta < 0 ? range.lowerBound : range.upperBound
        let position = previous?.position ?? input[..<edge].count
        let x =
            previous?.x
            ?? (position < lines.slots.count
                ? lines.slots[position].minX : lines.slots[lines.slots.count - 1].maxX)
        let target = lines.insertionIndex(from: position, movingBy: delta, atX: x)
        let next = min(target, session.committedCharacterCount)
        let offset = input.prefix(next).utf16.count
        let fixedEnd = previous?.anchor ?? (delta < 0 ? NSMaxRange(selection) : selection.location)
        let anchor = extending ? fixedEnd : offset
        let updated = NSRange(min(anchor, offset)..<max(anchor, offset))

        verticalMove = VerticalMove(x: x, anchor: anchor, position: next, selection: updated)
        editor.setSelectedRange(updated)
        refresh()
        return true
    }

    override func mouseDown(with event: NSEvent) {
        guard let editor, editor.isSelectable, !editor.hasMarkedText() else { return }
        window?.makeFirstResponder(editor)
        verticalMove = nil
        anchor =
            event.modifierFlags.contains(.shift)
            ? editor.selectedRange().location : offset(for: event)
        mouseDragged(with: event)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let editor, editor.isSelectable, !editor.hasMarkedText() else { return }
        let end = offset(for: event)
        editor.setSelectedRange(NSRange(location: min(anchor, end), length: abs(end - anchor)))
        needsDisplay = true
    }

    private func offset(for event: NSEvent) -> Int {
        guard let lines, let session = editor?.session else { return 0 }
        let index = lines.insertionIndex(at: convert(event.locationInWindow, from: nil))
        return session.committedText.prefix(index).utf16.count
    }
}
#endif
