import Foundation
import Testing
@testable import ELKRemote

/// Runs the whole app, minus the screens, against simulated lights.
@MainActor
struct RemoteTests {
    let radio = SimulatedRadio()
    let storage = Storage(file: .temporaryDirectory.appending(path: "test-\(UUID()).json"))
    var melk: SimulatedLight { radio.lights[0] }
    var elk: SimulatedLight { radio.lights[1] }
    var twin: SimulatedLight { radio.lights[2] }
    var television: SimulatedLight { radio.lights[3] }

    /// Waits until something is true, for up to eight seconds.
    private func eventually(_ what: String, _ isTrue: () -> Bool, sourceLocation: SourceLocation = #_sourceLocation) async {
        for _ in 0..<400 {
            if isTrue() { return }
            try? await Task.sleep(for: .milliseconds(20))
        }
        Issue.record("Never happened: \(what)", sourceLocation: sourceLocation)
    }

    private func add(_ light: SimulatedLight, named name: String, to remote: Remote) async {
        if remote.adding == nil { remote.startAdding() }
        await eventually("\(name) shows up") { remote.found.contains { $0.id == light.id } }
        remote.add(remote.found.first { $0.id == light.id }!)
        await eventually("\(name) asks for a name") { remote.adding == .naming(light.id) }
        remote.rename(remote.lights.last!, to: name)
        remote.keepLooking()
    }

    private func remoteWithThreeLights() async -> Remote {
        let remote = Remote(radio: radio, storage: storage)
        await add(melk, named: "Headboard", to: remote)
        await add(elk, named: "Left nightstand", to: remote)
        await add(twin, named: "Right nightstand", to: remote)
        remote.stopAdding()
        await eventually("all three light up") { [melk, elk, twin].allSatisfy { $0.isOn && $0.brightness == 40 } }
        return remote
    }

    @Test func addingALightMakesItBlinkAndKeepsItsName() async {
        let remote = Remote(radio: radio, storage: storage)
        #expect(remote.bluetooth == .starting, "Nothing should ask for Bluetooth before you add a light")
        Task {
            await eventually("it says hello") { !melk.log.isEmpty }
            #expect(remote.adding == .connecting(melk.id))
            #expect(remote.found.contains { $0.id == melk.id }, "Its row stays until it has blinked")
        }
        remote.startAdding()
        await eventually("it shows up") { remote.found.contains { $0.id == melk.id } }
        remote.add(remote.found.first { $0.id == melk.id }!)
        await eventually("it asks for a name") { remote.adding == .naming(melk.id) }
        #expect(storage.load().lights.map(\.id) == [melk.id], "It's saved before it has a name")
        remote.rename(remote.lights[0], to: "  Headboard ")
        remote.keepLooking()
        #expect(remote.lights.map(\.name) == ["Headboard"])
        await eventually("it lights up") { melk.isOn && melk.color != nil }
        #expect(Array(melk.log.prefix(2)) == [[0x7e, 0x07, 0x83], [0x7e, 0x04, 0x04]], "The hello comes first")
        #expect(melk.log.contains([0x7e, 0x04, 0x04, 0, 0, 0, 0xff, 0, 0xef]), "It goes off before it goes on")
        #expect(!remote.found.contains { $0.id == melk.id }, "An added light leaves the list")
    }

    @Test func aLightInUseByAnotherAppCanBeAdded() async {
        elk.isUsedByAnotherApp = true
        let remote = Remote(radio: radio, storage: storage)
        remote.startAdding()
        await eventually("both show up") { remote.found.count >= 3 }
        #expect(remote.found.first { $0.id == elk.id }?.signal == nil)
        #expect(remote.found.first { $0.id == twin.id }?.signal == -63)
        await add(elk, named: "Lamp", to: remote)
        await eventually("it lights up") { elk.isOn }
    }

    @Test func otherDevicesAreRefused() async {
        let remote = Remote(radio: radio, storage: storage)
        remote.startAdding()
        await eventually("the TV shows up") { remote.found.contains { $0.id == television.id } }
        remote.add(remote.found.first { $0.id == television.id }!)
        await eventually("it's refused") { if case .failed = remote.adding { true } else { false } }
        #expect(remote.lights.isEmpty)
    }

    @Test func controlsChangeOnlyThePickedLights() async {
        let remote = await remoteWithThreeLights()
        remote.setBrightness(80)
        await eventually("all three follow") { [melk, elk, twin].allSatisfy { $0.brightness == 80 } }

        remote.tap(remote.lights[1])
        #expect(remote.pickedLights.map(\.name) == ["Left nightstand"])
        remote.tap(remote.lights[2])
        #expect(remote.pickedLights.map(\.name) == ["Left nightstand", "Right nightstand"])
        melk.forgetLog()
        remote.setColor(hue: 120, strength: 1)
        await eventually("both turn green") { [elk, twin].allSatisfy { $0.color == RGB(red: 0, green: 255, blue: 0) } }
        #expect(melk.log.isEmpty)

        remote.tap(remote.lights[0])
        #expect(remote.picked == nil, "Picking every light is the same as picking none")
        remote.tap(remote.lights[0])
        remote.tap(remote.lights[0])
        #expect(remote.picked == nil, "Letting go of the last one goes back to all")
    }

    @Test func motionsUseEachFamilysOwnNumber() async {
        let remote = await remoteWithThreeLights()
        remote.setMotion(.wave)
        await eventually("they move") { melk.motion == 83 && elk.motion == 138 && melk.speed == 50 && elk.speed == 50 }
        remote.setMotion(nil)
        await eventually("they stand still") { melk.motion == nil && elk.motion == nil }
    }

