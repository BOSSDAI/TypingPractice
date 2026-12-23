import SwiftUI

/// Stable bit positions preserve the user's choices across launches.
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

    var bit: Int {
        1 << rawValue
    }

    func isVisible(in mask: Int) -> Bool {
        mask & bit != 0
    }

    func setVisibility(_ isVisible: Bool, in mask: Int) -> Int {
        isVisible ? mask | bit : mask & ~bit
    }

    /// Only the two typing rates offer a trend popover after an attempt ends.
    func shouldShowGraphButton(isCompleted: Bool) -> Bool {
        isCompleted && (self == .correctCharactersPerMinute || self == .keystrokesPerSecond)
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
        case .errorRate:
            return stats.errorRate?.formatted(percent) ?? "—"
        case .accuracy:
            return stats.errorRate.map {
                (1 - $0).formatted(percent)
            } ?? "—"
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

/// Isolates clock refreshes from the editor and reference text.
struct StatisticsPanel: View {
    private static let refreshInterval: TimeInterval = 1.0 / 30
    let session: PracticeSession
    @State private var showsOptions = false
    @AppStorage("practice.visibleMetrics") private var visibleMetricMask =
        PracticeMetric.correctCharactersPerMinute.bit
        | PracticeMetric.elapsedTime.bit | PracticeMetric.keystrokesPerSecond.bit
        | PracticeMetric.keystrokesPerCharacter.bit
        | PracticeMetric.errorRate.bit | PracticeMetric.accuracy.bit

    var body: some View {
        let isCompleted = session.isCompleted
        let metrics = PracticeMetric.allCases.filter {
            $0.isVisible(in: visibleMetricMask)
        }
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Label(
                    isCompleted ? "跟打完成" : "跟打统计",
                    systemImage: isCompleted ? "checkmark.circle" : "chart.bar"
                )
                .foregroundStyle(.secondary)
                Spacer()
                Button {
                    showsOptions.toggle()
                } label: {
                    Label("选择数据", systemImage: "slider.horizontal.3")
                }
                .buttonStyle(PanelActionStyle())
                .fixedSize()
                .popover(isPresented: $showsOptions, arrowEdge: .bottom) {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(PracticeMetric.allCases, id: \.self) { metric in
                            Toggle(isOn: bindVisibility(of: metric)) {
                                Text(metric.title)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(Color.primary)
                            }
                        }
                    }
                    .padding()
                }
            }
            .font(.subheadline.weight(.medium))
            if !metrics.isEmpty {
                TimelineView(
                    .animation(minimumInterval: Self.refreshInterval, paused: !session.isRunning)
                ) {
                    _ in
                    let stats = session.makeStatisticsSnapshot()
                    LazyVGrid(
                        columns: [
                            GridItem(.adaptive(minimum: 83), spacing: 12, alignment: .leading)
                        ],
                        alignment: .leading, spacing: 12
                    ) {
                        ForEach(metrics, id: \.self) { metric in
                            let formattedValue = metric.formatValue(stats)
                            if metric.shouldShowGraphButton(isCompleted: isCompleted) {
                                MetricGraphButton(
                                    metric: metric, formattedValue: formattedValue,
                                    typingProgress: session.typingProgress)
                            } else {
                                MetricValue(metric: metric, formattedValue: formattedValue)
                            }
                        }
                    }
                }
                Divider()
            }
            PassageProgress(
                completed: session.currentCorrectnessByPosition.count,
                total: session.referenceText.count)
        }
        .applyPracticePanelStyle()
    }

    private func bindVisibility(of metric: PracticeMetric) -> Binding<Bool> {
        Binding(
            get: {
                metric.isVisible(in: visibleMetricMask)
            },
            set: { enabled in
                visibleMetricMask = metric.setVisibility(enabled, in: visibleMetricMask)
            }
        )
    }
}

/// Keeps the title and value aligned when a metric becomes a button.
private struct MetricValue: View {
    let metric: PracticeMetric
    let formattedValue: String
    var showsGraphIcon = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(metric.title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack(spacing: 5) {
                Text(verbatim: formattedValue)
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                if showsGraphIcon {
                    Image(systemName: "chart.xyaxis.line")
                        .font(.caption.weight(.semibold))
                        .accessibilityHidden(true)
                }
            }
            .foregroundStyle(showsGraphIcon ? Color.accentColor : Color.primary)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Opens a completed attempt's results from the corresponding grid cell.
private struct MetricGraphButton: View {
    let metric: PracticeMetric
    let formattedValue: String
    let typingProgress: [TypingProgress]
    @State private var isHovered = false
    @State private var isGraphPresented = false

    var body: some View {
        let highlightPadding: CGFloat = 4
        Button {
            isGraphPresented = true
        } label: {
            MetricValue(metric: metric, formattedValue: formattedValue, showsGraphIcon: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                // Extend the highlight and hit area without changing the grid's spacing.
                .padding(highlightPadding)
                .background(
                    Color.accentColor.opacity(isHovered ? 0.18 : 0.09),
                    in: RoundedRectangle(cornerRadius: 7)
                )
                .contentShape(Rectangle())
                .padding(-highlightPadding)
        }
        .buttonStyle(.plain)
        .onHover {
            isHovered = $0
        }
        .help("查看趋势图")
        .accessibilityHint("查看趋势图")
        .popover(isPresented: $isGraphPresented) {
            if metric == .correctCharactersPerMinute {
                TypingSpeedChart(
                    samples: TypingSpeedSample.makeSamples(from: typingProgress),
                    formattedAverage: formattedValue)
            } else {
                VStack(spacing: 8) {
                    Label(metric.title, systemImage: "chart.xyaxis.line")
                        .font(.headline)
                    Text("本次平均值：\(formattedValue)")
                    Text("暂无趋势数据")
                        .foregroundStyle(.secondary)
                }
                .padding()
            }
        }
    }
}

/// Counts reached positions, including errors, independently of typing accuracy.
private struct PassageProgress: View {
    let completed: Int
    let total: Int

    var body: some View {
        let fraction = total > 0 ? Double(completed) / Double(total) : 0
        let percent = fraction.formatted(
            .percent.precision(.fractionLength(0...1)).rounded(rule: .down))
        let counts = Text("已打 \(completed) / \(total) 字")
        let summary = HStack(spacing: 12) {
            Text("剩余 \(total - completed) 字")
                .foregroundStyle(.secondary)
            Text(verbatim: percent)
                .fontWeight(.semibold)
                .foregroundStyle(Color.accentColor)
        }

        VStack(alignment: .leading, spacing: 6) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    counts
                    Spacer(minLength: 16)
                    summary
                }
                VStack(alignment: .leading, spacing: 4) {
                    counts
                    summary
                }
            }
            .font(.subheadline)
            .monospacedDigit()
            ProgressView(value: fraction)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
#Preview("Completed Attempt Statistics") {
    StatisticsPanel(session: PracticeSession.makeCompletedPreviewSession())
        .padding()
        .frame(width: 840)
}

#Preview("Paused Attempt Statistics") {
    StatisticsPanel(session: PracticeSession.makePreviewSession())
        .padding()
        .frame(width: 840)
}
#endif
