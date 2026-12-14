import Foundation
import CoreBluetooth
import SwiftUI
import Combine

@MainActor
final class ScannerViewModel: ObservableObject {
    let ble = BLEManager()
    private lazy var diag = DiagnosticService(ble: ble)
    private var cancellables = Set<AnyCancellable>()

    @Published var ecus: [ECU] = MercedesECUs.load()
    @Published var scanResults: [ModuleScanResult] = []
    @Published var dtcsByEcu: [String: [DTC]] = [:]
    @Published var liveValues: [LiveValue] = []
    @Published var log: [LogEntry] = []

    @Published var isBusy = false
    @Published var busyLabel = ""
    @Published var elmReady = false
    @Published var statusMessage = "Not connected"

    init() {
        ble.onLog = { [weak self] dir, text in
            Task { @MainActor in
                self?.appendLog(dir, text)
            }
        }
        // Re-publish the BLE manager's changes so views reading ble.state /
        // ble.discovered through this view model update.
        ble.objectWillChange
            .sink { [weak self] in self?.objectWillChange.send() }
            .store(in: &cancellables)
    }

    var connectionState: BLEManager.ConnectionState { ble.state }
    var discovered: [CBPeripheral] { ble.discovered }
    var connectedName: String? { ble.connectedName }

    // MARK: - Connection

    func startScan() { ble.startScan() }
    func connect(_ p: CBPeripheral) { ble.connect(p) }

    func disconnect() {
        ble.disconnect()
        elmReady = false
        statusMessage = "Disconnected"
    }

    func initializeAdapter() async {
        guard ble.state == .ready else {
            statusMessage = "Adapter not ready yet"
            return
        }
        setBusy("Initializing adapter…")
        defer { clearBusy() }
        do {
            let ok = try await diag.connectAndInit()
            elmReady = true
            statusMessage = ok ? "Adapter online, engine responding"
                               : "Adapter online, but no engine reply (check ignition)"
        } catch {
            statusMessage = "Init failed: \(error.localizedDescription)"
        }
    }

    // MARK: - Module scan

    func scanAllModules() async {
        setBusy("Scanning modules…")
        defer { clearBusy() }
        let list = ecus
        let results = await diag.scanModules(list) { [weak self] ecu in
            Task { @MainActor in self?.busyLabel = "Probing \(ecu.shortCode)…" }
        }
        scanResults = results
        let found = results.filter { $0.present }.count
        statusMessage = "Found \(found) of \(results.count) modules"
    }

    // MARK: - DTCs

    func readDTCs(for ecu: ECU) async {
        setBusy("Reading codes from \(ecu.shortCode)…")
        defer { clearBusy() }
        do {
            let codes = try await diag.readDTCs(ecu)
            dtcsByEcu[ecu.name] = codes
            statusMessage = codes.isEmpty ? "\(ecu.shortCode): no codes"
                                          : "\(ecu.shortCode): \(codes.count) code(s)"
        } catch {
            statusMessage = "Read failed: \(error.localizedDescription)"
        }
    }

    func readAllDTCs() async {
        setBusy("Reading all codes…")
        defer { clearBusy() }
        let present = scanResults.filter { $0.present }.map { $0.ecu }
        let targets = present.isEmpty ? ecus : present
        for ecu in targets {
            busyLabel = "Reading \(ecu.shortCode)…"
            if let codes = try? await diag.readDTCs(ecu) {
                dtcsByEcu[ecu.name] = codes
            }
        }
        let total = dtcsByEcu.values.reduce(0) { $0 + $1.count }
        statusMessage = "Total \(total) code(s) across modules"
    }

    func clearDTCs(for ecu: ECU) async {
        setBusy("Clearing codes on \(ecu.shortCode)…")
        defer { clearBusy() }
        do {
            try await diag.clearDTCs(ecu)
            dtcsByEcu[ecu.name] = []
            statusMessage = "\(ecu.shortCode): cleared"
        } catch {
            statusMessage = "Clear failed: \(error.localizedDescription)"
        }
    }

    // MARK: - Live data

    func refreshLiveData() async {
        guard let engine = ecus.first(where: { $0.shortCode == "ME" }) else { return }
        do {
            liveValues = try await diag.readLiveData(engine)
        } catch {
            statusMessage = "Live data failed: \(error.localizedDescription)"
        }
    }

    // MARK: - Console

    func sendRaw(_ cmd: String) async {
        let trimmed = cmd.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        _ = try? await diag.sendRaw(trimmed)
    }

    // MARK: - ECU editing

    func addECU(_ ecu: ECU) {
        ecus.append(ecu)
        MercedesECUs.save(ecus)
    }

    func removeECUs(at offsets: IndexSet) {
        ecus.remove(atOffsets: offsets)
        MercedesECUs.save(ecus)
    }

    func resetECUs() {
        MercedesECUs.reset()
        ecus = MercedesECUs.starter
    }

    // MARK: - Log

    func appendLog(_ dir: LogEntry.Direction, _ text: String) {
        log.append(LogEntry(time: Date(), direction: dir, text: text))
        if log.count > 2000 { log.removeFirst(log.count - 2000) }
    }

    func clearLog() { log.removeAll() }

    func exportLog() -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "HH:mm:ss.SSS"
        return log.map { entry in
            let tag: String
            switch entry.direction {
            case .tx: tag = "TX "
            case .rx: tag = "RX "
            case .info: tag = "-- "
            case .error: tag = "!! "
            }
            return "\(fmt.string(from: entry.time)) \(tag)\(entry.text)"
        }.joined(separator: "\n")
    }

    // MARK: - Busy helpers

    private func setBusy(_ label: String) { isBusy = true; busyLabel = label }
    private func clearBusy() { isBusy = false; busyLabel = "" }
}
