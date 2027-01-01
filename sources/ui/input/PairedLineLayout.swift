#if os(macOS)
import AppKit
import CoreText

/// Typeset the full passage once per width and font. The input can never move a line break.
/// Slots use the same extended grapheme indices as scoring, even for multi-scalar characters.
struct PairedLineLayout {
    struct Row {
        let range: Range<Int>
        let line: CTLine
        let originY: CGFloat
    }

    let font: NSFont
    let width: CGFloat
    let lineHeight: CGFloat
    let stride: CGFloat
    let inputOffset: CGFloat
    static let pairSpacing: CGFloat = 16
    let baseline: CGFloat
    let characters: [Character]
    private(set) var rows: [Row] = []
    private(set) var slots: [CGRect] = []
    private(set) var rowIndices: [Int] = []

    init(passage: String, width: CGFloat, font: NSFont) {
        self.width = width
        self.font = font
        characters = Array(passage)
        lineHeight = ceil(font.ascender - font.descender + font.leading) + 2
        baseline = ceil(font.ascender) + 1
        inputOffset = lineHeight + 6
        stride = inputOffset + lineHeight + Self.pairSpacing
        let source = NSAttributedString(
            string: passage,
            attributes: [
                .font: font,
                .ligature: 0,
                NSAttributedString.Key(kCTLanguageAttributeName as String): AppTheme
                    .practiceLayoutLanguage,
                NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
            ])
        let typesetter = CTTypesetterCreateWithAttributedString(source)
        var start = 0
        while start < source.length {
            // Leave a margin for explicit returns and the scroll indicator.
            let length = CTTypesetterSuggestLineBreak(typesetter, start, max(1, width - 24))
            let first = slots.count
            var end = start
            repeat {
                end += characters[slots.count].utf16.count
                slots.append(.zero)
            } while end < start + length
            let line = CTTypesetterCreateLine(
                typesetter, CFRange(location: start, length: end - start))
            let y = CGFloat(rows.count) * stride
            let range = first..<slots.count
            var offset = start
            for index in range {
                let x = CTLineGetOffsetForStringIndex(line, offset, nil)
                offset += characters[index].utf16.count
                let next = CTLineGetOffsetForStringIndex(line, offset, nil)
                let advance = characters[index].isNewline ? 16 : abs(next - x)
                slots[index] = CGRect(x: min(x, next), y: y, width: advance, height: lineHeight)
                rowIndices.append(rows.count)
            }
            rows.append(Row(range: range, line: line, originY: y))
            start = end
        }
    }

    func inputRect(at index: Int) -> CGRect {
        slots[index].offsetBy(dx: 0, dy: inputOffset)
    }

    /// Keep both halves of the active pair visible even after a large IME commit or resize.
    func page(for position: Int, viewport size: CGSize, previousTop: CGFloat)
        -> (top: CGFloat, height: CGFloat, warn: Bool)
    {
        let row = rowIndices[position]
        // Round the viewport down to whole pairs so paging cannot leave half a row on top.
        let capacity = max(1, Int((size.height + Self.pairSpacing) / stride))
        let visibleHeight =
            CGFloat(capacity) * stride - Self.pairSpacing + PassageScroll.cursorClearance
        let first = min(
            max(0, rows.count - capacity), max(0, Int((previousTop / stride).rounded())))
        var visible = CGRect(
            x: 0, y: CGFloat(first) * stride, width: size.width, height: visibleHeight)
        if let offset = page(at: row).calculateOffset(in: visible) {
            visible.origin.y = (offset / stride).rounded(.up) * stride
        }
        let height = CGFloat(max(0, rows.count - capacity)) * stride + size.height
        let range = rows[row].range
        let nextPage = page(at: row + 1)
        let nextOffset = nextPage.calculateOffset(in: visible)
        let warn =
            nextPage.nextLine != nil && (nextOffset ?? 0) > visible.minY
            && position - range.lowerBound >= range.count / 2
        return (visible.minY, max(height, visible.minY + size.height), warn)
    }

    private func page(at row: Int) -> PassageScroll {
        func frame(_ index: Int) -> CGRect? {
            guard rows.indices.contains(index) else { return nil }
            return CGRect(
                x: 0, y: rows[index].originY, width: width, height: stride - Self.pairSpacing)
        }
        return PassageScroll(
            previousLine: frame(row - 1), cursorLine: frame(row) ?? .zero,
            nextLine: frame(row + 1), secondLineAhead: frame(row + 2))
    }

    /// Keep an arrow move on the requested row even when a soft wrap leaves space at its end.
    func insertionIndex(from position: Int, movingBy delta: Int, atX x: CGFloat) -> Int {
        guard !slots.isEmpty else { return 0 }
        let row = rowIndices[min(position, slots.count - 1)] + delta
        if row < 0 { return 0 }
        if row >= rows.count { return slots.count }
        let target = insertionIndex(at: CGPoint(x: x, y: rows[row].originY + inputOffset))
        let end = rows[row].range.upperBound
        return end == slots.count ? target : min(target, end - 1)
    }

    func insertionIndex(at point: CGPoint) -> Int {
        let row = min(max(0, Int(point.y / stride)), rows.count - 1)
        guard row >= 0 else { return 0 }
        let range = rows[row].range
        return range.first { point.x < slots[$0].midX || characters[$0].isNewline }
            ?? range.upperBound
    }
}
#endif
