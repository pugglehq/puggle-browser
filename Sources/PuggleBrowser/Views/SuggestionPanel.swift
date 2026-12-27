import AppKit
import SwiftUI

/// The list of suggestions under the address field. It is a child window that never takes
/// the focus: typing goes on, and the list can be wider than the sidebar.
@MainActor
final class SuggestionPanel {
    private var panel: NSPanel?

    var isVisible: Bool { panel != nil }

    /// `leadingInset`: the width of the icons left of the field, under which the list begins.
    func show(
        _ palette: Palette, below field: NSView, leadingInset: CGFloat,
        onChoose: @escaping (Palette.Row.Action) -> Void
    ) {
        guard !palette.suggestions.isEmpty, let window = field.window else { return hide() }
        let panel = panel ?? makePanel(in: window, list: SuggestionList(palette: palette, onChoose: onChoose))
        self.panel = panel

        let anchor = window.convertToScreen(field.convert(field.bounds, to: nil))
        let size = NSSize(
            width: max(anchor.width + leadingInset + 10, 380),
            height: SuggestionList.height(rows: palette.suggestions.count)
        )
        var origin = NSPoint(x: anchor.minX - leadingInset, y: anchor.minY - 14 - size.height)
        if let screen = window.screen?.visibleFrame {
            origin.x = max(screen.minX, min(origin.x, screen.maxX - size.width))
        }
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
    }

    func hide() {
        guard let panel else { return }
        panel.parent?.removeChildWindow(panel)
        panel.close()
        self.panel = nil
    }

    private func makePanel(in window: NSWindow, list: SuggestionList) -> NSPanel {
        let panel = NSPanel(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true
        )
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        // It already follows its parent window when another app comes to the front.
        panel.hidesOnDeactivate = false
        panel.alphaValue = window.alphaValue
        panel.contentView = NSHostingView(rootView: list)
        window.addChildWindow(panel, ordered: .above)
        return panel
    }
}

private struct SuggestionList: View {
    let palette: Palette
    let onChoose: (Palette.Row.Action) -> Void

    private static let rowHeight: CGFloat = 42
    private static let padding: CGFloat = 6

    static func height(rows: Int) -> CGFloat { CGFloat(rows) * rowHeight + 2 * padding }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(palette.suggestions) { suggestion in
                let isSelected = palette.selectedID == suggestion.id
                Button { onChoose(.submit(suggestion.address)) } label: { row(suggestion) }
                    .buttonStyle(.plain)
                    .background(isSelected ? Theme.hover : .clear, in: .rect(cornerRadius: 8))
                    .onHover { if $0 { palette.selectedID = suggestion.id } }
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(Self.padding)
        .surface(Theme.raised, radius: 13)
        .foregroundStyle(Theme.ink)
    }

    private func row(_ suggestion: Suggestion) -> some View {
        HStack(spacing: 10) {
            Icon(.clock).foregroundStyle(Theme.ink3)
            VStack(alignment: .leading, spacing: 1) {
                Text(suggestion.title)
                Text(suggestion.shortAddress).font(.caption).foregroundStyle(Theme.ink2)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .frame(height: Self.rowHeight)
        .contentShape(.rect)
    }
}
