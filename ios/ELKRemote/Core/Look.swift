import Foundation

/// How one light looks: what the app last told it to do.
struct LightLook: Codable, Equatable, Sendable {
    var isOn = true
    /// Around the color wheel, 0 to 359.
    var hue = 20.0
    /// 0 is white, 1 is full color.
    var strength = 0.94
    /// 1 to 100.
    var brightness = 40
    /// nil means the color stands still.
    var motion: Motion?
    /// 1 to 100.
    var speed = 50

    var color: RGB { RGB(hue: hue, strength: strength) }
}

enum Motion: String, Codable, CaseIterable, Identifiable, Sendable {
    case fade, jump, wave, chase

    var id: Self { self }
    var name: String { rawValue.capitalized }

    /// The same motion has a different number in each family. ELK lights can't move a color along
    /// the strip, so wave and chase use their nearest match there.
    func number(for family: CommandSet.Family) -> Int {
        switch (self, family) {
        case (.fade, .elk), (.wave, .elk): 138
        case (.jump, .elk), (.chase, .elk): 136
        case (.fade, .melk): 199
        case (.jump, .melk): 193
        case (.wave, .melk): 83
        case (.chase, .melk): 77
        }
    }

    var movesAlongStrip: Bool { self == .wave || self == .chase }
}

/// A named way for the lights to look: either built in, or saved by you.
struct Look: Codable, Identifiable, Equatable, Sendable {
    struct Tone: Codable, Equatable, Sendable {
        var hue: Double
        var strength: Double
        var brightness: Int
    }

    var id = UUID()
    var name: String
    /// Built-in looks: lights take turns, so with two tones every other light gets the second one.
    var tones: [Tone] = []
    /// Saved looks: how each light looked, by its id.
    var lights: [String: LightLook] = [:]

    var isSaved: Bool { tones.isEmpty }

    static let builtIn = [
        Look(name: "Wind down", tones: [Tone(hue: 18, strength: 0.95, brightness: 40), Tone(hue: 30, strength: 0.9, brightness: 30)]),
        Look(name: "Reading", tones: [Tone(hue: 30, strength: 0.45, brightness: 90)]),
        Look(name: "Movie", tones: [Tone(hue: 232, strength: 0.95, brightness: 30), Tone(hue: 268, strength: 1, brightness: 18)]),
        Look(name: "Night light", tones: [Tone(hue: 12, strength: 1, brightness: 8)]),
    ]
}

// MARK: - Color

struct RGB: Equatable, Hashable, Sendable {
    var red: UInt8
    var green: UInt8
    var blue: UInt8

    init(red: UInt8, green: UInt8, blue: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    /// Full-brightness color. Brightness is a separate command, so it stays out of the color.
    init(hue: Double, strength: Double) {
        func channel(_ offset: Double) -> UInt8 {
            let k = (offset + hue / 60).truncatingRemainder(dividingBy: 6)
            return UInt8((255 * (1 - strength * min(max(min(k, 4 - k), 0), 1))).rounded())
        }
        self.init(red: channel(5), green: channel(3), blue: channel(1))
    }

    func mixed(with other: RGB, _ amount: Double) -> RGB {
        func mix(_ a: UInt8, _ b: UInt8) -> UInt8 { UInt8((Double(a) + (Double(b) - Double(a)) * amount).rounded()) }
        return RGB(red: mix(red, other.red), green: mix(green, other.green), blue: mix(blue, other.blue))
    }

    /// "Pale orange" and so on, for VoiceOver.
    static func name(hue: Double, strength: Double) -> String {
        if strength < 0.15 { return "White" }
        let names = ["red", "orange", "yellow", "lime", "green", "mint", "cyan", "sky blue", "blue", "violet", "magenta", "pink"]
        let name = names[Int((hue / 30).rounded()) % 12]
        return strength < 0.6 ? "Pale \(name)" : name.prefix(1).uppercased() + name.dropFirst()
    }
}
