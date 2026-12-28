import SwiftUI
import Testing

@testable import TypingPractice

@MainActor
struct TypingRateSelectionTests {
    private let samples = [
        TypingRateSample(elapsedTime: .seconds(1), value: 15),
        TypingRateSample(elapsedTime: .seconds(2), value: 30),
        TypingRateSample(elapsedTime: .milliseconds(2_250), value: 25),
    ]

    @Test(
        "A fractional final point and ties use elapsed time",
        arguments: [(0.0, 0), (1.5, 0), (2.0, 1), (2.125, 1), (2.13, 2), (4.0, 2)])
    func selectNearest(seconds: Double, expectedIndex: Int) {
        let selected = TypingRateSelection.nearestSample(to: seconds, in: samples)

        #expect(selected == samples[expectedIndex])
    }

    @Test("Short attempts can have zero or one sample")
    func selectShortSeries() {
        let empty = TypingRateSelection.nearestSample(to: 0, in: [])
        let single = TypingRateSelection.nearestSample(to: 1.5, in: [samples[0]])

        #expect(empty == nil)
        #expect(single == samples[0])
    }

    @Test("The pointer and pin can share a sample without duplicating the marker")
    func hoverAndPin() {
        var selection = TypingRateSelection()
        selection.hover(over: samples[0])

        selection.pin(samples[0])
        selection.hover(over: samples[0])

        #expect(selection.pinned == samples[0])
        #expect(selection.hovered == nil)

        selection.hover(over: samples[1])

        #expect(selection.hovered == samples[1])
        #expect(selection.pinned == samples[0])

        selection.hover(over: nil)

        #expect(selection.hovered == nil)
        #expect(selection.pinned == samples[0])
    }

    #if os(macOS)
    @Test(
        "Both completed charts render for a fractional finish",
        arguments: [PracticeMetric.correctCharactersPerMinute, .keystrokesPerSecond])
    func renderChart(metric: PracticeMetric) {
        let session = PracticeSession(passageText: "天气")
        let start = ContinuousClock.now
        session.recordKeystroke(at: start)
        session.updateCommittedText("天", at: start + .seconds(1))
        session.recordKeystroke(at: start + .seconds(2))
        session.updateCommittedText("天气", at: start + .milliseconds(2_250))
        let chart = TypingRateChart(metric: metric, session: session)

        let size = NSHostingController(rootView: chart).sizeThatFits(
            in: CGSize(width: 520, height: 400))

        #expect(size.height >= 220)
        #expect(size.width <= 520)
    }
    #endif
}
