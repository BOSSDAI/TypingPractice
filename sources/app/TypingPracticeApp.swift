import SwiftUI

/// Each window creates its own root view so practice sessions stay independent.
@main struct TypingPracticeApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        #if os(macOS)
        .defaultSize(width: 900, height: 600)
        #endif
    }
}
