import SwiftUI

/// Presents the passage editor and forwards confirmed text to the workspace.
struct LoadPassageMenu: View {
    let onLoadPassage: (String) -> Void

    @State private var isPassageEditorPresented = false
    @State private var isPassageOptionsPresented = false
    @State private var isOpenEditorButtonHovered = false

    var body: some View {
        Button {
            isPassageOptionsPresented.toggle()
        } label: {
            Label("载文", systemImage: "doc.badge.plus")
        }
        .buttonStyle(PanelActionStyle())
        .fixedSize()
        .popover(isPresented: $isPassageOptionsPresented, arrowEdge: .bottom) {
            Button {
                isPassageOptionsPresented = false
                isPassageEditorPresented = true
            } label: {
                Label {
                    Text("打开写字板")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Color.primary)
                } icon: {
                    Image(systemName: "square.and.pencil")
                        .foregroundStyle(Color.accentColor)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    .primary.opacity(isOpenEditorButtonHovered ? 0.13 : 0),
                    in: RoundedRectangle(cornerRadius: 7)
                )
                .contentShape(Rectangle())
                .onHover {
                    isOpenEditorButtonHovered = $0
                }
            }
            .buttonStyle(.plain)
            .padding(5)
            .onDisappear {
                isOpenEditorButtonHovered = false
            }
        }
        .sheet(isPresented: $isPassageEditorPresented) {
            PassageEditor(onLoad: onLoadPassage)
        }
    }
}

#Preview("Load Passage Menu") {
    LoadPassageMenu { _ in }
        .padding()
}
