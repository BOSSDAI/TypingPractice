#if os(macOS)
import SwiftUI

/// Batch addition is local to this window and never updates the database.
struct AddBookTerms: View {
    @Binding var book: MistakeBookDraft
    @Environment(\.dismiss) private var dismiss
    @State private var input = ""
    @FocusState private var editing: Bool

    var body: some View {
        let count = book.newTerms(in: input).count
        VStack(alignment: .leading, spacing: 14) {
            Text("添加字词").font(.headline)
            TextField("用空格、标点或换行分隔", text: $input, axis: .vertical)
                .lineLimit(3...6)
                .textFieldStyle(.roundedBorder)
                .focused($editing)
                .onAppear { editing = true }
            HStack {
                Text("仅添加不重复的汉字或词语").font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(count == 0 ? "添加" : "添加 \(count) 项") {
                    book.add(input)
                    dismiss()
                }.keyboardShortcut(.defaultAction).disabled(count == 0)
            }
        }
        .frame(width: 332)
        .padding(18)
    }
}

/// Keeps the filter controls visible while the result list scrolls.
struct BookFilterPanel: View {
    @Binding var filter: MistakeBookDraft.Filter
    @FocusState.Binding var focusedBound: String?
    let compact: Bool
    let availableWidth: CGFloat

    var body: some View {
        let minimumGap: CGFloat = compact ? 16 : 24
        let minimumColumnWidth: CGFloat = 268
        let wide = availableWidth >= 3 * minimumColumnWidth + 2 * minimumGap
        let columns: CGFloat = wide ? 3 : 2
        let width = min(312, max(0, availableWidth - minimumGap * (columns - 1)) / columns)
        let row = HStackLayout(spacing: (availableWidth - columns * width) / (columns - 1))
        let stack = VStackLayout(alignment: .leading, spacing: compact ? 8 : 10)

        // Keep the same text fields focused when the filter grid changes orientation.
        let panel = wide ? AnyLayout(row) : AnyLayout(stack)

        VStack(alignment: .trailing, spacing: compact ? 8 : 12) {
            panel {
                FilterRangeRow(
                    title: "正确率", unit: "%", range: $filter.accuracy,
                    focusedBound: $focusedBound, isPercentage: true
                ).frame(width: width)
                stack {
                    row {
                        FilterRangeRow(
                            title: "练习次数", unit: "次", range: $filter.attempts,
                            focusedBound: $focusedBound
                        ).frame(width: width)
                        FilterRangeRow(
                            title: "错误次数", unit: "次", range: $filter.errors,
                            focusedBound: $focusedBound
                        ).frame(width: width)
                    }
                    row {
                        FilterRangeRow(
                            title: "加入天数", unit: "天", range: $filter.daysSinceAdded,
                            focusedBound: $focusedBound
                        ).frame(width: width)
                        FilterRangeRow(
                            title: "未练天数", unit: "天", range: $filter.inactiveDays,
                            focusedBound: $focusedBound
                        )
                        .frame(width: width)
                    }
                }
            }

            Button("重置筛选", systemImage: "arrow.counterclockwise") {
                focusedBound = nil
                filter = .init()
            }
            .buttonStyle(.bordered)
            .disabled(filter == .init() && focusedBound == nil)
        }
        .controlSize(compact ? .small : .regular)
    }
}

private struct FilterRangeRow: View {
    let title: String
    let unit: String
    @Binding var range: MistakeBookDraft.FilterRange
    @FocusState.Binding var focusedBound: String?
    var isPercentage = false

    private var maximum: Binding<Int?> {
        Binding(
            get: { range.maximum },
            set: { range.maximum = isPercentage && $0 == 100 ? nil : $0 })
    }

    private var minimum: Binding<Int?> {
        Binding(
            get: { range.minimum == 0 ? nil : range.minimum },
            set: { range.minimum = $0 ?? 0 })
    }

    var body: some View {
        HStack(spacing: 6) {
            Text(title).frame(width: 56, alignment: .leading)
            FilterBoundField(
                label: title + "下限", placeholder: "0", value: minimum,
                limits: 0...(range.maximum ?? (isPercentage ? 100 : Int.max)),
                showsStepper: !isPercentage, focusedBound: $focusedBound)
            if isPercentage {
                AccuracyRangeSlider(range: $range)
                    .frame(maxWidth: .infinity)
            } else {
                Text("至").foregroundStyle(.secondary)
            }
            FilterBoundField(
                label: title + "上限", placeholder: isPercentage ? "100" : "∞", value: maximum,
                limits: range.minimum...(isPercentage ? 100 : Int.max),
                showsStepper: !isPercentage, focusedBound: $focusedBound)
            Text(unit).foregroundStyle(.secondary).frame(width: 16)
        }
    }
}

private struct FilterBoundField: View {
    let label: String
    let placeholder: String
    @Binding var value: Int?
    let limits: ClosedRange<Int>
    let showsStepper: Bool
    @FocusState.Binding var focusedBound: String?
    @State private var pendingInput: String?

    // Allow a partial upper bound such as "1" while typing "15" above a minimum of 5.
    private var input: Binding<String> {
        Binding(
            get: { pendingInput ?? value.map(String.init) ?? "" },
            set: { text in
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.isEmpty {
                    value = nil
                } else if let number = Int(trimmed), limits.contains(number) {
                    value = number
                } else {
                    pendingInput = text
                    return
                }
                pendingInput = nil
            })
    }

    var body: some View {
        HStack(spacing: 4) {
            TextField(placeholder, text: input)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .textFieldStyle(.roundedBorder)
                .frame(width: showsStepper ? nil : 40)
                .focused($focusedBound, equals: label)
                .accessibilityLabel(label)
                .foregroundStyle(pendingInput == nil ? Color.primary : Color.red)
                .onChange(of: focusedBound) {
                    if focusedBound != label { pendingInput = nil }
                }
                .onChange(of: value) { pendingInput = nil }
                .onChange(of: limits) { pendingInput = nil }
                .onSubmit { pendingInput = nil }
            if showsStepper {
                Stepper(label) {
                    pendingInput = nil
                    let current = value ?? limits.lowerBound
                    value = current < limits.upperBound ? current + 1 : current
                } onDecrement: {
                    pendingInput = nil
                    let current = value ?? limits.lowerBound
                    value = current > limits.lowerBound ? current - 1 : current
                }
                .labelsHidden()
                .fixedSize()
                .accessibilityValue(value.map(String.init) ?? placeholder)
            }
        }
    }
}
#endif
