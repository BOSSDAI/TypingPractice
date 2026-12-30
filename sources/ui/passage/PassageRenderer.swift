import SwiftUI

/// Marks the text from the cursor onward without adding characters to the passage.
struct PassageCursorTarget: TextAttribute {
    let isLineBreak: Bool
}

extension Text.Layout.Line {
    fileprivate var firstCharacterIndex: Text.Layout.CharacterIndex? {
        first?.first?.characterIndices.first
    }
}

extension Text.Layout {
    /// Visual lines followed by an explicit return, excluding soft wraps and the final line.
    var linesEndingInNewline: [Int] {
        // SwiftUI restarts character indices at each paragraph, even when the text is styled.
        guard let start = first?.firstCharacterIndex else { return [] }
        return indices.dropFirst().compactMap { index in
            self[index].firstCharacterIndex == start ? index - 1 : nil
        }
    }

    /// Returns one underline per visible term fragment, joining runs split by typing highlights.
    func termUnderlines(for terms: [String]) -> [CGRect] {
        var termLengths = terms.lazy.map(\.count).makeIterator()
        var remaining = 0
        var previousIndex: CharacterIndex?
        var marks: [CGRect] = []
        for line in self {
            let bounds = line.typographicBounds.rect
            let inset = bounds.height * 0.12
            var start = bounds.minX
            for glyph in line.joined() {
                guard let index = glyph.characterIndices.first, index != previousIndex else {
                    continue
                }
                previousIndex = index
                if remaining == 0 {
                    guard let length = termLengths.next() else { return marks }
                    remaining = length
                    start = glyph.typographicBounds.rect.minX + inset
                }
                remaining -= 1
                if remaining == 0 {
                    let end = glyph.typographicBounds.rect.maxX - inset
                    marks.append(
                        CGRect(x: start, y: bounds.maxY + 1, width: end - start, height: 2))
                }
            }
            // Let the underline reach the line edge when the same term continues below.
            if remaining > 0 {
                marks.append(
                    CGRect(x: start, y: bounds.maxY + 1, width: bounds.maxX - start, height: 2))
            }
        }
        return marks
    }
}

/// Draws term boundaries, the cursor and explicit returns without inserting characters.
struct PassageRenderer: TextRenderer {
    let practiceTerms: [String]?

    func draw(layout textLayout: Text.Layout, in context: inout GraphicsContext) {
        if let practiceTerms {
            var marks = Path()
            for rect in textLayout.termUnderlines(for: practiceTerms) {
                marks.addRoundedRect(in: rect, cornerSize: CGSize(width: 1, height: 1))
            }
            context.fill(marks, with: .color(.primary.opacity(0.32)))
        }

        var isCursorDrawn = false
        for line in textLayout {
            context.draw(line)
            // Use the first marked part so the pointer follows the cursor as lines wrap.
            guard !isCursorDrawn,
                let cursorRun = line.first(where: {
                    $0[PassageCursorTarget.self] != nil
                })
            else {
                continue
            }
            let bounds = cursorRun.typographicBounds.rect
            let cursorTipX =
                cursorRun[PassageCursorTarget.self]?.isLineBreak == true ? bounds.maxX : bounds.minX
            let cursorTipY = line.typographicBounds.rect.maxY
            var cursorPath = Path()
            cursorPath.move(to: CGPoint(x: cursorTipX, y: cursorTipY))
            cursorPath.addLine(to: CGPoint(x: cursorTipX - 4, y: cursorTipY + 6))
            cursorPath.addLine(to: CGPoint(x: cursorTipX + 4, y: cursorTipY + 6))
            cursorPath.closeSubpath()
            context.fill(cursorPath, with: .color(.blue))
            isCursorDrawn = true
        }

        let breaks = textLayout.linesEndingInNewline
        guard !breaks.isEmpty else { return }
        let mark = context.resolve(
            Text(Image(systemName: "return")).font(.system(size: 12))
                .foregroundStyle(.secondary.opacity(0.6)))
        for index in breaks {
            let bounds = textLayout[index].typographicBounds.rect
            context.draw(mark, at: CGPoint(x: bounds.maxX + 3, y: bounds.midY), anchor: .leading)
        }
    }
}
