import SwiftUI

struct ContentView: View {
    @EnvironmentObject var vm: ScannerViewModel

    var body: some View {
        TabView {
            ConnectionView()
                .tabItem { Label("Connect", systemImage: "antenna.radiowaves.left.and.right") }
            ModulesView()
                .tabItem { Label("Modules", systemImage: "square.stack.3d.up") }
            DTCView()
                .tabItem { Label("Codes", systemImage: "exclamationmark.triangle") }
            LiveDataView()
                .tabItem { Label("Live", systemImage: "waveform.path.ecg") }
            ConsoleView()
                .tabItem { Label("Console", systemImage: "terminal") }
            LogView()
                .tabItem { Label("Log", systemImage: "doc.plaintext") }
        }
        .overlay(alignment: .top) {
            if vm.isBusy {
                HStack(spacing: 8) {
                    ProgressView()
                    Text(vm.busyLabel).font(.footnote)
                }
                .padding(8)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(.top, 4)
            }
        }
    }
}
