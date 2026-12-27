import Foundation
import Testing
@testable import PuggleBrowser

@MainActor
@Suite(.timeLimit(.minutes(1))) final class DownloadsTests {
    private let folder = URL.temporaryDirectory.appending(path: "PuggleBrowserTests-\(UUID().uuidString)")
    private let downloads: Downloads
    private let browser: Browser

    init() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        downloads = Downloads(directory: folder)
        browser = Browser(history: .inMemory(), downloads: downloads)
    }

    deinit { try? FileManager.default.removeItem(at: folder) }

    /// A `_blank` link to a file: downloaded, without leaving an empty tab.
    @Test func attachmentIsSavedAndQuarantined() async throws {
        let server = try await TestServer()
        let page = browser.selectedTab
        page.load(server.url("/page"))
        try await wait { page.title == "Page /page" && !page.isLoading }

        for expected in ["note.txt", "note 2.txt"] {
            _ = try await page.webView.evaluateJavaScript("document.querySelector('a').click(); true")
            try await wait { self.downloads.items.first?.name == expected && !self.downloads.hasActiveItems }
            let item = try #require(downloads.items.first)
            #expect(item.state == .finished)
            let file = try #require(item.destination)
            #expect(try String(contentsOf: file, encoding: .utf8) == "content")
            let quarantine = try file.resourceValues(forKeys: [.quarantinePropertiesKey]).quarantineProperties
            #expect(quarantine?["LSQuarantineAgentName"] as? String == "Puggle Browser")
        }
        #expect(browser.tabs.count == 1 && browser.selectedTab === page)
    }

    @Test func cancellingRemovesThePartialFileAndRetryRestarts() async throws {
        let server = try await TestServer()
        browser.selectedTab.load(server.url("/slow"))
        try await wait { self.downloads.items.first?.destination != nil }
        let item = try #require(downloads.items.first)
        item.cancel()
        #expect(item.state == .cancelled)
        try await wait { self.files.isEmpty }

        item.retry()
        try await wait { item.isActive && item.destination != nil }
        item.cancel()
        try await wait { self.files.isEmpty }
        downloads.clearInactive()
        #expect(downloads.items.isEmpty)
    }

    @Test(arguments: [
        ("../../secret.txt", "secret.txt"), (".zshrc", "zshrc"), ("..", "Download"),
        ("", "Download"), ("photo.tar.gz", "photo.tar.gz"),
    ])
    func namesStayInsideTheFolder(suggested: String, expected: String) {
        #expect(downloads.availableURL(for: suggested).path == folder.appending(path: expected).path)
    }

    private var files: [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
    }
}
