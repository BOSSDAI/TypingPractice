import SwiftUI

@main struct TypingPracticeApp: App {
    var body: some Scene {
        WindowGroup {
            PracticeView()
        }
        #if os(macOS)
        .windowStyle(.hiddenTitleBar)
        .defaultSize(WindowConfiguration.defaultSize)
        #endif
    }
}
