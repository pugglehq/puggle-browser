import SwiftUI

struct BrowserCommands: Commands {
    let browser: Browser

    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    private let layout = LayoutPreferences()
    @AppStorage(SettingsPane.storageKey) private var settingsPane = SettingsPane.general

    var body: some Commands {
        let tab = browser.selectedTab

        CommandGroup(replacing: .sidebar) {
            item("Zoom In", "+", isEnabled: tab.hasPage, action: tab.zoomIn)
            item("Zoom Out", "-", isEnabled: tab.hasPage, action: tab.zoomOut)
            item("Actual Size", "0", isEnabled: tab.zoom != 1, action: tab.resetZoom)
            Divider()
            LayoutPickers()
            Divider()
            item(
                layout.isSidebarHidden ? "Show Sidebar" : "Hide Sidebar",
                "s", [.command, .control], isEnabled: layout.tabs == .sidebar
            ) { layout.isSidebarHidden.toggle() }
            item(
                "Show Downloads", "l", [.command, .option],
                isEnabled: !browser.downloads.items.isEmpty
            ) { browser.downloads.isListPresented = true }
            Divider()
        }

        CommandGroup(replacing: .newItem) {
            item("New Tab", "t") { browser.openTab() }
            item("New Private Tab", "n", [.command, .shift], action: browser.openPrivateTab)
            item(
                "Reopen Closed Tab", "t", [.command, .shift], isEnabled: !browser.closedTabs.isEmpty,
                action: browser.reopenClosedTab
            )
            item(
                browser.isFavorite(tab) ? "Remove from Favorites" : "Add to Favorites",
                "d", isEnabled: browser.canBeFavorite(tab)
            ) { browser.toggleFavorite(tab) }
            item("Close", "w", action: closeTabOrWindow)
        }
        CommandGroup(replacing: .printItem) {
            item("Print…", "p", isEnabled: tab.hasPage, action: tab.printPage)
        }
        CommandGroup(after: .pasteboard) {
            Divider()
            item("Find in Page", "f", isEnabled: tab.hasPage, action: tab.search.present)
            item("Find Next", "g", isEnabled: tab.search.isPresented) { tab.search.find() }
            item("Find Previous", "g", [.command, .shift], isEnabled: tab.search.isPresented) {
                tab.search.find(backwards: true)
            }
        }
        // Removes the system's Close, whose ⌘W would clash with the tabs.
        CommandGroup(replacing: .saveItem) {}

        CommandMenu("Navigation") {
            item("Back", "[", isEnabled: tab.canGoBack, action: tab.goBack)
            item("Forward", "]", isEnabled: tab.canGoForward, action: tab.goForward)
            item("Reload", "r", isEnabled: !tab.isBlank, action: tab.reload)
            item("Stop", ".", isEnabled: tab.isLoading, action: tab.stop)
            Divider()
            item("Enter an Address", "l", action: browser.focusAddressField)
            Divider()
            item("Next Tab", "]", [.command, .shift]) { browser.selectTab(offsetBy: 1) }
            item("Previous Tab", "[", [.command, .shift]) { browser.selectTab(offsetBy: -1) }
        }

        CommandMenu("History") {
            item("Show All History", "y") { openWindow(id: WindowID.history) }
            Section("Recent Pages") {
                ForEach(browser.history.recent) { entry in
                    Button(entry.displayTitle) {
                        if let url = entry.url { browser.open(url) }
                        openWindow(id: WindowID.main)
                    }
                }
            }
            Divider()
            Button("Clear Browsing Data…") {
                settingsPane = .privacy
                openSettings()
            }
        }
    }

    private func item(
        _ title: String, _ key: KeyEquivalent, _ modifiers: EventModifiers = .command,
        isEnabled: Bool = true, action: @escaping () -> Void
    ) -> some View {
        Button(title, action: action).keyboardShortcut(key, modifiers: modifiers).disabled(!isEnabled)
    }

    /// Closes the tab in the browser's window, and the window itself anywhere else.
    private func closeTabOrWindow() {
        // Read when it is needed: SwiftUI keeps the browser's `FocusedValue`s in Settings.
        guard let window = NSApp.keyWindow else { return }
        // SwiftUI names the window after its scene's identifier.
        if window.identifier?.rawValue.hasPrefix(WindowID.main) == true {
            browser.close(browser.selectedTab)
        } else {
            window.performClose(nil)
        }
    }
}
