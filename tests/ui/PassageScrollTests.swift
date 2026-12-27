import CoreGraphics
import Testing

@testable import TypingPractice

@MainActor
struct PassageScrollTests {
    private let lines = PassageScroll(
        previousLine: CGRect(x: 0, y: 80, width: 300, height: 22),
        cursorLine: CGRect(x: 0, y: 110, width: 300, height: 20),
        nextLine: CGRect(x: 0, y: 138, width: 300, height: 30))

    @Test("Keep a fully visible group of lines in place")
    func preserveVisiblePosition() {
        let viewport = CGRect(x: 0, y: 60, width: 500, height: 120)

        let offset = lines.calculateOffset(in: viewport)

        #expect(offset == nil)
    }

    @Test(
        "Reveal the next line even when the cursor itself is visible",
        arguments: [CGFloat(100), 120, 150])
    func showNextLine(height: CGFloat) {
        let viewport = CGRect(x: 0, y: 10, width: 500, height: height)

        let offset = lines.calculateOffset(in: viewport)

        #expect(offset == 168 - height)
    }

    @Test("Moving back reveals the entire preceding line")
    func showPreviousLine() {
        let viewport = CGRect(x: 0, y: 95, width: 500, height: 120)

        let offset = lines.calculateOffset(in: viewport)

        #expect(offset == 80)
    }

    @Test(
        "A short viewport prioritizes the next line, then the cursor alone",
        arguments: [(CGFloat(60), CGFloat(108)), (40, 98)])
    func fitShortViewport(height: CGFloat, expected: CGFloat) {
        let viewport = CGRect(x: 0, y: 0, width: 500, height: height)

        let offset = lines.calculateOffset(in: viewport)

        #expect(offset == expected)
    }

    @Test("The last line leaves room for the cursor without requesting another line")
    func showLastLine() {
        let lastLine = PassageScroll(
            previousLine: lines.previousLine, cursorLine: lines.cursorLine,
            nextLine: nil)
        let viewport = CGRect(x: 0, y: 10, width: 500, height: 120)

        let offset = lastLine.calculateOffset(in: viewport)

        #expect(offset == 18)
    }
}
