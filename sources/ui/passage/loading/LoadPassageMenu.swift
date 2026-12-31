import SwiftUI

/// Offers passage dialogs and shortcuts to the two practice libraries.
struct LoadPassageMenu: View {
    let workspace: PracticeWorkspace
    @State private var isPassageOptionsPresented = false

    var body: some View {
        Button {
            isPassageOptionsPresented.toggle()
        } label: {
            Label("载文", systemImage: "doc.badge.plus")
        }
        .buttonStyle(PanelActionStyle(layout: .menu))
        .fixedSize()
        .help("载文")
        .popover(isPresented: $isPassageOptionsPresented, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 0) {
                PassageOption(title: "打开写字板", systemImage: "square.and.pencil") {
                    isPassageOptionsPresented = false
                    workspace.passageDialog = .editor
                }
                PassageOption(title: "网络文章", systemImage: "globe") {
                    isPassageOptionsPresented = false
                    workspace.passageDialog = .online
                }
                PassageOption(title: "内置文章", systemImage: "books.vertical") {
                    isPassageOptionsPresented = false
                    workspace.passageDialog = .builtIn
                }
                #if os(macOS)
                Divider()
                PassageOption(title: "错题本", systemImage: "text.book.closed") {
                    isPassageOptionsPresented = false
                    workspace.selectSection(.mistakeBook)
                }
                PassageOption(title: "个人文章", systemImage: "doc.text") {
                    isPassageOptionsPresented = false
                    workspace.selectSection(.personalArticles)
                }
                #endif
            }
            .fixedSize()
            .padding(5)
        }
    }
}

/// The whole row is clickable. Only the row under the pointer is highlighted.
private struct PassageOption: View {
    let title: LocalizedStringKey
    let systemImage: String
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Label {
                Text(title)
                    .foregroundStyle(Color.primary)
            } icon: {
                Image(systemName: systemImage)
                    .foregroundStyle(Color.accentColor)
            }
            .font(.subheadline.weight(.medium))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                .primary.opacity(isHovered ? 0.13 : 0),
                in: RoundedRectangle(cornerRadius: 7)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover {
            isHovered = $0
        }
    }
}

#Preview("Load Passage Menu") {
    @Previewable @State var workspace = PracticeWorkspace { try PracticeStore(path: ":memory:") }
    LoadPassageMenu(workspace: workspace)
        .padding()
        .modifier(PassageDialogPresenter(workspace: workspace))
        .frame(width: 900, height: 800)
}
