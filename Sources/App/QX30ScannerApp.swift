import SwiftUI

@main
struct QX30ScannerApp: App {
    @StateObject private var scanner = ScannerViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(scanner)
        }
    }
}
