import SwiftUI

enum AppTheme {
    static let panelSpacing: CGFloat = 20
    static let horizontalMargin: CGFloat = 20
    static let panelHorizontalPadding: CGFloat = 32
    static let topMargin: CGFloat = 40
    static let bottomMargin: CGFloat = 56
    static let maximumWidth: CGFloat = 960

    #if os(macOS)
    /// Reduces vertical padding and gaps together while keeping the text at its normal size.
    static func panelSpacing(for height: CGFloat) -> CGFloat {
        let compactSpacing: CGFloat = 6
        let minimumHeight = WindowConfiguration.minimumSize.height
        let heightRange = WindowConfiguration.defaultSize.height - minimumHeight
        let fraction = min(1, max(0, (height - minimumHeight) / heightRange))
        return compactSpacing + (panelSpacing - compactSpacing) * fraction
    }
    #endif

    static func resolveCanvasColor(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.098, green: 0.106, blue: 0.125)
            : Color(red: 0.953, green: 0.961, blue: 0.973)
    }
}

extension EnvironmentValues {
    @Entry var practicePanelSpacing: CGFloat = AppTheme.panelSpacing
}

extension View {
    func applyPracticePanelStyle(isInput: Bool = false) -> some View {
        modifier(PracticePanel(isInput: isInput))
    }
}

private struct PracticePanel: ViewModifier {
    let isInput: Bool
    @Environment(\.practicePanelSpacing) private var panelSpacing
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        let fill = scheme == .dark ? Color(red: 0.145, green: 0.157, blue: 0.18) : .white
        let border = isInput ? Color.accentColor.opacity(0.45) : Color.primary.opacity(0.06)
        content
            .padding(.horizontal, AppTheme.panelHorizontalPadding)
            .padding(.vertical, panelSpacing)
            .background {
                shape.fill(fill)
                    .shadow(color: .black.opacity(0.055), radius: 5, y: 2)
            }
            .overlay {
                shape.strokeBorder(border).allowsHitTesting(false)
            }
    }
}
