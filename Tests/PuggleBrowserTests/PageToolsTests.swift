import AppKit
import PDFKit
import Testing
import WebKit
@testable import PuggleBrowser

/// Search, zoom, printing and dialogs, on real pages in an invisible window.
@MainActor
@Suite(.serialized, .timeLimit(.minutes(1))) struct PageToolsTests {
    private let browser = Browser(history: .inMemory())
    private let window: NSWindow
    private var tab: BrowserTab { browser.selectedTab }

    init() {
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: [.titled],
            backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.contentView = browser.selectedTab.webView
        window.orderBack(nil)
    }

    @Test func searchFollowsTypingAndMovesBothWays() async throws {
        defer { window.close() }
        try await show("<p>cat</p><p>catnip</p><p>black cat</p>")
        let search = tab.search
        search.present()

        // Completing "cat" into "catnip" must not skip a result.
        for (query, paragraph) in [("ca", 0), ("cat", 0), ("catnip", 1), ("cat", 1)] {
            search.query = query
            try await expectSelection(in: paragraph, "\(query)")
            #expect(search.hasMatch == true)
        }
        search.find()
        try await expectSelection(in: 2)
        search.find(backwards: true)
        try await expectSelection(in: 1)

        search.query = "giraffe"
        try await wait { search.hasMatch == false }
        search.query = ""
        #expect(search.hasMatch == nil)
        search.dismiss()
        #expect(!search.isPresented)
    }

    @Test func zoomStepsStayInRange() async throws {
        defer { window.close() }
        tab.zoomIn()
        #expect(tab.webView.pageZoom == 1.1)
        for _ in 0..<30 { tab.zoomIn() }
        #expect(tab.zoom == 3)
        for _ in 0..<30 { tab.zoomOut() }
        #expect(tab.webView.pageZoom == 0.5)
        tab.resetZoom()
        #expect(tab.zoom == 1 && tab.webView.pageZoom == 1)
    }

    @Test func printingProducesThePage() async throws {
        defer { window.close() }
        try await show("<p>Text to print</p>")
        let file = URL.temporaryDirectory.appending(path: "PuggleBrowserTests-\(UUID().uuidString).pdf")
        defer { try? FileManager.default.removeItem(at: file) }
        let info = NSPrintInfo(dictionary: [.jobSavingURL: file])
        info.jobDisposition = .save
        let operation = tab.printOperation(with: info)
        operation.showsPrintPanel = false
        operation.showsProgressPanel = false
        operation.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
        try await wait { PDFDocument(url: file)?.string?.contains("Text to print") == true }
    }

    @Test func protectedPageAsksForCredentials() async throws {
        defer { window.close() }
        let server = try await TestServer()
        var titles: [String] = []
        var texts: [String] = []
        tab.presentAlert = { alert, _ in
            titles.append(alert.messageText)
            texts.append(alert.informativeText)
            let fields = alert.accessoryView?.subviews.compactMap { $0 as? NSTextField } ?? []
            fields.first?.stringValue = "ana"
            fields.last?.stringValue = texts.count == 1 ? "wrong" : "secret"
            return .alertFirstButtonReturn
        }
        tab.load(server.url("/protected"))
        try await wait { tab.title == "Page /protected" }
        #expect(titles == ["127.0.0.1", "127.0.0.1"])
        #expect(texts.last?.contains("refused") == true)
    }

    @Test func promptReturnsTheAnswerOrNothing() async throws {
        defer { window.close() }
        try await show("<p>x</p>")
        tab.presentAlert = { alert, _ in
            let field = alert.accessoryView?.subviews.first as? NSTextField
            #expect(field?.stringValue == "Ana")
            field?.stringValue = "Zoë"
            return .alertFirstButtonReturn
        }
        #expect(try await tab.webView.evaluateJavaScript("prompt('Name?', 'Ana')") as? String == "Zoë")
        tab.presentAlert = { _, _ in .alertSecondButtonReturn }
        #expect(try await tab.webView.evaluateJavaScript("prompt('Name?') === null") as? Bool == true)
    }

    /// An HTML file from the Finder opens, but is neither restored nor put in the history.
    @Test func localFileOpens() async throws {
        defer { window.close() }
        let file = URL.temporaryDirectory.appending(path: "PuggleBrowserTests-\(UUID().uuidString).html")
        defer { try? FileManager.default.removeItem(at: file) }
        try Data("<title>Local</title>".utf8).write(to: file)
        browser.open(file)
        try await wait { tab.title == "Local" }
        #expect(tab.snapshot() == nil)
        #expect(Address.url(for: file.absoluteString, searchEngine: .google) == file)
    }

    private func show(_ html: String) async throws {
        let server = try await TestServer()
        tab.load(server.url("/page"))
        try await wait { tab.title == "Page /page" && !tab.isLoading }
        _ = try await tab.webView.callAsyncJavaScript(
            "document.body.innerHTML = html", arguments: ["html": html], in: nil, contentWorld: .page
        )
    }

    private func expectSelection(in paragraph: Int, _ comment: Comment? = nil) async throws {
        let script = """
            const s = getSelection();
            return s.isCollapsed ? -1
                : [...document.querySelectorAll("p")].findIndex(p => p.contains(s.anchorNode));
            """
        var found: Int?
        for _ in 0..<100 where found != paragraph {
            try await Task.sleep(for: .milliseconds(20))
            found = try await tab.webView.callAsyncJavaScript(
                script, arguments: [:], in: nil, contentWorld: .page
            ) as? Int
        }
        #expect(found == paragraph, comment)
    }
}
