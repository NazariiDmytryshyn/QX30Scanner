import SwiftUI

struct LiveDataView: View {
    @EnvironmentObject var vm: ScannerViewModel
    @State private var autoRefresh = false
    @State private var timer: Timer?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Toggle("Auto-refresh (1s)", isOn: $autoRefresh)
                        .onChange(of: autoRefresh) { on in
                            on ? startTimer() : stopTimer()
                        }
                    Button {
                        Task { await vm.refreshLiveData() }
                    } label: {
                        Label("Refresh once", systemImage: "arrow.clockwise")
                    }
                    .disabled(!vm.elmReady)
                } footer: {
                    Text("Standard engine values over OBD mode 01. Transmission and Parktronic live data need Mercedes-specific parameters — those get added as you decode them from the car.")
                }

                Section("Engine") {
                    if vm.liveValues.isEmpty {
                        Text("No data yet").foregroundStyle(.secondary).font(.footnote)
                    }
                    ForEach(vm.liveValues) { v in
                        LabeledContent(v.name) {
                            Text("\(v.value) \(v.unit)").monospacedDigit()
                        }
                    }
                }
            }
            .navigationTitle("Live data")
            .onDisappear { stopTimer() }
        }
    }

    private func startTimer() {
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            Task { await vm.refreshLiveData() }
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }
}
