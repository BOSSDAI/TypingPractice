import SwiftUI

/// Offers manual, built-in, and online passages for a new practice session.
struct LoadPassageMenu: View {
    let currentPassageText: String
    let onStartSession: (PracticeSession) -> Void

    @State private var isPassageEditorPresented = false
    @State private var isOnlinePassagePresented = false
    @State private var isBuiltInPassagePresented = false
    @State private var isPassageOptionsPresented = false

    var body: some View {
        Button {
            isPassageOptionsPresented.toggle()
        } label: {
            Label("载文", systemImage: "doc.badge.plus")
        }
        .buttonStyle(PanelActionStyle())
        .fixedSize()
        .popover(isPresented: $isPassageOptionsPresented, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 0) {
                PassageOption(title: "打开写字板", systemImage: "square.and.pencil") {
                    isPassageOptionsPresented = false
                    isPassageEditorPresented = true
                }
                PassageOption(title: "网络文章", systemImage: "globe") {
                    isPassageOptionsPresented = false
                    isOnlinePassagePresented = true
                }
                PassageOption(title: "内置文章", systemImage: "books.vertical") {
                    isPassageOptionsPresented = false
                    isBuiltInPassagePresented = true
                }
            }
            .fixedSize()
            .padding(5)
        }
        .sheet(isPresented: $isPassageEditorPresented) {
            PassageEditor { text in
                onStartSession(PracticeSession(passageText: text))
            }
        }
        .sheet(isPresented: $isOnlinePassagePresented) {
            OnlinePassageSheet(currentPassageText: currentPassageText) { passage in
                onStartSession(PracticeSession(passage: passage))
            }
        }
        .sheet(isPresented: $isBuiltInPassagePresented) {
            BuiltInPassageSheet { passage in
                onStartSession(PracticeSession(passage: passage))
            }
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
    @Previewable @State var passageText = PracticeConfiguration.initialPassageText
    LoadPassageMenu(currentPassageText: passageText) { passageText = $0.passage.text }
        .padding()
}
