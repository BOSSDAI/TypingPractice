import SwiftUI

/// Offers manual, built-in, and online passages for a new practice session.
struct LoadPassageMenu: View {
    @Environment(\.passageDialog) private var dialog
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
                    dialog.wrappedValue = .editor
                }
                PassageOption(title: "网络文章", systemImage: "globe") {
                    isPassageOptionsPresented = false
                    dialog.wrappedValue = .online
                }
                PassageOption(title: "内置文章", systemImage: "books.vertical") {
                    isPassageOptionsPresented = false
                    dialog.wrappedValue = .builtIn
                }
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
    @Previewable @State var dialog: PassageDialog?
    let session = PracticeSession(passageText: "")
    LoadPassageMenu()
        .padding()
        .modifier(
            PassageDialogPresenter(selection: $dialog, session: session) { _ in }
        )
        .frame(width: 900, height: 800)
}
