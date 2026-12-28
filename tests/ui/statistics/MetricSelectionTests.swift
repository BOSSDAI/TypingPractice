import Testing

@testable import TypingPractice

@MainActor
struct MetricSelectionTests {
    @Test("Existing checkbox preferences keep their display order")
    func restoreVisibilityMask() {
        let savedMask = 257

        let selection = MetricSelection(visibilityMask: savedMask)

        #expect(selection.visible == [.correctCharactersPerMinute, .errorCount])
        #expect(selection.hidden == PracticeMetric.allCases.filter { !$0.isVisible(in: savedMask) })
    }

    @Test("Moving displayed metrics preserves hidden rows and survives reopening")
    func saveOrder() {
        var selection = MetricSelection(rawValue: "0,1,2")

        selection.move(.keystrokesPerSecond, to: 0)
        selection.move(.correctCharactersPerMinute, to: 2)
        let restored = MetricSelection(rawValue: selection.rawValue)

        #expect(
            restored.visible == [.keystrokesPerSecond, .elapsedTime, .correctCharactersPerMinute])
        #expect(restored.hidden == Array(PracticeMetric.allCases.dropFirst(3)))
    }

    @Test("Dragging a hidden metric cannot change the grid")
    func ignoreHiddenMetric() {
        var selection = MetricSelection(rawValue: "1,0")

        selection.move(.errorCount, to: 0)

        #expect(selection.visible == [.elapsedTime, .correctCharactersPerMinute])
    }

    @Test("Showing a hidden metric appends it exactly once", arguments: PracticeMetric.allCases)
    func showMetric(_ metric: PracticeMetric) {
        var selection = MetricSelection(visibilityMask: ~0)
        let remaining = PracticeMetric.allCases.filter { $0 != metric }

        selection.setVisible(false, for: metric)

        #expect(selection.visible == remaining)
        #expect(selection.hidden == [metric])

        selection.setVisible(true, for: metric)
        selection.setVisible(true, for: metric)

        #expect(selection.visible == remaining + [metric])
        #expect(selection.hidden.isEmpty)
    }

    @Test("Hiding all metrics is distinct from using the default selection")
    func saveEmptySelection() {
        var selection = MetricSelection(rawValue: "0")

        selection.setVisible(false, for: .correctCharactersPerMinute)
        let restored = MetricSelection(rawValue: selection.rawValue)

        #expect(restored.visible.isEmpty)
        #expect(restored.hidden == PracticeMetric.allCases)
    }

    @Test("Unknown or repeated identifiers do not create invalid rows")
    func restoreKnownMetrics() {
        let selection = MetricSelection(rawValue: "8,1,missing,99,1")

        #expect(selection.visible == [.errorCount, .elapsedTime])
    }
}
