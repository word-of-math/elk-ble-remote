#if DEBUG
import Foundation

extension Remote {
    /// What the app runs with when it's started with `-simulatedLights`. More arguments set the scene:
    ///
    ///     -added          three lights are already added
    ///     -oneAway        the last of them is out of reach
    ///     -bluetoothOff   Bluetooth is off
    static func simulated(_ arguments: [String]) -> Remote {
        let radio = SimulatedRadio()
        radio.isOff = arguments.contains("-bluetoothOff")
        radio.lights[2].isInReach = !arguments.contains("-oneAway")
        let storage = Storage(file: .temporaryDirectory.appending(path: "simulated-\(UUID()).json"))
        if arguments.contains("-added") {
            storage.save(SavedState(lights: zip(radio.lights, ["Headboard", "Left nightstand", "Right nightstand"]).map {
                SavedState.SavedLight(id: $0.id, name: $1, bluetoothName: $0.name)
            }))
        }
        return Remote(radio: radio, storage: storage)
    }
}

/// Pretend lights, for tests and for the iPhone simulator. They only react to the exact bytes that
/// real ones are documented to take.
@MainActor
final class SimulatedRadio: LightRadio {
    weak var delegate: (any LightRadioDelegate)?

    let lights: [SimulatedLight]
    var isOff = false
    private var wanted: Set<UUID> = []
    private var scan: Task<Void, Never>?

    init(lights: [SimulatedLight] = SimulatedLight.examples) {
        self.lights = lights
    }

    subscript(id: UUID) -> SimulatedLight { lights.first { $0.id == id }! }

    func start() {
        Task { delegate?.radioDidChange(to: isOff ? .off : .ready) }
    }

    func startScanning() {
        scan?.cancel()
        scan = Task {
            while !Task.isCancelled {
                for light in lights where !light.isConnected && light.isInReach {
                    delegate?.radioDidFind(FoundLight(id: light.id, name: light.name.trimmingCharacters(in: .whitespaces), signal: light.isUsedByAnotherApp ? nil : light.signal))
                }
                try? await Task.sleep(for: .milliseconds(200))
            }
        }
    }

    func stopScanning() { scan?.cancel() }

    func connect(_ id: UUID) {
        wanted.insert(id)
        Task {
            try? await Task.sleep(for: .milliseconds(50))
            let light = self[id]
            guard wanted.contains(id), light.isInReach, !light.isConnected else { return }
            guard light.isELK else { wanted.remove(id); delegate?.radioDidReject(id); return }
            light.connect()
            delegate?.radioDidConnect(id)
        }
    }

    func disconnect(_ id: UUID) {
        wanted.remove(id)
        self[id].isConnected = false
    }

    func write(_ message: Data, to id: UUID) {
        let light = self[id]
        if light.isConnected { light.receive([UInt8](message)) }
    }

    /// Someone pulled the plug, or walked away.
    func drop(_ id: UUID) {
        self[id].isConnected = false
        delegate?.radioDidDisconnect(id)
    }
}

@MainActor
final class SimulatedLight {
    let id: UUID
    let name: String
    let signal: Int
    var isELK = true
    var isInReach = true
    var isUsedByAnotherApp = false
    var isConnected = false
    /// Whether the start of a full power message counts as the second half of the hello.
    var acceptsQuietHello = true

    private(set) var log: [[UInt8]] = []
    private(set) var strangeMessages = 0

    // What the light is doing right now.
    private(set) var isOn = false
    private(set) var color: RGB?
    private(set) var brightness = 100
    private(set) var motion: Int?
    private(set) var speed: Int?

    private let onByte: UInt8
    private let offByte: UInt8
    private var isMELK: Bool { name.hasPrefix("MELK") }
    private var helloStep = 0

    init(id: UUID = UUID(), name: String, signal: Int = -50, onByte: UInt8 = 0xf0, offByte: UInt8 = 0) {
        self.id = id
        self.name = name
        self.signal = signal
        self.onByte = onByte
        self.offByte = offByte
    }

    static var examples: [SimulatedLight] {
        let television = SimulatedLight(name: "[TV] Living room", signal: -71)
        television.isELK = false
        return [
            SimulatedLight(name: "MELK-OA10   5B", signal: -46),
            SimulatedLight(name: "ELK-BLEDOM   ", signal: -52),
            SimulatedLight(name: "ELK-BLEDOM   ", signal: -63),
            television,
        ]
    }

    func connect() {
        isConnected = true
        helloStep = isMELK ? 0 : 2
    }

    func forgetLog() { log = [] }

    func receive(_ bytes: [UInt8]) {
        log.append(bytes)
        if isMELK, bytes.count == 3 {
            if bytes == [0x7e, 0x07, 0x83] { helloStep = max(helloStep, 1); return }
            if bytes == [0x7e, 0x04, 0x04] { if helloStep == 1 { helloStep = 2 }; isOn = false; return }
        }
        if helloStep == 1, acceptsQuietHello, bytes.starts(with: [0x7e, 0x04, 0x04]) { helloStep = 2 }
        guard helloStep == 2 || !isMELK else { return }
        guard [9, 10].contains(bytes.count), bytes.first == 0x7e, bytes.last == 0xef else { strangeMessages += 1; return }
        let value = bytes[3]
        switch bytes[2] {
        case 0x01: brightness = Int(value)
        case 0x02: speed = Int(value)
        case 0x03 where bytes[4] == (isMELK ? 6 : 3): motion = Int(value)
        case 0x04 where value == offByte: isOn = false
        case 0x04 where value == onByte: isOn = true
        case 0x05 where value == 3: color = RGB(red: bytes[4], green: bytes[5], blue: bytes[6]); motion = nil
        default: break
        }
    }
}
#endif
