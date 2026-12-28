import SwiftData
import SwiftUI

/// Opens the saved records, or says plainly that they wouldn't open. Handing the types straight
/// to `.modelContainer(for:)` crashes the app on every launch when the file is damaged.
enum Records {
    static func open(_ types: [any PersistentModel.Type]) -> ModelContainer? {
        try? ModelContainer(for: Schema(types))
    }

    /// Moves the files that wouldn't open into a dated folder beside them. Nothing is deleted.
    /// An app with an app group keeps its store in the shared folder, but SwiftData also reads one
    /// left in the app's own folder, so both are checked. False when nothing was found or a file
    /// couldn't be moved.
    static func setAside(folders: [URL] = [ModelConfiguration().url.deletingLastPathComponent(), .applicationSupportDirectory],
                         now: Date = Date()) -> Bool {
        let fm = FileManager.default
        var moved: [(from: URL, to: URL)] = []
        do {
            for dir in folders {
                let names = ["default.store", "default.store-shm", "default.store-wal", ".default_SUPPORT"]
                    .filter { fm.fileExists(atPath: dir.appendingPathComponent($0).path) }
                guard !names.isEmpty else { continue }
                let kept = dir.appendingPathComponent("SetAside-\(Int(now.timeIntervalSince1970))", isDirectory: true)
                try fm.createDirectory(at: kept, withIntermediateDirectories: true)
                for name in names {
                    let from = dir.appendingPathComponent(name), to = kept.appendingPathComponent(name)
                    try fm.moveItem(at: from, to: to)
                    moved.append((from, to))
                }
            }
            return !moved.isEmpty
        } catch {
            for m in moved { try? fm.moveItem(at: m.to, to: m.from) }
            return false
        }
    }
}

struct RecordsGate<Content: View>: View {
    private let types: [any PersistentModel.Type]
    private let content: Content
    @State private var container: ModelContainer?
    @State private var asking = false
    @State private var failed = false

    init(_ container: ModelContainer?, types: [any PersistentModel.Type], @ViewBuilder content: () -> Content) {
        _container = State(initialValue: container)
        self.types = types
        self.content = content()
    }

    var body: some View {
        if let container {
            content.modelContainer(container)
        } else {
            VStack(spacing: 18) {
                Text("Your saved data didn't open")
                    .font(.title2.bold())
                Text(failed
                     ? "It couldn't be moved aside, so it was left alone. Restart your phone and open the app again."
                     : "It's still on this phone. Close the app and open it again first. If this screen comes back, you can start fresh.")
                    .foregroundStyle(.secondary)
                Button("Start fresh") { asking = true }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            }
            .multilineTextAlignment(.center)
            .padding(32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .alert("Start with an empty app?", isPresented: $asking) {
                Button("Start fresh", role: .destructive) {
                    guard Records.setAside(), let new = Records.open(types) else { failed = true; return }
                    container = new
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Your old data is put aside on this phone, and the app can't open it again yet.")
            }
        }
    }
}
