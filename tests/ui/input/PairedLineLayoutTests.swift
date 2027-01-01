#if os(macOS)
import SwiftUI
import Testing

@testable import TypingPractice

@MainActor
struct PairedLineLayoutTests {
    private let passage = "春眠不觉晓，处处闻啼鸟。夜来风雨声，花落知多少。"

    @Test(
        "Pointer hit testing uses Swift character boundaries at every size", arguments: [-3, 0, 5])
    func characterSlots(step: Int) {
        let text = "𠮷，AＢ👩‍💻e\u{301}。\n第二行，半角123。\n最后一行"
        let lines = PairedLineLayout(
            passage: text, width: 160, font: AppTheme.practiceFont(sizeStep: step))

        #expect(lines.slots.count == text.count)
        #expect(lines.rows.flatMap(\.range) == Array(0..<text.count))
        for index in lines.slots.indices {
            let slot = lines.slots[index]
            let input = lines.inputRect(at: index)
            #expect(slot.minX == input.minX)
            #expect(input.width > 0)
            #expect(lines.insertionIndex(at: CGPoint(x: input.minX + 0.1, y: input.midY)) == index)
            if lines.characters[index].isNewline {
                #expect(lines.rows[lines.rowIndices[index]].range.last == index)
            }
        }
    }

    @Test("Paging warns before the penultimate pair, then keeps one pair of context")
    func turningPage() {
        let lines = PairedLineLayout(
            passage: String(repeating: passage, count: 10),
            width: 420, font: AppTheme.defaultPracticeFont)
        let size = CGSize(width: lines.width, height: lines.stride * 5 + 9)
        let before = lines.page(
            for: lines.rows[2].range.upperBound - 1, viewport: size, previousTop: 0)
        let page = lines.page(
            for: lines.rows[3].range.lowerBound, viewport: size, previousTop: before.top)
        let back = lines.page(for: 0, viewport: size, previousTop: page.top)

        #expect(before.top == 0)
        #expect(before.warn)
        #expect(page.top == lines.rows[2].originY)
        #expect(back.top == 0)
    }

    @Test("A long jump, resize and backspace retain the active pair", arguments: [-3, 0, 5])
    func longPractice(step: Int) throws {
        let text = String(
            String(repeating: passage, count: 1 + 10_000 / passage.count).prefix(10_000))
        try #require(text.count == 10_000)
        let lines = PairedLineLayout(
            passage: text, width: 398, font: AppTheme.practiceFont(sizeStep: step))
        var top: CGFloat = 0
        for (index, height) in [
            (0, 300), (9_999, 260), (8_000, 190), (8_000, 750), (700, 250), (0, 210),
        ] {
            let size = CGSize(width: lines.width, height: CGFloat(height))
            let page = lines.page(for: index, viewport: size, previousTop: top)
            let visible = CGRect(origin: CGPoint(x: 0, y: page.top), size: size)

            #expect(visible.contains(lines.slots[index]))
            #expect(visible.contains(lines.inputRect(at: index)))
            #expect(page.top.truncatingRemainder(dividingBy: lines.stride) == 0)
            #expect(page.height >= visible.maxY)
            top = page.top
        }
    }
}
#endif
