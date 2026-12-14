import SwiftUI
import UIKit

struct LogView: View {
    @EnvironmentObject var vm: ScannerViewModel
    @State private var shareText: String?

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 1) {
                        ForEach(vm.log) { entry in
                            Text(render(entry))
                                .font(.caption2.monospaced())
                                .foregroundStyle(color(entry.direction))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id(entry.id)
                        }
                    }
                    .padding(8)
                }
                .onChange(of: vm.log.count) { _ in
                    if let last = vm.log.last { proxy.scrollTo(last.id, anchor: .bottom) }
                }
            }
            .navigationTitle("Exchange log")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        shareText = vm.exportLog()
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Clear") { vm.clearLog() }
                }
            }
            .sheet(item: Binding(
                get: { shareText.map { ShareItem(text: $0) } },
                set: { shareText = $0?.text }
            )) { item in
                ShareSheet(items: [item.text])
            }
        }
    }

    private func render(_ e: LogEntry) -> String {
        let fmt = Self.timeFmt
        let tag: String
        switch e.direction {
        case .tx: tag = "TX"
        case .rx: tag = "RX"
        case .info: tag = "--"
        case .error: tag = "!!"
        }
        return "\(fmt.string(from: e.time)) \(tag) \(e.text)"
    }

    private func color(_ d: LogEntry.Direction) -> Color {
        switch d {
        case .tx: return .blue
        case .rx: return .primary
        case .info: return .secondary
        case .error: return .red
        }
    }

    private static let timeFmt: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss.SSS"; return f
    }()
}

private struct ShareItem: Identifiable {
    let id = UUID()
    let text: String
}

/// Minimal UIActivityViewController wrapper for sharing the log text/file.
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
