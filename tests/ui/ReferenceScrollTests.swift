import CoreGraphics
import Testing

@testable import TypingPractice

@MainActor
struct ReferenceScrollTests {
    private let viewport = CGRect(x: 0, y: 100, width: 500, height: 120)

    @Test("A fully visible cursor leaves manual scrolling undisturbed")
    func preserveVisiblePosition() {
        let line = CGRect(x: 0, y: 192, width: 300, height: 20)

        let scrollOffset = ReferenceScroll.calculateOffset(
            for: line, visibleRect: viewport, panelHeight: viewport.height
        )

        #expect(scrollOffset == nil)
    }

    @Test("A clipped cursor scrolls ahead by one line")
    func revealClippedPointer() {
        let line = CGRect(x: 0, y: 193, width: 300, height: 20)

        let scrollOffset = ReferenceScroll.calculateOffset(
            for: line, visibleRect: viewport, panelHeight: viewport.height
        )

        #expect(scrollOffset == 129)
    }

    @Test(
        "Scrolling upward reveals the line without passing the top", arguments: [CGFloat(-2), 80])
    func revealLineAboveViewport(_ lineTop: CGFloat) {
        let line = CGRect(x: 0, y: lineTop, width: 300, height: 20)

        let scrollOffset = ReferenceScroll.calculateOffset(
            for: line, visibleRect: viewport, panelHeight: viewport.height
        )

        #expect(scrollOffset == max(0, lineTop))
    }
}
