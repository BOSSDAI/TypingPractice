import SwiftUI

/// Shared visual feedback for actions in practice panel headers.
struct PanelActionStyle: ButtonStyle {
    var showsChevron = true
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.label
                .labelStyle(.titleAndIcon)
            Spacer(minLength: 0)
            if showsChevron {
                Image(systemName: "chevron.down")
                    .imageScale(.small)
                    .accessibilityHidden(true)
            }
        }
        .font(.subheadline.weight(.medium))
        .frame(minWidth: 88)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            .primary.opacity(configuration.isPressed ? 0.19 : (isHovered ? 0.13 : 0.07)),
            in: RoundedRectangle(cornerRadius: 7)
        )
        .contentShape(Rectangle())
        .onHover {
            isHovered = $0
        }
    }
}

#Preview("Panel Action Buttons") {
    HStack {
        Button("载文", systemImage: "doc.badge.plus") {}
            .buttonStyle(PanelActionStyle())
        Button("重打", systemImage: "arrow.counterclockwise") {}
            .buttonStyle(PanelActionStyle(showsChevron: false))
    }
    .fixedSize()
    .padding()
}
