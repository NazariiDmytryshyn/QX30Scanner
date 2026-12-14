import SwiftUI
import CoreBluetooth

struct ConnectionView: View {
    @EnvironmentObject var vm: ScannerViewModel

    var body: some View {
        NavigationStack {
            List {
                Section("Status") {
                    LabeledContent("State", value: stateText)
                    LabeledContent("Adapter", value: vm.connectedName ?? "—")
                    Text(vm.statusMessage)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("Adapter") {
                    Button {
                        vm.startScan()
                    } label: {
                        Label("Scan for adapters", systemImage: "magnifyingglass")
                    }

                    ForEach(vm.discovered, id: \.identifier) { p in
                        Button {
                            vm.connect(p)
                        } label: {
                            HStack {
                                Text(p.name ?? "Unknown")
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                }

                Section {
                    Button {
                        Task { await vm.initializeAdapter() }
                    } label: {
                        Label("Initialize (ELM / CAN 500k)", systemImage: "bolt")
                    }
                    .disabled(vm.connectionState != .ready)

                    Button(role: .destructive) {
                        vm.disconnect()
                    } label: {
                        Label("Disconnect", systemImage: "xmark.circle")
                    }
                } footer: {
                    Text("Turn the ignition on (engine running is best) before initializing, so every module is powered.")
                }
            }
            .navigationTitle("QX30 Scan")
        }
    }

    private var stateText: String {
        switch vm.connectionState {
        case .poweredOff: return "Idle"
        case .scanning: return "Scanning…"
        case .connecting: return "Connecting…"
        case .connected: return "Linking…"
        case .ready: return vm.elmReady ? "Online" : "Ready to init"
        case .failed(let m): return m
        }
    }
}
