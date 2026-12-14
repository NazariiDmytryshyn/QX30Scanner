import Foundation
import CoreBluetooth

/// Talks to a BLE ELM327 adapter (e.g. Vgate iCar Pro BLE).
///
/// We don't hard-code the adapter's service/characteristic UUIDs because the
/// clones vary (FFE0/FFE1, FFF0/FFF1, 18F0/2AF0...). Instead we discover a
/// service that has BOTH a writable characteristic and a notify characteristic,
/// and use those. That makes it work across most BLE ELM327 variants.
///
/// Commands are newline-terminated ("\r") AT/OBD strings; responses stream back
/// in chunks over notify and are accumulated until the ELM327 prompt char ">".
@MainActor
final class BLEManager: NSObject, ObservableObject {

    // Discovered peripherals shown in the connect list.
    @Published var discovered: [CBPeripheral] = []
    @Published var state: ConnectionState = .poweredOff
    @Published var connectedName: String?

    enum ConnectionState: Equatable {
        case poweredOff
        case scanning
        case connecting
        case ready          // characteristics found, ELM ready to take commands
        case connected      // link up but not yet negotiated
        case failed(String)
    }

    /// Called for every log line (TX/RX/info/error) so the UI can show raw traffic.
    var onLog: ((LogEntry.Direction, String) -> Void)?

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var writeChar: CBCharacteristic?
    private var notifyChar: CBCharacteristic?
    private var writeType: CBCharacteristicWriteType = .withResponse

    // Response accumulation / async command plumbing.
    private var rxBuffer = ""
    private var pendingContinuation: CheckedContinuation<String, Error>?
    private var commandTimeoutTask: Task<Void, Never>?

    enum BLEError: Error { case notReady, timeout, disconnected }

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    // MARK: - Scanning / connection

    func startScan() {
        guard central.state == .poweredOn else {
            log(.error, "Bluetooth not powered on")
            return
        }
        discovered.removeAll()
        state = .scanning
        // nil services = discover everything; ELM clones rarely advertise a known UUID.
        central.scanForPeripherals(withServices: nil,
                                   options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        log(.info, "Scanning for adapters…")
    }

    func stopScan() {
        central.stopScan()
    }

    func connect(_ p: CBPeripheral) {
        stopScan()
        peripheral = p
        p.delegate = self
        state = .connecting
        log(.info, "Connecting to \(p.name ?? "adapter")…")
        central.connect(p, options: nil)
    }

    func disconnect() {
        if let p = peripheral { central.cancelPeripheralConnection(p) }
        resetLink()
    }

    private func resetLink() {
        writeChar = nil
        notifyChar = nil
        rxBuffer = ""
        connectedName = nil
        failPending(BLEError.disconnected)
    }

    // MARK: - Sending commands

    /// Send a raw command string and await the full response up to the ">" prompt.
    func send(_ command: String, timeout: TimeInterval = 5.0) async throws -> String {
        guard let peripheral, let writeChar else { throw BLEError.notReady }

        // Only one command in flight at a time.
        if pendingContinuation != nil { failPending(BLEError.timeout) }

        rxBuffer = ""
        let payload = command + "\r"
        guard let data = payload.data(using: .ascii) else { throw BLEError.notReady }

        log(.tx, command)
        peripheral.writeValue(data, for: writeChar, type: writeType)

        return try await withCheckedThrowingContinuation { cont in
            self.pendingContinuation = cont
            self.commandTimeoutTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                await MainActor.run { self?.failPending(BLEError.timeout) }
            }
        }
    }

    private func completePending(_ response: String) {
        commandTimeoutTask?.cancel()
        commandTimeoutTask = nil
        let cont = pendingContinuation
        pendingContinuation = nil
        cont?.resume(returning: response)
    }

    private func failPending(_ error: Error) {
        commandTimeoutTask?.cancel()
        commandTimeoutTask = nil
        let cont = pendingContinuation
        pendingContinuation = nil
        cont?.resume(throwing: error)
    }

    private func handleIncoming(_ chunk: String) {
        rxBuffer += chunk
        // ELM327 terminates every response with the prompt char ">".
        if rxBuffer.contains(">") {
            let full = rxBuffer
                .replacingOccurrences(of: ">", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            rxBuffer = ""
            if !full.isEmpty { log(.rx, full) }
            completePending(full)
        }
    }

    private func log(_ dir: LogEntry.Direction, _ text: String) {
        onLog?(dir, text)
    }
}

// MARK: - CBCentralManagerDelegate

extension BLEManager: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            state = .poweredOff // idle, waiting for user to scan
            log(.info, "Bluetooth ready")
        case .poweredOff:
            state = .failed("Bluetooth is off")
        case .unauthorized:
            state = .failed("Bluetooth permission denied — enable it in Settings")
        default:
            state = .poweredOff
        }
    }

    func centralManager(_ central: CBCentralManager,
                        didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        // Keep only named devices to cut noise; most ELM clones advertise a name.
        guard peripheral.name?.isEmpty == false else { return }
        if !discovered.contains(where: { $0.identifier == peripheral.identifier }) {
            discovered.append(peripheral)
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        state = .connected
        connectedName = peripheral.name
        log(.info, "Connected. Discovering services…")
        peripheral.discoverServices(nil)
    }

    func centralManager(_ central: CBCentralManager,
                        didFailToConnect peripheral: CBPeripheral, error: Error?) {
        state = .failed(error?.localizedDescription ?? "Failed to connect")
    }

    func centralManager(_ central: CBCentralManager,
                        didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        state = .poweredOff
        resetLink()
        log(.info, "Disconnected")
    }
}

// MARK: - CBPeripheralDelegate

extension BLEManager: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let services = peripheral.services else { return }
        for service in services {
            peripheral.discoverCharacteristics(nil, for: service)
        }
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard let chars = service.characteristics else { return }

        var foundWrite: CBCharacteristic?
        var foundNotify: CBCharacteristic?

        for c in chars {
            if c.properties.contains(.notify) || c.properties.contains(.indicate) {
                foundNotify = foundNotify ?? c
            }
            if c.properties.contains(.writeWithoutResponse) {
                foundWrite = c
                writeType = .withoutResponse
            } else if c.properties.contains(.write), foundWrite == nil {
                foundWrite = c
                writeType = .withResponse
            }
        }

        // Only adopt this service if it carries both roles.
        if let w = foundWrite, let n = foundNotify, writeChar == nil {
            writeChar = w
            notifyChar = n
            peripheral.setNotifyValue(true, for: n)
            log(.info, "Using service \(service.uuid.uuidString)")
        }
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        if characteristic.uuid == notifyChar?.uuid, error == nil {
            state = .ready
            log(.info, "Adapter ready")
        }
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard error == nil, let data = characteristic.value else { return }
        let chunk = String(decoding: data, as: UTF8.self)
        handleIncoming(chunk)
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        if let error { log(.error, "Write error: \(error.localizedDescription)") }
    }
}
