#if os(macOS)
import SwiftUI

extension EnvironmentValues {
    @Entry var practiceWindowSize: CGSize = WindowConfiguration.defaultSize
}

/// Sizes the passage sheets from their presenting window, before the practice panels are capped.
struct PassageSheetLayout: ViewModifier {
    @Environment(\.practiceWindowSize) private var windowSize

    func body(content: Content) -> some View {
        let size = Self.size(for: windowSize)
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        content
            .frame(width: size.width, height: size.height)
            .background {
                shape.fill(.background)
                    .shadow(color: .black.opacity(0.2), radius: 24, y: 8)
            }
            .overlay {
                shape.strokeBorder(.primary.opacity(0.15)).allowsHitTesting(false)
            }
    }

    /// Leaves room around the sheet and limits the line length on large displays.
    ///
    /// - Parameter windowSize: The available area in the current practice window.
    /// - Returns: The sheet size in points, including its padding and controls.
    static func size(for windowSize: CGSize) -> CGSize {
        let width = (windowSize.width * 0.75).rounded()
        let height = (windowSize.height * 0.8).rounded()
        return CGSize(
            width: min(max(width, 490), 1_080),
            height: min(max(height, 510), 900))
    }
}
#endif
