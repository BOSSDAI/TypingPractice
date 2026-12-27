import SwiftUI

extension PassageCategory {
    var displayName: LocalizedStringKey {
        switch self {
        case .classicalPoetry: "古诗词曲"
        case .classicalProse: "古文"
        case .chineseFiction: "中国小说"
        case .chineseProse: "中国散文"
        case .foreignFiction: "外国小说"
        case .foreignProse: "外国散文"
        case .dailyConversation: "日常对话"
        case .encyclopedia: "百科知识"
        case .quotation: "名言佳句"
        }
    }
}

/// Keeps the current selection visible while leaving the preview room to expand.
struct OnlinePassageCategoryButton: View {
    let picker: OnlinePassagePicker
    @State private var isPresented = false

    var body: some View {
        Button(selectionLabel, systemImage: "line.3.horizontal.decrease") {
            isPresented.toggle()
        }
        .buttonStyle(PanelActionStyle())
        .help("选择文章类别")
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            OnlinePassageCategories(picker: picker)
                .padding(16)
                .frame(width: 360)
        }
    }

    private var selectionLabel: LocalizedStringKey {
        let selected = picker.selectedCategories
        if selected.isEmpty {
            return "选择类别"
        }
        if selected == picker.availableCategories {
            return "全部类别"
        }
        if selected.count == 1, let category = selected.first {
            return category.displayName
        }
        return "已选 \(selected.count) 类"
    }
}

private struct OnlinePassageCategories: View {
    let picker: OnlinePassagePicker

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("文章类别").font(.headline)
                Spacer()
                selectionButton
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: 3),
                alignment: .leading, spacing: 8)
            {
                ForEach(PassageCategory.allCases, id: \.self) { category in
                    Toggle(category.displayName, isOn: categoryBinding(for: category))
                        #if os(macOS)
                        .toggleStyle(.checkbox)
                        #else
                        .toggleStyle(.button)
                        #endif
                        .disabled(!picker.availableCategories.contains(category))
                }
            }
        }
    }

    private var selectionButton: some View {
        let availableCategories = picker.availableCategories
        let allSelected = !availableCategories.isEmpty
            && picker.selectedCategories == availableCategories
        let title: LocalizedStringKey = allSelected ? "取消全选" : "全选"

        return Button {
            picker.selectCategories(allSelected ? [] : availableCategories)
        } label: {
            // Keep the button the same width so the next click still works at the same spot.
            Text(title)
                .frame(minWidth: 60)
                .contentShape(Rectangle())
        }
        .buttonStyle(.bordered)
        .disabled(availableCategories.isEmpty)
    }

    /// Changes one checkbox without changing the others.
    ///
    /// - Parameter category: The category for this checkbox.
    /// - Returns: A binding that reads and updates the checkbox.
    private func categoryBinding(for category: PassageCategory) -> Binding<Bool> {
        Binding {
            picker.selectedCategories.contains(category)
        } set: { selected in
            var categories = picker.selectedCategories
            if selected {
                categories.insert(category)
            } else {
                categories.remove(category)
            }
            picker.selectCategories(categories)
        }
    }
}

struct OnlinePassageLength: View {
    let picker: OnlinePassagePicker
    private let step = PassageLengthSelection.step
    private let shortcuts = [50, 100, 300, 500, 1_000, 3_000]

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text("练习字数").font(.headline)
                Spacer()
                rangeLabel
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(.tint)
            }
            HStack(spacing: 12) {
                Button("减少 50 字", systemImage: "minus") {
                    picker.selectLength(picker.selectedCharacterLimit - step)
                }
                .disabled(picker.selectedCharacterLimit == step)
                Slider(
                    value: Binding(
                        get: { Double(picker.selectedCharacterLimit) },
                        set: { picker.selectLength(Int($0.rounded())) }),
                    in: Double(step)...Double(PassageLengthSelection.maximumUpperBound),
                    step: Double(step)
                ) {
                    Text("练习字数")
                }
                .accessibilityValue(rangeLabel)
                Button("增加 50 字", systemImage: "plus") {
                    picker.selectLength(picker.selectedCharacterLimit + step)
                }
                .disabled(picker.selectedCharacterLimit == PassageLengthSelection.maximumUpperBound)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .labelsHidden()
            HStack(spacing: 6) {
                ForEach(shortcuts, id: \.self) { limit in
                    Button {
                        picker.selectLength(limit)
                    } label: {
                        Text(limit, format: .number)
                            .monospacedDigit()
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(limit == picker.selectedCharacterLimit ? Color.accentColor : nil)
                    .accessibilityLabel("\(limit) 字")
                }
            }
        }
    }

    private var rangeLabel: Text {
        if picker.selectedCharacterLimit == step {
            Text("\(step) 字以内")
        } else {
            Text("\(picker.selectedCharacterLimit - step + 1)–\(picker.selectedCharacterLimit) 字")
        }
    }
}

#if DEBUG
#Preview("Online Passage Filters") {
    if let sample = OnlinePassagePreviewData() {
        VStack(spacing: 18) {
            OnlinePassageCategories(picker: sample.picker)
            Divider()
            OnlinePassageLength(picker: sample.picker)
        }
        .padding(24)
        .frame(width: 540)
    }
}
#endif
