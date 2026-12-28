import SwiftUI

/// Lists the lights nearby. Tapping one connects it, makes it blink, and asks for a name.
struct AddLightView: View {
    @Environment(Remote.self) private var remote
    @Environment(\.dismiss) private var dismiss
    @State private var showsEverything = false

    var body: some View {
        NavigationStack {
            List {
                if case .failed(let reason) = remote.adding {
                    Section { Label(reason, systemImage: "exclamationmark.triangle.fill") }
                }
                if let problem = remote.bluetooth.problem {
                    Section { BluetoothNotice(text: problem) }
                } else {
                    lights
                    Section {
                        Toggle("Show every Bluetooth device", isOn: $showsEverything)
                    } footer: {
                        Text("For a light whose name doesn’t start with ELK or MELK.")
                    }
                }
            }
            .animation(.default, value: nearby.map(\.id))
            .navigationTitle("Add a light")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .navigationDestination(item: lightToName) { id in
                if let light = remote.lights.first(where: { $0.id == id }) { NameLightView(light: light) }
            }
        }
    }

    private var lights: some View {
        Section {
            ForEach(nearby) { row($0) }
            if nearby.isEmpty {
                HStack(spacing: 12) { ProgressView(); Text("Looking for lights") }
            }
        } header: {
            Text("Nearby")
        } footer: {
            Text("Is your light missing? Check that it has power and that no other phone is using it. Each light only takes one phone at a time.")
        }
    }

    /// Strongest signal first. Sorting by bars keeps rows from jumping around under your finger.
    private var nearby: [FoundLight] {
        remote.found
            .filter { showsEverything || $0.isELK }
            .sorted { ($1.bars ?? 5, $0.name, $0.id.uuidString) < ($0.bars ?? 5, $1.name, $1.id.uuidString) }
    }

    private var lightToName: Binding<UUID?> {
        Binding {
            if case .naming(let id) = remote.adding { id } else { nil }
        } set: { if $0 == nil { remote.keepLooking() } }
    }

    private func row(_ found: FoundLight) -> some View {
        let isConnecting = remote.adding == .connecting(found.id)
        return Button { remote.add(found) } label: {
            HStack {
                Text(found.name)
                Spacer()
                if isConnecting {
                    ProgressView()
                } else if let bars = found.bars {
                    Image(systemName: "cellularbars", variableValue: Double(bars) / 4)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Signal \(bars) of 4")
                } else {
                    Text("In another app too")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .contentShape(.rect)
        }
        .foregroundStyle(.primary)
        .disabled(isBusy)
    }

    private var isBusy: Bool {
        if case .connecting = remote.adding { return true }
        return false
    }
}

extension FoundLight {
    var bars: Int? {
        guard let signal else { return nil }
        return switch signal {
        case (-55)...: 4
        case (-67)...: 3
        case (-80)...: 2
        default: 1
        }
    }
}

/// Asks what to call the light that just blinked.
struct NameLightView: View {
    @Environment(Remote.self) private var remote
    let light: Light
    @State private var name = ""
    @FocusState private var isTyping: Bool

    var body: some View {
        Form {
            Section {
                TextField(light.name, text: $name)
                    .focused($isTyping)
                    .submitLabel(.done)
                    .onSubmit(save)
            } header: {
                Text("Name")
            } footer: {
                Text("This is the light that just blinked.")
            }
            Section {
                Button("Blink again", systemImage: "lightbulb.max") { Task { await light.blink() } }
            }
        }
        .navigationTitle("Name this light")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Save", action: save) }
        }
        .task {
            // Opening the keyboard is a lot of work, so it waits until this screen has slid in.
            try? await Task.sleep(for: .milliseconds(600))
            isTyping = true
        }
        .sensoryFeedback(.success, trigger: isTyping) { _, isTyping in isTyping }
    }

    private func save() {
        remote.rename(light, to: name)
        remote.keepLooking()
    }
}
