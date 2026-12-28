import Foundation

/// How ELK lights talk.
///
/// Every ELK light listens on the same Bluetooth characteristic and takes short messages, usually
/// nine bytes, starting with 7e and ending with ef. The third byte says what the message is about:
/// 01 brightness, 02 speed, 03 motion, 04 power, 05 color.
///
/// Capital letters in the templates below get filled in when a message is sent:
///
///     R G B     red, green and blue, 0 to 255
///     N         brightness or speed (0 to 100), or the number of a motion
///     H M S D   hour, minute, second, day of the week (Monday is 1)
///
/// A comma means "send these one after the other".
///
/// The bytes were worked out by two open-source projects: github.com/dave-code-ruiz/elkbledom (MIT)
/// and github.com/rnodern/uantii-hex-ble.
struct CommandSet: Equatable, Sendable {
    enum Family: Sendable {
        /// One color at a time: Lotus Lantern, duoCo Strip and others.
        case elk
        /// Can move colors along the strip: Magic Lantern.
        case melk
    }

    var family: Family
    /// Sent once after connecting, because some MELK lights ignore everything until they get it.
    var hello: String?
    var on: String
    var off: String
    var color: String
    var brightness: String
    var motion: String
    var speed: String
    /// How long the light needs between messages.
    var gap: Duration = .milliseconds(100)

    /// The usual MELK hello ends with a message that also turns the light off.
    var helloTurnsLightOff: Bool { hello?.hasSuffix("7e 04 04") ?? false }
}

// MARK: - Turning a command into bytes

enum Command: Equatable, Sendable {
    case hello(Date)
    case on
    case off
    case color(RGB)
    case brightness(Int)
    case motion(Motion)
    case speed(Int)
}

extension CommandSet {
    /// The messages to send for a command, in order.
    func messages(for command: Command) -> [Data] {
        switch command {
        case .hello(let date):
            let now = Calendar(identifier: .gregorian).dateComponents([.hour, .minute, .second, .weekday], from: date)
            // Calendar counts Sunday as 1. The lights count Monday as 1 and Sunday as 7.
            let day = ((now.weekday ?? 1) + 5) % 7 + 1
            return fill(hello ?? "", ["H": now.hour ?? 0, "M": now.minute ?? 0, "S": now.second ?? 0, "D": day])
        case .on:
            return fill(on)
        case .off:
            return fill(off)
        case .color(let rgb):
            return fill(color, ["R": Int(rgb.red), "G": Int(rgb.green), "B": Int(rgb.blue)])
        case .brightness(let percent):
            return fill(brightness, ["N": percent])
        case .motion(let chosen):
            return fill(motion, ["N": chosen.number(for: family)])
        case .speed(let percent):
            return fill(speed, ["N": percent])
        }
    }

    private func fill(_ template: String, _ values: [String: Int] = [:]) -> [Data] {
        template.split(separator: ",").map { message in
            Data(message.split(separator: " ").map { part in
                if part.count == 1 {
                    guard let value = values[String(part)] else { preconditionFailure("No value for \(part) in \(template)") }
                    return UInt8(clamping: value)
                }
                guard let byte = UInt8(part, radix: 16) else { preconditionFailure("\(part) isn't a byte in \(template)") }
                return byte
            })
        }
    }
}

// MARK: - Every known model

extension CommandSet {
    static let elk = CommandSet(
        family: .elk,
        on:         "7e 00 04 f0 00 01 ff 00 ef",
        off:        "7e 00 04 00 00 00 ff 00 ef",
        color:      "7e 00 05 03 R G B 00 ef",
        brightness: "7e 00 01 N ff 00 ff 00 ef",
        motion:     "7e 00 03 N 03 00 00 00 ef",
        speed:      "7e 00 02 N 00 00 00 00 ef"
    )

    /// Models disagree on the "on" byte, so this general set sends both versions.
    static let melk = CommandSet(
        family: .melk,
        hello:      "7e 07 83, 7e 04 04",
        on:         "7e 00 04 01 00 00 00 00 ef, 7e 04 04 f0 00 01 ff 00 ef",
        off:        "7e 00 04 00 00 00 ff 00 ef",
        color:      "7e 00 05 03 R G B 00 ef",
        brightness: "7e 04 01 N ff 00 ff 00 ef",
        motion:     "7e 05 03 N 06 ff ff 00 ef",
        speed:      "7e 04 02 N ff ff ff 00 ef"
    )

