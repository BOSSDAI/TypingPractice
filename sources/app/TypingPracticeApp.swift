import SwiftUI

@main struct TypingPracticeApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(PracticeMenuBar.self) private var menuBar
    #endif

    var body: some Scene {
        WindowGroup {
            #if os(macOS)
            if #available(macOS 26, *) {
                PracticeView()
                    .toolbar {
                        // Use the native toolbar inset for the three window controls.
                        ToolbarSpacer(.flexible)
                    }
                    .windowToolbarFullScreenVisibility(.onHover)
                    .padding(.top, -20)  // Absorb the extra toolbar height in the top margin.
            } else {
                PracticeView()
                    .windowToolbarFullScreenVisibility(.onHover)
            }
            #else
            PracticeView()
            #endif
        }
        #if os(macOS)
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(WindowConfiguration.defaultSize)
        .commands { PracticeCommands() }
        #endif
    }
}
