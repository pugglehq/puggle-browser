import Foundation
import SwiftData
import Testing
import WebKit
@testable import PuggleBrowser

@MainActor
@Suite struct HistoryTests {
    private let page = URL(string: "https://example.com/a")!

    @Test func visitsToTheSamePageAreMerged() throws {
        let history = History.inMemory()
        history.recordVisit(to: page, title: nil)
        history.updateTitle("Example", for: page)
        history.recordVisit(to: page, title: nil)

        let entry = try #require(history.recent.first)
        #expect(history.recent.count == 1)
        #expect(entry.visitCount == 2)
        #expect(entry.title == "Example")
    }

    @Test func onlyWebPagesAreKeptWithoutCredentials() {
        let history = History.inMemory()
        for address in ["about:blank", "file:///etc/hosts", "data:text/html,x"] {
            history.recordVisit(to: URL(string: address)!, title: nil)
        }
        #expect(history.recent.isEmpty)
        history.recordVisit(to: URL(string: "https://me:secret@example.com/a")!, title: nil)
        #expect(history.recent.map(\.address) == ["https://example.com/a"])
    }

    @Test func clearingRespectsThePeriod() {
        let history = History.inMemory()
        let old = URL(string: "https://example.com/old")!
        history.recordVisit(to: old, title: nil, at: .now.addingTimeInterval(-7200))
        history.recordVisit(to: page, title: nil)

        history.clear(since: ClearingPeriod.hour.start(from: .now))
        #expect(history.recent.map(\.address) == [old.absoluteString])
        history.clear(since: ClearingPeriod.all.start(from: .now))
        #expect(history.recent.isEmpty)
    }

    @Test func historySurvivesReopeningAndDropsExpiredPages() throws {
        let folder = URL.temporaryDirectory.appending(path: "PuggleBrowserTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = folder.appending(path: "History.store")

        do {
            let history = try History(storeURL: store)
            history.recordVisit(to: page, title: "Example")
            let expired = URL(string: "https://example.com/expired")!
            history.recordVisit(to: expired, title: nil, at: .now.addingTimeInterval(-400 * 86_400))
            #expect(history.recent.count == 2)
        }
        let reopened = try History(storeURL: store)
        #expect(reopened.recent.map(\.title) == ["Example"])
    }

    /// A page that really loads, then a change of address through `pushState`.
    @Test(.timeLimit(.minutes(1))) func browsingFillsTheHistory() async throws {
        let history = History.inMemory()
        let browser = Browser(history: history)
        browser.selectedTab.webView.loadHTMLString("<title>One</title>", baseURL: page)
        try await wait { history.recent.first?.title == "One" && !browser.selectedTab.webView.isLoading }

        _ = try await browser.selectedTab.webView.evaluateJavaScript(
            "history.pushState({}, '', '/b'); document.title = 'Two'; true"
        )
        try await wait { history.recent.first?.title == "Two" }
        #expect(history.recent.map(\.address) == ["https://example.com/b", "https://example.com/a"])
        #expect(history.recent.map(\.title) == ["Two", "One"])
    }

    @Test func suggestionsAreRanked() {
        let history = History.inMemory()
        func visit(_ address: String, _ title: String, times: Int = 1) {
            for _ in 0..<times { history.recordVisit(to: URL(string: address)!, title: title) }
        }
        visit("https://www.github.com/", "GitHub")
        visit("https://example.com/git", "Learn Git", times: 5)
        visit("https://example.com/cats", "Cats")

        func addresses(_ input: String) -> [String] { history.suggestions(for: input).map(\.shortAddress) }
        #expect(addresses("git") == ["github.com", "example.com/git"])
        #expect(addresses("https://www.gith") == ["github.com"])
        #expect(addresses("git learn") == ["example.com/git"])
        #expect(addresses("https").isEmpty)
        #expect(addresses("  ").isEmpty)
    }

    @Test(.timeLimit(.minutes(1))) func privateTabsLeaveNoTrace() async throws {
        let history = History.inMemory()
        let browser = Browser(history: history)
        browser.openPrivateTab()
        let tab = browser.selectedTab
        #expect(tab.isPrivate && !browser.tabs[0].isPrivate)

        tab.webView.loadHTMLString("<title>Secret</title>", baseURL: page)
        try await wait { tab.title == "Secret" && !tab.webView.isLoading }
        #expect(history.recent.isEmpty)

        // Private tabs share a store, forgotten when the last one closes.
        tab.load(URL(string: "about:blank")!)
        browser.openPrivateTab()
        let second = browser.selectedTab
        #expect(second !== tab && second.dataStore === tab.dataStore)
        let store = tab.dataStore
        browser.close(tab)
        browser.close(second)
        browser.openPrivateTab()
        #expect(browser.selectedTab.dataStore !== store)
    }

    @Test func popupsInheritPrivacy() {
        let parent = BrowserTab(dataStore: .nonPersistent())
        #expect(BrowserTab(configuration: parent.webView.configuration, isBlank: false).isPrivate)
        #expect(!BrowserTab().isPrivate)
    }

    @Test func tabsShareThePersistentStore() {
        let store = BrowserTab().webView.configuration.websiteDataStore
        #expect(store.isPersistent)
        #expect(store === BrowserTab().webView.configuration.websiteDataStore)
    }

    /// In a store in memory: the real cookies are not touched.
    @Test(.timeLimit(.minutes(1))) func siteDataIsListedAndCleared() async throws {
        let store = WKWebsiteDataStore.nonPersistent()
        let cookie = try #require(HTTPCookie(properties: [
            .domain: "example.com", .path: "/", .name: "session", .value: "1",
        ]))
        await store.httpCookieStore.setCookie(cookie)

        let siteData = SiteData(store: store)
        await siteData.refresh()
        #expect(siteData.records.map(\.displayName) == ["example.com"])
        await siteData.clear(since: .distantPast)
        #expect(siteData.records.isEmpty)
        #expect(await store.httpCookieStore.allCookies().isEmpty)
    }
}
