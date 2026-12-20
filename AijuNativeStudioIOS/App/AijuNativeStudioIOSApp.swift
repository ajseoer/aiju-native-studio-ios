import SwiftUI

@main
@MainActor
struct AijuNativeStudioIOSApp: App {
    @StateObject private var store = StudioStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .preferredColorScheme(.light)
        }
    }
}
