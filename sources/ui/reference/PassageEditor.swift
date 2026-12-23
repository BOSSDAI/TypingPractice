import SwiftUI

/// Keeps draft edits separate from the active attempt until the user confirms.
struct PassageEditor: View {
    let onLoad: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""
    @FocusState private var isEditing: Bool

    private var characterCount: Int {
        draft.count {
            !$0.isNewline
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("写字板")
                .font(.title2.bold())
            Text("在下方粘贴或输入跟打原文。载入后将重新开始练习。")
                .foregroundStyle(.secondary)
            TextEditor(text: $draft)
                .font(.title3)
                .focused($isEditing)
                .accessibilityLabel("跟打原文")
                .padding(8)
                .overlay {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(.secondary.opacity(0.35))
                        .allowsHitTesting(false)
                }
            HStack {
                Text("\(characterCount) 字")
                    .foregroundStyle(.secondary)
                Spacer()
                Button("取消", role: .cancel) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                Button("载入") {
                    onLoad(draft)
                    dismiss()
                }
                .keyboardShortcut(.return, modifiers: .command)
                .buttonStyle(.borderedProminent)
                .disabled(draft.allSatisfy(\.isWhitespace))
            }
        }
        .padding(24)
        #if os(macOS)
        .frame(minWidth: 420, idealWidth: 560, minHeight: 300, idealHeight: 400)
        #endif
        .onAppear {
            isEditing = true
        }
    }
}

#Preview("Passage Editor") {
    PassageEditor { _ in }
}
