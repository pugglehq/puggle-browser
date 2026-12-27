import SwiftUI

/// Puggle's line icons, on a grid of 16 points. Those Puggle does not have
/// (`back`, `clock`, `download`, `glasses`, `lock`, `unlocked`) follow the same drawing.
enum IconName: String {
    case plus = "M8 3v10M3 8h10"
    case search = "M7 11.5a4.5 4.5 0 1 0 0-9 4.5 4.5 0 0 0 0 9ZM10.5 10.5l3 3"
    case gear = "M8 10a2 2 0 1 0 0-4 2 2 0 0 0 0 4ZM8 1.8v1.7M8 12.5v1.7M1.8 8h1.7M12.5 8h1.7M3.6 3.6l1.2 1.2M11.2 11.2l1.2 1.2M12.4 3.6l-1.2 1.2M4.8 11.2l-1.2 1.2"
    case sidebar = "M2.5 4.5a1.5 1.5 0 0 1 1.5-1.5h8a1.5 1.5 0 0 1 1.5 1.5v7a1.5 1.5 0 0 1-1.5 1.5H4a1.5 1.5 0 0 1-1.5-1.5zM6.2 3v10"
    case send = "M8 13V3M3.8 7.2 8 3l4.2 4.2"
    case trash = "M3 4.5h10M6.2 4.5V3h3.6v1.5M4.3 4.5l.6 8.5h6.2l.6-8.5"
    case check = "m3.5 8.5 3 3 6-7"
    case close = "m4 4 8 8M12 4l-8 8"
    case back = "m10 4-4 4 4 4"
    case forward = "m6 4 4 4-4 4"
    case up = "m4 10 4-4 4 4"
    case down = "m4 6 4 4 4-4"
    case folder = "M2.5 4.5A1 1 0 0 1 3.5 3.5h3l1.5 1.5h4.5a1 1 0 0 1 1 1v5.5a1 1 0 0 1-1 1h-9a1 1 0 0 1-1-1z"
    case file = "M4 2.5h5l3 3v8H4zM9 2.5v3h3"
    case globe = "M8 13.5a5.5 5.5 0 1 0 0-11 5.5 5.5 0 0 0 0 11ZM2.5 8h11M8 2.5c3.2 3.2 3.2 7.8 0 11M8 2.5c-3.2 3.2-3.2 7.8 0 11"
    case refresh = "M13 8a5 5 0 1 1-1.5-3.5M13 2.5v3h-3"
    case open = "M3 13 13 3M7 3h6v6"
    case eye = "M1.5 8s2.3-4.5 6.5-4.5S14.5 8 14.5 8s-2.3 4.5-6.5 4.5S1.5 8 1.5 8ZM8 10a2 2 0 1 0 0-4 2 2 0 0 0 0 4Z"
    case warn = "M8 2.5 14 13H2zM8 6.5v3M8 11.2h.01"
    case clock = "M8 13.5a5.5 5.5 0 1 0 0-11 5.5 5.5 0 0 0 0 11ZM8 5v3l2 1.5"
    case download = "M8 2.5v7.5M4.5 6.8 8 10.3l3.5-3.5M3 13.5h10"
    case glasses = "M4.5 10.5a2 2 0 1 0 0-4 2 2 0 0 0 0 4ZM11.5 10.5a2 2 0 1 0 0-4 2 2 0 0 0 0 4ZM6.5 8.3c.8-.8 2.2-.8 3 0M2.5 8.3 1.5 6M13.5 8.3l1-2.3"
    case lock = "M4 7.5h8v5.5H4zM5.5 7.5V5.5a2.5 2.5 0 0 1 5 0v2"
    case unlocked = "M4 7.5h8v5.5H4zM5.5 7.5V5a2.5 2.5 0 0 1 4.7-1.2"
}

/// An icon, in the color of the text.
struct Icon: View {
    let name: IconName
    var size: CGFloat = 16

    init(_ name: IconName, size: CGFloat = 16) {
        self.name = name
        self.size = size
    }

    var body: some View {
        Self.image(name).resizable().frame(width: size, height: size).accessibilityHidden(true)
    }

    /// For places that want an `Image`, such as the toolbar of Settings.
    static func image(_ name: IconName) -> Image { Image(nsImage: drawing(name)).renderingMode(.template) }

    @MainActor private static var drawn: [IconName: NSImage] = [:]

    @MainActor private static func drawing(_ name: IconName) -> NSImage {
        if let image = drawn[name] { return image }
        let svg = """
            <svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16" fill="none" \
            stroke="#000" stroke-width="1.4" stroke-linecap="round" stroke-linejoin="round"><path d="\(name.rawValue)"/></svg>
            """
        let image = NSImage(data: Data(svg.utf8)) ?? NSImage()
        image.isTemplate = true
        drawn[name] = image
        return image
    }
}

/// A puggle, a cousin of Puggle's: its head tilted, it looks elsewhere.
/// `Support/PuggleBrowser.icon` has the same drawing.
struct Mascot: View {
    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 666, y: size.width / 666)
            context.translateBy(x: 512 - 205, y: 512 - 248)
            context.rotate(by: .degrees(-9))
            context.translateBy(x: -512, y: -512)
            func disc(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ color: Color) {
                let box = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
                context.fill(Path(ellipseIn: box), with: .color(color))
            }
            disc(512, 512, 256, Theme.ink)
            // A line of the background separates the bill from the head.
            context.stroke(Self.bill, with: .color(Theme.card), lineWidth: 68)
            context.fill(Self.bill, with: .color(Theme.ink))
            for x in [392.0, 632] {
                disc(x, 438, 50, Theme.card)
                disc(x + 16, 424, 17, Theme.ink)
            }
            for x in [476.0, 548] { disc(x, 640, 15, Theme.card) }
        }
        .aspectRatio(666.0 / 564, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private static let bill = Path { path in
        func curve(_ a: CGPoint, _ b: CGPoint, to end: CGPoint) { path.addCurve(to: end, control1: a, control2: b) }
        path.move(to: CGPoint(x: 512, y: 500))
        curve(CGPoint(x: 600, y: 500), CGPoint(x: 610, y: 562), to: CGPoint(x: 680, y: 578))
        curve(CGPoint(x: 762, y: 598), CGPoint(x: 832, y: 622), to: CGPoint(x: 832, y: 694))
        curve(CGPoint(x: 832, y: 764), CGPoint(x: 698, y: 796), to: CGPoint(x: 512, y: 796))
        curve(CGPoint(x: 326, y: 796), CGPoint(x: 192, y: 764), to: CGPoint(x: 192, y: 694))
        curve(CGPoint(x: 192, y: 622), CGPoint(x: 262, y: 598), to: CGPoint(x: 344, y: 578))
        curve(CGPoint(x: 414, y: 562), CGPoint(x: 424, y: 500), to: CGPoint(x: 512, y: 500))
        path.closeSubpath()
    }
}
