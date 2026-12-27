import SwiftUI

/// Shared visual feedback for actions in practice panels.
struct PanelActionStyle: ButtonStyle {
    var showsChevron = true
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        let isHighlighted = isEnabled && isHovered

        configuration.label
            .labelStyle(PanelActionLabelStyle(showsChevron: showsChevron))
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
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

/// Center menu titles between the symbols and keep direct actions centered as a pair.
private struct PanelActionLabelStyle: LabelStyle {
    let showsChevron: Bool
    @ScaledMetric(relativeTo: .subheadline) private var iconInset: CGFloat = 20

    func makeBody(configuration: Configuration) -> some View {
        Group {
            if showsChevron {
                configuration.title
                    .padding(.horizontal, iconInset)
            } else {
                HStack(spacing: 5) {
                    configuration.icon
                    configuration.title
                }
            }
        }
        .frame(minWidth: 68)
        .overlay {
            if showsChevron {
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
}

#Preview("Panel Action Buttons") {
    HStack {
        Button("数据", systemImage: "slider.horizontal.3") {}
            .buttonStyle(PanelActionStyle())
        Button("载文", systemImage: "doc.badge.plus") {}
            .buttonStyle(PanelActionStyle())
        Button("重打", systemImage: "arrow.counterclockwise") {}
            .buttonStyle(PanelActionStyle(showsChevron: false))
        Button("乱序", systemImage: "shuffle") {}
            .buttonStyle(PanelActionStyle(showsChevron: false))
    }
    .fixedSize()
    .padding()
}
