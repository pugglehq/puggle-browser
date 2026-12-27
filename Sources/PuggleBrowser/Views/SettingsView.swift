import SwiftUI

enum SettingsPane: String {
    case general, privacy

    static let storageKey = "settingsPane"
}

struct SettingsView: View {
    @AppStorage(SettingsPane.storageKey) private var pane = SettingsPane.general

    var body: some View {
        TabView(selection: $pane) {
            Tab(value: .general) { GeneralSettings() } label: {
                Label { Text("General") } icon: { Icon.image(.gear) }
            }
            Tab(value: .privacy) { PrivacySettings() } label: {
                Label { Text("Privacy") } icon: { Icon.image(.eye) }
            }
        }
        .frame(width: 480)
        .scrollContentBackground(.hidden)
        .background(Theme.frame)
        .toggleStyle(InkToggleStyle())
        .tint(Theme.ink)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct GeneralSettings: View {
    @AppStorage(Session.restoresTabsKey) private var restoresTabs = true
    @AppStorage(SearchEngine.storageKey) private var searchEngine = SearchEngine.duckDuckGo

    var body: some View {
        Form {
            DefaultBrowserSettings()
            Section("At Launch") {
                Toggle("Reopen the tabs of the last session", isOn: $restoresTabs)
            }
            Section("Search") {
                Picker("Search Engine", selection: $searchEngine) {
                    ForEach(SearchEngine.allCases) { Text($0.name) }
                }
            }
            Section {
                LayoutPickers()
                    .pickerStyle(.segmented)
            } header: {
                Text("Layout")
            } footer: {
                Text("The address bar can be in the sidebar only if the tabs are there.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
