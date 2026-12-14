import Foundation

/// High-level diagnostic operations built on ELM327 + BLEManager.
actor DiagnosticService {
    private let ble: BLEManager
    private let elm: ELM327

    init(ble: BLEManager) {
        self.ble = ble
        self.elm = ELM327(ble)
    }

    func connectAndInit() async throws -> Bool {
        try await elm.initialize()
    }

    // MARK: - Module scan

    /// Probe each ECU: present if it answers a UDS Tester Present / identity read.
    func scanModules(_ ecus: [ECU],
                     progress: @escaping (ECU) -> Void) async -> [ModuleScanResult] {
        var results: [ModuleScanResult] = []
        for ecu in ecus {
            progress(ecu)
            let result = await probe(ecu)
            results.append(result)
        }
        await elm.resetAddressing()
        return results
    }

    private func probe(_ ecu: ECU) async -> ModuleScanResult {
        do {
            if ecu.protocolKind == .obd2 {
                // Standard OBD: a mode 01 PID 00 reply means it's alive.
                await elm.resetAddressing()
                try await elm.address(ecu)
                let raw = try await elm.send("0100", timeout: 2.0)
                let alive = !ELMParser.looksLikeNoData(raw)
                return ModuleScanResult(ecu: ecu, present: alive, rawIdentity: alive ? raw : nil, dtcCount: nil)
            } else {
                // UDS: try reading VIN DID 0xF190 (ReadDataByIdentifier).
                try await elm.address(ecu)
                let raw = try await elm.send("22F190", timeout: 2.5)
                if ELMParser.looksLikeNoData(raw) {
                    // fall back to tester present
                    let tp = try await elm.send("3E00", timeout: 2.0)
                    let alive = !ELMParser.looksLikeNoData(tp)
                    return ModuleScanResult(ecu: ecu, present: alive, rawIdentity: alive ? tp : nil, dtcCount: nil)
                }
                let bytes = ELMParser.dataBytes(from: raw, rxHeader: ecu.rxHeader)
                let present = ELMParser.isPositive(bytes, service: 0x22) || !bytes.isEmpty
                return ModuleScanResult(ecu: ecu, present: present, rawIdentity: raw, dtcCount: nil)
            }
        } catch {
            return ModuleScanResult(ecu: ecu, present: false, rawIdentity: nil, dtcCount: nil)
        }
    }

    // MARK: - DTCs

    /// Read DTCs from one module. Uses OBD mode 03 for obd2 ECUs, UDS 19 02 for the rest.
    func readDTCs(_ ecu: ECU) async throws -> [DTC] {
        if ecu.protocolKind == .obd2 {
            return try await readOBDDTCs(ecu)
        } else {
            return try await readUDSDTCs(ecu)
        }
    }

    private func readOBDDTCs(_ ecu: ECU) async throws -> [DTC] {
        await elm.resetAddressing()
        try await elm.address(ecu)
        let raw = try await elm.send("03", timeout: 4.0)
        if ELMParser.looksLikeNoData(raw) { return [] }
        let bytes = ELMParser.dataBytes(from: raw, rxHeader: ecu.rxHeader)
        guard let idx = bytes.firstIndex(of: 0x43) else { return [] }
        var codes: [DTC] = []
        var i = idx + 1
        // Mode 03 is followed by a count byte on some ECUs; skip if it looks like one.
        while i + 1 < bytes.count {
            let hi = bytes[i], lo = bytes[i + 1]
            i += 2
            if hi == 0 && lo == 0 { continue }
            let code = DTCDecoder.code(hi, lo)
            codes.append(DTC(ecuName: ecu.name, code: code, status: nil,
                             description: DTCDecoder.describe(code)))
        }
        return codes
    }

    private func readUDSDTCs(_ ecu: ECU) async throws -> [DTC] {
        try await elm.address(ecu)
        // 19 02 FF = ReadDTCInformation / reportDTCByStatusMask / all status bits.
        let raw = try await elm.send("1902FF", timeout: 5.0)
        if ELMParser.looksLikeNoData(raw) { return [] }
        let bytes = ELMParser.dataBytes(from: raw, rxHeader: ecu.rxHeader)
        guard let idx = bytes.firstIndex(of: 0x59) else { return [] }
        // Layout: 59 02 <statusAvailabilityMask> then records of [b0 b1 b2 statusByte].
        var codes: [DTC] = []
        var i = idx + 3
        while i + 3 < bytes.count {
            let b0 = bytes[i]
            let b1 = bytes[i + 1]
            let status = bytes[i + 3]   // bytes[i + 2] is the low DTC byte, folded into the code
            i += 4
            if b0 == 0 && b1 == 0 { continue }
            let code = DTCDecoder.code(b0, b1)
            codes.append(DTC(ecuName: ecu.name, code: code,
                             status: DTCDecoder.udsStatus(status),
                             description: DTCDecoder.describe(code)))
        }
        return codes
    }

    /// Clear DTCs from one module. OBD mode 04, or UDS 14 FF FF FF (clear all).
    func clearDTCs(_ ecu: ECU) async throws {
        if ecu.protocolKind == .obd2 {
            await elm.resetAddressing()
            try await elm.address(ecu)
            _ = try await elm.send("04", timeout: 4.0)
        } else {
            try await elm.address(ecu)
            _ = try await elm.send("14FFFFFF", timeout: 4.0)
        }
    }

    // MARK: - Live data (OBD mode 01, engine)

    func readLiveData(_ ecu: ECU) async throws -> [LiveValue] {
        await elm.resetAddressing()
        try await elm.address(ecu)
        var out: [LiveValue] = []

        func pid(_ cmd: String) async -> [UInt8] {
            guard let raw = try? await elm.send(cmd, timeout: 2.0),
                  !ELMParser.looksLikeNoData(raw) else { return [] }
            return ELMParser.dataBytes(from: raw, rxHeader: ecu.rxHeader)
        }

        // RPM (010C) -> ((A*256)+B)/4
        let rpm = await pid("010C")
        if let a = valueAfter(rpm, response: 0x0C, offset: 0),
           let b = valueAfter(rpm, response: 0x0C, offset: 1) {
            out.append(LiveValue(name: "Engine RPM",
                                 value: String(Int((Double(a) * 256 + Double(b)) / 4)), unit: "rpm"))
        }
        // Coolant temp (0105) -> A-40
        let ect = await pid("0105")
        if let a = valueAfter(ect, response: 0x05, offset: 0) {
            out.append(LiveValue(name: "Coolant", value: String(Int(a) - 40), unit: "°C"))
        }
        // Intake air temp (010F) -> A-40
        let iat = await pid("010F")
        if let a = valueAfter(iat, response: 0x0F, offset: 0) {
            out.append(LiveValue(name: "Intake air", value: String(Int(a) - 40), unit: "°C"))
        }
        // MAP (010B) -> A kPa (boost proxy)
        let map = await pid("010B")
        if let a = valueAfter(map, response: 0x0B, offset: 0) {
            out.append(LiveValue(name: "Manifold pressure", value: String(Int(a)), unit: "kPa"))
        }
        // Throttle (0111) -> A*100/255
        let thr = await pid("0111")
        if let a = valueAfter(thr, response: 0x11, offset: 0) {
            out.append(LiveValue(name: "Throttle", value: String(Int(Double(a) * 100 / 255)), unit: "%"))
        }
        // Vehicle speed (010D) -> A km/h
        let spd = await pid("010D")
        if let a = valueAfter(spd, response: 0x0D, offset: 0) {
            out.append(LiveValue(name: "Speed", value: String(Int(a)), unit: "km/h"))
        }
        return out
    }

    /// Find the data byte at `offset` after the "41 <pid>" marker in a mode-01 reply.
    private func valueAfter(_ bytes: [UInt8], response pid: UInt8, offset: Int) -> UInt8? {
        guard let i = firstIndex(of: [0x41, pid], in: bytes) else { return nil }
        let idx = i + 2 + offset
        return idx < bytes.count ? bytes[idx] : nil
    }

    private func firstIndex(of pattern: [UInt8], in bytes: [UInt8]) -> Int? {
        guard pattern.count <= bytes.count else { return nil }
        for i in 0...(bytes.count - pattern.count) {
            if Array(bytes[i..<i + pattern.count]) == pattern { return i }
        }
        return nil
    }

    // MARK: - Raw console

    func sendRaw(_ cmd: String) async throws -> String {
        try await elm.send(cmd, timeout: 6.0)
    }
}
