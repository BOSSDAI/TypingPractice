import SwiftUI

enum AppTheme {
    static let panelSpacing: CGFloat = 20
    static let horizontalMargin: CGFloat = 32
    static let topMargin: CGFloat = 16
    static let bottomMargin: CGFloat = 32
    static let maximumWidth: CGFloat = 960
    static let maximumHeight: CGFloat = 820

    /// Centering this container leaves 40% of excess height above the workspace.
    static func calculateWorkspaceContainerHeight(for height: CGFloat) -> CGFloat {
        let topShare: CGFloat = 0.4
        let excess = max(0, height - maximumHeight)
        return height - 2 * topShare * excess
    }

    static func resolveCanvasColor(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.098, green: 0.106, blue: 0.125)
            : Color(red: 0.953, green: 0.961, blue: 0.973)
    }
}

extension View {
    func applyPracticePanelStyle(isInput: Bool = false) -> some View {
        modifier(PracticePanel(isInput: isInput))
    }
}

private struct PracticePanel: ViewModifier {
    let isInput: Bool
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        let fill = scheme == .dark ? Color(red: 0.145, green: 0.157, blue: 0.18) : .white
        let border = isInput ? Color.accentColor.opacity(0.45) : Color.primary.opacity(0.06)
        content
            .padding(20)
            .background {
                shape.fill(fill)
                    .shadow(color: .black.opacity(0.055), radius: 5, y: 2)
            }
            .overlay {
                shape.strokeBorder(border).allowsHitTesting(false)
            }
    }
}
