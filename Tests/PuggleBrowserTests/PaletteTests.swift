import AppKit
import Testing
@testable import PuggleBrowser

@MainActor
@Suite struct PaletteTests {
    private let history = History.inMemory()
    private let browser: Browser

    init() {
        browser = Browser(history: history)
    }

    private func visit(_ path: String, times: Int = 1) {
        for _ in 0..<times { history.recordVisit(to: URL(string: "http://localhost:59999/\(path)")!, title: path) }
    }

    @Test func restingPaletteListsClosedThenFrequentPages() throws {
        let palette = Palette(browser: browser, isPrivate: false)
        #expect(palette.sections.isEmpty)
        for index in 0..<12 { visit("page\(index)", times: index + 1) }

        let tab = browser.selectedTab
        let url = try #require(URL(string: "http://localhost:59999/page11"))
        tab.load(url)
        tab.fail("test", url: url)
        browser.close(tab)

        let sections = palette.sections
        #expect(sections.map(\.title) == ["Recently Closed", "Often Opened"])
        #expect(sections[0].rows.map(\.site) == [url])
        // The closed page is not repeated.
        #expect(sections[1].rows.map(\.title) == (4...10).reversed().map { "page\($0)" })

        // Reopening it replaces the blank tab.
        #expect(browser.selectedTab.isBlank)
        browser.perform(sections[0].rows[0].action)
        #expect(browser.tabs.count == 1 && browser.selectedTab.url == url)
        #expect(browser.closedTabs.isEmpty)
    }

    @Test func enterAlwaysOpensWhatWasTyped() {
        visit("recipe", times: 5)
        let palette = Palette(browser: browser, isPrivate: false)
        #expect(palette.selection == nil)

        palette.input = "rec"
        #expect(palette.selection?.title == "rec")
        #expect(palette.selection?.detail == "Search with DuckDuckGo")
        palette.moveSelection(by: 1)
        #expect(palette.selection?.title == "recipe")
        palette.moveSelection(by: 5)
        #expect(palette.selection?.title == "recipe")
        palette.moveSelection(by: -9)
        #expect(palette.selection?.title == "rec")

        palette.moveSelection(by: 1)
        palette.input = "example.com"
        #expect(palette.selection?.detail == "Open the page")

        palette.input = " "
        #expect(palette.selection == nil)
        palette.moveSelection(by: 1)
        #expect(palette.selection?.title == "recipe")
        palette.moveSelection(by: -1)
        #expect(palette.selection == nil)
    }

    @Test func privatePaletteStaysEmptyAndFollowsClearing() {
        visit("secret")
        #expect(Palette(browser: browser, isPrivate: true).sections.isEmpty)
        let palette = Palette(browser: browser, isPrivate: false)
        #expect(palette.sections.count == 1)
        browser.clearHistory(since: .distantPast)
        #expect(palette.sections.isEmpty)
    }

    @Test func removingAPageAlsoForgetsItsClosedTab() throws {
        for path in ["secret", "other"] {
            visit(path)
            let url = try #require(URL(string: "http://localhost:59999/\(path)"))
            browser.selectedTab.load(url)
            browser.selectedTab.fail("test", url: url)
            browser.close(browser.selectedTab)
        }
        browser.removeFromHistory(try #require(history.recent.first { $0.title == "secret" }))
        #expect(browser.closedTabs.map { $0.url.path() } == ["/other"])
        #expect(history.recent.map(\.title) == ["other"])
    }

    @Test func iconsLiveAsLongAsTheirHistory() throws {
        let folder = URL.temporaryDirectory.appending(path: "PuggleBrowserTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = folder.appending(path: "History.store")
        let image = NSImage(size: NSSize(width: 8, height: 8), flipped: false) { rect in
            NSColor.red.setFill()
            rect.fill()
            return true
        }
        let icon = try #require(image.tiffRepresentation.flatMap(SiteIcon.init(data:)))
        let page = try #require(URL(string: "https://example.com/a"))

        do {
            let history = try History(storeURL: store)
            history.recordVisit(to: page, title: nil)
            #expect(history.icon(forHost: "example.com") == nil)
            history.recordIcon(icon, for: page)
        }
        let reopened = try History(storeURL: store)
        #expect(reopened.icon(forHost: "example.com") != nil)
        reopened.remove(try #require(reopened.recent.first))
        #expect(reopened.icon(forHost: "example.com") == nil)
        // The erased page may still be open: its icon does not come back.
        reopened.recordIcon(icon, for: page)
        #expect(reopened.icon(forHost: "example.com") == nil)
    }
}
