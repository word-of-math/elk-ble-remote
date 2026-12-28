import SwiftUI

/// One light in the list: its name, what it's doing, and its strip.
struct LightRow: View {
    @Environment(Remote.self) private var remote
    @Environment(\.dynamicTypeSize) private var typeSize
    let light: Light
    let openSettings: @MainActor () -> Void

    var body: some View {
        if light.status == .ready { ready } else { away }
    }

    private var ready: some View {
        let isPicked = remote.isPicked(light)
        return Button { remote.tap(light) } label: {
            VStack(alignment: .leading, spacing: 10) {
                nameAndState
                    .padding(.trailing, 40)   // room for the settings button
                StripView(look: light.look, showsOneColor: light.showsOneColor)
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 14)
            .foregroundStyle(isPicked ? AnyShapeStyle(.primary) : AnyShapeStyle(Color.white.opacity(0.72)))
            .background(Color(LightShow.tape).opacity(0.6), in: .rect(cornerRadius: 20))
            .overlay {
                RoundedRectangle(cornerRadius: 20)
                    .strokeBorder(.white.opacity(isPicked ? 0.6 : 0), lineWidth: 1.5)
            }
            .contentShape(.rect(cornerRadius: 20))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(light.name), \(light.stateText)")
        .accessibilityHint(remote.picked == nil ? "Changes only this light" : "Adds or removes this light")
        .accessibilityAddTraits(isPicked ? .isSelected : [])
        .overlay(alignment: .topTrailing) { settingsButton }
        .background {
            GlowView(look: light.look, showsOneColor: light.showsOneColor)
                .padding(.horizontal, -20)
                .padding(.top, -34)
                .padding(.bottom, -62)
        }
        .sensoryFeedback(.selection, trigger: isPicked)
    }

    private var away: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(light.name).font(.headline)
                Text(awayText)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.72))
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            if !light.isTakingLong && remote.bluetooth == .ready { ProgressView() }
        }
        .padding(.leading, 14)
        .padding(.trailing, 48)
        .padding(.vertical, 12)
        .overlay {
            RoundedRectangle(cornerRadius: 20).strokeBorder(.white.opacity(0.2), lineWidth: 1.5)
        }
        .overlay(alignment: .topTrailing) { settingsButton }
    }

    private var awayText: String {
        if remote.bluetooth.problem != nil { return "Not connected" }
        return light.isTakingLong ? "Not in reach. Check that it has power and that no other phone is using it." : light.stateText
    }

    @ViewBuilder
    private var nameAndState: some View {
        let name = Text(light.name).font(.headline).multilineTextAlignment(.leading)
        let state = Text(light.stateText).font(.subheadline).monospacedDigit()
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading) { name; state }
        } else {
            // A long name wraps, so the state always stays on one line.
            HStack(alignment: .firstTextBaseline) { name; Spacer(minLength: 12); state.fixedSize() }
        }
    }

    private var settingsButton: some View {
        Button("Settings for \(light.name)", systemImage: "ellipsis", action: openSettings)
            .labelStyle(.iconOnly)
            .frame(width: 44, height: 44)
            .contentShape(.rect)
            .buttonStyle(.plain)
            .padding(.trailing, 4)
    }
}
