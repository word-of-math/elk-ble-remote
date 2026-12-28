import SwiftUI

/// Everything that changes the lights you've picked.
struct ControlsView: View {
    @Environment(Remote.self) private var remote

    var body: some View {
        // The controls show the first picked light, and change all of them.
        if let first = remote.pickedLights.first {
            VStack(spacing: 24) {
                PickedLightsRow()
                LooksRow()
                ColorField(hue: first.look.hue, strength: first.look.strength) { remote.setColor(hue: $0, strength: $1) }
                percent("Brightness", value: first.look.brightness, tint: first.look.color, change: remote.setBrightness)
                motion(first.look)
            }
        }
    }

    private func percent(_ name: String, value: Int, tint: RGB, change: @escaping @MainActor (Int) -> Void) -> some View {
        VStack(spacing: 4) {
            HStack {
                Text(name).font(.headline)
                Spacer()
                Text("\(value)%").monospacedDigit().foregroundStyle(.white.opacity(0.72))
            }
            .accessibilityHidden(true)
            Slider(value: Binding { Double(value) } set: { change(Int($0.rounded())) }, in: 1...100) { Text(name) }
                .tint(Color(tint))
                .accessibilityValue("\(value) percent")
        }
    }

    private func motion(_ look: LightLook) -> some View {
        let motions = Set(remote.pickedLights.map(\.look.motion))
        let shared = motions.count == 1 ? look.motion : nil
        return VStack(alignment: .leading, spacing: 12) {
            Text("Motion").font(.headline).accessibilityHidden(true)
            Picker("Motion", selection: Binding { look.motion } set: { remote.setMotion($0) }) {
                Text("Still").tag(Motion?.none)
                ForEach(Motion.allCases) { Text($0.name).tag(Motion?.some($0)) }
            }
            .pickerStyle(.segmented)

            if let shared, shared.movesAlongStrip, remote.pickedLights.contains(where: \.showsOneColor) {
                Text("Lights that show one color at a time \(shared == .wave ? "fade" : "jump") instead.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.72))
            }
            if look.motion != nil {
                percent("Speed", value: look.speed, tint: look.color, change: remote.setSpeed)
                    .padding(.top, 8)
            }
        }
        .animation(.snappy, value: look.motion)
    }
}

/// Says which lights the controls change, next to the power button.
private struct PickedLightsRow: View {
    @Environment(Remote.self) private var remote
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let picked = remote.pickedLights
        let isOn = picked.contains { $0.look.isOn }
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16)) : AnyLayout(HStackLayout(spacing: 16))
        layout {
            VStack(alignment: .leading, spacing: 6) {
                Text(sentence)
                if !remote.isChangingAll {
                    Button("Change all") { remote.pickAll() }
                        .buttonStyle(.text)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { remote.setPower(!isOn) } label: {
                Label(isOn ? "Turn off" : "Turn on", systemImage: "power").foregroundStyle(.black)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .tint(.white)
            .fixedSize()
            .sensoryFeedback(.impact, trigger: isOn)
        }
    }

    private var sentence: String {
        let picked = remote.pickedLights, all = remote.readyLights
        if picked.count == all.count, all.count > 1 {
            return "Changing \(all.count == 2 ? "both" : "all \(all.count)") lights. Tap one to change it alone."
        }
        if picked.count > 3 { return "Changing \(picked.count) of \(all.count) lights." }
        let names = picked.map(\.name).formatted(.list(type: .and))
        return all.count > picked.count ? "Changing \(names). Tap others to add them." : "Changing \(names)."
    }
}

/// One-tap looks. Saved ones come first.
private struct LooksRow: View {
    @Environment(Remote.self) private var remote
    @State private var isNaming = false
    @State private var name = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Looks").font(.headline)
                Spacer()
                Button("Save this look") { name = ""; isNaming = true }
                    .buttonStyle(.text)
            }
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(remote.looks) { look in
                        Button { remote.apply(look) } label: {
                            HStack(spacing: 9) { LookIcon(look: look); Text(look.name) }
                        }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                        .controlSize(.large)
                        .tint(.white)
                        .contextMenu {
                            if look.isSaved {
                                Button("Remove \(look.name)", systemImage: "trash", role: .destructive) { remote.remove(look) }
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
            }
            .scrollIndicators(.hidden)
            .padding(.horizontal, -20)
        }
        .alert("Name this look", isPresented: $isNaming) {
            TextField("My look", text: $name)
            Button("Save") { remote.saveLook(named: name) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Touch and hold a saved look to remove it.")
        }
    }
}

/// A button that's only text, with room for your finger around it that doesn't push anything away.
private struct TextButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(.medium)
            .foregroundStyle(.tint)
            .opacity(configuration.isPressed ? 0.5 : 1)
            .padding(12)
            .contentShape(.rect)
            .padding(-12)
    }
}

private extension ButtonStyle where Self == TextButtonStyle {
    static var text: Self { TextButtonStyle() }
}

/// Three LEDs in the look's colors.
private struct LookIcon: View {
    let look: Look

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<3, id: \.self) { index in
                RoundedRectangle(cornerRadius: 3).fill(fill(index)).frame(width: 10, height: 11)
            }
        }
        .accessibilityHidden(true)
    }

    private func fill(_ index: Int) -> AnyShapeStyle {
        if !look.isSaved {
            let tone = look.tones[index % look.tones.count]
            return AnyShapeStyle(Color(RGB(hue: tone.hue, strength: tone.strength)))
        }
        let lights = look.lights.sorted { $0.key < $1.key }.map(\.value)
        guard !lights.isEmpty else { return AnyShapeStyle(Color(LightShow.unlit)) }
        let light = lights[index % lights.count]
        guard light.isOn else { return AnyShapeStyle(Color(LightShow.unlit)) }
        if light.motion != nil {
            return AnyShapeStyle(LinearGradient(colors: [.red, .green, .blue], startPoint: .leading, endPoint: .trailing))
        }
        return AnyShapeStyle(Color(light.color))
    }
}
