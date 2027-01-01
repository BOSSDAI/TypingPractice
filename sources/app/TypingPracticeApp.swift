import SwiftUI

@main struct TypingPracticeApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(PracticeMenuBar.self) private var menuBar

    private let updates = AppUpdates()

    init() {
        NSWindow.allowsAutomaticWindowTabbing = false
    }
    #endif

    var body: some Scene {
        #if os(macOS)
        Window("打着玩儿跟打器", id: "practice") {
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
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(WindowConfiguration.defaultSize)
        .commands { PracticeCommands(updates: updates) }
        #else
        WindowGroup {
            PracticeView()
        }
        #endif
    }
}
