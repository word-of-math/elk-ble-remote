import SwiftUI

/// The main screen: your lights on top, the controls under them.
struct RemoteView: View {
    @Environment(Remote.self) private var remote
    @State private var lightWithOpenSettings: Light?
    @State private var showsAppSettings = false

    var body: some View {
        NavigationStack {
            Group {
                if remote.lights.isEmpty { FirstLightView() } else { lightsAndControls }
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

    private var lightsAndControls: some View {
        ScrollView {
            VStack(spacing: 24) {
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

/// What you see before you've added anything.
private struct FirstLightView: View {
    @Environment(Remote.self) private var remote
    private let demo = LightLook(brightness: 80, motion: .wave, speed: 20)

    var body: some View {
        // Centered, and it only scrolls when large text needs the room.
        GeometryReader { proxy in
            ScrollView {
                content.frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var content: some View {
        VStack(spacing: 16) {
            StripView(look: demo, showsOneColor: false)
                .background {
                    GlowView(look: demo, showsOneColor: false).padding(.horizontal, -32).padding(.vertical, -70)
                }
                .padding(.bottom, 32)
            Text("Add your first light")
                .font(.title2.bold())
            Text("This works with LED lights made for Lotus Lantern, Magic Lantern and other ELK apps.")
                .foregroundStyle(.white.opacity(0.72))
            Button { remote.startAdding() } label: { Text("Add a light").foregroundStyle(.black) }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .padding(.top, 8)
        }
        .multilineTextAlignment(.center)
        .padding(32)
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
