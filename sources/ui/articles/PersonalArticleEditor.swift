#if os(macOS)
import SwiftUI

struct PersonalArticleEditor: View {
    let original: PersonalArticle?
    let library: PersonalLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var content: String
    @State private var error: String?
    @FocusState private var editingTitle: Bool

    init(original: PersonalArticle?, library: PersonalLibrary) {
        self.original = original
        self.library = library
        _title = State(initialValue: original?.title ?? "")
        _content = State(initialValue: original?.content ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(original == nil ? "添加文章" : "编辑文章").font(.title2.bold())
            HStack {
                TextField("标题", text: $title)
                    .textFieldStyle(.roundedBorder)
                    .focused($editingTitle)
                counter(title.count, limit: PersonalArticle.titleLimit)
            }
            TextEditor(text: $content)
                .font(.title3)
                .accessibilityLabel("正文")
                .padding(8)
                .background(.background, in: RoundedRectangle(cornerRadius: 8))
                .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.secondary.opacity(0.3)) }
            HStack {
                counter(content.count, limit: PersonalArticle.contentLimit)
                Spacer()
                Button("取消", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("保存", action: save)
                    .keyboardShortcut(.return, modifiers: .command)
                    .buttonStyle(.borderedProminent)
                    .disabled(!PersonalArticle.isValid(title: title, content: content))
            }
        }
        .padding(24)
        .onAppear { editingTitle = true }
        .alert(
            error ?? "",
            isPresented: Binding(
                get: { error != nil }, set: { if !$0 { error = nil } }
            )
        ) { Button("好") {} }
    }

    private func counter(_ count: Int, limit: Int) -> some View {
        Text("\(count) / \(limit)")
            .monospacedDigit()
            .foregroundStyle(count > limit ? Color.red : .secondary)
            .fixedSize()
    }

    private func save() {
        do {
            try library.save(original: original, title: title, content: content)
            dismiss()
        } catch PersonalArticle.SaveError.full {
            error = "最多保存 100 篇文章"
        } catch {
            self.error = "文章未保存，请重试。"
        }
    }
}
#endif
