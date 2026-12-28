import SwiftUI

/// Every color at once: left to right picks the color, top to bottom fades it to white.
struct ColorField: View {
    let hue: Double
    let strength: Double
    let pick: @MainActor (_ hue: Double, _ strength: Double) -> Void

    private let height = 150.0
    private let rainbow = (0...6).map { Color(RGB(hue: Double($0) * 60, strength: 1)) }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            RoundedRectangle(cornerRadius: 20)
                .fill(LinearGradient(colors: rainbow, startPoint: .leading, endPoint: .trailing))
                .overlay {
                    RoundedRectangle(cornerRadius: 20)
                        .fill(LinearGradient(colors: [.white.opacity(0), .white], startPoint: .top, endPoint: .bottom))
                }
                .overlay(alignment: .topLeading) {
                    Circle()
                        .fill(Color(RGB(hue: hue, strength: strength)))
                        .strokeBorder(.white, lineWidth: 4)
                        .frame(width: 36, height: 36)
                        .shadow(color: .black.opacity(0.45), radius: 3)
                        .position(x: hue / 359 * size.width, y: (1 - strength) * size.height)
                }
                .contentShape(.rect)
                .gesture(
                    DragGesture(minimumDistance: 0).onChanged { drag in
                        let across: Double = min(max(drag.location.x / size.width, 0), 1)
                        let down: Double = min(max(drag.location.y / size.height, 0), 1)
                        // Whole degrees and whole percents.
                        pick((across * 359).rounded(), ((1 - down) * 100).rounded() / 100)
                    }
                )
        }
        .frame(height: height)
        // A light tick every time you cross into another color.
        .sensoryFeedback(.selection, trigger: Int(hue / 30))
        .accessibilityElement()
        .accessibilityLabel("Color")
        .accessibilityValue(RGB.name(hue: hue, strength: strength))
        .accessibilityAdjustableAction { direction in
            let step = direction == .increment ? 15.0 : -15.0
            pick((hue + step + 360).truncatingRemainder(dividingBy: 360), strength)
        }
        .accessibilityAction(named: "Closer to white") { pick(hue, max(0, strength - 0.2)) }
        .accessibilityAction(named: "Stronger color") { pick(hue, min(1, strength + 0.2)) }
    }
}
