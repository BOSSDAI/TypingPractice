import SwiftUI

@main struct TypingPracticeApp: App {
    var body: some Scene {
        WindowGroup {
            PracticeView()
                #if os(macOS)
            .toolbar {
                // Use the native toolbar inset for the three window controls.
                ToolbarSpacer(.flexible)
            }
            .windowToolbarFullScreenVisibility(.onHover)
            .padding(.top, -20)  // Absorb the extra toolbar height in the top margin.
                #endif
        }
        #if os(macOS)
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(WindowConfiguration.defaultSize)
        #endif
    }
}