    @Test func looksTakeTurnsAndSavedLooksComeBack() async {
        let remote = await remoteWithThreeLights()
        remote.apply(Look.builtIn.first { $0.name == "Movie" }!)
        await eventually("two tones") { melk.brightness == 30 && elk.brightness == 18 && twin.brightness == 30 }
        let blue = melk.color
        remote.saveLook(named: "Date night")
        remote.apply(Look.builtIn.first { $0.name == "Reading" }!)
        await eventually("it changes") { melk.brightness == 90 && melk.color != blue }
        remote.apply(remote.savedLooks[0])
        await eventually("it comes back") { melk.brightness == 30 && melk.color == blue && elk.brightness == 18 }
        remote.remove(remote.savedLooks[0])
        #expect(remote.savedLooks.isEmpty)
    }

    @Test func turningOffAndTouchingAControlTurnsBackOn() async {
        let remote = await remoteWithThreeLights()
        remote.setPower(false)
        await eventually("dark") { [melk, elk, twin].allSatisfy { !$0.isOn } }
        remote.setBrightness(25)
        await eventually("back on") { [melk, elk, twin].allSatisfy { $0.isOn && $0.brightness == 25 } }
    }

    @Test func draggingNeverFloodsALight() async {
        let remote = await remoteWithThreeLights()
        elk.forgetLog()
        let start = ContinuousClock.now
        for step in 0..<300 {
            remote.setColor(hue: Double(step), strength: 1)
            try? await Task.sleep(for: .milliseconds(3))
        }
        await eventually("the last color arrives") { elk.color == RGB(hue: 299, strength: 1) }
        let limit = Int((ContinuousClock.now - start) / .milliseconds(100)) + 3
        #expect(elk.log.count <= limit, "\(elk.log.count) messages, at most \(limit) expected")
        #expect(elk.log.count >= 5)
    }

    @Test func aDroppedLightComesBackWithoutChangingTheOthers() async {
        let remote = await remoteWithThreeLights()
        elk.forgetLog()
        radio.drop(elk.id)
        #expect(remote.readyLights.count == 2)
        await eventually("it reconnects") { remote.readyLights.count == 3 }
        try? await Task.sleep(for: .milliseconds(400))
        #expect(elk.log.isEmpty, "Reconnecting alone must not change a light")
        remote.setBrightness(61)
        await eventually("the next change sends everything") { elk.brightness == 61 && elk.log.count == 3 }
    }

    @Test func aMELKLightGetsItsLookBackAfterTheHello() async {
        let remote = await remoteWithThreeLights()
        radio.drop(melk.id)
        await eventually("it reconnects") { remote.readyLights.count == 3 }
        await eventually("and lights up again") { melk.isOn }

        remote.setQuietConnect(true, for: remote.lights[0])
        melk.forgetLog()
        radio.drop(melk.id)
        await eventually("it reconnects quietly") { remote.readyLights.count == 3 }
        #expect(melk.isOn, "Quiet connect never turns it off")
        #expect(melk.log == [[0x7e, 0x07, 0x83]])
        remote.setBrightness(33)
        await eventually("and still listens") { melk.brightness == 33 }
    }

    @Test func aConnectionLostDuringTheHelloIsNotReady() async {
        let remote = await remoteWithThreeLights()
        radio.drop(melk.id)
        await eventually("the hello starts") { melk.isConnected }
        melk.isInReach = false
        radio.drop(melk.id)
        try? await Task.sleep(for: .seconds(2.5))
        #expect(remote.lights[0].status == .searching)
    }

    @Test func everythingIsRememberedNextTime() async {
        let first = await remoteWithThreeLights()
        first.setColor(hue: 200, strength: 0.5)
        first.saveLook(named: "Cozy")
        first.setQuietConnect(true, for: first.lights[0])
        first.staysConnected = false
        first.wentToBackground()
        #expect(radio.lights.allSatisfy { !$0.isConnected }, "The lights are free for someone else")
        #expect(first.readyLights.isEmpty)

        let second = Remote(radio: radio, storage: storage)
        #expect(second.lights.map(\.name) == ["Headboard", "Left nightstand", "Right nightstand"])
        #expect(second.lights[1].look.hue == 200)
        #expect(second.lights[0].quietConnect)
        #expect(second.savedLooks.map(\.name) == ["Cozy"])
        #expect(!second.staysConnected)
        await eventually("they reconnect by themselves") { second.readyLights.count == 3 }
    }

    @Test func forgettingALightLetsItGo() async {
        let remote = await remoteWithThreeLights()
        remote.tap(remote.lights[1])
        remote.forget(remote.lights[1])
        #expect(remote.lights.map(\.name) == ["Headboard", "Right nightstand"])
        #expect(remote.picked == nil)
        #expect(!elk.isConnected)
        remote.saveNow()
        #expect(storage.load().lights.count == 2)
    }

    @Test func nothingMalformedIsEverSent() async {
        let remote = await remoteWithThreeLights()
        for motion in Motion.allCases { remote.setMotion(motion); try? await Task.sleep(for: .milliseconds(250)) }
        remote.setSpeed(100)
        remote.setPower(false)
        try? await Task.sleep(for: .milliseconds(500))
        #expect(radio.lights.allSatisfy { $0.strangeMessages == 0 })
    }
}
