import SwiftUI

/// Separates the draggable rows on the panel from the available metrics below them.
struct MetricPicker: View {
    @Binding var selection: MetricSelection
    @GestureState private var drag: MetricRowDrag?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(selection.visible.enumerated()), id: \.element) { index, metric in
                row(for: metric, position: index)
                    .zIndex(drag?.source == index ? 1 : 0)
                    .offset(y: drag?.offset(for: index) ?? 0)
                    .animation(
                        drag == nil || reduceMotion || drag?.source == index
                            ? nil : .snappy(duration: 0.16),
                        value: drag?.destination)
            }

            if !selection.visible.isEmpty && !selection.hidden.isEmpty {
                Divider()
                    .padding(8)
            }

            ForEach(selection.hidden, id: \.self) { metric in
                row(for: metric, position: nil)
            }
        }
        .padding(10)
        .frame(width: 236)
    }

    private func row(for metric: PracticeMetric, position: Int?) -> some View {
        let visibility = Binding(
            get: { selection.visible.contains(metric) },
            set: { selection.setVisible($0, for: metric) })
        let canMove = position != nil && selection.visible.count > 1
        return HStack {
            HStack(spacing: 9) {
                Image(systemName: "line.3.horizontal")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .opacity(canMove ? 1 : 0)
                Text(metric.title)
                    .font(.body)
                    .foregroundStyle(position == nil ? .secondary : .primary)
            }
            .frame(maxWidth: .infinity, minHeight: MetricRowDrag.rowHeight, alignment: .leading)
            .contentShape(Rectangle())
            .gesture(position.map { moveGesture(for: metric, from: $0) }, isEnabled: canMove)
            #if os(macOS)
            .pointerStyle(canMove ? (drag == nil ? .grabIdle : .grabActive) : nil)
            #endif
            .accessibilityHidden(true)

            Toggle(metric.title, isOn: visibility)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .accessibilityActions {
                    if let position {
                        if position > 0 {
                            Button("上移") { selection.move(metric, to: position - 1) }
                        }
                        if position < selection.visible.count - 1 {
                            Button("下移") { selection.move(metric, to: position + 1) }
                        }
                    }
                }
        }
        .padding(.horizontal, 8)
        .background {
            if let drag, drag.source == position {
                RoundedRectangle(cornerRadius: 7)
                    .fill(.regularMaterial)
                    .shadow(color: .black.opacity(0.14), radius: 4, y: 2)
            }
        }
    }

    private func moveGesture(for metric: PracticeMetric, from index: Int) -> some Gesture {
        let lastIndex = selection.visible.count - 1
        return DragGesture(minimumDistance: 3, coordinateSpace: .global)
            .updating($drag) { value, drag, _ in
                drag = MetricRowDrag(
                    source: index, translation: value.translation.height, last: lastIndex)
            }
            .onEnded { value in
                let drop = MetricRowDrag(
                    source: index, translation: value.translation.height, last: lastIndex)
                selection.move(metric, to: drop.destination)
            }
    }
}

/// Keep the dragged row inside the displayed section and open a gap at the drop position.
struct MetricRowDrag {
    static let rowHeight: CGFloat = 30
    let source: Int
    let translation: CGFloat
    let last: Int

    var destination: Int {
        min(last, max(0, source + Int((translation / Self.rowHeight).rounded())))
    }

    func offset(for index: Int) -> CGFloat {
        if index == source {
            let upperLimit = -CGFloat(source) * Self.rowHeight
            let lowerLimit = CGFloat(last - source) * Self.rowHeight
            return min(lowerLimit, max(upperLimit, translation))
        }
        if source < index && index <= destination {
            return -Self.rowHeight
        }
        if destination <= index && index < source {
            return Self.rowHeight
        }
        return 0
    }
}

#Preview("Choose Statistics") {
    @Previewable @State var selection = MetricSelection()
    MetricPicker(selection: $selection)
}
