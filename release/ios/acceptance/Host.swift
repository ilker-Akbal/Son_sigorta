import SwiftUI

@main
struct AcceptanceHost: App {
    @State private var touched = false

    var body: some Scene {
        WindowGroup {
            VStack(spacing: 24) {
                Text("Türkçe")
                Button("Simulator check") { touched = true }
                if touched { Text("Touch passed") }
            }
            .font(.title)
        }
    }
}
