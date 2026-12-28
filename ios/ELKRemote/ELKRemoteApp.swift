import SwiftUI

@main
struct ELKRemoteApp: App {
    @State private var remote = ELKRemoteApp.makeRemote()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RemoteView()
                .environment(remote)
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
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-simulatedLights") { return .simulated(arguments) }
        #endif
        return Remote(radio: BluetoothRadio(), storage: .standard)
    }
}
