import Foundation
import Testing
@testable import PuggleBrowser

@MainActor
@Suite struct BrowserTests {
    /// A browser with `count` tabs, the last one selected. No network access.
    private func makeBrowser(tabs count: Int) -> Browser {
        let browser = Browser(history: .inMemory())
        browser.selectedTab.load(URL(string: "about:blank")!)
        for _ in 1..<count {
            browser.openTab()
            browser.selectedTab.load(URL(string: "about:blank")!)
        }
        return browser
    }

    @Test func openingReusesTheBlankTab() {
        let browser = Browser(history: .inMemory())
        browser.openTab()
        #expect(browser.tabs.count == 1)
    }

    @Test func closingTheLastTabLeavesABlankOne() {
        let browser = makeBrowser(tabs: 1)
        browser.close(browser.selectedTab)
        #expect(browser.tabs.count == 1)
        #expect(browser.selectedTab === browser.tabs[0])
        #expect(browser.selectedTab.isBlank)
    }

    @Test func closingTheSelectedTabSelectsItsNeighbour() {
        let browser = makeBrowser(tabs: 3)
        let tabs = browser.tabs
        browser.select(id: tabs[1].id)
        browser.close(tabs[1])
        #expect(browser.selectedTab === tabs[2])
        browser.close(tabs[2])
        #expect(browser.selectedTab === tabs[0])
    }

    @Test func closingAnotherTabKeepsTheSelection() {
        let browser = makeBrowser(tabs: 3)
        let selected = browser.selectedTab
        browser.close(browser.tabs[0])
        #expect(browser.selectedTab === selected)
    }

    @Test func adjacentSelectionWraps() {
        let browser = makeBrowser(tabs: 3)
        browser.selectTab(offsetBy: 1)
        #expect(browser.selectedTab === browser.tabs[0])
        browser.selectTab(offsetBy: -1)
        #expect(browser.selectedTab === browser.tabs[2])
    }

    @Test func favoritesOpenReturnAndPersist() throws {
        let file = URL.temporaryDirectory.appending(path: "PuggleBrowserTests-\(UUID().uuidString)/Favorites.plist")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let browser = Browser(history: .inMemory(), favorites: Favorites(fileURL: file))
        let url = try #require(URL(string: "http://localhost:59999/one"))
        let other = try #require(URL(string: "http://localhost:59999/two"))
        let first = browser.selectedTab
        #expect(!browser.canBeFavorite(first))
        first.load(url)
        first.fail("test", url: url)
        browser.toggleFavorite(first)
        let favorite = try #require(browser.favorites.items.first)

        // Even after going elsewhere, the favorite leads back to its tab.
        browser.open(favorite)
        first.fail("test", url: other)
        browser.openTab()
        browser.open(favorite)
        #expect(browser.selectedTab === first)
        browser.close(first)
        browser.open(favorite)
        #expect(browser.selectedTab !== first && !browser.selectedTab.isBlank)

        // A tab dropped on a tile becomes a favorite, then changes place.
        let tab = browser.selectedTab
        tab.fail("test", url: other)
        #expect(browser.dropOnFavorite(id: tab.id, target: favorite.id))
        let added = try #require(browser.favorites.items.last)
        #expect(browser.dropOnFavorite(id: added.id, target: favorite.id))
        #expect(browser.favorites.items.map(\.url) == [other, url])
        #expect(Favorites(fileURL: file).items == browser.favorites.items)

        // Never from a private tab, nor into one.
        browser.openPrivateTab()
        browser.open(favorite)
        #expect(!browser.selectedTab.isPrivate)
        browser.toggleFavorite(tab)
        #expect(browser.favorites.items.map(\.url) == [url])
    }

    @Test func droppingATabTakesTheTargetPlace() {
        let browser = makeBrowser(tabs: 3)
        let tabs = browser.tabs
        #expect(browser.moveTab(id: tabs[0].id, to: tabs[2]))
        #expect(browser.tabs.map(\.id) == [tabs[1].id, tabs[2].id, tabs[0].id])
        #expect(browser.moveTab(id: tabs[0].id, to: tabs[1]))
        #expect(browser.tabs.map(\.id) == tabs.map(\.id))
        #expect(!browser.moveTab(id: UUID(), to: tabs[0]))
    }

    @Test(.timeLimit(.minutes(1))) func pagesCanGoFullscreen() async throws {
        let tab = BrowserTab()
        tab.webView.loadHTMLString("<video></video>", baseURL: nil)
        for _ in 0..<250 where tab.webView.isLoading {
            try await Task.sleep(for: .milliseconds(20))
        }
        try #require(!tab.webView.isLoading)
        let isEnabled = try await tab.webView.evaluateJavaScript(
            "document.fullscreenEnabled ?? document.webkitFullscreenEnabled"
        )
        #expect(isEnabled as? Bool == true)
    }

    @Test(.timeLimit(.minutes(1))) func pagesOpenTabsOnlyWhenAsked() async throws {
        let browser = makeBrowser(tabs: 1)
        let webView = browser.selectedTab.webView
        webView.loadHTMLString(
            "<script>window.result = window.open('about:blank') ? 'opened' : 'blocked'</script>",
            baseURL: URL(string: "https://example.com")
        )
        var result: String?
        for _ in 0..<250 where result == nil {
            try await Task.sleep(for: .milliseconds(20))
            result = try? await webView.evaluateJavaScript("window.result") as? String
        }
        #expect(result == "blocked")
        #expect(browser.tabs.count == 1)
    }

    @Test func linkedTabOpensNextToItsParent() {
        let browser = makeBrowser(tabs: 2)
        let parent = browser.tabs[0]
        browser.select(id: parent.id)
        let child = BrowserTab()
        browser.tab(parent, didOpen: child, inBackground: true)
        #expect(browser.tabs[1] === child)
        #expect(browser.selectedTab === parent)
    }
}
