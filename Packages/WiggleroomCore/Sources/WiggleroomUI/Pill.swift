import WiggleroomCore
import SwiftUI

/// A pill: a small toggle button that is filled when it is on (the UI spec of Dec 12, 2026).
/// One click turns a choice on or off, which is why Wiggleroom has no dropdowns.
public struct Pill: View {
    let title: String
    let isOn: Bool
    let enabled: Bool
    /// False where the keyboard never lands on a control (the popover: its keys go through a table).
    let focusable: Bool
    let help: String?
    /// The name the layout tests find it by.
    let probe: String?
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme

    public init(_ title: String, isOn: Bool, enabled: Bool = true, focusable: Bool = true, help: String? = nil, probe: String? = nil, action: @escaping () -> Void) {
        self.title = title
        self.isOn = isOn
        self.enabled = enabled
        self.focusable = focusable
        self.help = help
        self.probe = probe
        self.action = action
    }

    /// Every pill is this tall, inside a 24-point row.
    public static let height: CGFloat = 20

    public var body: some View {
        let p = Palette(scheme)
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(isOn ? Color.white : Color.primary)
                .padding(.horizontal, 8)
                .frame(height: Self.height)
                // One shape behind the words: filled when on, an outline when off.
                .background {
                    if isOn {
                        Capsule().fill(p.blue)
                    } else {
                        RoundedRectangle(cornerRadius: Self.height / 2, style: .circular).inset(by: 0.5).stroke(Color.secondary.opacity(0.5), lineWidth: 1)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .focusable(focusable)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .accessibilityLabel(title)
        .accessibilityValue(isOn ? UICaptions.on : UICaptions.off)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .help(help ?? title)
        .layoutProbe(probe)
    }
}
