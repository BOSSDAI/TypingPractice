import Foundation
import Testing

@testable import TypingPractice

@MainActor
struct PracticeMetricTests {
    @Test("Graph buttons appear only for speed and keystrokes per second after completion")
    func showGraphButtonsAfterCompletion() {
        let graphMetrics: Set<PracticeMetric> = [.correctCharactersPerMinute, .keystrokesPerSecond]

        let completedButtons = PracticeMetric.allCases.filter {
            $0.shouldShowGraphButton(isCompleted: true)
        }
        let unfinishedButtons = PracticeMetric.allCases.filter {
            $0.shouldShowGraphButton(isCompleted: false)
        }

        #expect(Set(completedButtons) == graphMetrics)
        #expect(unfinishedButtons.isEmpty)
    }

    @Test("Unavailable rates show a dash while zero counts remain visible")
    func formatUnavailableMetrics() {
        let statistics = PracticeSession(referenceText: "测试").makeStatisticsSnapshot()

        let accuracyText = PracticeMetric.accuracy.formatValue(statistics)
        let errorRateText = PracticeMetric.errorRate.formatValue(statistics)
        let errorCountText = PracticeMetric.errorCount.formatValue(statistics)

        #expect(accuracyText == "—")
        #expect(errorRateText == "—")
        #expect(errorCountText == 0.formatted())
    }

    @Test("Accuracy and error rate display complementary percentages")
    func formatAccuracyAndErrors() {
        let session = PracticeSession(referenceText: "清晨阳光")
        session.updateCommittedText("清城阳光")
        let statistics = session.makeStatisticsSnapshot()
        let percent = FloatingPointFormatStyle<Double>.Percent.percent.precision(.fractionLength(1))

        let accuracyText = PracticeMetric.accuracy.formatValue(statistics)
        let errorRateText = PracticeMetric.errorRate.formatValue(statistics)

        #expect(accuracyText == 0.75.formatted(percent))
        #expect(errorRateText == 0.25.formatted(percent))
    }

    @Test("Saved visibility bits restore speed and error count")
    func readSavedSelection() {
        // A previously saved selection with speed and error count enabled.
        let savedMask = 257

        let isSpeedVisible = PracticeMetric.correctCharactersPerMinute.isVisible(in: savedMask)
        let isErrorCountVisible = PracticeMetric.errorCount.isVisible(in: savedMask)

        #expect(isSpeedVisible)
        #expect(isErrorCountVisible)
    }

    @Test("Toggling a metric preserves every other selection and can be reversed")
    func toggleMetricVisibility() {
        let savedMask = 257
        for metric in PracticeMetric.allCases {
            let isSelected = metric.isVisible(in: savedMask)

            let updatedMask = metric.setVisibility(!isSelected, in: savedMask)

            #expect(metric.isVisible(in: updatedMask) != isSelected)
            for otherMetric in PracticeMetric.allCases where otherMetric != metric {
                #expect(
                    otherMetric.isVisible(in: updatedMask) == otherMetric.isVisible(in: savedMask))
            }

            // Reversing the toggle must restore the original persisted value.
            let restoredMask = metric.setVisibility(isSelected, in: updatedMask)

            #expect(restoredMask == savedMask)
        }
    }
}
