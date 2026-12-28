import Foundation

/// Everything the app remembers between launches. It stays on this iPhone.
struct SavedState: Codable, Equatable {
    struct SavedLight: Codable, Equatable {
        /// The identifier iOS gave this light on this iPhone.
        var id: UUID
        var name: String
        var bluetoothName: String
        var commandSet: String?
        var quietConnect = false
        var look = LightLook()
    }

    var lights: [SavedLight] = []
    var looks: [Look] = []
    var staysConnected = true
}

/// Reads and writes the saved state as one JSON file.
struct Storage: Sendable {
    var file: URL

    static let standard = Storage(file: .applicationSupportDirectory.appending(path: "lights.json"))

    func load() -> SavedState {
        guard let data = try? Data(contentsOf: file) else { return SavedState() }
        do {
            return try JSONDecoder().decode(SavedState.self, from: data)
        } catch {
            // Keep the unreadable file, so nothing you named is lost for good.
            try? FileManager.default.moveItem(at: file, to: file.appendingPathExtension("unreadable"))
            return SavedState()
        }
    }

    func save(_ state: SavedState) {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(state).write(to: file, options: .atomic)
        } catch {
            print("Couldn't save the lights:", error)
        }
    }
}
