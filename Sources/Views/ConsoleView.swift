import SwiftUI

struct ConsoleView: View {
    @EnvironmentObject var vm: ScannerViewModel
    @State private var command = ""

    private let quickCommands = ["ATZ", "0100", "03", "ATSH7E0", "22F190", "1902FF", "ATRV"]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(vm.log.suffix(300)) { entry in
                                Text(line(entry))
                                    .font(.caption.monospaced())
                                    .foregroundStyle(color(entry.direction))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .id(entry.id)
                            }
                        }
                        .padding(.horizontal, 8)
                    }
                    .onChange(of: vm.log.count) { _ in
                        if let last = vm.log.last { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(quickCommands, id: \.self) { c in
                            Button(c) { command = c }
                                .font(.caption.monospaced())
                                .buttonStyle(.bordered)
                        }
                    }
                    .padding(.horizontal, 8)
                }
                .frame(height: 44)

                HStack {
                    TextField("Enter command (e.g. 0100)", text: $command)
                        .textFieldStyle(.roundedBorder)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.characters)
                        .font(.body.monospaced())
                        .onSubmit(sendCurrent)
                    Button("Send", action: sendCurrent)
                        .buttonStyle(.borderedProminent)
                        .disabled(!vm.elmReady || command.isEmpty)
                }
                .padding(8)
            }
            .navigationTitle("Console")
        }
    }

    private func sendCurrent() {
        let c = command
        command = ""
        Task { await vm.sendRaw(c) }
    }

    private func line(_ e: LogEntry) -> String {
        switch e.direction {
        case .tx: return "> \(e.text)"
        case .rx: return "  \(e.text)"
        case .info: return "· \(e.text)"
        case .error: return "! \(e.text)"
        }
    }

    private func color(_ d: LogEntry.Direction) -> Color {
        switch d {
        case .tx: return .blue
        case .rx: return .primary
        case .info: return .secondary
        case .error: return .red
        }
    }
}
