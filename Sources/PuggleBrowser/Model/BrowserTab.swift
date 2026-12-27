import AppKit
import Combine
import Observation
import WebKit

@MainActor
protocol BrowserTabDelegate: AnyObject {
    func tab(_ tab: BrowserTab, didOpen child: BrowserTab, inBackground: Bool)
    func tab(_ tab: BrowserTab, didVisit url: URL, title: String?)
    func tab(_ tab: BrowserTab, didRetitle url: URL, to title: String)
    func tab(_ tab: BrowserTab, didFind icon: SiteIcon, for url: URL)
    func tab(_ tab: BrowserTab, didStart download: WKDownload)
    func tabDidRequestClose(_ tab: BrowserTab)
}

/// A tab: a `WKWebView` and the observable reflection of its state.
@MainActor
@Observable
final class BrowserTab: NSObject, Identifiable {
    struct Failure {
        let message: String
        let url: URL?
        /// True if the previous page is still loaded underneath: going back to it is enough.
        let coversPage: Bool
    }

    nonisolated let id = UUID()

    /// True as long as nothing was asked for: the start page is shown.
    private(set) var isBlank: Bool
    private(set) var failure: Failure?
    private(set) var isLoading = false
    private(set) var progress = 0.0
    var canGoBack: Bool { failure?.coversPage == true || webViewCanGoBack }
    private var webViewCanGoBack = false
    private(set) var canGoForward = false
    private(set) var isSecure = false
    private(set) var icon: SiteIcon?
    private var pageTitle: String?
    private var pageURL: URL?

    /// The size of the page, kept from one page to the next in the tab.
    private(set) var zoom = 1.0

    let search: PageSearch
    @ObservationIgnored let webView: WKWebView
    /// Shows a dialog of the page. Tests can replace it.
    @ObservationIgnored var presentAlert: @MainActor (NSAlert, NSWindow) async -> NSApplication.ModalResponse = {
        await $0.beginSheetModal(for: $1)
    }
    @ObservationIgnored weak var delegate: (any BrowserTabDelegate)?
    @ObservationIgnored private var visitedURL: URL?
    /// A restored tab loads its page only when it is first shown.
    @ObservationIgnored private var pendingRestoration: SavedTab?
    @ObservationIgnored private var iconHost: String?
    @ObservationIgnored private var iconTask: Task<Void, Never>?
    @ObservationIgnored private var observations: Set<AnyCancellable> = []

    /// A private tab keeps nothing: its data lives in memory alone. The windows it
    /// opens inherit its configuration, so they are private too.
    var isPrivate: Bool { !dataStore.isPersistent }
    var dataStore: WKWebsiteDataStore { webView.configuration.websiteDataStore }

    var url: URL? { failure?.url ?? pageURL }

    var title: String {
        if failure == nil, let pageTitle, !pageTitle.isEmpty { return pageTitle }
        return url?.displayHost ?? (isPrivate ? "Private Tab" : "New Tab")
    }

    convenience init(dataStore: WKWebsiteDataStore = SiteData.store) {
        self.init(configuration: .browser(dataStore: dataStore), isBlank: true)
    }

    convenience init(restoring saved: SavedTab) {
        self.init(configuration: .browser(dataStore: SiteData.store), isBlank: false)
        pendingRestoration = saved
        pageURL = saved.url
        pageTitle = saved.title
        icon = saved.icon.flatMap(SiteIcon.init(data:))
        iconHost = saved.url.host()
        // Reopening a tab is not a new visit.
        visitedURL = saved.url
    }

    /// WebKit imposes its own configuration on the windows a page opens.
    init(configuration: WKWebViewConfiguration, isBlank: Bool) {
        self.isBlank = isBlank
        webView = WKWebView(frame: .zero, configuration: configuration)
        search = PageSearch(webView: webView)
        super.init()

        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsMagnification = true
        observeWebView()
    }

    /// Loads the page of a restored tab, if that is not done yet.
    func activate() {
        guard let saved = pendingRestoration else { return }
        pendingRestoration = nil
        if let state = saved.state { webView.interactionState = state }
        // No state, or one this version of WebKit refuses: the page alone.
        if webView.backForwardList.currentItem == nil { load(saved.url) }
    }

    /// What it takes to reopen the tab, or nil if it must not be.
    func snapshot() -> SavedTab? {
        if let pendingRestoration { return pendingRestoration }
        guard !isPrivate, !isBlank, let url, url.isWeb else { return nil }
        let state = failure == nil ? webView.interactionState as? Data : nil
        return SavedTab(url: url, title: title, state: state, icon: icon?.png)
    }

    func load(_ url: URL) {
        isBlank = false
        pendingRestoration = nil
        failure = nil
        if url.isFileURL {
            // The folder, for the images and styles next to the page.
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        } else {
            webView.load(URLRequest(url: url))
        }
    }

