import SwiftUI

/// Measures shared by the window's frame.
enum Chrome {
    static let margin: CGFloat = 8
    /// Height of the top row. With the margin, it centers everything on the window's buttons.
    static let rowHeight: CGFloat = 36
    /// Room for the window's three buttons, after the margin.
    static let windowButtonsWidth: CGFloat = 78
    static let cornerRadius: CGFloat = 12
}

/// A quiet icon button that shows itself under the pointer.
struct ChromeButton: View {
    let title: String
    let icon: IconName
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    var body: some View {
        let isActive = isHovered && isEnabled
        Button(action: action) {
            Icon(icon)
                .foregroundStyle(isActive ? Theme.ink : Theme.ink2)
                .frame(width: 28, height: 28)
                .background(isActive ? Theme.hover : .clear, in: .rect(cornerRadius: 7))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.45)
        .onHover { isHovered = $0 }
        .help(title)
        .accessibilityLabel(title)
    }
}

/// Back, forward, reload.
struct NavigationButtons: View {
    let tab: BrowserTab

    var body: some View {
        HStack(spacing: 1) {
            ChromeButton(title: "Back", icon: .back, action: tab.goBack)
                .disabled(!tab.canGoBack)
            ChromeButton(title: "Forward", icon: .forward, action: tab.goForward)
                .disabled(!tab.canGoForward)
            if tab.isLoading {
                ChromeButton(title: "Stop", icon: .close, action: tab.stop)
            } else {
                ChromeButton(title: "Reload", icon: .refresh, action: tab.reload)
                    .disabled(tab.isBlank)
            }
        }
    }
}

/// Moves the window's buttons down to the top row.
struct WindowButtonsPlacer: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { Placer() }
    func updateNSView(_ view: NSView, context: Context) {}

    private final class Placer: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            let center = NotificationCenter.default
            center.removeObserver(self)
            guard let window, let close = window.standardWindowButton(.closeButton) else { return }
            // macOS puts them back, or the strip they are in, when the window or its title changes.
            for view in [close, close.superview, close.superview?.superview].compactMap(\.self) {
                view.postsFrameChangedNotifications = true
                center.addObserver(self, selector: #selector(moved), name: NSView.frameDidChangeNotification, object: view)
            }
            center.addObserver(self, selector: #selector(moved), name: NSWindow.didResizeNotification, object: window)
            center.addObserver(self, selector: #selector(moved), name: NSWindow.didExitFullScreenNotification, object: window)
            place()
        }

        @objc private func moved() {
            place()
            // macOS may not be done yet: once more after its layout.
            DispatchQueue.main.async { [weak self] in self?.place() }
        }

        private func place() {
            guard let window, !window.styleMask.contains(.fullScreen),
                  let bar = window.standardWindowButton(.closeButton)?.superview, let container = bar.superview
            else { return }
            // Outside of this strip, the buttons would not get the clicks.
            let height = Chrome.margin + Chrome.rowHeight
            let band = CGRect(x: 0, y: window.frame.height - height, width: window.frame.width, height: height)
            if container.frame != band { container.frame = band }
            for (index, kind) in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].enumerated() {
                guard let button = window.standardWindowButton(kind) else { continue }
                let center = bar.convert(
                    CGPoint(x: 26 + CGFloat(index) * 23, y: window.frame.height - Chrome.margin - Chrome.rowHeight / 2),
                    from: nil
                )
                let origin = CGPoint(x: center.x - button.frame.width / 2, y: center.y - button.frame.height / 2)
                // Moving a button calls this function again: stop once it is in place.
                if button.frame.origin != origin { button.setFrameOrigin(origin) }
            }
        }
    }
}
