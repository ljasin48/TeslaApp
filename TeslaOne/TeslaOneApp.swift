import SwiftUI

@main
struct TeslaOneApp: App {
    @StateObject private var model = TeslaOneAppModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(model)
                .preferredColorScheme(.dark)
        }
    }
}
