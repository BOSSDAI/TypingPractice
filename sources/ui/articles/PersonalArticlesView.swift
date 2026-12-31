#if os(macOS)
import SwiftUI

struct PersonalArticlesView: View {
    @Bindable var library: PersonalLibrary
    let onPractice: (PersonalArticle) -> Void
    @Environment(\.practiceWindowSize) private var windowSize
    @State private var editor: Editor?
    @State private var pendingDeletion: PersonalArticle?
    @State private var deletionFailed = false

    private struct Editor: Identifiable {
        let id = UUID()
        let original: PersonalArticle?
    }

    var body: some View {
        VStack(spacing: 14) {
            toolbar
            Group {
                if !library.loaded {
                    ContentUnavailableView {
                        Label("无法读取个人文章", systemImage: "exclamationmark.triangle")
                    } actions: {
                        Button("重试", action: load)
                    }
                } else if library.articles.isEmpty {
                    ContentUnavailableView {
                        Label("暂无个人文章", systemImage: "doc.text")
                    } actions: {
                        Button("添加文章") { editor = Editor(original: nil) }
                    }
                } else {
                    browser
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear(perform: load)
        .sheet(item: $editor) { item in
            let size = PassageSheetLayout.size(for: windowSize)
            PersonalArticleEditor(original: item.original, library: library)
                .frame(width: size.width, height: min(size.height, windowSize.height - 110))
        }
        .alert(
            "删除《\(pendingDeletion?.title ?? "")》？",
            isPresented: Binding(
                get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } }
            ), presenting: pendingDeletion
        ) { article in
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive) {
                do { try library.delete(article) } catch { deletionFailed = true }
            }
        } message: { _ in
            Text("删除后无法恢复。")
        }
        .alert("删除失败，请重试", isPresented: $deletionFailed) { Button("好") {} }
    }

    private func load() {
        // A failed load leaves the retry view visible.
        try? library.load()
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            Text("个人文章").font(.title2.bold())
            Text("\(library.articles.count) / \(PersonalArticle.capacity)")
                .foregroundStyle(.secondary)
            Spacer()
            TextField("搜索标题或正文", text: $library.query)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 210)
            let full = library.articles.count >= PersonalArticle.capacity
            Button("添加文章", systemImage: "plus") { editor = Editor(original: nil) }
                .buttonStyle(PanelActionStyle(layout: .action))
                .disabled(!library.loaded || full)
                .help(full ? "最多保存 100 篇文章" : "添加文章")
        }
    }

    private var sortMenu: some View {
        Menu {
            Picker("排序方式", selection: $library.order) {
                ForEach(PersonalArticle.SortOrder.allCases, id: \.self) { order in
                    Text(order.label).tag(order)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            Label(library.order.label, systemImage: "arrow.up.arrow.down")
                .labelStyle(.titleAndIcon)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .accessibilityLabel("文章排序")
        .accessibilityValue(library.order.label)
    }

    private var browser: some View {
        let rows = library.results
        let selected = rows.first { $0.id == library.selection } ?? rows.first
        return GeometryReader { proxy in
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    sortMenu
                    Divider().padding(.horizontal, 14)
                    List(rows, selection: $library.selection) { article in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(article.title).fontWeight(.medium).lineLimit(1)
                            Text("\(article.characterCount) 字").font(.caption).foregroundStyle(
                                .secondary)
                        }
                        .padding(.vertical, 5)
                        .help(article.title)
                    }
                    .listStyle(.inset)
                    .scrollContentBackground(.hidden)
                    .padding(.horizontal, 7)
                }
                .frame(width: min(260, proxy.size.width * 0.32))
                Divider()
                if let selected {
                    preview(selected)
                } else {
                    ContentUnavailableView.search(text: library.query)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .modifier(PanelStyle())
        }
        .onChange(of: rows.map(\.id), initial: true) {
            library.selection = selected?.id
        }
    }

    private func preview(_ article: PersonalArticle) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(article.title).font(.title2.bold()).lineLimit(2).help(article.title)
                Spacer()
                Button("编辑", systemImage: "pencil") { editor = Editor(original: article) }
                    .help("编辑文章")
                Button("删除", systemImage: "trash") { pendingDeletion = article }
                    .help("删除文章")
            }
            .buttonStyle(PanelActionStyle(layout: .action))
            ScrollView {
                Text(verbatim: article.content)
                    .font(.title3)
                    .lineSpacing(6)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .id(article.id)
            Divider()
            HStack {
                Text("\(article.characterCount) 字").foregroundStyle(.secondary)
                Spacer()
                Button("开始跟打", systemImage: "play.fill") { onPractice(article) }
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
    }
}

private extension PersonalArticle.SortOrder {
    var label: String {
        switch self {
        case .pinyin: "按拼音排序"
        case .shortestFirst: "字数升序"
        case .longestFirst: "字数降序"
        }
    }
}
#endif
