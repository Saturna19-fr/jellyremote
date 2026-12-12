import SwiftUI

@main
struct JellyRemoteApp: App {
    @State private var state = AppState()

    var body: some Scene {
        WindowGroup {
            Group {
                if state.isLoggedIn { RemoteView() } else { LoginView() }
            }
            .environment(state)
            .tint(Color(red: 0.64, green: 0.36, blue: 0.77))
            .preferredColorScheme(.dark)
        }
    }
}
