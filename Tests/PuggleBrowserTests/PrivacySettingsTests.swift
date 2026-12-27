import AppKit
import SwiftUI
import Testing
import WebKit
@testable import PuggleBrowser

@MainActor
@Suite struct PrivacySettingsTests {
    /// Clicks "Clear…", confirms, and checks that everything is gone.
    @Test(.timeLimit(.minutes(1))) func clearingAsksThenErasesEverything() async throws {
        let history = History.inMemory()
        history.recordVisit(to: URL(string: "https://example.com/")!, title: nil)
        let store = WKWebsiteDataStore.nonPersistent()
        await store.httpCookieStore.setCookie(try #require(HTTPCookie(properties: [
            .domain: "example.com", .path: "/", .name: "session", .value: "1",
        ])))

        let view = PrivacySettings(siteData: SiteData(store: store)).environment(Browser(history: history))
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.isReleasedWhenClosed = false
        window.setContentSize(NSSize(width: 480, height: 440))
        window.alphaValue = 0
        window.orderBack(nil)
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(300))

        // The button is in the left column, under the labels.
        for y in stride(from: 430.0, to: 150, by: -10) where window.attachedSheet == nil {
            click(CGPoint(x: 68, y: y), in: window)
            try await Task.sleep(for: .milliseconds(60))
        }
        let sheet = try #require(window.attachedSheet)
        #expect(history.recent.count == 1)

        let confirm = try #require(button("Clear", in: sheet.contentView))
        confirm.performClick(nil)
        for _ in 0..<150 {
            if history.recent.isEmpty, await store.httpCookieStore.allCookies().isEmpty { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(history.recent.isEmpty)
        #expect(await store.httpCookieStore.allCookies().isEmpty)
    }

    private func button(_ title: String, in view: NSView?) -> NSButton? {
        guard let view else { return nil }
        if let button = view as? NSButton, button.title == title { return button }
        return view.subviews.lazy.compactMap { self.button(title, in: $0) }.first
    }

    private func click(_ point: CGPoint, in window: NSWindow) {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ).map(window.sendEvent)
        }
    }
}
