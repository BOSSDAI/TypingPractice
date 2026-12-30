#if os(macOS)
import AppKit
import CoreText

extension TypingTextView: NSTextContentStorageDelegate, NSTextLayoutManagerDelegate {
    /// Gives TextKit the passage's glyph advances and line breaks without changing the input.
    /// Only the layout paragraph contains substitutions. Editing, copying and scoring use the
    /// original text storage, and the IME keeps control of unconfirmed characters.
    func textContentStorage(
        _ textContentStorage: NSTextContentStorage, textParagraphWith range: NSRange
    ) -> NSTextParagraph? {
        guard let storage = textContentStorage.textStorage, let session, range.length > 0 else {
            return nil
        }

        let input = storage.mutableString.substring(with: range)
        let start = storage.mutableString.substring(to: range.location).count
        let passage = session.passage.text.dropFirst(start)
        let marked = markedRange()
        var offset = 0
        var layout: NSMutableAttributedString?
        var typedGlyphs: [Int: NSAttributedString] = [:]
        for (typed, expected) in zip(input, passage) {
            let length = typed.utf16.count
            defer { offset += length }
            // TextKit requires identical UTF-16 offsets. Keep line boundaries and tabs native.
            guard typed != expected, length == 1, expected.utf16.count == 1,
                !typed.isNewline, !expected.isNewline, typed != "\t", expected != "\t",
                !NSLocationInRange(range.location + offset, marked)
            else { continue }

            // Ordinary Chinese substitutions already have the same advance and break rules.
            if typed.unicodeScalars.first?.properties.isIdeographic == true,
                expected.unicodeScalars.first?.properties.isIdeographic == true
            {
                continue
            }

            let paragraph =
                layout
                ?? NSMutableAttributedString(
                    attributedString: storage.attributedSubstring(from: range))
            layout = paragraph
            let slot = NSRange(location: offset, length: length)
            let reference = String(expected)
            paragraph.replaceCharacters(in: slot, with: reference)

            // Use the font's own full/half-width form when only the width differs.
            // For a different character, reserve the slot and draw the actual input over it.
            if String(typed).compare(reference, options: .widthInsensitive) != .orderedSame {
                let original = NSRange(location: range.location + offset, length: length)
                typedGlyphs[offset] = storage.attributedSubstring(from: original)
                paragraph.addAttribute(.foregroundColor, value: NSColor.clear, range: slot)
            }
        }

        guard let layout else { return nil }
        if typedGlyphs.isEmpty { return NSTextParagraph(attributedString: layout) }
        let paragraph = AlignedParagraph(attributedString: layout)
        paragraph.typedGlyphs = typedGlyphs
        return paragraph
    }

    /// Draws substituted characters only in paragraphs that need width adjustments.
    func textLayoutManager(
        _ textLayoutManager: NSTextLayoutManager, textLayoutFragmentFor location: NSTextLocation,
        in textElement: NSTextElement
    ) -> NSTextLayoutFragment {
        if textElement is AlignedParagraph {
            return AlignedFragment(textElement: textElement, range: textElement.elementRange)
        }
        return NSTextLayoutFragment(textElement: textElement, range: textElement.elementRange)
    }
}

private final class AlignedParagraph: NSTextParagraph {
    var typedGlyphs: [Int: NSAttributedString] = [:]
}

private final class AlignedFragment: NSTextLayoutFragment {
    override func draw(at point: CGPoint, in context: CGContext) {
        super.draw(at: point, in: context)
        guard let paragraph = textElement as? AlignedParagraph else { return }
        for line in textLineFragments {
            for index in line.characterRange.lowerBound..<line.characterRange.upperBound {
                guard let typed = paragraph.typedGlyphs[index] else { continue }
                let start = line.locationForCharacter(at: index)
                let end = line.locationForCharacter(at: index + 1)
                let width = abs(end.x - start.x)
                let glyph = CTLineCreateWithAttributedString(typed)
                let advance = CTLineGetTypographicBounds(glyph, nil, nil, nil)
                guard width > 0, advance > 0 else { continue }

                // Center narrow glyphs and compress wide ones without changing the baseline.
                let x = min(start.x, end.x) + max(0, width - advance) / 2
                context.saveGState()
                context.translateBy(
                    x: point.x + x, y: point.y + line.typographicBounds.minY + start.y)
                context.scaleBy(x: min(1, width / advance), y: -1)
                context.textMatrix = .identity
                context.textPosition = .zero
                CTLineDraw(glyph, context)
                context.restoreGState()
            }
        }
    }
}
#endif
