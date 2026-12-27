import AppKit

/// What must happen when the app quits.
final class AppDelegate: NSObject, NSApplicationDelegate {
    var browser: Browser?

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let browser, browser.downloads.hasActiveItems else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "Quit and stop the downloads?"
        alert.informativeText = "The files still downloading will be lost."
        alert.addButton(withTitle: "Keep Downloading")
        alert.addButton(withTitle: "Quit")
        guard alert.runModal() == .alertSecondButtonReturn else { return .terminateCancel }
        browser.downloads.items.forEach { $0.cancel() }
        return .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) {
        browser?.saveSession()
    }
}
