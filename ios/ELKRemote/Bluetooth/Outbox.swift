import Foundation

/// Messages waiting to go to one light.
///
/// Dragging a slider makes far more messages than a light can take. Only the newest message of each
/// kind waits here, so a light never falls behind your finger.
@MainActor
final class Outbox {
    enum Kind { case power, color, motion, speed, brightness }

    /// How long the light needs between messages.
    var gap: Duration = .milliseconds(100)

    private let write: @MainActor (Data) -> Void
    private var waiting: [(kind: Kind, messages: [Data])] = []
    private var sender: Task<Void, Never>?

    init(write: @escaping @MainActor (Data) -> Void) {
        self.write = write
    }

    func add(_ kind: Kind, _ messages: [Data]) {
        if let index = waiting.firstIndex(where: { $0.kind == kind }) {
            waiting[index].messages = messages
        } else {
            waiting.append((kind, messages))
        }
        if sender == nil { sender = Task { await sendAll() } }
    }

    func remove(_ kinds: Kind...) {
        waiting.removeAll { kinds.contains($0.kind) }
    }

    func removeAll() {
        waiting = []
    }

    private func sendAll() async {
        while !waiting.isEmpty {
            for message in waiting.removeFirst().messages {
                write(message)
                try? await Task.sleep(for: gap)
            }
        }
        sender = nil
    }
}
