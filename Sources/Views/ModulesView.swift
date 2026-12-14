import SwiftUI

struct ModulesView: View {
    @EnvironmentObject var vm: ScannerViewModel
    @State private var showingAdd = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        Task { await vm.scanAllModules() }
                    } label: {
                        Label("Scan all modules", systemImage: "dot.radiowaves.left.and.right")
                    }
                    .disabled(!vm.elmReady)
                } footer: {
                    Text("Probes every module in the list. Green = answered. Grey = no reply (either not fitted, or the address needs correcting).")
                }

                Section("Modules") {
                    ForEach(vm.ecus) { ecu in
                        ModuleRow(ecu: ecu, result: result(for: ecu))
                    }
                    .onDelete { vm.removeECUs(at: $0) }
                }

                Section {
                    Button {
                        showingAdd = true
                    } label: {
                        Label("Add module address", systemImage: "plus")
                    }
                    Button(role: .destructive) {
                        vm.resetECUs()
                    } label: {
                        Label("Reset to defaults", systemImage: "arrow.counterclockwise")
                    }
                } footer: {
                    Text("As you confirm a module's real request/response IDs from captured Xentry traffic, add or edit it here.")
                }
            }
            .navigationTitle("Modules")
            .sheet(isPresented: $showingAdd) {
                AddECUView { vm.addECU($0) }
            }
        }
    }

    private func result(for ecu: ECU) -> ModuleScanResult? {
        vm.scanResults.first { $0.ecu.name == ecu.name }
    }
}

private struct ModuleRow: View {
    let ecu: ECU
    let result: ModuleScanResult?

    var body: some View {
        HStack {
            Circle()
                .fill(color)
                .frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(ecu.name)
                HStack(spacing: 6) {
                    Text("req \(ecu.txHeader) · rsp \(ecu.rxHeader)")
                    if ecu.confidence == .unconfirmed {
                        Text("unverified")
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .background(Color.orange.opacity(0.2), in: Capsule())
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
            Spacer()
        }
    }

    private var color: Color {
        guard let result else { return .gray.opacity(0.4) }
        return result.present ? .green : .gray.opacity(0.4)
    }
}
