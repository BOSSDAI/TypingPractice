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

    @Test(
        "Accuracy and error rate display complementary percentages",
        arguments: [
            (353, 400, 0.882, 0.118), (347, 400, 0.868, 0.132),
            (3, 4, 0.75, 0.25), (4, 4, 1.0, 0.0), (0, 4, 0.0, 1.0),
            (400, 401, 0.998, 0.002),
        ])
    func formatAccuracyAndErrors(
        correct: Int, typed: Int, expectedAccuracy: Double, expectedErrorRate: Double
    ) {
        let session = PracticeSession(passageText: String(repeating: "字", count: 400))
        let text =
            String(repeating: "字", count: correct) + String(repeating: "错", count: typed - correct)
        session.updateCommittedText(text)
        let statistics = session.makeStatisticsSnapshot()
        let percent = FloatingPointFormatStyle<Double>.Percent.percent.precision(.fractionLength(1))

        let accuracyText = PracticeMetric.accuracy.formatValue(statistics)
        let errorRateText = PracticeMetric.errorRate.formatValue(statistics)

        #expect(accuracyText == expectedAccuracy.formatted(percent))
        #expect(errorRateText == expectedErrorRate.formatted(percent))
    }
}
