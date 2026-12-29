import SwiftUI

/// Shared visual feedback for actions in practice panels.
struct PanelActionStyle: ButtonStyle {
    enum Layout {
        case action
        case menu
        case titledMenu
    }

    let layout: Layout
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        let isHighlighted = isEnabled && isHovered

        label(for: configuration)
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

    @ViewBuilder
    private func label(for configuration: Configuration) -> some View {
        if layout == .titledMenu {
            configuration.label
                .labelStyle(PanelMenuLabelStyle())
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
        } else {
            HStack(spacing: 5) {
                configuration.label.labelStyle(.iconOnly)
                if layout == .menu {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .accessibilityHidden(true)
                }
            }
            .font(.system(size: 14, weight: .medium))
            .frame(width: layout == .menu ? 44 : 32, height: 26)
        }
    }
}

/// Keep the selected category visible between the filter icon and disclosure arrow.
private struct PanelMenuLabelStyle: LabelStyle {
    @ScaledMetric(relativeTo: .subheadline) private var iconInset: CGFloat = 20

    func makeBody(configuration: Configuration) -> some View {
        configuration.title
            .padding(.horizontal, iconInset)
            .frame(minWidth: 68)
            .overlay {
                HStack {
                    configuration.icon
                    Spacer()
                    Image(systemName: "chevron.down")
                        .imageScale(.small)
                        .accessibilityHidden(true)
                }
            }
    }
}

#Preview("Panel Action Buttons") {
    HStack {
        Button("数据", systemImage: "slider.horizontal.3") {}
            .buttonStyle(PanelActionStyle(layout: .menu))
        Button("载文", systemImage: "doc.badge.plus") {}
            .buttonStyle(PanelActionStyle(layout: .menu))
        Button("重打", systemImage: "arrow.counterclockwise") {}
            .buttonStyle(PanelActionStyle(layout: .action))
        Button("乱序", systemImage: "shuffle") {}
            .buttonStyle(PanelActionStyle(layout: .action))
    }
    .fixedSize()
    .padding()
}
