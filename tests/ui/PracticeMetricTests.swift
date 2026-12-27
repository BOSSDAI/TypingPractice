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
        let statistics = PracticeSession(passageText: "测试").makeStatisticsSnapshot()

        let accuracyText = PracticeMetric.accuracy.formatValue(statistics)
        let errorRateText = PracticeMetric.errorRate.formatValue(statistics)
        let errorCountText = PracticeMetric.errorCount.formatValue(statistics)

        #expect(accuracyText == "—")
        #expect(errorRateText == "—")
        #expect(errorCountText == 0.formatted())
    }

    @Test("Accuracy and error rate display complementary percentages")
    func formatAccuracyAndErrors() {
        let session = PracticeSession(passageText: "清晨阳光")
        session.updateCommittedText("清城阳光")
        let statistics = session.makeStatisticsSnapshot()
        let percent = FloatingPointFormatStyle<Double>.Percent.percent.precision(.fractionLength(1))

        let accuracyText = PracticeMetric.accuracy.formatValue(statistics)
        let errorRateText = PracticeMetric.errorRate.formatValue(statistics)

        #expect(accuracyText == 0.75.formatted(percent))
        #expect(errorRateText == 0.25.formatted(percent))
    }
}
