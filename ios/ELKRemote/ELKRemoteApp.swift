import SwiftUI

@main
struct ELKRemoteApp: App {
    @State private var remote = ELKRemoteApp.makeRemote()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RemoteView()
                .environment(remote)
                .fontDesign(.rounded)
                // You'll mostly use this at night, so it stays dark.
                .preferredColorScheme(.dark)
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active: remote.becameActive()
            case .background: remote.wentToBackground()
            default: break
            }
        }
    }

    private static func makeRemote() -> Remote {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-simulatedLights") {
            let file = URL.temporaryDirectory.appending(path: "simulated-\(UUID()).json")
            return Remote(radio: SimulatedRadio(), storage: Storage(file: file))
        }
        #endif
        return Remote(radio: BluetoothRadio(), storage: .standard)
    }
}
