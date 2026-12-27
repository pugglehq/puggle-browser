import SwiftUI

/// Offers Puggle Browser as the default browser. macOS itself asks for confirmation.
struct DefaultBrowserSettings: View {
    @State private var isDefault = false
    @State private var failure: String?

    var body: some View {
        Section {
            LabeledContent("Default Browser") {
                if isDefault {
                    Label { Text("Puggle Browser") } icon: { Icon(.check) }
                } else {
                    Button("Choose Puggle Browser…") { Task { await makeDefault() } }
                }
            }
        } footer: {
            if let failure { Text(failure).foregroundStyle(.secondary) }
        }
        .onAppear(perform: refresh)
        // The choice can also change in System Settings.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refresh()
        }
    }

    private func refresh() {
        isDefault = ["http", "https"].allSatisfy { scheme in
            URL(string: "\(scheme)://exemple.fr")
                .flatMap(NSWorkspace.shared.urlForApplication(toOpen:))
                .flatMap { Bundle(url: $0)?.bundleIdentifier } == Bundle.main.bundleIdentifier
        }
    }

    private func makeDefault() async {
        failure = nil
        do {
            for scheme in ["http", "https"] {
                try await NSWorkspace.shared.setDefaultApplication(
                    at: Bundle.main.bundleURL,
                    toOpenURLsWithScheme: scheme
                )
            }
        } catch {
            failure = "The default browser was not changed."
        }
        refresh()
    }
}
