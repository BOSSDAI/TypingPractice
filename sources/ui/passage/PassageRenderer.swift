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
}

/// Draws the cursor and explicit line breaks without inserting extra characters.
struct PassageRenderer: TextRenderer {
    func draw(layout textLayout: Text.Layout, in context: inout GraphicsContext) {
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
