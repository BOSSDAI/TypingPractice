import CoreGraphics

/// Bounds of the cursor and adjacent visual lines, including soft wraps.
struct PassageScroll: Equatable {
    static let cursorClearance: CGFloat = 8
    let previousLine: CGRect?
    let cursorLine: CGRect
    let nextLine: CGRect?
    let secondLineAhead: CGRect?

    /// Starts a new page one line above the cursor on the penultimate visible line.
    ///
    /// - Parameter viewport: The visible rectangle in passage content coordinates.
    /// - Returns: The new top edge, or `nil` if the page should stay in place.
    private func calculateForwardPageOffset(in viewport: CGRect) -> CGFloat? {
        guard let previousLine, let nextLine,
            nextLine.maxY - previousLine.minY <= viewport.height
        else {
            return nil
        }
        // Even a partially visible row counts when deciding which line is penultimate.
        if let secondLineAhead {
            guard secondLineAhead.minY >= viewport.maxY else {
                return nil
            }
        } else if nextLine.maxY <= viewport.maxY {
            return nil
        }
        // In a three-line viewport the second line is already in place.
        let pageTop = previousLine.minY.rounded(.down)
        return pageTop > viewport.minY ? pageTop : nil
    }

    /// Turns the page or restores the surrounding lines after a correction.
    ///
    /// - Parameter visibleRect: The current viewport in passage content coordinates.
    /// - Returns: The new vertical offset, or `nil` when no scrolling is needed.
    func calculateOffset(in visibleRect: CGRect) -> CGFloat? {
        guard visibleRect.height > 0, cursorLine.height > 0 else {
            return nil
        }

        if let pageTop = calculateForwardPageOffset(in: visibleRect) {
            return pageTop
        }

        var top = cursorLine.minY
        var bottom = cursorLine.maxY + Self.cursorClearance
        // In a cramped viewport, prioritize the cursor, then the upcoming line.
        if let nextLine, nextLine.maxY - top <= visibleRect.height {
            bottom = max(bottom, nextLine.maxY)
        }
        if let previousLine, bottom - previousLine.minY <= visibleRect.height {
            top = previousLine.minY
        }
        if top < visibleRect.minY {
            return max(0, top.rounded(.down))
        }
        if bottom > visibleRect.maxY {
            // Scroll positions are pixel-aligned. Rounding down could clip the last row.
            return max(0, min(top, (bottom - visibleRect.height).rounded(.up)))
        }
        return nil
    }
}
