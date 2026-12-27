import CoreGraphics

/// Platform-specific defaults for newly created windows.
enum WindowConfiguration {
    #if os(macOS)
    static let defaultSize = CGSize(width: 900, height: 800)
    #endif
}
