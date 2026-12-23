import SwiftUI

/// Stable bit positions preserve the user's choices across launches.
private enum Metric: Int, CaseIterable {
    case speed = 0
    case elapsed = 1
    case keysPerSecond = 2
    case codeLength = 3
    case errorRate = 4
    case accuracy = 5
    case keys = 6
    case effectiveKeys = 9
    case keyEfficiency = 11
    case backspaces = 10
    case characters = 7
    case errors = 8

    var bit: Int { 1 << rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .speed: "速度（字/分）"
        case .elapsed: "用时"
        case .keysPerSecond: "击键（次/秒）"
        case .codeLength: "码长（键/字）"
        case .errorRate: "错误率"
        case .accuracy: "准确率"
        case .keys: "总击键"
        case .effectiveKeys: "有效击键"
        case .keyEfficiency: "击键有效率"
        case .backspaces: "退格数"
        case .characters: "已打字数"
        case .errors: "错字数"
        }
    }

    func value(_ stats: PracticeStatistics) -> String {
        let decimal = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(2))
        let percent = FloatingPointFormatStyle<Double>.Percent.percent.precision(.fractionLength(1))
        switch self {
        case .speed: return stats.speed?.formatted(decimal) ?? "—"
        case .elapsed:
            return stats.elapsed.formatted(
                .time(
                    pattern: .minuteSecond(
                        padMinuteToLength: 2, fractionalSecondsLength: 3,
                        roundFractionalSeconds: .down)))
        case .keysPerSecond: return stats.keysPerSecond?.formatted(decimal) ?? "—"
        case .codeLength: return stats.codeLength?.formatted(decimal) ?? "—"
        case .errorRate: return stats.errorRate?.formatted(percent) ?? "—"
        case .accuracy: return stats.errorRate.map { (1 - $0).formatted(percent) } ?? "—"
        case .keys: return stats.keys.formatted()
        case .effectiveKeys: return stats.effectiveKeys.formatted()
        case .keyEfficiency: return stats.keyEfficiency?.formatted(percent) ?? "—"
        case .backspaces: return stats.backspaces.formatted()
        case .characters: return stats.characters.formatted()
        case .errors: return stats.errors.formatted()
        }
    }
}

/// Isolates clock refreshes from the editor and reference text.
struct StatisticsPanel: View {
    let session: PracticeSession
    @State private var showsOptions = false
    @AppStorage("practice.visibleMetrics") private var visible =
        Metric.speed.bit
        | Metric.elapsed.bit | Metric.keysPerSecond.bit | Metric.codeLength.bit
        | Metric.errorRate.bit | Metric.accuracy.bit

    var body: some View {
        let metrics = Metric.allCases.filter { visible & $0.bit != 0 }
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Label(
                    session.isComplete ? "跟打完成" : "跟打统计",
                    systemImage: session.isComplete ? "checkmark.circle" : "chart.bar"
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
                        ForEach(Metric.allCases, id: \.self) { metric in
                            Toggle(isOn: visibility(of: metric)) {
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
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !session.isRunning)) {
                    _ in
                    let stats = session.statistics()
                    LazyVGrid(
                        columns: [
                            GridItem(.adaptive(minimum: 83), spacing: 12, alignment: .leading)
                        ],
                        alignment: .leading, spacing: 12
                    ) {
                        ForEach(metrics, id: \.self) { metric in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(metric.title)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                Text(verbatim: metric.value(stats))
                                    .font(.title3.weight(.semibold))
                                    .monospacedDigit()
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                Divider()
            }
            PassageProgress(completed: session.matches.count, total: session.passage.count)
        }
        .padding(16)
        .background(.secondary.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))
    }

    private func visibility(of metric: Metric) -> Binding<Bool> {
        Binding(
            get: { visible & metric.bit != 0 },
            set: { enabled in
                visible = enabled ? visible | metric.bit : visible & ~metric.bit
            }
        )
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
