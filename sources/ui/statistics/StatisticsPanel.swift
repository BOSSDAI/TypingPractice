import SwiftUI

/// Shows the selected metrics and passage progress for the current attempt.
struct StatisticsPanel: View {
    @Environment(\.practicePanelSpacing) private var panelSpacing
    let session: PracticeSession
    @Binding var showsOptions: Bool
    @AppStorage("practice.visibleMetrics") private var legacyVisibilityMask =
        PracticeMetric.defaultVisibilityMask
    @AppStorage("practice.metricOrder") private var savedSelection: MetricSelection?

    private var selection: Binding<MetricSelection> {
        Binding(
            get: { savedSelection ?? MetricSelection(visibilityMask: legacyVisibilityMask) },
            set: { savedSelection = $0 })
    }

    var body: some View {
        let metrics = selection.wrappedValue.visible
        VStack(alignment: .leading, spacing: min(12, panelSpacing)) {
            StatisticsHeader(
                isCompleted: session.isCompleted, selection: selection, showsOptions: $showsOptions)
            if !metrics.isEmpty {
                MetricGrid(session: session, metrics: metrics)
                Divider()
            }
            PassageProgress(
                completed: session.currentCorrectnessByPosition.count,
                total: session.passageCharacterCount)
        }
        .applyPracticePanelStyle()
    }
}

/// Keeps the metric picker available even when all metrics are hidden.
private struct StatisticsHeader: View {
    let isCompleted: Bool
    @Binding var selection: MetricSelection
    @Binding var showsOptions: Bool

    var body: some View {
        HStack {
            Label("统计", systemImage: "chart.bar")
                .font(AppTheme.panelTitleFont)
                .foregroundStyle(.secondary)
            if isCompleted {
                Label("跟打完成", systemImage: "checkmark.circle")
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("数据", systemImage: "slider.horizontal.3") {
                showsOptions.toggle()
            }
            .buttonStyle(PanelActionStyle(layout: .menu))
            .fixedSize()
            .help("选择统计数据")
            .popover(isPresented: $showsOptions, arrowEdge: .bottom) {
                MetricPicker(selection: $selection)
            }
        }
        .font(.subheadline.weight(.medium))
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
                            metric: metric, formattedValue: formattedValue, session: session)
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

/// Opens the graph when the user clicks the button after practice.
private struct MetricGraphButton: View {
    let metric: PracticeMetric
    let formattedValue: String
    let session: PracticeSession
    @State private var isHovered = false
    @State private var isGraphPresented = false

    var body: some View {
        let highlightPadding: CGFloat = 4
        Button {
            isGraphPresented = true
        } label: {
            MetricValue(metric: metric, formattedValue: formattedValue, showsGraphIcon: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                // Make the highlight and click area larger without moving the other cells.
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
            TypingRateChart(metric: metric, session: session)
        }
    }
}

/// Counts every character typed up to the end of the passage, including mistakes.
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
    @Previewable @State var showsOptions = false
    StatisticsPanel(
        session: PracticeSession.makeCompletedPreviewSession(), showsOptions: $showsOptions
    )
    .padding()
    .frame(width: 840)
}

#Preview("Paused Attempt Statistics") {
    @Previewable @State var showsOptions = false
    StatisticsPanel(session: PracticeSession.makePreviewSession(), showsOptions: $showsOptions)
        .padding()
        .frame(width: 840)
}
#endif
