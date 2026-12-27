import AppKit
import Testing
@testable import PuggleBrowser

@MainActor
@Suite(.timeLimit(.minutes(1))) final class SessionTests {
    private let store = SessionStore(
        fileURL: URL.temporaryDirectory.appending(path: "PuggleBrowserTests-\(UUID().uuidString)/Session.plist")
    )

    deinit { try? FileManager.default.removeItem(at: store.fileURL.deletingLastPathComponent()) }

    @Test func tabsComeBackWithTheirHistoryAndLoadLazily() async throws {
        let server = try await TestServer()
        do {
            let browser = Browser(history: .inMemory(), sessionStore: store)
            let first = browser.selectedTab
            first.load(server.url("/one"))
            try await wait { first.title == "Page /one" && !first.isLoading }
            browser.open(server.url("/a"))
            let second = browser.selectedTab
            try await wait { second.title == "Page /a" && !second.isLoading }
            second.load(server.url("/b"))
            try await wait { second.title == "Page /b" && second.canGoBack && !second.isLoading }
            browser.openPrivateTab()
            browser.selectedTab.load(server.url("/private"))
            try await wait { browser.selectedTab.title == "Page /private" }
            browser.select(id: second.id)
            browser.saveSession()
        }

        let permissions = try FileManager.default.attributesOfItem(atPath: store.fileURL.path)[.posixPermissions]
        #expect(permissions as? Int == 0o600)

        let history = History.inMemory()
        let browser = Browser(history: history, sessionStore: store)
        #expect(browser.tabs.map(\.title) == ["Page /one", "Page /b"])
        #expect(browser.selectedTab === browser.tabs[1])
        try await wait { browser.selectedTab.canGoBack && !browser.selectedTab.isLoading }
        browser.selectedTab.goBack()
        try await wait { browser.selectedTab.title == "Page /a" }

        // The first tab has not loaded anything yet.
        let first = browser.tabs[0]
        #expect(first.webView.url == nil)
        browser.select(id: first.id)
        try await wait { first.webView.url == server.url("/one") && !first.isLoading }
        #expect(first.title == "Page /one")
        // Only going back is a new visit.
        #expect(history.recent.map(\.address) == [server.url("/a").absoluteString])
    }

    @Test func backFromAFailureReturnsToThePageBefore() async throws {
        let server = try await TestServer()
        let tab = BrowserTab()
        let broken = try #require(URL(string: "http://localhost:59999/broken"))
        tab.load(server.url("/a"))
        try await wait { tab.title == "Page /a" && !tab.isLoading }
        #expect(!tab.canGoBack)
        tab.load(broken)
        try await wait { tab.failure != nil }
        #expect(tab.canGoBack)
        tab.goBack()
        #expect(tab.failure == nil && !tab.canGoBack)
        try await wait { tab.title == "Page /a" && tab.url == server.url("/a") }

        // A page that stops once loaded already has its place in the history.
        tab.load(server.url("/b"))
        try await wait { tab.title == "Page /b" && tab.canGoBack && !tab.isLoading }
        tab.fail("test", url: server.url("/b"))
        tab.goBack()
        try await wait { tab.title == "Page /a" && !tab.isLoading }
    }

    @Test func favoriteAddedWhileLoadingIsCompleted() async throws {
        let server = try await TestServer()
        let browser = Browser(history: .inMemory())
        let url = server.url("/icon")
        browser.favorites.add(url: url, title: try #require(url.displayHost), icon: nil)
        browser.selectedTab.load(url)
        try await wait { browser.favorites.items.first?.icon != nil }
        #expect(browser.favorites.items.map(\.title) == ["Page /icon"])
    }

    @Test func unreadableFileIsSetAside() throws {
        let file = store.fileURL
        store.save(Session())
        let damaged = Data("damaged".utf8)
        try damaged.write(to: file)
        #expect(store.load() == nil)
        store.save(Session())
        #expect(store.load() == Session())
        #expect(try Data(contentsOf: file.appendingPathExtension("unreadable")) == damaged)
    }

    @Test func iconIsLoadedKeptAndSavedButNotForPrivateTabs() async throws {
        let server = try await TestServer()
        let browser = Browser(history: .inMemory())
        let tab = browser.selectedTab
        tab.load(server.url("/icon"))
        try await wait { tab.icon != nil }
        let png = try #require(tab.icon?.png)
        let bitmap = try #require(NSBitmapImageRep(data: png))
        let color = try #require(bitmap.colorAt(x: 32, y: 32))
        #expect(color.redComponent > 0.9 && color.greenComponent < 0.2)
        let saved = try #require(tab.snapshot())
        #expect(BrowserTab(restoring: saved).icon != nil)

        // Another site: the icon before must not stay.
        tab.load(try #require(URL(string: "about:blank")))
        try await wait { tab.icon == nil }

        browser.openPrivateTab()
        let privateTab = browser.selectedTab
        privateTab.load(server.url("/icon"))
        try await wait { privateTab.title == "Page /icon" && !privateTab.isLoading }
        try await Task.sleep(for: .milliseconds(300))
        #expect(privateTab.icon == nil)
        #expect(SiteIcon(data: Data("not an image".utf8)) == nil)
    }

    @Test func restorationCanBeTurnedOffAndSurvivesABadFile() throws {
        let saved = SavedTab(url: URL(string: "http://localhost:59999/")!, title: "One", state: nil)
        store.save(Session(tabs: [saved], selectedIndex: 7))
        #expect(Browser(history: .inMemory(), sessionStore: store, restoresTabs: false).selectedTab.isBlank)
        #expect(Browser(history: .inMemory(), sessionStore: store).tabs.map(\.title) == ["One"])
        try Data("damaged".utf8).write(to: store.fileURL)
        #expect(Browser(history: .inMemory(), sessionStore: store).selectedTab.isBlank)
    }

    @Test func closedTabsReopenExceptPrivateOnes() throws {
        let browser = Browser(history: .inMemory())
        let url = try #require(URL(string: "http://localhost:59999/closed"))
        browser.selectedTab.load(url)
        browser.close(browser.selectedTab)
        browser.openPrivateTab()
        browser.selectedTab.load(url)
        browser.close(browser.selectedTab)
        #expect(browser.closedTabs.map(\.url) == [url])

        browser.reopenClosedTab()
        #expect(browser.selectedTab.url == url)
        #expect(browser.closedTabs.isEmpty)

        browser.close(browser.selectedTab)
        browser.clearHistory(since: .distantPast)
        #expect(browser.closedTabs.isEmpty)
    }
}
