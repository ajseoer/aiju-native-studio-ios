import SwiftUI

@main
@MainActor
struct AijuNativeStudioIOSApp: App {
    @StateObject private var store = StudioStore()

    init() {
        _ = AppUiConfigStore.shared
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .preferredColorScheme(.light)
        }
    }
}
