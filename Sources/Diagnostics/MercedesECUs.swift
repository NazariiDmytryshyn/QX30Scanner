import Foundation

/// Starting list of modules to probe on the QX30 (W176/X156 platform).
///
/// IMPORTANT, read this before trusting the non-standard addresses:
/// - `.standard` entries use the OBD-II mandated 11-bit IDs. These are safe.
/// - `.unconfirmed` entries are PLACEHOLDER guesses so the UI has something to
///   probe. Mercedes' real per-module CAN IDs on this car are not public.
///   Confirm each one by capturing Xentry traffic on your own car (OBD splitter
///   + adapter in listen mode), then correct the txId/rxId here and set
///   `.confirmed`. Wrong addresses just mean "module not found" — probing is
///   read-only and safe.
enum MercedesECUs {
    static let starter: [ECU] = [
        // ---- Reliable: OBD-II standard addresses ----
        ECU(name: "Engine (ME / ECM)", shortCode: "ME",
            txId: 0x7E0, rxId: 0x7E8, protocolKind: .obd2, confidence: .standard),
        ECU(name: "Transmission (EGS / 7G-DCT)", shortCode: "EGS",
            txId: 0x7E1, rxId: 0x7E9, protocolKind: .obd2, confidence: .standard),

        // ---- Best-guess Mercedes modules: VERIFY before trusting ----
        ECU(name: "ABS / ESP", shortCode: "ESP",
            txId: 0x7E2, rxId: 0x7EA, protocolKind: .uds, confidence: .unconfirmed),
        ECU(name: "Airbag (SRS)", shortCode: "SRS",
            txId: 0x7E3, rxId: 0x7EB, protocolKind: .uds, confidence: .unconfirmed),
        ECU(name: "Parktronic (PTS)", shortCode: "PTS",
            txId: 0x7E4, rxId: 0x7EC, protocolKind: .uds, confidence: .unconfirmed),
        ECU(name: "Instrument cluster (IC)", shortCode: "IC",
            txId: 0x7E5, rxId: 0x7ED, protocolKind: .uds, confidence: .unconfirmed),
        ECU(name: "Body / SAM", shortCode: "SAM",
            txId: 0x7E6, rxId: 0x7EE, protocolKind: .uds, confidence: .unconfirmed),
        ECU(name: "Gateway (CGW)", shortCode: "CGW",
            txId: 0x7E7, rxId: 0x7EF, protocolKind: .uds, confidence: .unconfirmed),
    ]

    /// Persisted user edits are stored here; falls back to `starter`.
    static func load() -> [ECU] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([ECU].self, from: data),
              !decoded.isEmpty else {
            return starter
        }
        return decoded
    }

    static func save(_ ecus: [ECU]) {
        if let data = try? JSONEncoder().encode(ecus) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    static func reset() {
        UserDefaults.standard.removeObject(forKey: key)
    }

    private static let key = "qx30.ecus"
}
