import SwiftUI
#if canImport(AgentIslandUI)
import AgentIslandUI
#endif

@main
struct CodexIslandDemo: App {
    var body: some Scene {
        WindowGroup {
            IslandDemo()
        }
    }
}
