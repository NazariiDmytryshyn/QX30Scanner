import SwiftUI

struct AddECUView: View {
    @Environment(\.dismiss) private var dismiss
    let onAdd: (ECU) -> Void

    @State private var name = ""
    @State private var shortCode = ""
    @State private var txHex = "7E0"
    @State private var rxHex = "7E8"
    @State private var isUDS = true

    var body: some View {
        NavigationStack {
            Form {
                Section("Module") {
                    TextField("Name (e.g. ABS / ESP)", text: $name)
                    TextField("Short code (e.g. ESP)", text: $shortCode)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.characters)
                }
                Section("CAN addresses (hex)") {
                    TextField("Request ID", text: $txHex)
                        .autocorrectionDisabled()
                    TextField("Response ID", text: $rxHex)
                        .autocorrectionDisabled()
                    Toggle("Mercedes UDS (off = standard OBD)", isOn: $isUDS)
                } footer: {
                    Text("Enter 11-bit IDs like 7E0 / 7E8. Get the real ones by watching Xentry traffic on your car.")
                }
            }
            .navigationTitle("Add module")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { add() }
                        .disabled(name.isEmpty || UInt32(txHex, radix: 16) == nil || UInt32(rxHex, radix: 16) == nil)
                }
            }
        }
    }

    private func add() {
        guard let tx = UInt32(txHex, radix: 16), let rx = UInt32(rxHex, radix: 16) else { return }
        let ecu = ECU(name: name,
                      shortCode: shortCode.isEmpty ? name : shortCode,
                      txId: tx, rxId: rx,
                      protocolKind: isUDS ? .uds : .obd2,
                      confidence: .unconfirmed)
        onAdd(ecu)
        dismiss()
    }
}
