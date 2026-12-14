import Foundation

/// Thin protocol layer on top of BLEManager: ELM327 init + helpers to address
/// a specific ECU and parse multi-frame ISO-TP responses.
actor ELM327 {
    private let ble: BLEManager
    private var currentHeader: String?   // ATSH currently set, to avoid redundant sets

    init(_ ble: BLEManager) {
        self.ble = ble
    }

    /// Run the standard init for ISO 15765-4 CAN 11-bit / 500 kbps.
    /// Returns true if the adapter answered the probe.
    func initialize() async throws -> Bool {
        let seq = [
            "ATZ",      // reset
            "ATE0",     // echo off
            "ATL0",     // linefeeds off
            "ATS0",     // spaces off
            "ATH1",     // headers on (so we see which ECU replied)
            "ATSP6",    // protocol 6: ISO 15765-4 CAN 11/500
            "ATAT1",    // adaptive timing
            "ATCAF1",   // CAN auto-formatting on (ISO-TP handled by adapter)
        ]
        for cmd in seq {
            let timeout: TimeInterval = (cmd == "ATZ") ? 3.0 : 2.0
            _ = try? await send(cmd, timeout: timeout)
            try? await Task.sleep(nanoseconds: 60_000_000)
        }
        currentHeader = nil
        // Probe standard engine PIDs to confirm comms.
        let r = try await send("0100", timeout: 4.0)
        return r.contains("41 00") || r.replacingOccurrences(of: " ", with: "").contains("4100")
    }

    func send(_ cmd: String, timeout: TimeInterval = 5.0) async throws -> String {
        try await ble.send(cmd, timeout: timeout)
    }

    /// Point the adapter at a specific ECU (request id + response filter + flow control).
    func address(_ ecu: ECU) async throws {
        if currentHeader != ecu.txHeader {
            _ = try? await send("ATSH\(ecu.txHeader)")
            currentHeader = ecu.txHeader
        }
        _ = try? await send("ATCRA\(ecu.rxHeader)")   // receive filter
        _ = try? await send("ATFCSH\(ecu.txHeader)")  // flow-control header
        _ = try? await send("ATFCSD300000")           // flow control data
        _ = try? await send("ATFCSM1")                // flow control mode 1
    }

    /// Reset addressing back to functional broadcast (for standard OBD).
    func resetAddressing() async {
        _ = try? await send("ATCRA")   // clear receive filter
        _ = try? await send("ATSH7DF") // functional request header
        currentHeader = "7DF"
    }
}

/// Parsing helpers for raw ELM327 hex responses.
enum ELMParser {
    /// Collapse an ELM response into clean hex byte tokens for one ECU.
    /// Handles headers-on output like "7E8 06 41 00 BE 3F B8 13".
    static func dataBytes(from raw: String, rxHeader: String) -> [UInt8] {
        var bytes: [UInt8] = []
        for line in raw.split(whereSeparator: { $0 == "\n" || $0 == "\r" }) {
            let tokens = line.split(separator: " ").map(String.init)
            guard !tokens.isEmpty else { continue }
            // Drop the leading CAN id token if present.
            var payload = tokens
            if let first = tokens.first,
               first.uppercased() == rxHeader.uppercased() || first.count == 3 {
                payload = Array(tokens.dropFirst())
            }
            for t in payload {
                if let b = UInt8(t, radix: 16) { bytes.append(b) }
            }
        }
        return bytes
    }

    /// True if the response is a UDS positive reply to `service` (service + 0x40).
    static func isPositive(_ bytes: [UInt8], service: UInt8) -> Bool {
        bytes.contains(service + 0x40)
    }

    /// True if the response is a UDS negative reply (0x7F).
    static func isNegative(_ bytes: [UInt8]) -> Bool {
        bytes.contains(0x7F)
    }

    static func looksLikeNoData(_ raw: String) -> Bool {
        let u = raw.uppercased()
        return u.contains("NO DATA") || u.contains("UNABLE") ||
               u.contains("ERROR") || u.contains("CAN ERROR") ||
               u.contains("BUFFER") || u.contains("STOPPED") ||
               u.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