    /// Each model lists only what it does differently from its family.
    static let all: [String: CommandSet] = [
        "ELK": elk,
        "ELK-BLEDOB": elk.with {
            $0.on = "7e 07 04 ff 00 01 02 01 ef"
            $0.off = "7e 07 04 00 00 00 02 01 ef"
            $0.color = "7e 07 05 03 R G B 0a ef"
            $0.brightness = "7e 04 01 N 01 ff 02 01 ef"
            $0.motion = "7e 07 03 N 03 ff ff 00 ef"
            $0.speed = "7e 07 02 N 00 00 00 00 ef"
        },
        "ELK-BLEDDM": elk.with {
            $0.on = "7e 04 04 f0 00 01 ff 00 ef"
            $0.off = "7e 04 04 00 00 00 ff 00 ef"
            $0.brightness = "7e 04 01 N ff 00 ff 00 ef"
            $0.motion = "7e 05 03 N 03 ff ff 00 ef"
            $0.speed = "7e 04 02 N ff ff ff 00 ef"
            $0.gap = .milliseconds(300)
        },
        "ELK-BTC": elk.with {
            $0.color = "7e 00 05 03 R G B 0a ef"
            $0.brightness = "7e 00 01 N 00 00 00 00 ef"
            $0.motion = "7e 00 03 N 03 ff ff 00 ef"
        },
        "ELK-BULB": elk.with {
            $0.on = "7e 00 04 01 00 00 00 00 ef"
            $0.brightness = "7e 04 01 N ff 00 ff 00 ef"
        },
        "ELK-BULB2": elk.with {
            $0.off = "7e 00 04 01 00 00 00 00 ef"
            $0.brightness = "7e 04 01 N ff 00 ff 00 ef"
        },
        "ELK-LAMPL": elk.with {
            $0.on = "7e 00 04 01 00 00 00 00 ef"
            $0.brightness = "7e 04 01 N ff 00 ff 00 ef"
            $0.motion = "7e 00 03 N 03 00 00 00 00 ef"
        },
        "MELK": melk,
        "MELK-OA10": melk.with {
            $0.on = "7e 04 04 f0 00 01 ff 00 ef"
            $0.off = "7e 04 04 00 00 00 ff 00 ef"
            $0.brightness = "7e 04 01 N 01 ff ff 00 ef"
        },
        "MELK-OG10": melk.with {
            $0.on = "7e 07 04 ff 00 01 02 01 ef"
            $0.off = "7e 07 04 00 00 00 02 00 ef"
        },
        "MELK-OF21": melk.with {
            $0.hello = "7e 06 83 H M S D 00 ef, 7e 07 37 ff ff ff 00 ff ef"
            $0.on = "7e 07 04 ff 00 01 02 01 ef"
            $0.off = "7e 07 04 00 00 00 02 01 ef"
            $0.color = "7e 07 05 03 R G B 10 ef"
            $0.brightness = "7e 04 01 N 01 ff 02 01 ef"
            $0.motion = "7e 07 03 N 06 ff ff 00 ef"
        },
    ]

    /// Names that share another model's messages.
    static let sameAs = [
        "ELK-BLEDOM0E": "ELK-BLEDOB",
        "MELK-OA21": "MELK-OA10",
        "MELK-OC10": "MELK-OA10",
        "MELK-OF10": "MELK-OA10",
    ]

    /// The model whose name is the longest match for the start of a Bluetooth name,
    /// so "MELK-OA10   5B" is a MELK-OA10. Anything unknown is treated as a plain ELK light.
    static func model(for bluetoothName: String) -> String {
        let name = bluetoothName.uppercased()
        let known = Array(all.keys) + Array(sameAs.keys)
        let best = known.filter { name.hasPrefix($0) }.max { $0.count < $1.count } ?? "ELK"
        return sameAs[best] ?? best
    }

    private func with(_ change: (inout CommandSet) -> Void) -> CommandSet {
        var copy = self
        change(&copy)
        return copy
    }
}
