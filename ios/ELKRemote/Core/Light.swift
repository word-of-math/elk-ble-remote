import Foundation
import Observation

/// One of your lights: its name, how it looks, and how to talk to it.
@MainActor
@Observable
final class Light: Identifiable {
    enum Status: Equatable {
        /// Waiting for the light to come into reach. iOS connects by itself when it does.
        case searching
        case ready
    }

    let id: UUID
    var name: String
    let bluetoothName: String
    /// A command set chosen by hand. nil goes by the Bluetooth name.
    var commandSet: String?
    /// Skips the part of the hello that makes MELK lights blink.
    var quietConnect: Bool
    var look: LightLook

    var status = Status.searching
    /// It hasn't been found for a while, so it's time to say what might be wrong.
    var isTakingLong = false

    /// Someone may have used the remote or another app since we last talked to this light,
    /// so the next change sends everything instead of only what changed.
    @ObservationIgnored var mayHaveChanged = true
    @ObservationIgnored private let outbox: Outbox
    @ObservationIgnored private let write: @MainActor (Data) -> Void
    /// Goes up with every new or lost connection, so a slow hello can tell that it's out of date.
    @ObservationIgnored private var connection = 0

    init(
        id: UUID, name: String, bluetoothName: String, commandSet: String? = nil,
        quietConnect: Bool = false, look: LightLook = LightLook(), write: @escaping @MainActor (Data) -> Void
    ) {
        self.id = id
        self.name = name
        self.bluetoothName = bluetoothName
        self.commandSet = commandSet
        self.quietConnect = quietConnect
        self.look = look
        self.write = write
        outbox = Outbox(write: write)
    }

    var matchingCommandSet: String { CommandSet.model(for: bluetoothName) }
    var commands: CommandSet { CommandSet.all[commandSet ?? matchingCommandSet] ?? .elk }
    /// Shows one color at a time, so it can't move a color along the strip.
    var showsOneColor: Bool { commands.family == .elk }

    var stateText: String {
        guard status == .ready else { return isTakingLong ? "Not in reach" : "Connecting" }
        guard look.isOn else { return "Off" }
        let brightness = "\(look.brightness)%"
        return look.motion.map { "\($0.name), \(brightness)" } ?? brightness
    }

    // MARK: Sending

    func sendColor() {
        outbox.remove(.motion, .speed)
        send(.color, .color(look.color))
    }

    func sendMotion() {
        guard let motion = look.motion else { sendColor(); return }
        outbox.remove(.color)
        send(.motion, .motion(motion))
        sendSpeed()
    }

    func sendSpeed() { send(.speed, .speed(look.speed)) }

    func sendBrightness() { send(.brightness, .brightness(look.brightness)) }

    /// Send everything, for example after picking a look.
    func sendLook() {
        guard status == .ready else { return }
        mayHaveChanged = false
        outbox.removeAll()
        guard look.isOn else { send(.power, .off); return }
        send(.power, .on)
        if look.motion == nil { sendColor() } else { sendMotion() }
        sendBrightness()
    }

    private func send(_ kind: Outbox.Kind, _ command: Command) {
        guard status == .ready else { return }
        outbox.gap = commands.gap
        outbox.add(kind, commands.messages(for: command))
    }

    // MARK: Connecting

    /// Say hello, then get the light back to how it was if the hello turned it off.
    func welcome(blinking: Bool) async {
        let set = commands
        let hello = set.messages(for: .hello(.now))
        let isQuiet = quietConnect && set.helloTurnsLightOff
        connection += 1
        let current = connection
        for message in isQuiet ? Array(hello.prefix(1)) : hello {
            write(message)
            try? await Task.sleep(for: isQuiet ? set.gap : .seconds(1))
            guard connection == current else { return }
        }
        status = .ready
        isTakingLong = false
        if blinking {
            look.isOn = true
            await blink()
        } else if set.helloTurnsLightOff && !isQuiet {
            sendLook()
        }
    }

    func lostConnection() {
        connection += 1
        status = .searching
        mayHaveChanged = true
        outbox.removeAll()
    }

    /// Off and on again (or on and off), so you can see which light this is.
    func blink() async {
        guard status == .ready else { return }
        outbox.removeAll()
        send(.power, look.isOn ? .off : .on)
        try? await Task.sleep(for: .milliseconds(600))
        sendLook()
    }
}
