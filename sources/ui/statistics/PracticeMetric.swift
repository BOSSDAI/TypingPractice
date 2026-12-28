import SwiftUI

/// Keep raw values stable for saved metric order and legacy visibility bits.
enum PracticeMetric: Int, CaseIterable {
    case correctCharactersPerMinute = 0
    case elapsedTime = 1
    case keystrokesPerSecond = 2
    case keystrokesPerCharacter = 3
    case errorRate = 4
    case accuracy = 5
    case totalKeystrokeCount = 6
    case effectiveKeystrokeCount = 9
    case keystrokeEfficiency = 11
    case backspaceCount = 10
    case committedCharacterCount = 7
    case errorCount = 8

    /// Used until the user saves a selection of metrics.
    static let defaultVisibilityMask =
        PracticeMetric.correctCharactersPerMinute.bit
        | PracticeMetric.elapsedTime.bit | PracticeMetric.keystrokesPerSecond.bit
        | PracticeMetric.keystrokesPerCharacter.bit
        | PracticeMetric.errorRate.bit | PracticeMetric.accuracy.bit

    var bit: Int {
        1 << rawValue
    }

    var title: LocalizedStringKey {
        switch self {
        case .correctCharactersPerMinute: "速度（字/分）"
        case .elapsedTime: "用时"
        case .keystrokesPerSecond: "击键（次/秒）"
        case .keystrokesPerCharacter: "码长（键/字）"
        case .errorRate: "错误率"
        case .accuracy: "准确率"
        case .totalKeystrokeCount: "总击键"
        case .effectiveKeystrokeCount: "有效击键"
        case .keystrokeEfficiency: "击键有效率"
        case .backspaceCount: "退格数"
        case .committedCharacterCount: "已打字数"
        case .errorCount: "错字数"
        }
    }

    func isVisible(in mask: Int) -> Bool {
        mask & bit != 0
    }

    /// Only typing speed and keystrokes per second show a graph button after practice.
    func shouldShowGraphButton(isCompleted: Bool) -> Bool {
        isCompleted && (self == .correctCharactersPerMinute || self == .keystrokesPerSecond)
    }

    func formatValue(_ stats: PracticeStatistics) -> String {
        let decimal = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(2))
        let percent = FloatingPointFormatStyle<Double>.Percent.percent.precision(.fractionLength(1))
        switch self {
        case .correctCharactersPerMinute:
            return stats.correctCharactersPerMinute?.formatted(decimal) ?? "—"
        case .elapsedTime:
            return stats.elapsedTime.formatted(
                .time(
                    pattern: .minuteSecond(
                        padMinuteToLength: 2, fractionalSecondsLength: 3,
                        roundFractionalSeconds: .down)))
        case .keystrokesPerSecond:
            return stats.keystrokesPerSecond?.formatted(decimal) ?? "—"
        case .keystrokesPerCharacter:
            return stats.keystrokesPerCharacter?.formatted(decimal) ?? "—"
        case .accuracy, .errorRate:
            // One unit is 0.1%. Round once so both displayed percentages add up to 100%.
            let units = 1_000.0
            guard let accuracy = stats.calculateAccuracy(outOf: units) else { return "—" }
            let roundedAccuracy = accuracy.rounded(.toNearestOrEven)
            let value = self == .accuracy ? roundedAccuracy : units - roundedAccuracy
            return (value / units).formatted(percent)
        case .totalKeystrokeCount:
            return stats.totalKeystrokeCount.formatted()
        case .effectiveKeystrokeCount:
            return stats.effectiveKeystrokeCount.formatted()
        case .keystrokeEfficiency:
            return stats.keystrokeEfficiency?.formatted(percent) ?? "—"
        case .backspaceCount:
            return stats.backspaceCount.formatted()
        case .committedCharacterCount:
            return stats.committedCharacterCount.formatted()
        case .errorCount:
            return stats.errorCount.formatted()
        }
    }
}
