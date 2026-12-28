import SwiftUI

/// Works out what a light looks like right now, so the screen can match the room.
enum LightShow {
    static let wall = RGB(red: 28, green: 30, blue: 41)
    static let tape = RGB(red: 15, green: 17, blue: 24)
    static let unlit = RGB(red: 59, green: 63, blue: 82)

    /// The colors along the strip, from left to right. Just one if it's the same all over.
    static func colors(of look: LightLook, showsOneColor: Bool, at seconds: Double) -> [RGB] {
        guard let motion = look.motion else { return [look.color] }
        let turn = seconds * (0.02 + Double(look.speed) / 500)

        switch motion {
        case .fade,
             .wave where showsOneColor:
            return [rainbow(turn)]
        case .jump,
             .chase where showsOneColor:
            return [step(turn * 7)]
        case .wave:
            return (0..<13).map { rainbow(turn * 2 - Double($0) / 13) }
        case .chase:
            let count = 13.0
            return (0..<13).map { index in
                let behind = wrap(turn * 3 * count - Double(index), count)
                return unlit.mixed(with: step(turn * 3), max(0, 1 - behind / 5))
            }
        }
    }

    /// How bright the light should look on screen, 0 to 1.
    static func level(of look: LightLook) -> Double {
        look.isOn ? 0.2 + 0.8 * pow(Double(look.brightness) / 100, 0.7) : 0
    }

    private static func rainbow(_ turn: Double) -> RGB { RGB(hue: wrap(turn, 1) * 360, strength: 1) }
    private static func step(_ turn: Double) -> RGB { RGB(hue: wrap(floor(turn) * 60, 360), strength: 1) }

    private static func wrap(_ value: Double, _ limit: Double) -> Double {
        let rest = value.truncatingRemainder(dividingBy: limit)
        return rest < 0 ? rest + limit : rest
    }

    /// The color at a point along the strip, from 0 (left) to 1 (right).
    static func color(at point: Double, in colors: [RGB]) -> RGB {
        guard colors.count > 1 else { return colors[0] }
        let place = min(max(point, 0), 1) * Double(colors.count - 1)
        let index = min(Int(place), colors.count - 2)
        return colors[index].mixed(with: colors[index + 1], place - Double(index))
    }
}

extension Color {
    init(_ rgb: RGB) {
        self.init(red: Double(rgb.red) / 255, green: Double(rgb.green) / 255, blue: Double(rgb.blue) / 255)
    }
}

/// Redraws its content while a light moves, and leaves it alone otherwise.
struct WhileMoving<Content: View>: View {
    let look: LightLook
    @ViewBuilder let content: (_ seconds: Double) -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isMoving = look.isOn && look.motion != nil && !reduceMotion
        TimelineView(.animation(minimumInterval: 1 / 20, paused: !isMoving)) { timeline in
            // With Reduce Motion on, one fixed moment stands for the whole motion.
            content(reduceMotion ? 5 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 100_000))
        }
    }
}

/// An LED strip, lit the way it's lit in the room.
struct StripView: View {
    let look: LightLook
    let showsOneColor: Bool

    var body: some View {
        WhileMoving(look: look) { seconds in
            let colors = LightShow.colors(of: look, showsOneColor: showsOneColor, at: seconds)
            Canvas { context, size in draw(colors, in: &context, size) }
        }
        .frame(height: 20)
        .accessibilityHidden(true)
    }

    private func draw(_ colors: [RGB], in context: inout GraphicsContext, _ size: CGSize) {
        let level = LightShow.level(of: look)
        let tape = colors.map { Color(LightShow.tape.mixed(with: $0, 0.42 * level)) }
        context.fill(
            Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 5),
            with: .linearGradient(Gradient(colors: tape.count > 1 ? tape : tape + tape), startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0))
        )

        let spacing = 15.0, side = 11.0
        let count = max(1, Int((size.width - 6) / spacing))
        let start = (size.width - Double(count) * spacing) / 2
        let white = RGB(red: 255, green: 255, blue: 255)
        for index in 0..<count {
            let x = start + (Double(index) + 0.5) * spacing
            let color = LightShow.color(at: x / size.width, in: colors)
            let led = CGRect(x: x - side / 2, y: (size.height - side) / 2, width: side, height: side)
            let fill = look.isOn ? LightShow.unlit.mixed(with: color.mixed(with: white, 0.12), 0.3 + 0.7 * level) : LightShow.unlit
            context.fill(Path(roundedRect: led, cornerRadius: 3), with: .color(Color(fill)))
            if look.isOn {
                context.fill(Path(ellipseIn: led.insetBy(dx: 3, dy: 3)), with: .color(.white.opacity(0.75)))
            }
        }
    }
}

/// The light a strip throws on the wall around it.
struct GlowView: View {
    let look: LightLook
    let showsOneColor: Bool

    var body: some View {
        WhileMoving(look: look) { seconds in
            let colors = LightShow.colors(of: look, showsOneColor: showsOneColor, at: seconds).map { Color($0) }
            LinearGradient(colors: colors.count > 1 ? colors : colors + colors, startPoint: .leading, endPoint: .trailing)
        }
        .mask {
            EllipticalGradient(stops: [
                .init(color: .black.opacity(0.58), location: 0),
                .init(color: .black.opacity(0.26), location: 0.5),
                .init(color: .clear, location: 1),
            ])
        }
        .opacity(LightShow.level(of: look))
        .blendMode(.screen)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .animation(.easeOut(duration: 0.3), value: look.isOn)
    }
}

/// The wall behind everything. It picks up a little of the light from strips that stand still.
struct WallView: View {
    let lights: [Light]

    var body: some View {
        Color(tinted).ignoresSafeArea()
    }

    private var tinted: RGB {
        let still = lights.map(\.look).filter { $0.isOn && $0.motion == nil }
        let total = still.reduce(0) { $0 + LightShow.level(of: $1) }
        guard total > 0 else { return LightShow.wall }
        func average(_ channel: KeyPath<RGB, UInt8>) -> UInt8 {
            UInt8(still.reduce(0) { $0 + Double($1.color[keyPath: channel]) * LightShow.level(of: $1) } / total)
        }
        let tint = RGB(red: average(\.red), green: average(\.green), blue: average(\.blue))
        return LightShow.wall.mixed(with: tint, 0.09 * min(1, total))
    }
}
