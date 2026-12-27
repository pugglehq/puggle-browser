import AppKit
import WebKit

extension BrowserTab: WKNavigationDelegate {
    /// Schemes handed over to macOS. The others stay in WebKit: a page must not be
    /// able to start just any application.
    private static let systemSchemes: Set<String> = ["mailto", "tel"]

    func webView(
        _ webView: WKWebView,
        decidePolicyFor action: WKNavigationAction
    ) async -> WKNavigationActionPolicy {
        if action.shouldPerformDownload { return .download }
        guard action.navigationType == .linkActivated, let url = action.request.url else {
            return .allow
        }
        if let scheme = url.scheme?.lowercased(), Self.systemSchemes.contains(scheme) {
            NSWorkspace.shared.open(url)
            return .cancel
        }
        if action.modifierFlags.contains(.option) { return .download }
        if action.modifierFlags.contains(.command) {
            let child = BrowserTab(dataStore: dataStore)
            child.load(url)
            delegate?.tab(self, didOpen: child, inBackground: true)
            return .cancel
        }
        return .allow
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor response: WKNavigationResponse
    ) async -> WKNavigationResponsePolicy {
        let disposition = (response.response as? HTTPURLResponse)?
            .value(forHTTPHeaderField: "Content-Disposition")
        let isAttachment = disposition?.lowercased().hasPrefix("attachment") == true
        return response.canShowMIMEType && !isAttachment ? .allow : .download
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        start(download)
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        start(download)
    }

    private func start(_ download: WKDownload) {
        delegate?.tab(self, didStart: download)
        // A tab opened only for this file would stay empty.
        if webView.backForwardList.currentItem == nil { delegate?.tabDidRequestClose(self) }
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        clearFailure()
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        // The title is still the previous page's.
        reportVisit(title: nil)
        resetIcon()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        updateIcon()
    }

    func webView(
        _ webView: WKWebView,
        didFailProvisionalNavigation navigation: WKNavigation!,
        withError error: any Error
    ) {
        report(error)
    }

    func webView(
        _ webView: WKWebView,
        didFail navigation: WKNavigation!,
        withError error: any Error
    ) {
        report(error)
    }

    /// Credentials the server itself asks for (router, intranet…). Everything else, certificates
    /// included, follows the rules of macOS.
    func webView(
        _ webView: WKWebView,
        respondTo challenge: URLAuthenticationChallenge
    ) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        let space = challenge.protectionSpace
        let methods = [
            NSURLAuthenticationMethodDefault, NSURLAuthenticationMethodHTTPBasic,
            NSURLAuthenticationMethodHTTPDigest, NSURLAuthenticationMethodNTLM,
        ]
        guard methods.contains(space.authenticationMethod) else { return (.performDefaultHandling, nil) }

        var lines = ["This site asks for a user name and a password."]
        if challenge.previousFailureCount > 0 { lines = ["The user name or the password was refused."] }
        if !space.receivesCredentialSecurely {
            lines.append("The connection is not secure: the password could be intercepted.")
        }
        let user = NSTextField(string: challenge.proposedCredential?.user ?? "")
        user.placeholderString = "User Name"
        let password = NSSecureTextField(string: "")
        password.placeholderString = "Password"
        guard await ask(lines.joined(separator: "\n"), title: space.host, fields: [user, password]) else {
            return (.cancelAuthenticationChallenge, nil)
        }
        let credential = URLCredential(
            user: user.stringValue, password: password.stringValue, persistence: .forSession
        )
        return (.useCredential, credential)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        fail("The page stopped unexpectedly.", url: webView.url)
    }

    private func report(_ error: any Error) {
        let error = error as NSError
        // Stopped on purpose, or a navigation our own rules refused (WebKit 102).
        let isCancelled = error.domain == NSURLErrorDomain && error.code == NSURLErrorCancelled
        let isInterrupted = error.domain == "WebKitErrorDomain" && error.code == 102
        guard !isCancelled, !isInterrupted else { return }
        fail(error.localizedDescription, url: error.userInfo[NSURLErrorFailingURLErrorKey] as? URL)
    }
}

extension BrowserTab: WKUIDelegate {
    /// `target="_blank"` and `window.open`: the page keeps its link to the tab it made.
    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for action: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        let child = BrowserTab(configuration: configuration, isBlank: false)
        delegate?.tab(self, didOpen: child, inBackground: false)
        return child.webView
    }

    func webViewDidClose(_ webView: WKWebView) {
        delegate?.tabDidRequestClose(self)
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptAlertPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo
    ) async {
        await ask(message, title: frame.securityOrigin.host, canCancel: false)
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptConfirmPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo
    ) async -> Bool {
        await ask(message, title: frame.securityOrigin.host)
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptTextInputPanelWithPrompt prompt: String,
        defaultText: String?,
        initiatedByFrame frame: WKFrameInfo
    ) async -> String? {
        let field = NSTextField(string: defaultText ?? "")
        return await ask(prompt, title: frame.securityOrigin.host, fields: [field]) ? field.stringValue : nil
    }

    func webView(
        _ webView: WKWebView,
        runOpenPanelWith parameters: WKOpenPanelParameters,
        initiatedByFrame frame: WKFrameInfo
    ) async -> [URL]? {
        guard let window = webView.window else { return nil }
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.canChooseDirectories = parameters.allowsDirectories
        return await panel.beginSheetModal(for: window) == .OK ? panel.urls : nil
    }

    /// True if the person accepts. The title names the site: a page cannot pass itself off
    /// as the application. A tab in the background has no window: its dialog is ignored.
    @discardableResult
    private func ask(
        _ message: String, title: String, fields: [NSTextField] = [], canCancel: Bool = true
    ) async -> Bool {
        guard let window = webView.window else { return false }
        let alert = NSAlert()
        alert.messageText = title.isEmpty ? "Puggle Browser" : title
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        if canCancel { alert.addButton(withTitle: "Cancel") }
        if !fields.isEmpty {
            let stack = NSStackView(views: fields)
            stack.orientation = .vertical
            stack.spacing = 8
            for field in fields { field.widthAnchor.constraint(equalToConstant: 230).isActive = true }
            stack.setFrameSize(stack.fittingSize)
            alert.accessoryView = stack
            alert.window.initialFirstResponder = fields.first
        }
        return await presentAlert(alert, window) == .alertFirstButtonReturn
    }
}
