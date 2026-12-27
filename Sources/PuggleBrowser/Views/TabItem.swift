import SwiftUI

/// A tab to click, drag and close, in the sidebar or in the strip at the top.
struct TabItem: View {
    let tab: BrowserTab

    @Environment(Browser.self) private var browser
    @State private var isHovered = false

    var body: some View {
        let isSelected = tab === browser.selectedTab

        HStack(spacing: 8) {
            badge
            Text(tab.title)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button { browser.close(tab) } label: { Icon(.close, size: 13).contentShape(.rect) }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.ink2)
                .opacity(isHovered ? 1 : 0)
        }
        .padding(.horizontal, 9)
        .frame(height: 32)
        .background {
            if isSelected {
                Capsule().fill(Theme.selected)
                    .strokeBorder(Theme.line)
                    .shadow(color: .black.opacity(0.07), radius: 1.5, y: 1)
            } else if isHovered {
                Capsule().fill(Theme.hover)
            }
        }
        .contentShape(.capsule)
        .onHover { isHovered = $0 }
        .help(tab.title)
        .onTapGesture { browser.select(id: tab.id) }
        .contextMenu { menu }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tab.isPrivate ? "\(tab.title), private" : tab.title)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { browser.select(id: tab.id) }
        .accessibilityAction(named: "Close Tab") { browser.close(tab) }
        .draggable(tab.id.uuidString)
        .dropDestination(for: String.self) { items, _ in
            guard let id = items.first.flatMap(UUID.init) else { return false }
            return browser.moveTab(id: id, to: tab)
        }
    }

    /// A private tab has its tile inverted: light on ink.
    private var badge: some View {
        Tile(color: tab.isPrivate ? Theme.ink : Theme.raised) {
            if tab.isLoading {
                ProgressView().controlSize(.mini).scaleEffect(0.8)
            } else if tab.isPrivate {
                Icon(.glasses, size: 14).foregroundStyle(Theme.card)
            } else if let icon = tab.icon {
                Image(nsImage: icon.image)
                    .resizable()
                    .frame(width: 14, height: 14)
                    .clipShape(.rect(cornerRadius: 3))
            } else if let initial = tab.url?.displayHost?.first {
                Text(String(initial).uppercased())
            } else {
                Icon(.globe, size: 13)
            }
        }
    }

    @ViewBuilder
    private var menu: some View {
        if browser.canBeFavorite(tab) {
            Button(browser.isFavorite(tab) ? "Remove from Favorites" : "Add to Favorites") {
                browser.toggleFavorite(tab)
            }
            Divider()
        }
        Button("Close Tab") { browser.close(tab) }
    }
}