    /// True when a page is shown, and so can be searched, zoomed or printed.
    var hasPage: Bool { !isBlank && failure == nil }

    private static let zoomLevels = [0.5, 0.67, 0.75, 0.8, 0.9, 1, 1.1, 1.25, 1.5, 1.75, 2, 2.5, 3]

    func zoomIn() { setZoom(Self.zoomLevels.first { $0 > zoom } ?? zoom) }
    func zoomOut() { setZoom(Self.zoomLevels.last { $0 < zoom } ?? zoom) }
    func resetZoom() { setZoom(1) }

    private func setZoom(_ value: Double) {
        zoom = value
        webView.pageZoom = value
    }

    func printPage() {
        guard let window = webView.window else { return }
        printOperation(with: .shared).runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
    }

    func printOperation(with info: NSPrintInfo) -> NSPrintOperation {
        let operation = webView.printOperation(with: info)
        operation.jobTitle = title
        // Without dimensions, WebKit prints blank pages.
        operation.view?.frame = webView.bounds
        return operation
    }

    func goBack() {
        // The page that failed did not enter WebKit's history.
        let coversPage = failure?.coversPage == true
        failure = nil
        if !coversPage { webView.goBack() }
    }

    func goForward() {
        failure = nil
        webView.goForward()
    }

    func reload() {
        if let url = failure?.url {
            load(url)
        } else {
            failure = nil
            webView.reload()
        }
    }

    func stop() { webView.stopLoading() }
    func focusPage() { webView.window?.makeFirstResponder(webView) }

    /// Cuts loading and media without waiting for the view to be released.
    func tearDown() {
        observations.removeAll()
        iconTask?.cancel()
        delegate = nil
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
        webView.stopLoading()
        webView.closeAllMediaPresentations {}
        webView.pauseAllMediaPlayback {}
    }

    func fail(_ message: String, url: URL?) {
        let url = url ?? pageURL
        let loaded = webView.backForwardList.currentItem?.url
        failure = Failure(message: message, url: url, coversPage: loaded != nil && loaded != url)
    }

    /// Reports a page that was really shown, once as long as the address does not change.
    func reportVisit(title: String?) {
        guard let url = webView.url, url != visitedURL else { return }
        visitedURL = url
        delegate?.tab(self, didVisit: url, title: title)
    }

    /// Forgets the icon when the site changes; on the same site it stays until the next one.
    func resetIcon() {
        iconTask?.cancel()
        guard webView.url?.host() != iconHost else { return }
        icon = nil
        iconHost = webView.url?.host()
    }

    /// A private tab keeps its glasses: no need to ask for the icon.
    func updateIcon() {
        iconTask?.cancel()
        guard !isPrivate else { return }
        iconTask = Task { [weak self, webView] in
            let icon = await SiteIcon.load(from: webView)
            guard let self, let icon, !Task.isCancelled else { return }
            self.icon = icon
            if let url = webView.url, url.host() == iconHost { delegate?.tab(self, didFind: icon, for: url) }
        }
    }

    func clearFailure() { failure = nil }

    private func observeWebView() {
        func observe<Value>(
            _ keyPath: KeyPath<WKWebView, Value>,
            _ update: @escaping (BrowserTab, Value) -> Void
        ) {
            webView.publisher(for: keyPath)
                .sink { [weak self] value in
                    if let self { update(self, value) }
                }
                .store(in: &observations)
        }

        observe(\.title) { tab, title in
            tab.pageTitle = title
            if let title, let url = tab.visitedURL, url == tab.webView.url {
                tab.delegate?.tab(tab, didRetitle: url, to: title)
            }
        }
        observe(\.url) { tab, url in
            tab.pageURL = url
            // Outside of loading, the address changes through `history.pushState` (YouTube, X…).
            if !tab.webView.isLoading { tab.reportVisit(title: nil) }
        }
        observe(\.isLoading) { $0.isLoading = $1 }
        observe(\.estimatedProgress) { $0.progress = $1 }
        observe(\.canGoBack) { $0.webViewCanGoBack = $1 }
        observe(\.canGoForward) { $0.canGoForward = $1 }
        observe(\.hasOnlySecureContent) { $0.isSecure = $1 }
    }
}

extension WKWebViewConfiguration {
    static func browser(dataStore: WKWebsiteDataStore) -> WKWebViewConfiguration {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = dataStore
        // Without this suffix, some sites serve a lesser version.
        configuration.applicationNameForUserAgent = "Version/26.0 Safari/605.1.15"
        // A page opens a tab only in answer to a click or a key.
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        // Off by default in WebKit: without it, video players refuse full screen.
        configuration.preferences.isElementFullscreenEnabled = true
        return configuration
    }
}

extension URL {
    var isWeb: Bool { ["http", "https"].contains(scheme?.lowercased()) }

    /// The host without `www.`, to show.
    var displayHost: String? {
        guard let host = host(), !host.isEmpty else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}
