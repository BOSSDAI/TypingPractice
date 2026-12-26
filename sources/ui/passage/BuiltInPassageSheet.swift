import SwiftUI

/// Previews a built-in exercise without changing the current session until the user confirms.
struct BuiltInPassageSheet: View {
    let onLoad: (Passage) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selectedExercise = CommonCharacterExercise.first500
    @State private var previewPassage: Passage?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("内置文章", systemImage: "books.vertical")
                .font(.title2.bold())
                .foregroundStyle(.primary, Color.accentColor)
            Text("常用汉字")
                .font(.headline)
            Picker("常用汉字", selection: $selectedExercise) {
                ForEach(CommonCharacterExercise.allCases, id: \.self) { exercise in
                    Text("\(exercise.rawValue)字").tag(exercise)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .onChange(of: selectedExercise, initial: true) {
                previewPassage = selectedExercise.loadPassage()
            }
            preview
            HStack {
                Button("取消", role: .cancel) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                Spacer()
                Button("载入") {
                    guard let previewPassage else {
                        return
                    }
                    onLoad(previewPassage)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(previewPassage == nil)
            }
        }
        .padding(24)
        #if os(macOS)
        .frame(minWidth: 420, idealWidth: 560, minHeight: 340, idealHeight: 440)
        #endif
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let previewPassage {
                HStack {
                    Text("原文预览")
                        .font(.headline)
                    Spacer()
                    Text("\(previewPassage.characterCount) 字")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Divider()
                ScrollView {
                    Text(previewPassage.text)
                        .lineSpacing(4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .id(selectedExercise)
            } else {
                Text("无法读取内置字表。")
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(16)
        .background(.background, in: RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(0.08))
        }
    }
}

#Preview("Built-in Passage") {
    BuiltInPassageSheet { _ in }
}
