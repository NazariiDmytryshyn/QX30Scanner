import Foundation

/// A control unit we can try to talk to over the diagnostic CAN bus.
///
/// On the QX30 (Mercedes W176/X156 platform) the modules sit behind a central
/// gateway and speak UDS over CAN. To reach one with an ELM327 you set:
///   - the request header (txId)  -> `ATSH`
///   - the receive filter (rxId)  -> `ATCRA`
///   - the flow-control header    -> `ATFCSH` (= txId)
///
/// The OBD-mandated modules (engine, transmission) use the standard
/// 11-bit addresses and are reliable. The other Mercedes modules below are
/// STARTING GUESSES marked `.unconfirmed` — confirm each by sniffing the real
/// Xentry traffic on your own car, then flip it to `.confirmed`.
struct ECU: Identifiable, Codable, Hashable {
    enum Confidence: String, Codable {
        case standard      // OBD-II standard address, reliable
        case confirmed     // verified on this car
        case unconfirmed   // best guess, needs verification
    }

    var id: String { name }
    var name: String
    var shortCode: String          // e.g. "ME" engine, "EGS" transmission
    var txId: UInt32               // request CAN id (11-bit, e.g. 0x7E0)
    var rxId: UInt32               // response CAN id (e.g. 0x7E8)
    var protocolKind: ProtocolKind
    var confidence: Confidence

    enum ProtocolKind: String, Codable {
        case obd2   // standard OBD services (mode 01/03/04)
        case uds    // Mercedes diagnostic services (0x22/0x19/0x14)
    }

    /// 11-bit header as a 3-char hex string for ATSH.
    var txHeader: String { String(format: "%03X", txId) }
    var rxHeader: String { String(format: "%03X", rxId) }
}
