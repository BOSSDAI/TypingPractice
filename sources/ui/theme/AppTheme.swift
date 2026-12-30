import SwiftUI

enum AppTheme {
    static let panelTitleFont = Font.subheadline.weight(.semibold)
    static let practiceLineSpacing: CGFloat = 8
    // A neutral language keeps Chinese line balancing from moving previously typed characters
    // to the next line when only a few characters of that line have been entered.
    static let practiceLayoutLanguage = "und"
    static let panelSpacing: CGFloat = 20
    static let minimumHorizontalMargin: CGFloat = 20
    static let panelHorizontalPadding: CGFloat = 32
    static let bottomMargin: CGFloat = 56
    static let maximumPanelWidth: CGFloat = 920

    #if os(macOS)
    static let defaultPracticeFont = NSFont.preferredFont(forTextStyle: .title1)

    /// Keeps the system title font at the default size and adjusts both text areas together.
    static func practiceFont(sizeStep: Int) -> NSFont {
        guard sizeStep != 0 else { return defaultPracticeFont }
        return .systemFont(ofSize: defaultPracticeFont.pointSize + CGFloat(sizeStep) * 2)
    }

    /// Measure from the window edge even when the toolbar stops reserving space in full screen.
    static func topMargin(contentOriginY: CGFloat) -> CGFloat {
        let preferredTopInset: CGFloat = 72
        return max(0, preferredTopInset - contentOriginY)
    }

    /// Keep enough width for six metric columns as the side margins contract.
    static func horizontalMargin(for width: CGFloat) -> CGFloat {
        let preferredMargin: CGFloat = 80
        let minimumPanelWidth = WindowConfiguration.minimumSize.width - 2 * minimumHorizontalMargin
        let availableMargin = (width - minimumPanelWidth) / 2
        return min(preferredMargin, max(minimumHorizontalMargin, availableMargin))
    }

    /// Reduces vertical padding and gaps together while keeping the text at its normal size.
    static func panelSpacing(for height: CGFloat) -> CGFloat {
        let compactSpacing: CGFloat = 6
        let minimumHeight = WindowConfiguration.minimumSize.height
        let heightRange = WindowConfiguration.defaultSize.height - minimumHeight
        let fraction = min(1, max(0, (height - minimumHeight) / heightRange))
        return compactSpacing + (panelSpacing - compactSpacing) * fraction
    }
    #else
    static let topMargin: CGFloat = 40
    #endif

    static func resolveCanvasColor(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.098, green: 0.106, blue: 0.125)
            : Color(red: 0.953, green: 0.961, blue: 0.973)
    }
}

extension EnvironmentValues {
    #if os(macOS)
    @Entry var practiceFont: NSFont = AppTheme.defaultPracticeFont
    #endif
    @Entry var practicePanelSpacing: CGFloat = AppTheme.panelSpacing
}

extension View {
    func applyPracticePanelStyle(isFocused: Bool = false) -> some View {
        modifier(PracticePanel(isFocused: isFocused))
    }
}

private struct PracticePanel: ViewModifier {
    let isFocused: Bool
    @Environment(\.practicePanelSpacing) private var panelSpacing

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, AppTheme.panelHorizontalPadding)
            .padding(.vertical, panelSpacing)
            .modifier(PanelStyle(isFocused: isFocused))
    }
}

/// Shared panel appearance. Each panel controls its own content insets.
struct PanelStyle: ViewModifier {
    var isFocused = false
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        let fill = scheme == .dark ? Color(red: 0.145, green: 0.157, blue: 0.18) : .white
        let border = isFocused ? Color.accentColor.opacity(0.45) : Color.primary.opacity(0.06)
        content
            .background {
                shape.fill(fill)
                    .shadow(color: .black.opacity(0.085), radius: 7, y: 3)
            }
            .overlay {
                shape.strokeBorder(border).allowsHitTesting(false)
            }
    }
}
