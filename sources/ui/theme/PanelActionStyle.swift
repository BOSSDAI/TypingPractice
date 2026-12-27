import SwiftUI

/// Shared visual feedback for actions in practice panels.
struct PanelActionStyle: ButtonStyle {
    var showsChevron = true
    @Environment(\.controlSize) private var controlSize
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        let isSmall = controlSize == .small
        let isHighlighted = isEnabled && isHovered

        HStack(spacing: 5) {
            configuration.label
                .labelStyle(.titleAndIcon)
            if showsChevron {
                Spacer(minLength: 0)
                Image(systemName: "chevron.down")
                    .imageScale(.small)
                    .accessibilityHidden(true)
            }
        }
        .font(.subheadline.weight(.medium))
        .frame(minWidth: isSmall ? nil : 88, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, isSmall ? 3 : 5)
        .background(
            .primary.opacity(configuration.isPressed ? 0.19 : (isHighlighted ? 0.13 : 0.07)),
            in: RoundedRectangle(cornerRadius: 7)
        )
        .opacity(isEnabled ? 1 : 0.45)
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
