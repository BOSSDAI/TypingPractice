import SwiftUI

/// Previews a built-in exercise without changing the current session until the user confirms.
struct BuiltInPassageSheet: View {
    let onLoad: (Passage) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selectedExercise = CommonCharacterExercise.first500
    @State private var previewPassage: Passage?

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 0) {
                exerciseList
                Divider()
                preview
            }
            .background(.background)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(0.08))
            }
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
        .frame(minWidth: 490, idealWidth: 640, minHeight: 340, idealHeight: 440)
        #endif
    }

    private var exerciseList: some View {
        List(CommonCharacterExercise.allCases, id: \.self, selection: $selectedExercise) {
            exercise in
            Text("\(exercise.rawValue)字")
                .monospacedDigit()
                .listRowSeparator(.hidden)
        }
        .listStyle(.inset)
        .scrollContentBackground(.hidden)
        .environment(\.defaultMinListRowHeight, 32)
        .onChange(of: selectedExercise, initial: true) {
            previewPassage = selectedExercise.loadPassage()
        }
        .frame(width: 132)
        .background(.primary.opacity(0.03))
    }

    private var preview: some View {
        Group {
            if let previewPassage {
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
    }
}

#Preview("Built-in Passage") {
    BuiltInPassageSheet { _ in }
}
