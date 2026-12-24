import SwiftUI

@main
@MainActor
struct AijuNativeStudioIOSApp: App {
    var body: some Scene {
        WindowGroup {
            WebShellView()
                .preferredColorScheme(.light)
        }
    }
}
