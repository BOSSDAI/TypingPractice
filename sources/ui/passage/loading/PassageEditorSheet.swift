import SwiftUI

/// Changes the current passage only when the user loads the draft.
struct PassageEditorSheet: View {
    let onLoad: (String) -> Void
    @Environment(\.passageDialog) private var dialog
    @State private var draft = ""
    @FocusState private var isEditing: Bool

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
                    dialog.wrappedValue = nil
                }
                .keyboardShortcut(.cancelAction)
                Button("载入") {
                    onLoad(draft)
                    dialog.wrappedValue = nil
                }
                .keyboardShortcut(.return, modifiers: .command)
                .buttonStyle(.borderedProminent)
                .disabled(draft.allSatisfy(\.isWhitespace))
            }
        }
        .padding(24)
        #if os(macOS)
        .modifier(PassageSheetLayout())
        #endif
        .onAppear {
            isEditing = true
        }
    }

    private var characterCount: Int {
        Passage.normalizeText(draft).count
    }
}

#Preview("Passage Editor") {
    PassageEditorSheet { _ in }
}
