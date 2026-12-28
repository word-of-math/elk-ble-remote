import Foundation

/// Finds lights, connects to them and writes messages. `BluetoothRadio` does it for real;
/// `SimulatedRadio` stands in for tests, since the iPhone simulator has no Bluetooth.
@MainActor
protocol LightRadio: AnyObject {
    var delegate: (any LightRadioDelegate)? { get set }

    /// Turns Bluetooth on for the app. iOS asks the person for permission the first time.
    func start()
    func startScanning()
    func stopScanning()
    /// Keeps trying until the light is in reach, and again whenever the connection drops.
    func connect(_ id: UUID)
    func disconnect(_ id: UUID)
    func write(_ message: Data, to id: UUID)
}

@MainActor
protocol LightRadioDelegate: AnyObject {
    func radioDidChange(to state: RadioState)
    func radioDidFind(_ light: FoundLight)
    func radioDidConnect(_ id: UUID)
    func radioDidDisconnect(_ id: UUID)
    /// The device connected, but it doesn't take ELK messages.
    func radioDidReject(_ id: UUID)
}

enum RadioState: Equatable, Sendable {
    case starting, ready, off, notAllowed, unsupported
}

/// A light that's nearby and free to connect.
struct FoundLight: Identifiable, Equatable, Sendable {
    let id: UUID
    var name: String
    /// Signal strength in dBm. Closer to zero is stronger. nil means it can't be measured, because
    /// another app on this iPhone is connected to the light. Both apps can use it at the same time.
    var signal: Int?

    var isELK: Bool {
        let name = name.uppercased()
        return name.hasPrefix("ELK") || name.hasPrefix("MELK")
    }
}
