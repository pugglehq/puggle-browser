import AppKit
import SwiftUI
import Testing
@testable import PuggleBrowser

/// Builds the real window, invisible, to check the address field and the layouts.
@MainActor
@Suite(.serialized) struct WindowTests {
    private let history = History.inMemory()
    private let browser: Browser
    private let window: NSWindow
    private let defaults: UserDefaults

    init() throws {
        browser = Browser(history: history)
        // Settings of the test's own: the user's are neither read nor changed.
        // One name, reset each time: every name leaves a file in Preferences.
        let suite = "PuggleBrowserTests"
        defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        let root = BrowserView().environment(browser).defaultAppStorage(defaults)
        let controller = NSHostingController(rootView: root)
        window = NSWindow(contentViewController: controller)
        window.isReleasedWhenClosed = false
        window.styleMask.insert(.fullSizeContentView)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.setContentSize(NSSize(width: 1000, height: 700))
        window.alphaValue = 0
        window.orderBack(nil)
    }

    @Test func startPageTakesFocus() async throws {
        defer { window.close() }
        try await wait { field?.currentEditor() != nil }
    }

    /// macOS puts the window's buttons back at every change of title or size.
    @Test func windowButtonsStayOnTheTopRow() async throws {
        defer { window.close() }
        func centers() -> [CGPoint] {
            [NSWindow.ButtonType.closeButton, .zoomButton].compactMap(window.standardWindowButton).map {
                let frame = $0.convert($0.bounds, to: nil)
                return CGPoint(x: frame.midX, y: window.frame.height - frame.midY)
            }
        }
        let expected = [CGPoint(x: 26, y: 26), CGPoint(x: 72, y: 26)]
        try await wait { centers() == expected }
        for change in [{ window.title = "Other" }, { window.setContentSize(NSSize(width: 900, height: 600)) }] {
            change()
            window.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(200))
            #expect(centers() == expected, "\(centers())")
        }
    }

    @Test func toolbarFieldEditsTheFullAddress() async throws {
        defer { window.close() }
        // A closed port: the page fails at once, without network access.
        let address = "http://localhost:59999/chemin"
        browser.selectedTab.load(try #require(URL(string: address)))
        try await wait { browser.selectedTab.failure != nil && field?.stringValue == "localhost" }

        browser.focusAddressField()
        try await wait { field?.currentEditor() != nil }
        let editor = try #require(field?.currentEditor() as? NSTextView)
        #expect(editor.string == address)
        #expect(editor.selectedRange().length == address.count)

        editor.insertText("localhost:59999/other", replacementRange: editor.selectedRange())
        editor.doCommand(by: #selector(NSResponder.insertNewline))
        try await wait { browser.selectedTab.url?.path() == "/other" }
    }

    /// In every layout there is one field, ⌘L reaches it, and the page stays on screen.
    @Test func everyLayoutKeepsOneFieldAndThePage() async throws {
        defer {
            window.close()
            defaults.removeObject(forKey: "tabPosition")
            defaults.removeObject(forKey: "addressPosition")
        }
        let tab = browser.selectedTab
        try await wait { fields.count == 1 }
        tab.load(try #require(URL(string: "about:blank")))

        let layouts: [(Position, Position)] = [
            (.sidebar, .sidebar), (.top, .top), (.sidebar, .top), (.top, .sidebar), (.sidebar, .sidebar),
        ]
        for (tabs, address) in layouts {
            defaults.set(tabs.rawValue, forKey: "tabPosition")
            defaults.set(address.rawValue, forKey: "addressPosition")
            try await Task.sleep(for: .milliseconds(400))
            try await wait { fields.count == 1 && tab.webView.window === window }

            browser.focusAddressField()
            try await wait { field?.currentEditor() != nil }
            tab.focusPage()
            try await wait { field?.currentEditor() == nil }

            let inSidebar = tabs == .sidebar && address == .sidebar
            #expect(isFieldInSidebar == inSidebar, "\(tabs) \(address)")
        }
    }

    /// On a blank tab, the field in the middle takes the focus; the one in the sidebar
    /// can still be used, and gives it back once the page is open.
    @Test func sidebarFieldReleasesFocusAfterTheFirstPage() async throws {
        defer { window.close() }
        defaults.set("sidebar", forKey: "addressPosition")
        try await wait { fields.count == 2 }
        browser.focusAddressField()
        try await wait { fields.contains { !isInSidebar($0) && $0.currentEditor() != nil } }

        let sidebarField = try #require(fields.first(where: isInSidebar))
        sidebarField.focus()
        let editor = try #require(sidebarField.currentEditor() as? NSTextView)
        editor.insertText("localhost:59999", replacementRange: editor.selectedRange())
        editor.doCommand(by: #selector(NSResponder.insertNewline))
        try await wait {
            browser.selectedTab.failure != nil && fields.count == 1 && field?.stringValue == "localhost"
        }
        #expect(isFieldInSidebar)
        #expect(field?.currentEditor() == nil)
    }

    /// On a blank tab, everything happens in the page: arrows, Return, Escape.
    @Test func paletteIsDrivenWithTheKeyboard() async throws {
        defer { window.close() }
        history.recordVisit(to: URL(string: "http://localhost:59999/recipe")!, title: "Jalapeño poppers")
        try await wait { field?.currentEditor() != nil }
        let editor = try #require(field?.currentEditor() as? NSTextView)

        // Nothing is chosen at first: Return must not open anything.
        editor.doCommand(by: #selector(NSResponder.insertNewline))
        #expect(browser.selectedTab.isBlank)

        editor.insertText("jalapen", replacementRange: editor.selectedRange())
        #expect(window.childWindows?.isEmpty ?? true)
        editor.doCommand(by: #selector(NSResponder.cancelOperation))
        #expect(editor.string.isEmpty && field?.currentEditor() != nil)

        editor.insertText("jalapen", replacementRange: editor.selectedRange())
        editor.doCommand(by: #selector(NSResponder.moveDown))
        editor.doCommand(by: #selector(NSResponder.insertNewline))
        try await wait { browser.selectedTab.url?.path() == "/recipe" }
    }

    @Test func suggestionsAreChosenWithTheKeyboard() async throws {
        defer { window.close() }
        history.recordVisit(to: URL(string: "http://localhost:59999/recipe")!, title: "Jalapeño poppers")
        browser.selectedTab.load(try #require(URL(string: "http://localhost:59999/")))
        try await wait { browser.selectedTab.failure != nil && field?.stringValue == "localhost" }
        browser.focusAddressField()
        try await wait { field?.currentEditor() != nil }
        let editor = try #require(field?.currentEditor() as? NSTextView)

        editor.insertText("jalapen", replacementRange: editor.selectedRange())
        #expect(window.childWindows?.count == 1)
        editor.doCommand(by: #selector(NSResponder.cancelOperation))
        #expect(window.childWindows?.isEmpty ?? true)
        #expect(field?.currentEditor() != nil)

        editor.insertText("o", replacementRange: editor.selectedRange())
        editor.doCommand(by: #selector(NSResponder.moveDown))
        editor.doCommand(by: #selector(NSResponder.insertNewline))
        #expect(window.childWindows?.isEmpty ?? true)
        try await wait { browser.selectedTab.url?.path() == "/recipe" }
    }

    @Test(arguments: [false, true]) func newTabTakesFocusFromAPage(isPrivate: Bool) async throws {
        defer { window.close() }
        let page = browser.selectedTab
        page.load(try #require(URL(string: "about:blank")))
        try await wait { page.webView.window === window && window.firstResponder === page.webView }

        if isPrivate { browser.openPrivateTab() } else { browser.openTab() }
        try await wait { fields.count == 1 && field?.currentEditor() != nil }
        // Nothing must take it back afterwards.
        try await Task.sleep(for: .milliseconds(600))
        #expect(field?.currentEditor() != nil)
    }

    /// In the app, SwiftUI asks for the focus before it puts the field in the window.
    @Test func earlyFocusRequestIsHonoured() async throws {
        defer { window.close() }
        let early = SelectAllTextField()
        early.focus()
        #expect(early.currentEditor() == nil)
        window.contentView?.addSubview(early)
        try await wait { early.currentEditor() != nil }
    }

    @Test func clickingInTheStripSelectsAndOpensTabs() async throws {
        defer { window.close() }
        defaults.set("top", forKey: "tabPosition")
        let first = browser.selectedTab
        first.load(try #require(URL(string: "about:blank")))
        browser.openTab()
        let second = browser.selectedTab
        second.load(try #require(URL(string: "about:blank")))
        try await wait { second.webView.window === window }
        try await Task.sleep(for: .milliseconds(500))

        let y = window.frame.height - Chrome.margin - Chrome.rowHeight / 2
        click(CGPoint(x: 120, y: y))
        try await wait { browser.selectedTab === first }
        click(CGPoint(x: 400, y: y))
        try await wait { browser.selectedTab === second }
        click(CGPoint(x: window.frame.width - Chrome.margin - 14, y: y))
        try await wait { browser.tabs.count == 3 && browser.selectedTab.isBlank }
    }

    /// The hidden sidebar: the left edge brings it back, with the tabs and the address.
    @Test func collapsedSidebarComesBackAtTheEdge() async throws {
        defer { window.close() }
        let first = browser.selectedTab
        first.load(try #require(URL(string: "about:blank")))
        browser.openTab()
        let second = browser.selectedTab
        second.load(try #require(URL(string: "about:blank")))
        try await wait { second.webView.window === window && fields.count == 1 }
        // The button follows the window's buttons.
        click(CGPoint(
            x: Chrome.margin + Chrome.windowButtonsWidth + 14,
            y: window.frame.height - Chrome.margin - Chrome.rowHeight / 2
        ))
        try await wait { defaults.bool(forKey: "sidebarHidden") }
        try await Task.sleep(for: .milliseconds(500))
        #expect(fields.count == 1)

        try await move(to: CGPoint(x: 3, y: 300))
        try await wait { fields.count == 2 }
        try await Task.sleep(for: .milliseconds(400))
        let peekField = try #require(fields.first(where: isInSidebar))
        // The first tab, under the field and the title "Tabs".
        let fieldY = peekField.convert(CGPoint(x: 0, y: peekField.bounds.midY), to: nil).y
        click(CGPoint(x: 100, y: fieldY - 16 - 10 - 28 - 2 - 16))
        try await wait { browser.selectedTab === first }

        // While typing, it stays even if the pointer moves away.
        // Changing tabs replaces the field.
        try await Task.sleep(for: .milliseconds(400))
        let editedField = try #require(fields.first(where: isInSidebar))
        editedField.focus()
        try await Task.sleep(for: .milliseconds(200))
        try await move(to: CGPoint(x: 700, y: 300))
        try await Task.sleep(for: .milliseconds(700))
        #expect(fields.count == 2)
        first.focusPage()
        try await wait { fields.count == 1 }
    }

    /// The pointer is not really moved: the tracking area gets the event macOS
    /// would send it, depending on whether it has the point or not.
    private func move(to point: CGPoint) async throws {
        func search(_ view: NSView) -> HoverArea.TrackingView? {
            (view as? HoverArea.TrackingView) ?? view.subviews.lazy.compactMap(search).first
        }
        try await wait { window.contentView.flatMap(search) != nil }
        let area = try #require(window.contentView.flatMap(search))
        let event = try #require(NSEvent.enterExitEvent(
            with: .mouseEntered, location: point, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, trackingNumber: 0, userData: nil
        ))
        if area.convert(area.bounds, to: nil).contains(point) {
            area.mouseEntered(with: event)
        } else {
            area.mouseExited(with: event)
        }
    }

    private func click(_ point: CGPoint) {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ).map(window.sendEvent)
        }
    }

    private var isFieldInSidebar: Bool {
        field.map(isInSidebar) ?? false
    }

    private func isInSidebar(_ field: SelectAllTextField) -> Bool {
        field.convert(CGPoint.zero, to: nil).x < 100
    }

    private var field: SelectAllTextField? {
        fields.first
    }

    private var fields: [SelectAllTextField] {
        func search(_ view: NSView) -> [SelectAllTextField] {
            (view as? SelectAllTextField).map { [$0] } ?? view.subviews.flatMap(search)
        }
        return window.contentView?.superview.map(search) ?? []
    }
}
