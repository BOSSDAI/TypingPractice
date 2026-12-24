import SwiftUI

/// Shows the selected metrics and passage progress for the current attempt.
struct StatisticsPanel: View {
    let session: PracticeSession
    @AppStorage("practice.visibleMetrics") private var visibleMetricMask =
        PracticeMetric.defaultVisibilityMask

    var body: some View {
        let metrics = PracticeMetric.allCases.filter {
            $0.isVisible(in: visibleMetricMask)
        }
        VStack(alignment: .leading, spacing: 12) {
            StatisticsHeader(
                isCompleted: session.isCompleted, visibleMetricMask: $visibleMetricMask)
            if !metrics.isEmpty {
                MetricGrid(session: session, metrics: metrics)
                Divider()
            }
            PassageProgress(
                completed: session.currentCorrectnessByPosition.count,
                total: session.passage.characterCount)
        }
        .applyPracticePanelStyle()
    }
}

/// Keeps the metric picker available even when all metrics are hidden.
private struct StatisticsHeader: View {
    let isCompleted: Bool
    @Binding var visibleMetricMask: Int
    @State private var showsOptions = false

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Label(
                isCompleted ? "跟打完成" : "跟打统计",
                systemImage: isCompleted ? "checkmark.circle" : "chart.bar"
            )
            .foregroundStyle(.secondary)
            Spacer()
            Button("选择数据", systemImage: "slider.horizontal.3") {
                showsOptions.toggle()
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

/// Refreshes the displayed values only while the practice clock is running.
private struct MetricGrid: View {
    let session: PracticeSession
    let metrics: [PracticeMetric]
    private static let refreshInterval: TimeInterval = 1.0 / 30

    var body: some View {
        let isCompleted = session.isCompleted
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
