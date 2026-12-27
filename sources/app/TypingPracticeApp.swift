import SwiftUI

@main struct TypingPracticeApp: App {
    var body: some Scene {
        WindowGroup {
            PracticeView()
        }
        #if os(macOS)
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(WindowConfiguration.defaultSize)
        #endif
    }
}
