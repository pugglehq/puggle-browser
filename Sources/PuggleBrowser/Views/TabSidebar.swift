import SwiftUI

/// Favorites as tiles, then the tabs.
struct TabSidebar: View {
    let showsAddress: Bool
    /// False when another address field is always shown.
    var takesFocusRequests = true
    var onAddressFocusChange: (Bool) -> Void = { _ in }

    @Environment(Browser.self) private var browser
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(spacing: 10) {
            if showsAddress { address }
            if !browser.favorites.items.isEmpty { FavoritesGrid() }
            tabs
            HStack {
                ChromeButton(title: "History", icon: .clock) { openWindow(id: WindowID.history) }
                Spacer()
                ChromeButton(title: "Settings", icon: .gear) { openSettings() }
            }
        }
    }

    private var address: some View {
        let tab = browser.selectedTab
        return AddressField(
            tab: tab, takesFocusRequests: takesFocusRequests && !tab.isBlank, onFocusChange: onAddressFocusChange
        )
        .id(tab.id)
        .padding(.horizontal, 10)
        .frame(height: 32)
        .surface(Theme.raised, radius: 8)
        .overlay(alignment: .bottom) { LoadingBar(tab: tab).padding(.horizontal, 8) }
    }

    private var tabs: some View {
        VStack(spacing: 2) {
            HStack {
                Text("Tabs").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.ink2)
                Spacer()
                NewTabButton()
            }
            .padding(.leading, 9)
            .frame(height: 28)
            ScrollViewReader { scroller in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(browser.tabs) { TabItem(tab: $0) }
                    }
                    // Room for the shadow of the chosen tab.
                    .padding(EdgeInsets(top: 2, leading: 4, bottom: 4, trailing: 4))
                }
                .padding(.horizontal, -4)
                .scrollIndicators(.never)
                .onChange(of: browser.selectedTab.id, initial: true) { _, id in
                    scroller.scrollTo(id)
                }
            }
        }
    }
}
