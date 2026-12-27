import SwiftUI
import WebKit

/// Shows a tab's `WKWebView`, which outlives a change of tab.
struct WebView: NSViewRepresentable {
    let webView: WKWebView

    func makeNSView(context: Context) -> WKWebView {
        // The page on screen gets the keyboard, once it is in the window.
        Task { webView.window?.makeFirstResponder(webView) }
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {}
}
