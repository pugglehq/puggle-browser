import Observation
import WebKit

/// The search in a tab's page.
@MainActor
@Observable
final class PageSearch {
    private(set) var isPresented = false
    /// False if the text is not found. Nil as long as nothing was searched for.
    private(set) var hasMatch: Bool?
    /// Changes at every ⌘F: the field then takes the focus again.
    private(set) var focusRequest = 0
    var query = "" {
        didSet {
            if query != oldValue { find(isNewQuery: true) }
        }
    }

    @ObservationIgnored private let webView: WKWebView
    @ObservationIgnored private var task: Task<Void, Never>?

    init(webView: WKWebView) {
        self.webView = webView
    }

    func present() {
        isPresented = true
        focusRequest += 1
    }

    func dismiss() {
        isPresented = false
        task?.cancel()
        webView.window?.makeFirstResponder(webView)
    }

    func find(backwards: Bool = false) {
        guard !query.isEmpty else { return present() }
        find(isNewQuery: false, backwards: backwards)
    }

    private func find(isNewQuery: Bool, backwards: Bool = false) {
        task?.cancel()
        guard !query.isEmpty else {
            hasMatch = nil
            return
        }
        let query = query
        task = Task {
            // WebKit searches after the selection: when a word is completed, it would
            // always stay one result ahead otherwise.
            if isNewQuery {
                _ = try? await webView.callAsyncJavaScript(
                    "const s = getSelection(); if (s.rangeCount) s.collapseToStart();",
                    arguments: [:], in: nil, contentWorld: .defaultClient
                )
            }
            guard !Task.isCancelled else { return }
            let configuration = WKFindConfiguration()
            configuration.backwards = backwards
            let result = try? await webView.find(query, configuration: configuration)
            if !Task.isCancelled { hasMatch = result?.matchFound ?? false }
        }
    }
}
