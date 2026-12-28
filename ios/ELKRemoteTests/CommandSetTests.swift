import Foundation
import Testing
@testable import ELKRemote

/// Compares every message with the table in github.com/dave-code-ruiz/elkbledom (MIT), which
/// `reference.json` was copied from. In it, r g b, i and v stand for the values below.
struct CommandSetTests {
    struct Reference: Decodable, Sendable, CustomTestStringConvertible {
        var name: String
        var hello: [[Value]]?
        var commands: [String: [Value]]
        var testDescription: String { name }
    }

    enum Value: Decodable, Sendable {
        case byte(UInt8), placeholder(String)

        init(from decoder: any Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let byte = try? container.decode(UInt8.self) { self = .byte(byte) } else { self = .placeholder(try container.decode(String.self)) }
        }

        func filled(with values: [String: UInt8]) -> UInt8 {
            switch self {
            case .byte(let byte): byte
            case .placeholder(let name): values[name]!
            }
        }
    }

    static let references: [Reference] = {
        let file = Bundle(for: BundleFinder.self).url(forResource: "reference", withExtension: "json")!
        return try! JSONDecoder().decode([Reference].self, from: Data(contentsOf: file))
    }()

    private final class BundleFinder {}

    // Monday 28 December 2026, 13:02:03
    private let date = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 13, minute: 2, second: 3))!

    @Test("Messages match the reference", arguments: references)
    func messagesMatch(_ reference: Reference) throws {
        let set = try #require(CommandSet.all[CommandSet.model(for: reference.name)])
        let color = RGB(red: 1, green: 2, blue: 3)
        let motionNumber = UInt8(Motion.wave.number(for: set.family))
        let sent: [(String, Command, [String: UInt8])] = [
            ("turn_on", .on, [:]),
            ("turn_off", .off, [:]),
            ("color", .color(color), ["r": 1, "g": 2, "b": 3]),
            ("brightness", .brightness(77), ["i": 77]),
            ("effect", .motion(.wave), ["v": motionNumber]),
            ("effect_speed", .speed(66), ["v": 66]),
        ]
        for (name, command, values) in sent {
            guard let expected = reference.commands[name] else { continue }
            let bytes = expected.map { $0.filled(with: values) }
            #expect(set.messages(for: command).contains(Data(bytes)), "\(reference.name) \(name)")
        }

        let clock: [String: UInt8] = ["hh": 13, "mm": 2, "ss": 3, "dow": 1]
        let hello = reference.hello?.map { Data($0.map { $0.filled(with: clock) }) } ?? []
        #expect(set.messages(for: .hello(date)) == hello)
    }

    @Test("Every command set is checked against the reference")
    func everySetIsCovered() {
        let covered = Set(Self.references.map { CommandSet.model(for: $0.name) })
        #expect(covered == Set(CommandSet.all.keys))
        #expect(Self.references.count == 15)
    }

    @Test("Bluetooth names find the right model", arguments: [
        ("ELK-BLEDOM   ", "ELK"), ("MELK-OA10   5B", "MELK-OA10"), ("ELK-BULB2-A1", "ELK-BULB2"),
        ("ELK-BULB-7", "ELK-BULB"), ("MELK-ZZ", "MELK"), ("elk-bledob", "ELK-BLEDOB"), ("Whatever", "ELK"), ("", "ELK"),
    ])
    func modelForName(_ bluetoothName: String, _ model: String) {
        #expect(CommandSet.model(for: bluetoothName) == model)
    }

    @Test("Colors come out right")
    func colors() {
        #expect(RGB(hue: 0, strength: 1) == RGB(red: 255, green: 0, blue: 0))
        #expect(RGB(hue: 120, strength: 1) == RGB(red: 0, green: 255, blue: 0))
        #expect(RGB(hue: 240, strength: 1) == RGB(red: 0, green: 0, blue: 255))
        #expect(RGB(hue: 200, strength: 0) == RGB(red: 255, green: 255, blue: 255))
        #expect(RGB(hue: 30, strength: 0.45) == RGB(red: 255, green: 198, blue: 140))
        #expect(RGB.name(hue: 20, strength: 1) == "Orange")
        #expect(RGB.name(hue: 230, strength: 0.4) == "Pale blue")
        #expect(RGB.name(hue: 197, strength: 0.9) == "Sky blue")
    }
}
