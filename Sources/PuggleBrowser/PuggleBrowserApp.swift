import SwiftUI

enum WindowID {
    static let main = "main"
    static let history = "history"
}

@main
struct PuggleBrowserApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate
    @State private var browser: Browser

    init() {
        // The app manages the tabs, not the tabs of macOS.
        NSWindow.allowsAutomaticWindowTabbing = false

        let browser = Browser(
            history: .standard(),
            favorites: Favorites(fileURL: .supportDirectory.appending(path: "Favorites.plist")),
            sessionStore: SessionStore(fileURL: .supportDirectory.appending(path: "Session.plist")),
            restoresTabs: UserDefaults.standard.object(forKey: Session.restoresTabsKey) as? Bool ?? true
        )
        _browser = State(initialValue: browser)
        appDelegate.browser = browser
    }

    var body: some Scene {
        Window("Puggle Browser", id: WindowID.main) {
            BrowserView()
                .environment(browser)
                // Links from other apps, and HTML files opened from the Finder.
                .onOpenURL(perform: browser.open)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1200, height: 800)
        .commands { BrowserCommands(browser: browser) }

        Window("History", id: WindowID.history) {
            HistoryView()
                .environment(browser)
                .modelContainer(browser.history.container)
        }
        .defaultSize(width: 640, height: 560)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        .commandsRemoved()

        Settings {
            SettingsView()
                .environment(browser)
        }
    }
}
