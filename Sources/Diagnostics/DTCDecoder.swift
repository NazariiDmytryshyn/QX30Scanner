import Foundation

/// Decodes raw 2-byte DTC words into the P/C/B/U code format.
///
/// This gives you standard SAE codes (P0xxx etc.) correctly. Mercedes-specific
/// codes still show as the letter+number form but their *text description* lives
/// in Xentry's closed database — those stay "unknown" until you add them to
/// `MercedesDTCText` from what you confirm on your own car.
enum DTCDecoder {

    /// Convert two bytes into e.g. "P0171".
    static func code(_ hi: UInt8, _ lo: UInt8) -> String {
        let firstChar: Character
        switch (hi & 0xC0) >> 6 {
        case 0: firstChar = "P"
        case 1: firstChar = "C"
        case 2: firstChar = "B"
        default: firstChar = "U"
        }
        let secondDigit = (hi & 0x30) >> 4
        let rest = String(format: "%01X%02X", hi & 0x0F, lo)
        return "\(firstChar)\(secondDigit)\(rest)"
    }

    /// UDS status byte (ISO 14229 DTCStatusMask) -> short human text.
    static func udsStatus(_ b: UInt8) -> String {
        var parts: [String] = []
        if b & 0x01 != 0 { parts.append("active") }
        if b & 0x08 != 0 { parts.append("confirmed") }
        if b & 0x04 != 0 { parts.append("pending") }
        if b & 0x40 != 0 { parts.append("not-complete") }
        return parts.isEmpty ? String(format: "0x%02X", b) : parts.joined(separator: ", ")
    }

    /// Optional description lookup. Standard codes get a generic hint; everything
    /// else is nil until you fill the table in.
    static func describe(_ code: String) -> String? {
        if let txt = MercedesDTCText.table[code] { return txt }
        return GenericOBD.table[code]
    }
}

/// Small seed of common generic OBD-II code texts. Extend freely.
enum GenericOBD {
    static let table: [String: String] = [
        "P0171": "System too lean (bank 1)",
        "P0172": "System too rich (bank 1)",
        "P0300": "Random/multiple cylinder misfire",
        "P0301": "Cylinder 1 misfire",
        "P0302": "Cylinder 2 misfire",
        "P0303": "Cylinder 3 misfire",
        "P0304": "Cylinder 4 misfire",
        "P0420": "Catalyst efficiency below threshold (bank 1)",
        "P0455": "EVAP large leak",
        "P0128": "Coolant thermostat below regulating temp",
    ]
}

/// Your own, car-confirmed Mercedes code texts go here as you learn them.
/// Add entries like: "9C54": "Boost pressure control deviation"
enum MercedesDTCText {
    static let table: [String: String] = [
        // intentionally empty — fill from what you confirm on the car
    ]
}
