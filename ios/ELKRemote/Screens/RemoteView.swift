import SwiftUI

/// The main screen: your lights on top, the controls under them.
struct RemoteView: View {
    @Environment(Remote.self) private var remote
    @State private var lightWithOpenSettings: Light?
    @State private var showsAppSettings = false

    var body: some View {
        NavigationStack {
            Group {
                if remote.lights.isEmpty { noLights } else { lightsAndControls }
            }
            .background { WallView(lights: remote.readyLights) }
            .navigationTitle("ELK Remote")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("App settings", systemImage: "gearshape") { showsAppSettings = true }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Add a light", systemImage: "plus") { remote.startAdding() }
                }
            }
        }
        .sheet(isPresented: isAdding) { AddLightView() }
        .sheet(item: $lightWithOpenSettings) { LightSettingsView(light: $0) }
        .sheet(isPresented: $showsAppSettings) { AppSettingsView() }
    }

    private var isAdding: Binding<Bool> {
        Binding { remote.adding != nil } set: { if !$0 { remote.stopAdding() } }
    }

    private var noLights: some View {
        ContentUnavailableView {
            Label("Add your first light", systemImage: "light.strip.2")
        } description: {
            Text("This works with LED lights made for Lotus Lantern, Magic Lantern and other ELK apps.")
        } actions: {
            Button { remote.startAdding() } label: { Text("Add a light").foregroundStyle(.black) }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var lightsAndControls: some View {
        ScrollView {
            VStack(spacing: 28) {
                if let problem = remote.bluetooth.problem {
                    BluetoothNotice(text: problem)
                        .padding(16)
                        .background(.black.opacity(0.3), in: .rect(cornerRadius: 16))
                }
                VStack(spacing: 10) {
                    ForEach(remote.lights) { light in
                        LightRow(light: light) { lightWithOpenSettings = light }
                    }
                }
                if !remote.pickedLights.isEmpty { ControlsView() }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .scrollClipDisabled()
    }
}

/// Says what to do when Bluetooth can't be used.
struct BluetoothNotice: View {
    @Environment(Remote.self) private var remote
    @Environment(\.openURL) private var openURL
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(text)
            if remote.bluetooth == .notAllowed, let settings = URL(string: UIApplication.openSettingsURLString) {
                Button("Open Settings") { openURL(settings) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension RadioState {
    /// What's in the way of using Bluetooth, if anything.
    var problem: String? {
        switch self {
        case .off: "Bluetooth is off. Turn it on in Control Center to reach your lights."
        case .notAllowed: "ELK Remote isn’t allowed to use Bluetooth, so it can’t reach your lights. You can allow it in Settings."
        case .unsupported: "This device has no Bluetooth, so it can’t reach your lights."
        case .starting, .ready: nil
        }
    }
}
