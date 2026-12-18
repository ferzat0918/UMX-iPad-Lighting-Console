import SwiftUI

@main
struct ExhibitionLightControlApp: App {
    @StateObject private var store = ConsoleStore()

    var body: some Scene {
        WindowGroup {
            MainConsoleView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
        }
    }
}
