import CoreGraphics

/// Uses the same character boxes for drawing, pointer snapping and wrapped selections.
struct ReviewPassageLayout {
    struct Cell: Identifiable {
        let range: Range<Int>
        let frame: CGRect
        var id: Int { range.lowerBound }
        var isOmission: Bool { range.count > 1 }
    }

    struct Segment: Identifiable {
        let selection: ReviewSelection
        let frame: CGRect
        let id: Int
    }

    let cells: [Cell]
    let omissionButtons: [Cell]
    let height: CGFloat
    private let rowHeight: CGFloat

    init(draft: MistakeReviewDraft, width: CGFloat, fontSize: CGFloat) {
        let advance = ceil(fontSize + 4)
        let lineHeight = ceil(fontSize + 12)
        rowHeight = lineHeight + 24
        var gaps = Dictionary(uniqueKeysWithValues: draft.omissions.map { ($0.lowerBound, $0) })
        var buttons: [Cell] = []
        let words = Dictionary(uniqueKeysWithValues: draft.original.map { ($0.id, $0.range.count) })
        var result: [Cell] = []
        var x: CGFloat = 0
        var y: CGFloat = 12
        var position = 0
        while position < draft.characters.count {
            let character = draft.characters[position]
            let gap = gaps.removeValue(forKey: position)
            if let gap, draft.expanded.contains(position), !draft.canCollapse(gap) { continue }
            if character.isNewline && gap == nil {
                if x > 0 { y += rowHeight }
                x = 0
                position += 1
                continue
            }
            let range = gap ?? position..<(position + 1)
            let cellWidth = gap != nil ? advance * 1.5 : character.isASCII ? advance * 0.6 : advance
            // Keep a short prediction together when possible. User edits never reflow the line.
            let wordWidth = CGFloat(words[position, default: 0]) * advance
            let needed = wordWidth <= width ? max(cellWidth, wordWidth) : cellWidth
            if x > 0 && x + needed > width {
                y += rowHeight
                x = 0
            }
            let frame = CGRect(x: x, y: y, width: cellWidth, height: lineHeight)
            let cell = Cell(range: range, frame: frame)
            x += cellWidth
            if gap != nil {
                buttons.append(cell)
                // Keep the button in place and lay out the revealed text immediately after it.
                if draft.expanded.contains(position) { continue }
            }
            result.append(cell)
            position = range.upperBound
            if gap != nil && draft.characters[range].contains(where: \.isNewline) {
                y += rowHeight
                x = 0
            }
        }
        cells = result
        omissionButtons = buttons
        height = (result.last?.frame.maxY ?? 0) + 12
    }

    /// A selection can have a separate outline on each line, with just two outer handles.
    func segments(for selections: [ReviewSelection]) -> [Segment] {
        var result: [Segment] = []
        var index = 0
        for term in selections {
            while index < cells.count && cells[index].id < term.id { index += 1 }
            while index < cells.count && cells[index].id < term.range.upperBound {
                let first = cells[index]
                var frame = first.frame
                index += 1
                while index < cells.count, cells[index].id < term.range.upperBound,
                    cells[index].frame.minY == frame.minY
                {
                    frame = frame.union(cells[index].frame)
                    index += 1
                }
                result.append(Segment(selection: term, frame: frame, id: first.id))
            }
        }
        return result
    }

    /// Snaps to the nearest boundary on the pointer's line, even beyond a short line's end.
    func boundary(at point: CGPoint) -> Int {
        let row = max(0, floor(point.y / rowHeight))
        let line = cells.filter { floor($0.frame.midY / rowHeight) == row }
        return line.first(where: { point.x < $0.frame.midX })?.id
            ?? line.last?.range.upperBound ?? cells.last?.range.upperBound ?? 0
    }
}
