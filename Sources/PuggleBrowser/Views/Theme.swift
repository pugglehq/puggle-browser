import SwiftUI

/// Puggle's colors: black, white and gray. A real color always means something.
enum Theme {
    /// The window's frame, and the cards laid on it.
    static let frame = dynamic(0xF5F5F5, 0x0B0B0C)
    static let card = dynamic(0xFFFFFF, 0x131314)
    /// Fields, menus and tiles, above the cards.
    static let raised = dynamic(0xFFFFFF, 0x1C1C1E)
    /// The text, from the most to the least important.
    static let ink = dynamic(0x0F0F10, 0xF4F4F5)
    static let ink2 = dynamic(0x5F5F64, 0x9C9CA1)
    static let ink3 = dynamic(0x8C8C91, 0x6D6D72)
    static let line = dynamic(0x000000, 0xFFFFFF, opacity: (0.09, 0.08))
    static let hover = dynamic(0x000000, 0xFFFFFF, opacity: (0.05, 0.055))
    /// The chosen element.
    static let selected = dynamic(0xFFFFFF, 0x252527)
    /// What is wrong.
    static let bad = dynamic(0xC0362C, 0xF27A6B)

    private static func dynamic(_ light: Int, _ dark: Int, opacity: (Double, Double) = (1, 1)) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            let hex = isDark ? dark : light
            return NSColor(
                srgbRed: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
                blue: Double(hex & 0xFF) / 255, alpha: isDark ? opacity.1 : opacity.0
            )
        })
    }
}

extension View {
    /// A surface with a thin border.
    func surface(_ color: Color, radius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius)
        return background(color, in: shape).overlay { shape.strokeBorder(Theme.line).allowsHitTesting(false) }
    }

    /// A surface that floats above the others.
    func floating(radius: CGFloat) -> some View {
        surface(Theme.raised, radius: radius).background {
            RoundedRectangle(cornerRadius: radius)
                .fill(Theme.raised)
                .shadow(color: .black.opacity(0.16), radius: 14, y: 8)
        }
    }
}

/// The small square that holds an icon, before a tab or a page.
struct Tile<Content: View>: View {
    var color = Theme.raised
    var side: CGFloat = 20
    @ViewBuilder let content: Content

    var body: some View {
        content
            .font(.system(size: side * 0.52, weight: .semibold))
            .foregroundStyle(Theme.ink)
            .frame(width: side, height: side)
            .surface(color, radius: side * 0.3)
            .accessibilityHidden(true)
    }
}

/// A button with a thin border.
struct OutlineButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 12)
            .frame(height: 29)
            .background(configuration.isPressed ? Theme.hover : .clear, in: .rect(cornerRadius: 8))
            .surface(Theme.raised, radius: 8)
            .contentShape(.rect)
    }
}

/// A switch in black and white.
struct InkToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        LabeledContent {
            Button { configuration.isOn.toggle() } label: {
                Circle()
                    .fill(configuration.isOn ? Theme.card : .white)
                    .padding(2)
                    .frame(width: 36, height: 22, alignment: configuration.isOn ? .trailing : .leading)
                    .background(configuration.isOn ? Theme.ink : Theme.ink3, in: .capsule)
                    .animation(.smooth(duration: 0.12), value: configuration.isOn)
            }
            .buttonStyle(.plain)
        } label: {
            configuration.label
        }
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}
