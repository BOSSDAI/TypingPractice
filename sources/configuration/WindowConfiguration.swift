import CoreGraphics

/// Platform-specific defaults for newly created windows.
enum WindowConfiguration {
    #if os(macOS)
    // Six metric columns keep all twelve metrics within two rows.
    static let minimumSize = CGSize(width: 680, height: 600)
    static let defaultSize = CGSize(width: 900, height: 800)
    #endif
}
