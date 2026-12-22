import SwiftUI

/// Each window creates its own root view so practice sessions stay independent.
@main struct MyApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
