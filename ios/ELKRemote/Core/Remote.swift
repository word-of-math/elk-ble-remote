import Foundation
import Observation

/// The whole app in one place: your lights, which ones you're changing, and your looks.
@MainActor
@Observable
final class Remote {
    private(set) var lights: [Light] = []
    private(set) var savedLooks: [Look] = []
    private(set) var bluetooth = RadioState.starting

    /// The lights the controls change. nil means all of them.
    private(set) var picked: Set<UUID>?

    /// Whether the lights stay connected after you leave the app.
    var staysConnected = true { didSet { save() } }

    @ObservationIgnored private let radio: any LightRadio
    @ObservationIgnored private let storage: Storage
    @ObservationIgnored private var saving: Task<Void, Never>?
    @ObservationIgnored private var isRestoring = true

    init(radio: any LightRadio, storage: Storage) {
        self.radio = radio
        self.storage = storage
        radio.delegate = self

        let state = storage.load()
        lights = state.lights.map { saved in
            makeLight(
                id: saved.id, name: saved.name, bluetoothName: saved.bluetoothName,
                commandSet: saved.commandSet, quietConnect: saved.quietConnect, look: saved.look
            )
        }
        savedLooks = state.looks
        staysConnected = state.staysConnected
        isRestoring = false
        // With nothing to connect to yet, wait for "Add a light" before asking to use Bluetooth.
        if !lights.isEmpty { radio.start() }
    }

    private func makeLight(
        id: UUID, name: String, bluetoothName: String,
        commandSet: String? = nil, quietConnect: Bool = false, look: LightLook = LightLook()
    ) -> Light {
        Light(
            id: id, name: name, bluetoothName: bluetoothName, commandSet: commandSet,
            quietConnect: quietConnect, look: look, write: { [radio] in radio.write($0, to: id) }
        )
    }

    var readyLights: [Light] { lights.filter { $0.status == .ready } }
    var pickedLights: [Light] { readyLights.filter { picked?.contains($0.id) ?? true } }
    var isChangingAll: Bool { pickedLights.count == readyLights.count }
    var looks: [Look] { savedLooks + Look.builtIn }

    func isPicked(_ light: Light) -> Bool { light.status == .ready && picked?.contains(light.id) ?? true }

    // MARK: - Picking lights

    /// From "all lights", a tap picks just that light. After that, taps add and remove.
    func tap(_ light: Light) {
        guard light.status == .ready else { return }
        if var chosen = picked {
            if chosen.remove(light.id) == nil { chosen.insert(light.id) }
            picked = chosen
        } else if readyLights.count > 1 {
            picked = [light.id]
        }
        if pickedLights.isEmpty || isChangingAll { picked = nil }
    }

    func pickAll() { picked = nil }

    // MARK: - Changing lights

    func setPower(_ isOn: Bool) {
        change({ $0.isOn = isOn }, then: { $0.sendLook() })
    }

    func setColor(hue: Double, strength: Double) {
        change({
            $0.hue = min(max(hue, 0), 359)
            $0.strength = min(max(strength, 0), 1)
            $0.motion = nil
        }, then: { $0.sendColor() })
    }

    func setBrightness(_ percent: Int) {
        change({ $0.brightness = min(max(percent, 1), 100) }, then: { $0.sendBrightness() })
    }

    func setMotion(_ motion: Motion?) {
        change({ $0.motion = motion }, then: { $0.sendMotion() })
    }

    func setSpeed(_ percent: Int) {
        change({ $0.speed = min(max(percent, 1), 100) }, then: { $0.sendSpeed() })
    }

    /// Every control ends up here. Touching a light that is off turns it on.
    private func change(_ edit: (inout LightLook) -> Void, then send: (Light) -> Void) {
        for light in pickedLights {
            let wasOff = !light.look.isOn
            light.look.isOn = true
            edit(&light.look)
            if wasOff || light.mayHaveChanged { light.sendLook() } else { send(light) }
        }
        save()
    }

    // MARK: - Looks

    func apply(_ look: Look) {
        for (index, light) in pickedLights.enumerated() {
            if look.isSaved {
                // Lights added after this look was saved stay as they are.
                guard let saved = look.lights[light.id.uuidString] else { continue }
                light.look = saved
            } else {
                let tone = look.tones[index % look.tones.count]
                light.look.isOn = true
                light.look.motion = nil
                light.look.hue = tone.hue
                light.look.strength = tone.strength
                light.look.brightness = tone.brightness
            }
            light.sendLook()
        }
        save()
    }

    func saveLook(named name: String) {
        let looks = pickedLights.map { ($0.id.uuidString, $0.look) }
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        savedLooks.append(Look(name: name.isEmpty ? "My look" : name, lights: Dictionary(uniqueKeysWithValues: looks)))
        save()
    }

    func remove(_ look: Look) {
        savedLooks.removeAll { $0.id == look.id }
        save()
    }

    // MARK: - Adding, naming and forgetting

    enum Adding: Equatable {
        case looking
        case connecting(UUID)
        case naming(UUID)
        case failed(String)
    }

