import SwiftUI

/// The hidden sidebar: it comes back over the page when the pointer touches the left
/// edge, and leaves when it moves away.
struct SidebarPeek: View {
    @Environment(Browser.self) private var browser
    @State private var isRevealed = false
    @State private var isHovered = false
    @State private var isEditingAddress = false

    private static let edgeWidth: CGFloat = 8
    private static let panelWidth: CGFloat = 250

    var body: some View {
        ZStack(alignment: .leading) {
            if isRevealed {
                TabSidebar(showsAddress: true, takesFocusRequests: false) { isEditingAddress = $0 }
                    .padding(8)
                    .frame(width: Self.panelWidth)
                    .surface(Theme.frame, radius: Chrome.cornerRadius)
                    .compositingGroup()
                    .shadow(color: .black.opacity(0.16), radius: 14, y: 8)
                    .padding(8)
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
        }
        .frame(minWidth: Self.edgeWidth, maxHeight: .infinity, alignment: .leading)
        .background {
            HoverArea { isHovered = $0 }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .animation(.smooth(duration: 0.2), value: isRevealed)
        // The field of the tab being left goes away without saying that editing has ended.
        .onChange(of: browser.selectedTab.id) { isEditingAddress = false }
        .task(id: isHovered || isEditingAddress) { await update() }
    }

    private func update() async {
        if isHovered || isEditingAddress {
            isRevealed = true
            return
        }
        // A short delay forgives leaving by accident; a tab being dragged is not cut off.
        repeat {
            try? await Task.sleep(for: .milliseconds(300))
            if Task.isCancelled { return }
        } while NSEvent.pressedMouseButtons != 0
        isRevealed = false
    }
}
