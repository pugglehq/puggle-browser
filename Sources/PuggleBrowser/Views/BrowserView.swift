import SwiftUI

/// The window: a plain frame, and the page laid on it like a card.
struct BrowserView: View {
    @Environment(Browser.self) private var browser
    private var layout = LayoutPreferences()

    var body: some View {
        let tab = browser.selectedTab

        HStack(spacing: Chrome.margin) {
            if showsSidebar { sidebar }
            VStack(spacing: Chrome.margin) {
                if layout.tabs == .top { TabStrip() }
                card(for: tab)
            }
        }
        .padding(Chrome.margin)
        .overlay(alignment: .leading) {
            if isSidebarFolded { SidebarPeek().padding(.top, Chrome.margin + Chrome.rowHeight) }
        }
        .background { Theme.frame.gesture(WindowDragGesture()) }
        .background { WindowButtonsPlacer() }
        // The content also takes the place of the hidden title bar.
        .ignoresSafeArea()
        .foregroundStyle(Theme.ink)
        .tint(Theme.ink)
        .animation(.smooth(duration: 0.25), value: layout.isSidebarHidden)
        .navigationTitle(tab.title)
        .frame(minWidth: 720, minHeight: 440)
    }

    private var showsSidebar: Bool { layout.tabs == .sidebar && !layout.isSidebarHidden }
    private var isSidebarFolded: Bool { layout.tabs == .sidebar && layout.isSidebarHidden }
    private var isAddressInSidebar: Bool { showsSidebar && layout.address == .sidebar }

    private var sidebar: some View {
        VStack(spacing: 6) {
            HStack(spacing: 1) {
                sidebarButton.padding(.leading, Chrome.windowButtonsWidth)
                Spacer(minLength: 0)
                if isAddressInSidebar {
                    DownloadsButton(downloads: browser.downloads)
                    NavigationButtons(tab: browser.selectedTab)
                }
            }
            .frame(height: Chrome.rowHeight)
            TabSidebar(showsAddress: isAddressInSidebar)
        }
        .frame(width: layout.clampedSidebarWidth)
        .overlay(alignment: .trailing) {
            SidebarResizer(width: layout.$sidebarWidth).offset(x: Chrome.margin)
        }
        .transition(.move(edge: .leading).combined(with: .opacity))
    }

    private var sidebarButton: some View {
        ChromeButton(
            title: layout.isSidebarHidden ? "Show Sidebar" : "Hide Sidebar",
            icon: .sidebar
        ) { layout.isSidebarHidden.toggle() }
    }

    private func card(for tab: BrowserTab) -> some View {
        VStack(spacing: 0) {
            if !isAddressInSidebar { header(for: tab) }
            TabContent(tab: tab)
                .id(tab.id)
                // Without a fade: the page being left must not stay under the new one.
                .transition(.identity)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .clipShape(.rect(cornerRadius: Chrome.cornerRadius))
        .surface(Theme.card, radius: Chrome.cornerRadius)
    }

    /// The title of the page, then its address, which a click lets you change.
    private func header(for tab: BrowserTab) -> some View {
        HStack(spacing: 6) {
            // The window's buttons are then on the card.
            if isSidebarFolded { sidebarButton.padding(.leading, Chrome.windowButtonsWidth - 6) }
            NavigationButtons(tab: tab)
            // A blank tab has a field of its own, in the middle of the page.
            if tab.isBlank {
                Text(tab.title).fontWeight(.semibold)
                Spacer()
            } else {
                AddressField(tab: tab, showsTitle: true).id(tab.id)
            }
            DownloadsButton(downloads: browser.downloads)
        }
        .padding(.horizontal, 6)
        .frame(height: Chrome.rowHeight)
        .background { Theme.card.gesture(WindowDragGesture()) }
        .overlay(alignment: .bottom) { LoadingBar(tab: tab) }
    }
}

/// The progress of loading, as a line.
struct LoadingBar: View {
    let tab: BrowserTab

    var body: some View {
        Theme.ink
            .frame(height: 2)
            .scaleEffect(x: tab.progress, anchor: .leading)
            .opacity(tab.isLoading ? 1 : 0)
            .animation(.smooth, value: tab.progress)
            .animation(.smooth, value: tab.isLoading)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct SidebarResizer: View {
    @Binding var width: Double
    @State private var startWidth: Double?

    var body: some View {
        Color.clear
            .frame(width: Chrome.margin)
            .contentShape(.rect)
            .pointerStyle(.frameResize(position: .trailing))
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { drag in
                        let start = startWidth ?? LayoutPreferences.clamp(width)
                        startWidth = start
                        width = LayoutPreferences.clamp(start + drag.translation.width)
                    }
                    .onEnded { _ in startWidth = nil }
            )
            .accessibilityHidden(true)
    }
}

private struct TabContent: View {
    let tab: BrowserTab

    @Environment(Browser.self) private var browser

    var body: some View {
        if tab.isBlank {
            StartPage(tab: tab, browser: browser)
        } else if let failure = tab.failure {
            VStack(spacing: 12) {
                Tile(side: 44) { Icon(.globe, size: 24) }
                Text("Page Unavailable").font(.system(size: 20, weight: .semibold))
                Text(failure.message).foregroundStyle(Theme.ink2).multilineTextAlignment(.center)
                Button("Try Again") { tab.reload() }.buttonStyle(OutlineButtonStyle()).padding(.top, 6)
            }
            .padding(32)
        } else {
            WebView(webView: tab.webView)
                .overlay(alignment: .topTrailing) {
                    if tab.search.isPresented { FindBar(search: tab.search) }
                }
        }
    }
}