    /// Where the "Add a light" screen is. nil while it's closed.
    private(set) var adding: Adding?
    private(set) var found: [FoundLight] = []
    @ObservationIgnored private var newLight: Light?

    func startAdding() {
        found = []
        adding = .looking
        radio.start()
        radio.startScanning()
    }

    func stopAdding() {
        radio.stopScanning()
        if let newLight { radio.disconnect(newLight.id) }
        newLight = nil
        adding = nil
        found = []
    }

    func add(_ found: FoundLight) {
        guard newLight == nil, !lights.contains(where: { $0.id == found.id }) else { return }
        let light = makeLight(id: found.id, name: "Light \(lights.count + 1)", bluetoothName: found.name)
        newLight = light
        adding = .connecting(found.id)
        radio.connect(found.id)
        Task {
            try? await Task.sleep(for: .seconds(12))
            guard newLight === light else { return }
            giveUp("Couldn’t reach that light. Another phone may be using it. If not, unplug the light for 10 seconds, plug it back in, and try again.")
        }
    }

    private func giveUp(_ reason: String) {
        if let newLight { radio.disconnect(newLight.id) }
        newLight = nil
        adding = .failed(reason)
    }

    /// Back to the list, after naming a light or reading what went wrong.
    func keepLooking() {
        if adding != nil { adding = .looking }
    }

    func rename(_ light: Light, to name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        light.name = name
        save()
    }

    func setCommandSet(_ name: String, for light: Light) {
        light.commandSet = name == light.matchingCommandSet ? nil : name
        save()
        Task { await light.blink() }
    }

    func setQuietConnect(_ isQuiet: Bool, for light: Light) {
        light.quietConnect = isQuiet
        save()
    }

    func forget(_ light: Light) {
        radio.disconnect(light.id)
        lights.removeAll { $0.id == light.id }
        picked?.remove(light.id)
        if pickedLights.isEmpty { picked = nil }
        save()
    }

    // MARK: - Staying connected

    private func connectAll() {
        for light in lights where light.status == .searching { connect(light) }
    }

    private func connect(_ light: Light) {
        light.isTakingLong = false
        radio.connect(light.id)
        Task {
            try? await Task.sleep(for: .seconds(8))
            if light.status == .searching { light.isTakingLong = true }
        }
    }

    func becameActive() {
        if bluetooth == .ready { connectAll() }
    }

    func wentToBackground() {
        saveNow()
        guard !staysConnected else { return }
        for light in lights {
            radio.disconnect(light.id)
            light.lostConnection()
        }
    }

    // MARK: - Saving

    private func save() {
        guard !isRestoring else { return }
        saving?.cancel()
        saving = Task {
            try? await Task.sleep(for: .milliseconds(300))
            if !Task.isCancelled { saveNow() }
        }
    }

    func saveNow() {
        saving?.cancel()
        storage.save(SavedState(
            lights: lights.map {
                SavedState.SavedLight(
                    id: $0.id, name: $0.name, bluetoothName: $0.bluetoothName,
                    commandSet: $0.commandSet, quietConnect: $0.quietConnect, look: $0.look
                )
            },
            looks: savedLooks,
            staysConnected: staysConnected
        ))
    }
}

// MARK: - News from the radio

extension Remote: LightRadioDelegate {
    func radioDidChange(to state: RadioState) {
        bluetooth = state
        if state == .ready { connectAll() } else { found = [] }
    }

    func radioDidFind(_ light: FoundLight) {
        guard adding != nil, !lights.contains(where: { $0.id == light.id }) else { return }
        if let index = found.firstIndex(where: { $0.id == light.id }) {
            found[index].name = light.name
            if let old = found[index].signal, let new = light.signal {
                // Signal strength jumps around, so smooth it out and leave small changes alone.
                let signal = (old * 3 + new) / 4
                if abs(old - signal) > 2 { found[index].signal = signal }
            } else {
                found[index].signal = light.signal
            }
        } else {
            found.append(light)
        }
    }

    func radioDidConnect(_ id: UUID) {
        if let light = newLight, light.id == id {
            newLight = nil
            lights.append(light)
            Task {
                await light.welcome(blinking: true)
                // Saved before you name it, so it's yours whatever happens next.
                saveNow()
                // Until it has blinked, its row stays in the list with a spinner.
                found.removeAll { $0.id == id }
                if adding == .connecting(id) { adding = .naming(id) }
            }
        } else if let light = lights.first(where: { $0.id == id }) {
            Task { await light.welcome(blinking: false) }
        } else {
            radio.disconnect(id)
        }
    }

    func radioDidDisconnect(_ id: UUID) {
        guard let light = lights.first(where: { $0.id == id }) else { return }
        light.lostConnection()
        if pickedLights.isEmpty { picked = nil }
        connect(light)
    }

    func radioDidReject(_ id: UUID) {
        guard newLight?.id == id else { return }
        giveUp("That device isn’t an ELK light. Pick another one.")
    }
}
