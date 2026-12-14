import Foundation

/// A single diagnostic trouble code read from a module.
struct DTC: Identifiable, Hashable {
    var id: String { ecuName + "-" + code }
    var ecuName: String
    var code: String          // e.g. "P0171" or raw "9C54" for Mercedes-specific
    var status: String?       // UDS status byte decoded (active / stored / pending)
    var description: String?  // filled in once we have a lookup table; nil = unknown

    var displayDescription: String {
        description ?? "Unknown code — description not in table yet"
    }
}

/// Result of probing one ECU.
struct ModuleScanResult: Identifiable {
    var id: String { ecu.name }
    var ecu: ECU
    var present: Bool
    var rawIdentity: String?   // raw bytes returned by the identity request
    var dtcCount: Int?
}

/// One line in the raw exchange log.
struct LogEntry: Identifiable {
    enum Direction { case tx, rx, info, error }
    let id = UUID()
    let time: Date
    let direction: Direction
    let text: String
}

/// A live-data reading (OBD mode 01).
struct LiveValue: Identifiable {
    var id: String { name }
    var name: String
    var value: String
    var unit: String
}
