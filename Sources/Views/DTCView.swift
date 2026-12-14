import SwiftUI

struct DTCView: View {
    @EnvironmentObject var vm: ScannerViewModel

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        Task { await vm.readAllDTCs() }
                    } label: {
                        Label("Read codes from all modules", systemImage: "list.bullet.rectangle")
                    }
                    .disabled(!vm.elmReady)
                }

                ForEach(vm.ecus) { ecu in
                    Section {
                        let codes = vm.dtcsByEcu[ecu.name]
                        if let codes, !codes.isEmpty {
                            ForEach(codes) { dtc in
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(dtc.code).font(.body.monospaced().bold())
                                    if let s = dtc.status {
                                        Text(s).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Text(dtc.displayDescription)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        } else if codes != nil {
                            Text("No codes").foregroundStyle(.secondary).font(.footnote)
                        } else {
                            Text("Not read yet").foregroundStyle(.tertiary).font(.footnote)
                        }

                        HStack {
                            Button("Read") { Task { await vm.readDTCs(for: ecu) } }
                                .buttonStyle(.bordered)
                            Button("Clear", role: .destructive) { Task { await vm.clearDTCs(for: ecu) } }
                                .buttonStyle(.bordered)
                        }
                        .font(.footnote)
                        .disabled(!vm.elmReady)
                    } header: {
                        Text(ecu.name)
                    }
                }
            }
            .navigationTitle("Codes")
        }
    }
}
