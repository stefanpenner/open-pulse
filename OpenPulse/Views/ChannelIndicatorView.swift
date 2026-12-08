import SwiftUI

/// Hardware-style `● L · R ●` channel LED pill showing which neck electrode sides are active.
struct ChannelIndicatorView: View {
    let activeChannel: ActiveChannel
    let accentColor: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(leftActive ? accentColor : Color.white.opacity(0.18))
                .shadow(color: (leftActive && !reduceMotion) ? accentColor.opacity(0.7) : .clear, radius: 4)
                .frame(width: 6, height: 6)

            Text("L")
                .font(.caption2.monospaced().weight(.bold))
                .foregroundStyle(leftActive ? Theme.textPrimary : Theme.textTertiary.opacity(0.5))

            Text("·")
                .font(.caption2.weight(.bold))
                .foregroundStyle(Theme.textTertiary.opacity(0.45))

            Text("R")
                .font(.caption2.monospaced().weight(.bold))
                .foregroundStyle(rightActive ? Theme.textPrimary : Theme.textTertiary.opacity(0.5))

            Circle()
                .fill(rightActive ? accentColor : Color.white.opacity(0.18))
                .shadow(color: (rightActive && !reduceMotion) ? accentColor.opacity(0.7) : .clear, radius: 4)
                .frame(width: 6, height: 6)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .wellnessContentSurface(in: .capsule, color: Theme.solidSurface)
        .animation(
            reduceMotion ? nil : .easeInOut(duration: 0.25),
            value: activeChannel
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary)
    }

    private var leftActive: Bool {
        activeChannel == .bilateral || activeChannel == .left
    }

    private var rightActive: Bool {
        activeChannel == .bilateral || activeChannel == .right
    }

    private var accessibilitySummary: String {
        switch activeChannel {
        case .bilateral: "Both channels active"
        case .left: "Left channel active"
        case .right: "Right channel active"
        case .off: "Channels off"
        }
    }
}
