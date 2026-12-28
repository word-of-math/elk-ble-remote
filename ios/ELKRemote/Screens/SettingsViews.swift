import SwiftUI

/// Settings for one light.
struct LightSettingsView: View {
    @Environment(Remote.self) private var remote
    @Environment(\.dismiss) private var dismiss
    let light: Light
    @State private var name = ""
    @State private var isForgetting = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("Name", text: $name)
                        .submitLabel(.done)
                        .onSubmit { remote.rename(light, to: name) }
                }
                Section {
                    Button("Blink", systemImage: "lightbulb.max") { Task { await light.blink() } }
                        .disabled(light.status != .ready)
                } footer: {
                    Text("Shows you which light this is.")
                }
                if light.commands.helloTurnsLightOff {
                    Section {
                        Toggle("Quiet connect", isOn: Binding { light.quietConnect } set: { remote.setQuietConnect($0, for: light) })
                    } footer: {
                        Text("This kind of light goes dark for a moment when the app connects. Quiet connect skips that. If the light stops listening, turn it off again.")
                    }
                }
                Section {
                    Picker("Command set", selection: Binding { light.commandSet ?? light.matchingCommandSet } set: { remote.setCommandSet($0, for: light) }) {
                        ForEach(CommandSet.all.keys.sorted(), id: \.self) { Text($0) }
                    }
                    LabeledContent("Bluetooth name", value: light.bluetoothName)
                } footer: {
                    Text("If this light connects but ignores you, try another command set. \(light.matchingCommandSet) matches its name.")
                }
                Section {
                    Button(role: .destructive) { isForgetting = true } label: {
                        Label("Forget this light", systemImage: "trash").foregroundStyle(.red)
                    }
                    .confirmationDialog("Forget \(light.name)?", isPresented: $isForgetting, titleVisibility: .visible) {
                        Button("Forget", role: .destructive) {
                            dismiss()
                            remote.forget(light)
                        }
                    } message: {
                        Text("You can add it again later.")
                    }
                }
            }
            .navigationTitle(light.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .onAppear { name = light.name }
        .onDisappear { remote.rename(light, to: name) }
    }
}

/// Settings for the whole app.
struct AppSettingsView: View {
    @Environment(Remote.self) private var remote
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var remote = remote
        NavigationStack {
            Form {
                Section {
                    Toggle("Stay connected in the background", isOn: $remote.staysConnected)
                } footer: {
                    Text("Your lights answer right away when you come back. If someone else controls them too, turn this off, because each light only takes one phone at a time.")
                }
                Section {
                    LabeledContent("Version", value: version)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    private var version: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] ?? "?") (\(info?["CFBundleVersion"] ?? "?"))"
    }
}
